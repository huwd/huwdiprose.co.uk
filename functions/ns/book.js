// The book vocabulary and its SHACL shapes at /ns/book (#261), as Turtle
// or JSON-LD. There is no HTML version, so Turtle is the default and the
// fallback: a browser gets Turtle rather than a 406. /ns/book.ttl and
// /ns/book.jsonld are the same files, served statically.
import { handlePage } from '../../lib/linked_data.js';

const VOCABULARY = /^(\/ns\/book)()$/;
const VARIANTS = [
  { type: 'text/turtle', file: '.ttl', contentType: 'text/turtle; charset=utf-8' },
  { type: 'application/ld+json', file: '.jsonld', contentType: 'application/ld+json; charset=utf-8' },
];

export async function onRequest(context) {
  const url = new URL(context.request.url);
  // Pages routes /ns/book/ here too: one spelling only.
  if (url.pathname !== '/ns/book') {
    return Response.redirect(new URL(`/ns/book${url.search}`, url), 301);
  }
  return handlePage(context, VOCABULARY, { variants: VARIANTS, fallback: VARIANTS[0] });
}
