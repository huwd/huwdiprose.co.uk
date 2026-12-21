// Negotiated HTML, Turtle and JSON-LD for /reading/ (#261). The year
// pages under /reading/ fall through to static assets. See
// lib/linked_data.js and docs/linked-data.md.
import { handlePage } from '../../lib/linked_data.js';

const READING_PAGE = /^(\/reading\/)(index\.(?:ttl|jsonld))?$/;

export const onRequest = (context) => handlePage(context, READING_PAGE);
