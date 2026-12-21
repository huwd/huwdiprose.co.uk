// Content negotiation for the linked-data spike (#261): one URL serves a
// page as HTML, Turtle or JSON-LD, chosen by the request's Accept header.
// docs/linked-data.md is the contract; this is its implementation.
//
// The build writes each representation as a static file next to the
// page: index.html, index.ttl and index.jsonld. A Pages Function picks
// one and fetches it through env.ASSETS, so this code never holds data.
//
// Selection follows RFC 9110 section 12.5.1. Each representation takes the
// q-value of the most specific Accept range matching it, and the highest
// q wins. Ties go to the earlier entry in the list, so HTML wins them.
// A missing or empty header gets the first entry. q=0 excludes a type.
// When nothing offered is acceptable, pages answer 406 Not Acceptable
// rather than guessing; see `fallback` below for the vocabulary's policy.
// Media-type parameters other than q (charset, JSON-LD profile) are
// accepted but don't affect the choice.
//
// Every negotiated response, including errors, carries Vary: Accept so
// caches keep representations apart. Headers are set here because Pages
// doesn't apply _headers to Function responses.

export const PAGE_VARIANTS = [
  // Listed in tie-break order.
  { type: 'text/html', file: '', contentType: 'text/html; charset=utf-8' },
  { type: 'text/turtle', file: 'index.ttl', contentType: 'text/turtle; charset=utf-8' },
  { type: 'application/ld+json', file: 'index.jsonld', contentType: 'application/ld+json; charset=utf-8' },
];

const CACHE_CONTROL = 'public, max-age=0, must-revalidate';
const CONDITIONAL_HEADERS = ['If-None-Match', 'If-Modified-Since'];

export function parseAccept(header) {
  if (!header || !header.trim()) return [];

  return header.split(',').flatMap((part) => {
    const [range, ...params] = part.trim().split(';').map((s) => s.trim());
    if (!/^[^/\s]+\/[^/\s]+$/.test(range)) return [];

    let q = 1;
    for (const param of params) {
      const [key, value] = param.split('=').map((s) => s.trim());
      if (key.toLowerCase() === 'q') {
        q = Number.parseFloat(value);
        if (!Number.isFinite(q) || q < 0 || q > 1) return [];
      }
    }
    return [{ range: range.toLowerCase(), q }];
  });
}

function specificity(range, type) {
  if (range === type) return 3;
  const [rangeMain, rangeSub] = range.split('/');
  if (rangeSub === '*' && rangeMain === type.split('/')[0]) return 2;
  if (range === '*/*') return 1;
  return 0;
}

function qualityFor(type, ranges) {
  let best = { specificity: 0, q: 0 };
  for (const { range, q } of ranges) {
    const s = specificity(range, type);
    if (s > best.specificity) best = { specificity: s, q };
  }
  return best.q;
}

// The chosen variant, or null when the header rules out every one.
export function chooseVariant(acceptHeader, variants) {
  const ranges = parseAccept(acceptHeader);
  if (ranges.length === 0) return variants[0];

  let chosen = null;
  let chosenQ = 0;
  for (const variant of variants) {
    const q = qualityFor(variant.type, ranges);
    if (q > chosenQ) {
      chosen = variant;
      chosenQ = q;
    }
  }
  return chosen;
}

function alternates(pagePath, variants) {
  return variants
    .filter((v) => v.file)
    .map((v) => `<${pagePath}${v.file}>; rel="alternate"; type="${v.type}"`)
    .join(', ');
}

function withCommonHeaders(headers, pagePath, variants, { negotiated }) {
  if (negotiated) headers.set('Vary', 'Accept');
  headers.set('Access-Control-Allow-Origin', '*');
  headers.set('Access-Control-Expose-Headers', 'Content-Type, Link, Vary, ETag');
  headers.set('Link', alternates(pagePath, variants));
  return headers;
}

function plain(status, body, pagePath, variants, extra = {}) {
  const headers = withCommonHeaders(
    new Headers({ 'Content-Type': 'text/plain; charset=utf-8', 'Cache-Control': CACHE_CONTROL, ...extra }),
    pagePath,
    variants,
    { negotiated: true },
  );
  return new Response(body, { status, headers });
}

