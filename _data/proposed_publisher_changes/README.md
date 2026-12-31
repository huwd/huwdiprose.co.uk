# Proposed publishers for audiobook editions

Draft publisher (P123) statements for the 220 audiobook editions that our records link to and that have no publisher on Wikidata.
They follow the model proposed in #369 and on the WikiProject Books talk page on 21 December 2026.
Nothing here has been written to Wikidata.
The talk page proposal had one reply, from Vicarage, which supported the imprint as credited and P1932 only when the credit differs. The week's wait ended on 28 December 2026.

## The rules

- Each edition gets the imprint as credited in the Audible UK catalogue, not the company behind it.
- Each statement is referenced to the catalogue URL that the earlier ASIN and ISBN batches used, with the date it was retrieved.
- Where the credit differs from the item's name, the statement carries object of statement named as (P1932) with the exact credit.
- A name with no evidence behind it gets unknown value, with the credit in P1932.

## Files

- `2026-12-28-audiobook-publishers-ready.json`: the edits for the editions marked ready or unknown value, in the format that `scripts/improve_items.rb` reads.
- `audiobook-publishers-review.json`: one row for each of the 220 editions, with the credit, our record's name, the ISBN prefix, the proposed item and its status.
- `audiobook-publishers-mapping.json`: each credited name with the item, status and note it was given in review.

## Before writing

1. Fetch the catalogue again, and set the retrieved date (P813) to the day of writing.
2. Run `bundle exec ruby scripts/improve_items.rb _data/proposed_publisher_changes/2026-12-28-audiobook-publishers-ready.json` under `with-secrets` to see the plan.
3. Add `--write` only once the plan has been agreed.

On 31 December 2026 the catalogue was fetched again for the 92 ready editions. Every credit matched, and none of the editions had gained a publisher. The retrieved dates are set to 31 December 2026, and a dry run planned 92 edits, with none already present.

## Status of the 220 editions

| Status | Editions | Meaning |
|---|---|---|
| ready | 90 | An item exists and fits. In the ready proposal. |
| check | 69 | An item exists, but something needs confirming first. |
| decision | 22 | Needs a modelling decision: a "Digital" name or a joint credit. |
| needs-item | 34 | No item yet: needs a strong imprint item first. |
| somevalue | 2 | No evidence for the name: unknown value with the credited name. In the ready proposal. |
| no-credit | 3 | The catalogue gives no publisher name. |

### Check

An item exists, but something needs confirming first.

| Credit | Editions | Item | Note |
|---|---|---|---|
| Penguin | 18 | Q1336200 Penguin Books | Penguin Books; prefix decides Penguin Books vs Penguin Audio |
| Bolinda Publishing Pty Ltd. | 7 | Q116980330 Bolinda Publishing | Bolinda item has no identifier yet |
| Faber & Faber | 7 | Q898097 Faber & Faber | duplicate Q2516668 to merge first |
| Bloomsbury Publishing | 6 | Q138218859 Bloomsbury Publishing | imprint item; plc is Q568642 |
| William Collins | 5 | Q8007001 William Collins, Sons | item is 'William Collins, Sons'; modern imprint may need its own item |
| BBC Audio | 3 | none | Q4834788 BBC Audiobooks dissolved 2013; BBC Audio is a later PRH-licensed imprint? |
| Bolinda Publishing Pty Ltd | 3 | Q116980330 Bolinda Publishing | Bolinda item has no identifier yet |
| HarperCollins | 3 | Q95149 HarperCollins | US parent item; UK edition may be HarperCollins UK (Q1586013) |
| Macmillan | 3 | Q2108217 Macmillan Publishers | probably Pan Macmillan; prefix 978-1-5098 / 978-1-0350 |
| Blackstone Audio, Inc. | 2 | Q140921526 Blackstone Audio, Inc. | item has no identifier |
| Tor | 2 | Q80424644 Tor UK | Tor UK; confirm UK not US |
| Blackstone Publishing | 1 | Q116175101 Blackstone Publishing | item has no identifier |
| Bolinda audio | 1 | Q116980330 Bolinda Publishing | Bolinda item has no identifier yet |
| Chelsea Green Publishing | 1 | Q25022148 Chelsea Green Publishing | item has no identifier |
| Chelsea Green Publishing Company | 1 | Q25022148 Chelsea Green Publishing | item has no identifier |
| Ebury Digital | 1 | Q137101546  | item has no English label |
| HarperVoyager | 1 | Q89506071 HarperVoyager | duplicate Q137621961 to merge first |
| IT Revolution Press | 1 | Q141176729 IT Revolution | two IT Revolution items: Q141176729, Q63564737 |
| Pearson Education, Inc. | 1 | Q6420723 Pearson Education | Pearson Education item is broad |
| Tinder Press | 1 | Q102161524 Tinder Press | item has no identifier |
| Two Roads | 1 | Q7859199 Two Roads | item has no identifier |

### Decision

Needs a modelling decision: a "Digital" name or a joint credit.

| Credit | Editions | Item | Note |
|---|---|---|---|
| Vintage Digital | 13 | none | own imprint item, or UK Vintage with P1932? No UK Vintage item exists |
| Cornerstone Digital | 4 | none | a 'Digital' imprint name: Cornerstone (PRH UK) has no item |
| QUEST from W. F. Howes Ltd | 2 | none | QUEST imprint item, or W. F. Howes with P1932? |
| Audible Studios for Bloomsbury | 1 | none | joint credit; ISBN is Bloomsbury's |
| RH AudioGo | 1 | none | joint label: Random House with AudioGO (BBC Audiobooks successor) |
| Virgin Digital | 1 | Q3138589 Virgin Books | 'Digital' name: Virgin Books with P1932? |

### Needs item

No item yet: needs a strong imprint item first.

| Credit | Editions | Item | Note |
|---|---|---|---|
| Little, Brown Audio | 6 | none | MusicBrainz label 395f36a5 (US Little, Brown); UK use under Hachette Audio UK? |
| Profile Audio | 4 | none | imprint of Profile Books (Q7248254) |
| Simon & Schuster Audio UK | 4 | none | parent Simon & Schuster UK (Q137121819, no English label) |
| Ascent Audio | 2 | none | shares 978-1-6637 with Upfront Books |
| BBC Digital Audio | 2 | none | PRH audio imprint under BBC licence |
| Macmillan Digital Audio | 2 | none | MusicBrainz: audiobook imprint of Pan Macmillan |
| Upfront Books | 2 | none | shares 978-1-6637 with Ascent Audio |
| Balance | 1 | none | Hachette imprint? |
| Baskerville | 1 | none | John Murray Press imprint |
| Echo Point Books & Media, LLC | 1 | none | independent US |
| Fig Tree | 1 | none | Penguin imprint |
| Gateway | 1 | none | Orion imprint (Gollancz) |
| HarperNorth | 1 | none | HarperCollins UK imprint |
| Mantle | 1 | none | Pan Macmillan imprint |
| Penguin Life | 1 | none | Penguin imprint |
| Seven Dials | 1 | none | Orion imprint |
| Trapeze | 1 | none | Orion imprint |
| Watkins Publishing | 1 | none | independent; Watkins Media |
| riverrun | 1 | none | Quercus imprint (Hachette UK) |

### No credit

The catalogue gives no publisher name.

| Credit | Editions | Item | Note |
|---|---|---|---|
| (none) | 3 | none | Audible gives no publisher |

## Where our records differ from the catalogue

53 of our records give a different publisher name from the catalogue.
The Wikidata statements follow the catalogue, because it is the reference.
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
