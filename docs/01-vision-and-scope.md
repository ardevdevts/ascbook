# 01 — Vision and scope

## The problem

People who read ebooks do not read one format. A novel is an EPUB. A textbook,
a paper, a manual, a scanned book — those are PDFs. Most readers pick one
format and treat the other badly: EPUB readers open PDFs as a zoomable image
viewer with no outline and no real navigation; PDF readers show EPUBs as a wall
of unstyled text. So readers install two apps, split their library, and lose
track of what they have read.

Reading statistics have the same problem from the other side. Apps either do
not measure anything, or they measure something that does not survive contact
with reality: minutes that include the time the phone sat face-up on a table,
"pages" that change when you resize the window, streaks that break because a
session was recorded at the wrong midnight. Numbers that cannot be trusted are
worse than no numbers, because people make decisions with them.

## The product

One local library for PDF and EPUB, with a reading surface that gets out of the
way, and statistics computed from measured reading rather than guessed at.

The page is the product. Everything else — the library, the settings, the
charts — exists to get a reader back to the page, or to tell them something
true about the time they spent there.

## Principles

1. **The page is the product.** Chrome hides. Settings are one gesture away and
   then gone. Nothing animates while the reader is reading.
2. **Two formats, no second-class citizens.** PDF keeps its fixed layout and
   gets real navigation, outline, zoom, and search. EPUB reflows and gets real
   typography. Neither is forced to imitate the other.
3. **Settings travel with the reader, not the book.** Typography and theme are
   global defaults. A book can override them, and the override is visible and
   resettable. Nobody should re-set their font size forty times.
4. **Numbers you can defend.** Every stat has a written definition, a known
   source, and an answer for "why does it say that?" Time only counts while the
   reader is actually in the book. Progress never goes backwards because the
   reader flipped back a page.
5. **Yours, locally.** No account, no server, no network requirement. The
   library is a folder the reader owns and can back up. Nothing leaves the
   device unless the reader exports it.
6. **Accessible by default.** Large text, high contrast, keyboard operation,
   and screen-reader labels are not a mode. They are how the app works.

## Platforms

v1 targets phones, tablets, and desktop as equal citizens. Every feature must
have both a touch path and a pointer-and-keyboard path; a feature that only
works with a mouse is incomplete.

| Platform | v1 | Notes |
|----------|----|-------|
| Android (phone, tablet) | Yes | Primary mobile target |
| iOS (iPhone, iPad) | Yes | Primary mobile target |
| Windows | Yes | Primary desktop target |
| Linux | Yes | Primary desktop target |
| macOS | Not committed | Same codebase, unverified; decide in [08](08-roadmap-and-open-questions.md) |
| Web | No | Out of scope for v1 |

**Form factors to design for:** one-handed phone portrait; tablet portrait and
landscape; desktop window from 900 px wide upward, resizable at any time,
including across monitors with different scaling.

## In scope for v1

- Import PDF and EPUB from the file system, by picker, drag-and-drop, "open
  with", and folder scan; copy into a managed library with duplicate detection.
- A library with covers, search, sort, filter, collections, tags, and status.
- A PDF reader: continuous and paged modes, zoom, pan, outline, page jump,
  in-book search, bookmarks, exact position restore.
- An EPUB reader: reflowable text, publisher styling with a reader override,
  TOC, footnotes, images, in-book search, stable position across layout changes.
- Reading personalization: font family, size, line height, spacing, margins,
  padding, alignment, hyphenation, light/sepia/dark/black and custom colors.
- Reading flow: auto-saved position, resume, page-turn gestures and keys,
  progress and time-left display, bookmarks, keep-awake, dimming.
- Reading statistics: sessions, time, progress, pace, time left, goals,
  streaks, calendar heatmap, per-book and per-author/series/tag breakdowns.
- A complete metadata model, extracted from files, editable where it matters,
  with per-field provenance so a future metadata lookup can propose changes
  without destroying the reader's edits.
- Backup and export of library, metadata, and stats.

## Out of scope for v1

Each item below has a reason and a home in
[08](08-roadmap-and-open-questions.md). "Out of scope" means "do not build it,
do not design around it", not "nobody thought of it".

| Excluded | Reason |
|----------|--------|
| Text-to-speech | Deferred from v1; post-v1 design is in [10](10-text-to-speech.md), using the device speech engine offline |
| Highlights, notes, annotations | Large feature with its own data model; v1 must not half-build it |
| Accounts, cloud sync, multi-device | Local-first v1; sync changes identity, conflict, and privacy rules |
| Online metadata lookup or editing from external sources | The metadata model must support it first (provenance, field locks) |
| DRM removal | Not supported, not worked around; protected books are rejected with an explanation |
| Store, storefront, subscriptions, recommendations | Different product |
| Audiobooks, comics/CBZ, fixed-layout EPUB | Later formats; fixed layout changes navigation and stats |
| Dictionary, translation, AI features | Require network or licensed data; not core reading |
| Social features, public profiles, sharing progress | No account, no server |
| Web app | Desktop and mobile native only |

## Success criteria

Product outcomes, not engineering metrics. Engineering targets live in
[07](07-non-functional-requirements.md).

| Criterion | Target | How we know |
|-----------|--------|-------------|
| Time to first page | Median under 60 s from first launch to reading a book | First-run test with new users |
| Metadata without edits | 90% of EPUBs and 70% of PDFs show title, author, and a real cover (embedded or rendered, not a placeholder) with no user action | Audit a 200-book corpus |
| Position integrity | No lost or wrong resume position across 1,000 close/reopen cycles, including crashes and font changes | Reliability test |
| Stats credibility | Measured active time within ±5% of observed time in a supervised session | Instrumented usability test |
| Settings reuse | A reader changes typography once and it applies to every subsequent book without re-entry | Journey test (J2) |
| Reading interruption | Reader can reach any setting, bookmark, or chapter in at most two actions from the page | Interaction audit |

## Glossary

Terms used across the spec. Where a term is quantitative, the definition in
[06](06-reading-stats.md) wins.

| Term | Meaning |
|------|---------|
| **Book** | A library item: one imported file plus its metadata, position, and stats |
| **Work** | The abstract book, independent of edition. Not modeled in v1; reserved for edition grouping |
| **Edition** | A specific publication of a work. v1 stores edition-level data only |
| **Position** | The reader's exact place: page plus offset and zoom for PDF; text position plus offset for EPUB |
| **Progress** | How far through the book the reader has got, expressed as a percentage |
| **Furthest position** | The furthest point reached in the current read-through; the basis for progress and pages read |
| **Session** | A contiguous period of reading, ended by leaving the reader or by an idle gap |
| **Active reading time** | Time inside a session that counts as reading, after idle and background time are excluded |
| **Reading day** | A local calendar day with at least one qualifying session |
| **Reference page** | A page number derived for EPUB from word count (300 words per page), so numbers are comparable across devices. Not a physical page |
| **Collection** | A reader-created shelf. A book can be in many |
| **Tag** | A free-form label used for filtering and stats grouping |
| **Series** | An ordered set of books, with an index that may be fractional |
| **Provenance** | Where a metadata value came from: the file, a derivation, or the reader |
| **Field lock** | A metadata field the reader edited, which future automatic updates must not overwrite |