async function serveVariant({ request, env }, pagePath, variant, variants, { negotiated }) {
  const method = request.method.toUpperCase();

  // Pages doesn't apply _redirects to requests a Function handles, but
  // env.ASSETS does. So ask it whether the page itself has moved, without
  // following, and pass the redirect on for every representation: a data
  // client then negotiates again at the page's new URL.
  const probe = await env.ASSETS.fetch(new Request(new URL(pagePath, request.url), { method: 'HEAD', redirect: 'manual' }));
  if (probe.status >= 300 && probe.status < 400 && probe.headers.has('Location')) {
    const target = new URL(probe.headers.get('Location'), request.url);
    target.pathname += variant.file && !negotiated ? variant.file : '';
    target.search = new URL(request.url).search;
    const headers = withCommonHeaders(new Headers({ Location: target.pathname + target.search }), pagePath, variants, { negotiated });
    return new Response(null, { status: probe.status, headers });
  }

  const assetHeaders = new Headers();
  for (const name of CONDITIONAL_HEADERS) {
    if (request.headers.has(name)) assetHeaders.set(name, request.headers.get(name));
  }
  const asset = await env.ASSETS.fetch(new Request(new URL(pagePath + variant.file, request.url), { method, headers: assetHeaders, redirect: 'manual' }));

  // Never hand out HTML as RDF: a missing data file, or the site's 404
  // page standing in for one, is a 404 for that representation.
  const assetType = asset.headers.get('Content-Type') || '';
  const isHtmlVariant = variant.file === '';
  if (asset.status !== 304 && (!asset.ok || (!isHtmlVariant && assetType.startsWith('text/html')))) {
    if (isHtmlVariant) {
      const headers = withCommonHeaders(new Headers(asset.headers), pagePath, variants, { negotiated });
      return new Response(method === 'HEAD' ? null : asset.body, { status: asset.status, headers });
    }
    return plain(404, `No ${variant.type} representation of ${pagePath}\n`, pagePath, variants);
  }

  const headers = withCommonHeaders(new Headers(asset.headers), pagePath, variants, { negotiated });
  headers.set('Content-Type', variant.contentType);
  headers.set('Cache-Control', CACHE_CONTROL);
  const body = method === 'HEAD' || asset.status === 304 ? null : asset.body;
  return new Response(body, { status: asset.status, headers });
}

// Serve a request for a page matched by `pattern`, whose first group is
// the page's path (with its trailing slash) and whose optional second
// group names one of its data files directly. Anything else under the
// route falls through to static assets untouched.
//
// `fallback`, when given, is served instead of a 406 when nothing offered
// is acceptable: the vocabulary uses it, so a browser still gets Turtle.
export async function handlePage(context, pattern, { variants = PAGE_VARIANTS, fallback = null } = {}) {
  const { request } = context;
  const url = new URL(request.url);
  const match = url.pathname.match(pattern);

  if (!match) {
    // The page without its trailing slash: send everything to the one
    // canonical spelling, as Pages does for HTML, but for every format.
    const slashed = `${url.pathname}/`.match(pattern);
    if (slashed && !slashed[2]) {
      return new Response(null, {
        status: 308,
        headers: withCommonHeaders(new Headers({ Location: `${slashed[1]}${url.search}` }), slashed[1], variants, { negotiated: true }),
      });
    }
    return context.next();
  }

  const [, pagePath, file] = match;
  const method = request.method.toUpperCase();

  if (method === 'OPTIONS') {
    const headers = withCommonHeaders(new Headers(), pagePath, variants, { negotiated: true });
    headers.set('Access-Control-Allow-Methods', 'GET, HEAD, OPTIONS');
    headers.set('Access-Control-Allow-Headers', 'Accept, If-None-Match, If-Modified-Since');
    headers.set('Access-Control-Max-Age', '86400');
    return new Response(null, { status: 204, headers });
  }

  if (method !== 'GET' && method !== 'HEAD') {
    return plain(405, 'Method Not Allowed\n', pagePath, variants, { Allow: 'GET, HEAD, OPTIONS' });
  }

  // A data file asked for by name: no negotiation, no Vary.
  if (file) {
    const variant = variants.find((v) => v.file === file);
    return serveVariant(context, pagePath, variant, variants, { negotiated: false });
  }

  const variant = chooseVariant(request.headers.get('Accept'), variants) || fallback;
  if (!variant) {
    const offered = variants.map((v) => v.type).join(', ');
    return plain(406, `Not Acceptable. Available: ${offered}\n`, pagePath, variants);
  }
  return serveVariant(context, pagePath, variant, variants, { negotiated: true });
}
