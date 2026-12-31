# Publishers for audiobook editions

This directory records how publisher (P123) statements were added to the 220 audiobook editions that our records link to on Wikidata and that had no publisher.
All of them were written to Wikidata on 31 December 2026, and every one of the 220 editions now has a publisher.
The files are the edits as they were written, in the format that `scripts/improve_items.rb` reads, so each batch can be checked or rerun against Wikidata.

The model was proposed in #369 and on the [WikiProject Books talk page](https://www.wikidata.org/wiki/Wikidata_talk:WikiProject_Books) on 21 December 2026.
The proposal had one reply, from Vicarage, which supported the imprint as credited and P1932 only when the credit differs.
The week's wait ended on 28 December 2026.

## The rules

- Each edition gets the imprint as credited when it was published, not the company behind it.
- Each statement is referenced to the source of the credit, usually the Audible catalogue entry, with the date it was retrieved.
- Where the credit differs from the item's name, the statement carries object of statement named as (P1932) with the exact credit.
- Where an imprint has no item and no identifier that would make a new item notable, the edition gets the company that owns the imprint, with the imprint's name in P1932. For example, "Profile Audio" goes to Profile Books (Q7248254) with P1932 "Profile Audio".
- A name with no evidence behind it gets unknown value, with the credit in P1932.
- The publisher is the one credited when the edition was published, and it is not changed afterwards. Mergers, sales, renames and closures are recorded on the publisher items: a dated parent organisation (P749) or owner (P127) when an imprint survives, and dissolved (P576) with replaced by (P1366) or merged into (P7888) when it does not. That keeps a trace from every edition to the company behind its publisher today, without editing editions after each deal. The trace shows corporate succession, not who holds the rights to a title now.
- Catalogues rewrite publisher names after mergers, so the catalogue's credit is checked against the edition's ℗ line and its ISBN prefix and publication date. Where they show a different publisher at the time, that publisher is used. For example, two BBC titles from 2006 and 2008 now carry "(P) BBC Studios Distribution Ltd", but were published by BBC Audiobooks.
- A retailer credit can be the name of a group's sales account rather than the imprint. *Capitalist Realism* is credited to "Watkins Publishing", but its ℗ line and Repeater's own audiobook page name Repeater Books, so it gets Repeater Books.
- New publisher items must score strong in `scripts/notability_audit.rb` in their own right: an external identifier that is not a social media account, and a reference URL.

## What was written

| File | Editions | What it covers |
|---|---|---|
| `2026-12-28-audiobook-publishers-ready.json` | 92 | Editions whose credit matched an existing item, including 2 with unknown value |
| `2026-12-31-audiobook-publishers-checked.json` | 64 | Editions that needed a check first: Penguin, BBC Audio, Bolinda, Faber, Macmillan, HarperCollins and others |
| `2026-12-31-audiobook-publishers-joint.json` | 3 | Joint credits: "Audible Studios for Bloomsbury" and "QUEST from W. F. Howes Ltd" |
| `2026-12-31-audiobook-publishers-no-credit.json` | 2 | *Recoding America* (Audible Studios) and *The Internet Con* (self-published by Cory Doctorow) |
| `2026-12-31-audiobook-publishers-imprints.json` | 36 | Imprints with no item, sent to the owning publisher with P1932, and *Clean Code*, *The Clean Coder* and *Clean Architecture* to Upfront Books |
| `2026-12-31-penguin-random-house-uk.json` | 20 | Vintage Digital, Cornerstone Digital, Virgin Digital, RH AudioGo and BBC Digital Audio, to The Random House Group |
| `2026-12-31-echo-point.json` | 1 | *How to Blow Up a Pipeline*, with its ISBN, title, language, date and narrator credit |
| `2026-12-31-repeater.json` | 1 | *Capitalist Realism*, to Repeater Books |
| `2026-12-31-word-for-world.json` | 1 | *The Word for World Is Forest* (2009 recording), to Audible Frontiers, from its MusicBrainz release |

The proposal files also hold edits to publisher items: company numbers, MusicBrainz label IDs and parent organisations.

Some edits were made by one-off scripts and are not in these files:

- two UK editions, *Crack-Up Capitalism* and *How to Survive a Crisis*, moved from the US Penguin Audio item (Q40132019) to Penguin Books with P1932 "Penguin Audio". *The Witch's Heart* stays on the US item, because its ISBN (978-0-593) is a US one
- the publication dates of *Recoding America* (2023-06-13) and *Capitalist Realism* (2024-01-04) were corrected from print edition dates
- the new items listed below were created with the Wikidata API
- *Material World* was moved from The Random House Group to Virgin Books (Q3138589), keeping P1932 "Virgin Digital", because Virgin Books has its own item

## New and merged publisher items

Created on 31 December 2026, each referenced to its company register or catalogue record:

