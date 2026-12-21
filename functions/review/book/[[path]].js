// Negotiated HTML, Turtle and JSON-LD for book review pages (#261). See
// lib/linked_data.js and docs/linked-data.md.
import { handlePage } from '../../../lib/linked_data.js';

const REVIEW_PAGE = /^(\/review\/book\/\d{4}\/\d{2}\/\d{2}\/[^/]+\/)(index\.(?:ttl|jsonld))?$/;

export const onRequest = (context) => handlePage(context, REVIEW_PAGE);
