# Linked data for reviews and reading

Each book review page, the reading log at `/reading/` and the book vocabulary at `/ns/book` are published as linked data. The same URL that shows a person a web page gives a program Turtle or JSON-LD when it asks for one with the `Accept` header. This document is the publication contract: what is published, under which identifiers, and how requests are answered.

It started as the spike in [issue #261](https://github.com/huwd/huwdiprose.co.uk/issues/261), which recommended keeping negotiated URLs. [Deployment and caching](#deployment-and-caching) records how it was tested, why there is no edge cache rule, and how to roll it back.

## Publication contract

| Item | Value |
| --- | --- |
| Pages covered | Every review under `/review/book/`, single-book and multi-book; `/reading/`; `/ns/book` |
| Formats | HTML, Turtle (`text/turtle`) and JSON-LD (`application/ld+json`) |
| Identifier host | `https://huwdiprose.co.uk`, matching `rel=canonical` and the WebID |
| Vocabulary | [schema.org](https://schema.org/), plus Wikidata's subtitle property (P1680) |
| Source of truth | Book frontmatter in `src/_books/` and `src/_reviews/` |
| Update policy | Changes are made through Git and deployed with the site |

The bare domain currently redirects to `www` for every path except `/profile`, so an identifier on the bare domain resolves through a `301`. [Issue #388](https://github.com/huwd/huwdiprose.co.uk/issues/388) considers retiring `www`.

## Identifiers

A review page describes several things, and each has its own identifier, built from the page's URL:

| Identifier | Type | What it is |
| --- | --- | --- |
| `<page>` | `schema:WebPage` | The page itself |
| `<page>#review` | `schema:Review` | Huw's review, with its rating at `<page>#rating` |
| `<page>#book` | `schema:Book` | The work being reviewed |
| `<page>#edition-1`, `-2`… | `schema:Book` or `schema:Audiobook` | Each copy Huw read, in frontmatter order |
| `<page>#reading` | `schema:ReadAction` | Huw reading those copies, with start and finish dates |
| `https://huwdiprose.co.uk/profile#me` | `schema:Person` | Huw, the review's author and the reader (his [WebID](webid.md)) |

A multi-book review page has a `#review` that reviews each book it covers.

Books without a review page of their own are described on `/reading/` instead, so the data never names a URL the site doesn't serve. Their identifiers are fragments named after the book's file: `/reading/#2020-06-30-wolf-hall`, with `-reading` and `-edition-N` for the other nodes.

Works and editions link to Wikidata with `schema:sameAs`. Frontmatter keeps Wikidata page URLs (`https://www.wikidata.org/wiki/Q…`), and the published graph uses entity IRIs (`http://www.wikidata.org/entity/Q…`). A value that isn't a complete QID is left out rather than published as a placeholder.

The review's author is always Huw's WebID, and a book's authors are separate `schema:Person` nodes with only a name, so the two can't be confused.

## What is not published

- Private identifiers, such as the audiobook library's item IDs, and the `asin` field.
- The review text. The page carries it; the graph says what was reviewed and how it was rated.
- Books still being read. `/reading/` lists finished books, as the HTML page does.

## How it is served

| Request | Response |
| --- | --- |
| A review or `/reading/` from a browser, with no `Accept` header, or with `*/*` | HTML |
| A review or `/reading/` asking for `text/turtle` | Turtle |
| A review or `/reading/` asking for `application/ld+json` | JSON-LD |
| A review or `/reading/` asking only for other formats, such as `application/rdf+xml` or `application/json` | `406 Not Acceptable`, listing the formats on offer |
| `<page>index.ttl` or `<page>index.jsonld` | That format, without negotiation |
| A page without its trailing slash | `308` to the slashed URL, for every format |
| A review whose URL has moved (`src/_redirects`) | The same `301` for every format, so a data client negotiates again at the new URL |
| A review that doesn't exist, asked for as data | `404` as plain text, never an HTML page |
| `/ns/book` | Turtle by default, JSON-LD on request. Unsupported formats also get Turtle |
| `/ns/book.ttl` and `/ns/book.jsonld` | That format, served statically |
| `OPTIONS` on a review or `/reading/` | `204` with CORS headers |
| Any other method | `405` |

Each format takes the q-value of the most specific `Accept` range that matches it, as RFC 9110 sets out, and the highest wins. Ties go to HTML, then Turtle, then JSON-LD. `q=0` excludes a format. Media-type parameters other than `q`, such as `charset` or a JSON-LD `profile`, are accepted but don't change the choice.

### Why a 406, and why `/ns/book` differs

A data client that names only formats the site doesn't offer gets a `406`, not HTML it might mistake for data. Browsers always send `*/*` or `text/html`, so people never see the `406`. `/ns/book` has no HTML version, so it falls back to Turtle instead, as `/profile` does.

`application/json` isn't offered as a separate format. JSON-LD is already JSON, and no client so far needs a different shape.

### Headers

Every negotiated response, including errors and redirects, includes:

- `Vary: Accept`
- `Access-Control-Allow-Origin: *`, with `Content-Type`, `Link`, `Vary` and `ETag` exposed
- a `Link` header giving the Turtle and JSON-LD alternates
- `Cache-Control: public, max-age=0, must-revalidate`

Turtle and JSON-LD each have their own `ETag`, from their own file. `If-None-Match` and `If-Modified-Since` are passed through, so a client revalidating with an ETag gets a `304` for that format only, and an HTML request carrying a Turtle ETag gets the HTML in full. Deployed Pages sends no `ETag` on HTML, on the live site as well as previews, so HTML can't be revalidated. Local `wrangler pages dev` does send one.

HTML pages also advertise their data with `<link rel="alternate">` in the head, and embed the same graph as JSON-LD in a `<script>` element.

### Files

| File | Purpose |
| --- | --- |
| `plugins/book_graph.rb` | Builds the graph for a review, a multi-book review or `/reading/`, and writes it as Turtle or JSON-LD |
| `plugins/builders/linked_data.rb` | Writes `index.ttl` and `index.jsonld` beside each page, builds `/ns/book`, adds discovery links and the embedded JSON-LD |
| `lib/linked_data.js` | Negotiation, headers, redirects and error handling for the Functions below |
| `functions/review/book/[[path]].js` | Negotiates review pages |
| `functions/reading/[[path]].js` | Negotiates `/reading/`. The year pages under it stay static |
| `functions/ns/book.js` | Negotiates `/ns/book` |
| `src/_headers` | Headers for direct requests to `/ns/book.ttl` and `/ns/book.jsonld` |
| `scripts/check_linked_data.rb` | Checks the contract |

The Turtle, the JSON-LD and the embedded JSON-LD are all written from one graph, so they describe the same statements.

Pages doesn't apply `_redirects` to requests a Function handles. The review Function therefore asks the static assets whether a page has moved before serving it, without following the redirect, and passes the redirect on. Without this, a moved review's old URL would serve the new page's content with a `200`.

## Checking it

`rake verify` runs these checks against the build output and a local `wrangler pages dev` server, after the smoke, redirect and WebID checks.

To check a Pages preview or the live site, optionally naming a review:

```sh
bundle exec rake "check_linked_data[https://<preview>.pages.dev]"
bundle exec rake "check_linked_data[https://huwdiprose.co.uk,/review/book/2026/12/08/the-rouse/]"
```

The build checks confirm, for every review page and `/reading/`, that:

- the Turtle, the JSON-LD and the embedded JSON-LD are the same graph (isomorphic)
- every identifier is absolute, on the bare domain or external, with no `www` identifiers and no Wikidata page URLs or placeholders
- each review is a `schema:Review` by the named WebID, about books described in the same graph, whose authors aren't the reviewer
- the page advertises both alternates

The HTTP checks cover every row of the table in [How it is served](#how-it-is-served): weighted preferences, ties, wildcards, `q=0`, unsupported formats and media-type parameters, `HEAD`, per-format ETags and `304`s, redirects, trailing slashes, missing resources and CORS. As in the WebID checks, RDF is parsed against the URL actually fetched, so a relative identifier fails instead of passing only in production.

## Deployment and caching

### Pages preview: tested 21 December 2026

The Pages build bundled the Functions and their shared module unchanged. Against the preview deployment for [pull request #389](https://github.com/huwd/huwdiprose.co.uk/pull/389):

- `check_linked_data.rb` passed all 78 HTTP checks, and `check_webid.rb` passed.
- 24 requests alternating HTML, Turtle and JSON-LD, in both orders, each got the format asked for.
- Responses had no `cf-cache-status` header: the preview served every request fresh from the Function, so it says nothing about the custom domain's cache.
- The first request, seconds after the deployment finished, got a `404` for a review that then served normally. Checks against a new deployment should wait briefly or retry.

### Live site: tested 21 December 2026

After the merge, `check_linked_data.rb` passed all 78 checks against `https://www.huwdiprose.co.uk`, and `check_webid.rb` passed. 30 requests alternating HTML, Turtle and JSON-LD, in both orders, each got the format asked for. A Turtle request to a bare-domain identifier followed the `301` to `www` and got Turtle.

### Edge caching: not used

Cloudflare's edge doesn't cache these responses. Review pages, `/reading/`, `/ns/book` and `/profile` all report `cf-cache-status: DYNAMIC`. Every request reaches the Function, which fetches the right file from Pages' asset store, so the edge can't serve one format in place of another. The `Vary: Accept` header is still sent, for browser and other downstream caches.

A cache rule that varies on `Accept` would save Function runs and a little latency. It would also bring a risk of mixed-up formats if Cloudflare normalised `Accept` differently from the rules above, stale pages after deploys until a purge, and configuration outside this repository. Traffic doesn't justify that, so there is no cache rule. Don't add one for these paths without revisiting this decision.

### Function usage

The site is on the Workers Free plan. Static files are free and unlimited, but every request to a review page, `/reading/`, `/ns/book` or `/profile` runs a Function. Together they share the plan's 100,000 requests a day, which resets at midnight UTC. On launch day the count was 216.

If the allowance ran out, Pages would follow the project's **Fail open / closed** setting (Workers & Pages → the project → Settings → Runtime). It is set to **fail open**, confirmed on 21 December 2026. Failing open, Pages keeps serving static assets where a Function would normally run first ([Pages Functions routing](https://developers.cloudflare.com/pages/functions/routing/)). Reviews, `/reading/` and the rest of the site would keep working for people, but only as HTML, and `/profile` would return its HTML page instead of Turtle, breaking Solid logins until midnight UTC. Failing closed would instead show an error page on every path with a Function, including the WebID.

If daily Function requests approach about 20% of the allowance, either upgrade to Workers Paid or roll back as below.

### Rollback

Delete `functions/review/book/[[path]].js`, `functions/reading/[[path]].js` and `functions/ns/book.js`, then redeploy. The pages then serve HTML as before. The data stays reachable at `index.ttl` and `index.jsonld`, advertised with `<link rel="alternate">` and embedded in each page as JSON-LD. `/profile` is unaffected.

## Known limits

- **Stub identifiers can move.** A stub's file is renamed when the book is finished or reviewed, and a reviewed book moves from `/reading/#…` to its own page. Nothing yet links the old identifier to the new one.
- **`/reading/` is large.** It describes every finished book: about 420 KB as Turtle and 550 KB as JSON-LD. Splitting it by year would make it smaller.
- **People are names only.** Book authors, narrators and translators have no identifiers, even when Wikidata has them.
- **`/ns/book` has no HTML view.** A browser gets the Turtle.
- **Only `/ns/book` is published.** The `old:` (deprecated) and unmapped namespaces in `schema/book.context.jsonld` are not.