| Item | Identifier | Why |
|---|---|---|
| [Q143469869](https://www.wikidata.org/wiki/Q143469869) Penguin Random House UK | Companies House 00734421 | UK parent company of Penguin Books and The Random House Group (#396) |
| [Q143469871](https://www.wikidata.org/wiki/Q143469871) The Random House Group | Companies House 00954009 | Publisher of the UK Random House imprints (#396) |
| [Q143469593](https://www.wikidata.org/wiki/Q143469593) Upfront Books | OpenCorporates us_ct/1294352 | Published three 2021 audiobooks before RBmedia bought its catalogue in July 2022 |
| [Q143469553](https://www.wikidata.org/wiki/Q143469553) Echo Point Books & Media | OpenCorporates us_vt/0023919, MusicBrainz label | Vermont bookseller that produced its own audiobook |
| [Q143469783](https://www.wikidata.org/wiki/Q143469783) Watkins Media | Companies House 09171151 | Parent company of Repeater Books |
| [Q143470034](https://www.wikidata.org/wiki/Q143470034) Audible Frontiers | MusicBrainz label | Audible's imprint from 2008, replaced by Audible Studios |

Duplicates merged on the same day:

- Q140921526 "Blackstone Audio, Inc." into Blackstone Audio (Q4923391)
- Q63564737 into IT Revolution (Q141176729)
- Q122812248 into William Collins (Q107551407), the modern HarperCollins imprint

## Status of the 220 editions

| Route | Editions |
|---|---|
| Existing item for the credited imprint | 165 |
| Owning publisher with the imprint in P1932 | 48 |
| New publisher item | 5 |
| Unknown value with the credit in P1932 | 2 |
| **Total** | **220** |

`audiobook-publishers-review.json` keeps the status each edition had on 21 December 2026, before any of this was written.

## Remaining work

- Owners (P127) above Penguin Random House UK are recorded only on the global Penguin Random House item (Q2908540). A Bertelsmann UK Limited item was not created.
- UK Penguin Audio has no item of its own. Its two editions can move to one if a MusicBrainz label or WikiProject consensus supports it.

## Files

- `audiobook-publishers-review.json`: one row for each of the 220 editions, with the credit, our record's name, the ISBN prefix, the proposed item and its status on 21 December 2026.
- `audiobook-publishers-mapping.json`: each credited name with the item, status and note it was given in that review.
- The dated JSON files listed under "What was written".

To check a batch against Wikidata, run `bundle exec ruby scripts/improve_items.rb <file>` under `with-secrets`. Edits already present are reported as such, and nothing is written without `--write`.

## Where our records differ from the catalogue

53 of our records give a different publisher name from the catalogue.
The Wikidata statements follow the publisher at the time of publication, which is usually the catalogue's credit.
Updating the records to match is a separate change.

| Title | Our record | Catalogue |
|---|---|---|
| A Closed and Common Orbit | Hodder & Stoughton | Hodderscape |
| A Place of Greater Safety | (none) | W. F. Howes Ltd |
| Ancillary Justice | Hachette Audio UK | Little, Brown Book Group |
| Ancillary Mercy | Hachette Audio UK | Little, Brown Audio |
| Atomic Habits | Penguin Audio | Cornerstone Digital |
| Bring Up the Bodies | Whole Story Audiobooks | W. F. Howes Ltd |
| Butler to the World | Hachette Audio UK | Profile Audio |
| By the Sea | (none) | Bloomsbury Publishing |
| Consider Phlebas | Hachette Audio UK | Little, Brown Audio |
| Crashed | Penguin Books Ltd | Penguin |
| David Attenborough's New Life Stories | BBC Worldwide Ltd | BBC Digital Audio |
| Educated | Random House Audiobooks | Cornerstone Digital |
| Entangled Life | Penguin Audio | Vintage Digital |
| Ethics (2nd Edition) | (none) | Tantor Media |
| Excession | Hachette Audio UK | Little, Brown Book Group |
| Exercised | Penguin Audio | Allen Lane |
| Greetings from Bury Park | Whole Story Audio | W. F. Howes Ltd |
| Half of a Yellow Sun | HarperCollins Publishers Limited | Fourth Estate |
| In the Realm of the Last Man | (none) | Profile Audio |
| Inversions | Hachette Audio UK | Little, Brown Book Group |
| Is a River Alive? | (none) | Penguin |
| Leviathan Falls | Recorded Books, Inc. | Recorded Books |
| Look to Windward | Hachette Audio UK | Little, Brown Book Group |
| Lovecraft Country | Macmillan Digital Audio | Picador |
| Matter | Hachette Audio UK | Little, Brown Book Group |
| Moonlight Express | (none) | Bloomsbury Publishing |
| Nature's Ghosts | (none) | HarperNorth |
| Notes from the Underground | (none) | Christian Audio |
| Quest in Paradise | BBC Worldwide Ltd | BBC Audio |
| Shutdown | Penguin Audio | Allen Lane |
| Staying Power | (none) | W. F. Howes Ltd |
| Surface Detail | Hachette Audio UK | Little, Brown Book Group |
| The Age of Surveillance Capitalism | Hachette Audio | PublicAffairs |
| The Book of Trespass | Bloomsbury Publishing Plc | Bloomsbury Publishing |
| The City We Became | Hachette Audio UK | Little, Brown Audio |
| The Director | (none) | riverrun |
| The Fat Years | Random House AudioBooks | RH AudioGo |
| The Good Immigrant | Random House Audiobooks | Cornerstone Digital |
| The Hydrogen Sonata | Hachette Audio UK | Little, Brown Book Group |
| The Long Way to a Small, Angry Planet | Hodder & Stoughton | Hodderscape |
| The Memory Police | Penguin Audio | Vintage Digital |
| The Player of Games | Hachette Audio UK | Little, Brown Audio |
| The State of the Art | Hachette Audio UK | Little, Brown Book Group |
| The Thinking Machine | (none) | Vintage Digital |
| The Undercover Economist | Hachette Audio UK | Little, Brown Book Group |
| The Year of the Flood | Doubleday Nan A. Talese | Bolinda Publishing Pty Ltd. |
| There Is No Antimemetics Division | Penguin Audio | Penguin |
| This Is Going to Hurt | Picador | Macmillan Digital Audio |
| Use of Weapons | Hachette Audio UK | Little, Brown Audio |
| Vesper Flights | Penguin Audio | Vintage Digital |
| Who Rules the World? | Penguin Audio | Penguin |
| Wolf Hall | Whole Story Audiobooks | W. F. Howes Ltd |
| Zoo Quest for a Dragon | BBC Worldwide Ltd | BBC Audio |
