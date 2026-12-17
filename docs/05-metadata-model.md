# 05 — Metadata model

Reading statistics are only as good as the library's metadata. "How long until I
finish this series?" needs a series name and an index. "Which author do I read
most?" needs author entities, not a comma-separated string. "How much did I read
last year?" needs finish dates with a known precision. This document defines
what the library knows about a book, where each value comes from, and the rules
that keep it correct.

Two constraints shape the model:

1. **Complete, not sparse.** Every book carries the full field set, with empty
   values where unknown. No consumer — library UI, stats, export — has to
   special-case a missing field.
2. **Provenance is part of the data.** Every value knows whether it came from
   the file, from a derivation, or from the reader. That is what makes future
   metadata lookup safe: an automatic source can propose a change but never
   silently overwrite a person.

## Concepts

| Concept | Definition |
|---------|------------|
| **Book** | A library item: one imported file plus metadata, position, and stats. The unit the reader sees |
| **Work** | The abstract book, independent of edition. Not modeled in v1; the field is reserved so editions can be grouped later without a migration |
| **Edition** | A specific publication. v1 stores edition-level data only |
| **Identity** | The stable internal id plus the content fingerprint. Identity survives renames, moves, and re-imports |
| **Provenance** | Per-field origin: `file`, `derived`, `reader`, or (future) `service` |
| **Lock** | A reader-edited field that automatic sources must not overwrite |
| **Core fields** | The minimum a usable library entry needs: title, author, cover, language, format |

## Schema

Types: `string`, `string[]`, `entity[]`, `date` (value plus precision), `int`,
`decimal`, `enum`, `bool`, `ref`, `image`. "Source" is the v1 origin; `derived`
means the app computed it, `reader` means only a person can set it.

### Identity and file

| Field | Type | v1 source | Notes |
|-------|------|-----------|-------|
| `id` | string | app | Stable for the life of the book; never reused |
| `fingerprint` | string | derived | Hash of file content; duplicate detection and stats continuity |
| `format` | enum `epub`/`pdf` | file | Immutable for the book; a replacement file of a different format is a new book |
| `file_name` | string | file | Original name at import, preserved after library rename |
| `file_path` | string | app | Library-relative; changes when the library moves |
| `file_size` | int | derived | Bytes |
| `file_modified_at` | timestamp | file | As reported by the file system |
| `added_at` | timestamp | app | Import time; never changes |
| `source_path` | string? | file | Where it was imported from, for diagnostics |
| `drm` | enum `none`/`detected`/`unknown` | derived | Detected at import; never bypassed |
| `encryption` | enum `none`/`password`/`unknown` | derived | PDF only; the password itself is never stored |
| `readable` | bool | derived | False for corrupt or unsupported files, with a reason |
| `unreadable_reason` | string? | derived | Shown in the library |

### Title and attribution

| Field | Type | v1 source | Notes |
|-------|------|-----------|-------|
| `title` | string | file → derived → reader | Falls back to cleaned file name; never empty |
| `subtitle` | string? | file → reader | Kept separate, not merged into the title |
| `sort_title` | string | derived → reader | Leading articles stripped per language; editable |
| `original_title` | string? | file → reader | For translated works |
| `authors` | entity[] | file → derived → reader | `{name, sort_name, role}`; role is `author` unless stated |
| `contributors` | entity[] | file → reader | Editors, translators, illustrators, with roles |
| `language` | string | file → derived | BCP-47 tag; `und` when unknown, shown as "Unspecified" |
| `original_language` | string? | file → reader | BCP-47 |
| `edition_statement` | string? | file → reader | e.g. "2nd edition, revised" |
| `credits` | string? | file → reader | Free text for contributors the schema cannot name |

### Publication

| Field | Type | v1 source | Notes |
|-------|------|-----------|-------|
| `publisher` | string? | file → reader | |
| `imprint` | string? | file → reader | Kept apart from the publisher |
| `publish_date` | date? | file → reader | Original publication; precision preserved |
| `edition_date` | date? | file → reader | This edition's date |
| `publish_place` | string? | file → reader | |
| `identifiers` | entity[] | file → reader | `{scheme, value}`: isbn10, isbn13, asin, doi, oclc, lccn, uri |
| `rights` | string? | file → reader | Copyright statement |
| `page_count_print` | int? | file → reader | Publisher's page count, distinct from file pages |
| `word_count` | int? | derived | EPUB text; unknown for image-only PDFs |
| `audience` | enum | file → reader | `adult`, `young-adult`, `children`, `unknown` |
| `age_range` | string? | file → reader | As stated, e.g. "9-12" |
| `grade_level` | string? | file → reader | As stated |

### Series and relations

| Field | Type | v1 source | Notes |
|-------|------|-----------|-------|
| `series_name` | string? | file → derived → reader | |
| `series_index` | decimal? | file → derived → reader | Accepts 3 and 3.5; display string kept for non-numeric positions |
| `series_index_display` | string? | derived | What to show when the index is not a number, e.g. "Prequel" |
| `series_total` | int? | file → reader | Planned or known length |
| `series_source` | enum `file`/`derived`/`reader` | derived | Drives the "confirm this series" affordance |
| `work_id` | string? | — | Reserved for edition grouping; unused in v1 |

### Classification and content

| Field | Type | v1 source | Notes |
|-------|------|-----------|-------|
| `description` | string? | file → reader | Publisher blurb or summary; plain text, no HTML |
| `subjects` | string[] | file → reader | Publisher or catalog subjects, kept as supplied |
| `tags` | string[] | reader | Free-form; the reader's own vocabulary |
| `collections` | ref[] | reader | Membership is derived from the collections themselves |
| `rating` | int? | reader | 1–5; unrated is empty, not zero |
| `review` | string? | — | Reserved; annotations are out of scope for v1 |

### Structure and technical

| Field | Type | v1 source | Notes |
|-------|------|-----------|-------|
| `toc` | entity[] | file | `{title, level, target}`; powers navigation and chapter progress |
| `chapter_count` | int? | derived | From the TOC or the spine |
| `fixed_layout` | bool | derived | EPUB only; reserved because fixed layout is out of scope |
| `page_progression` | enum `ltr`/`rtl` | file → derived | EPUB page direction |
| `text_direction` | enum `ltr`/`rtl` | file → derived | Default for content |
| `embedded_fonts` | string[] | derived | Used to decide whether publisher styling has fonts to honor |
| `accessibility` | entity | file | `access_modes`, `features`, `hazards`, `summary`, `conforms_to` |
| `parse_warnings` | string[] | derived | Non-fatal problems surfaced on the book page |

### Cover and assets

| Field | Type | v1 source | Notes |
|-------|------|-----------|-------|
| `cover` | image? | file → derived | Embedded image, or a rendered first page for PDF |
| `cover_source` | enum `embedded`/`rendered`/`placeholder` | derived | Distinguishes a real cover from a generated one |
| `cover_updated_at` | timestamp? | derived | Refreshed when the file is replaced |

### Reading state

| Field | Type | v1 source | Notes |
|-------|------|-----------|-------|
| `status` | enum | reader → derived | `unread`, `reading`, `finished`, `abandoned` |
| `position` | entity | derived | PDF: page, offset, zoom, mode. EPUB: text position plus offset |
| `progress_percent` | decimal | derived | From furthest position in the current read-through, 0–100 |
| `furthest_position` | entity | derived | Never decreases except on an explicit reset or a new read-through |
| `furthest_percent` | decimal | derived | Basis for progress and pages read |
| `started_at` | date? | derived → reader | First session, or set by the reader |
| `finished_at` | date? | derived → reader | Set by the finish rule or the reader |
| `abandoned_at` | date? | reader | |
| `last_read_at` | timestamp? | derived | Drives continue reading |
| `bookmarks` | entity[] | reader | `{id, position, label, created_at}` |
| `reading_overrides` | entity? | reader | Per-book appearance overrides; absent means "use global" |

### Stats aggregates

Stored per book so library views and book pages do not have to recompute
history. Definitions in [06](06-reading-stats.md).

| Field | Type | v1 source | Notes |
|-------|------|-----------|-------|
| `total_active_seconds` | int | derived | Sum of qualifying sessions |
| `session_count` | int | derived | |
| `first_session_at` | timestamp? | derived | |
| `last_session_at` | timestamp? | derived | |
| `pages_read` | int | derived | Furthest-position advance, summed |
| `words_read` | int? | derived | EPUB only |
| `pace_value` | decimal? | derived | Words/hour or pages/hour |
| `pace_unit` | enum? | derived | `words_per_hour` or `pages_per_hour` |
| `estimated_finish_at` | timestamp? | derived | Recomputed as pace changes |
| `finish_count` | int | derived | 1 for the first finish, 2 after a re-read |

### Provenance and governance

| Field | Type | v1 source | Notes |
|-------|------|-----------|-------|
| `field_sources` | map | derived | Per field: `{source, at, confidence}` |
| `locked_fields` | string[] | reader | Fields automatic updates must not touch |
| `metadata_updated_at` | timestamp | derived | Last change to any bibliographic field |
| `schema_version` | int | app | For future migrations |

### Reserved for later

Present in the schema, never populated in v1: `work_id`, `edition_id`,
`external_ids`, `narrator`, `audio_length`, `highlights`, `notes`, `citations`,
`custom_fields`, `related_works`. Reserving them now means a future release adds
data instead of reshaping the model.

## Rules

### Precedence

1. **Reader** always wins, and the field becomes locked.
2. **File** metadata wins over anything derived.
3. **Derived** values fill gaps only.
4. **Future service** values are proposals, ranked below reader and file, and
   require acceptance.

Precedence is per field, not per record. Fixing a title must not freeze the
description.

### Dates

- Store the value and its precision: year, month, or day.
- Never invent a month or day. A year-only date displays as "1965", sorts as
  1965, and is never rendered as 1 January.
- Invalid or impossible dates are rejected at entry, not silently corrected.
- Finish and start dates follow the reader's local calendar.

### Authors

- Prefer structured creator fields from the file. When only a string exists,
  split on semicolons and " and " when the pattern is clearly a list; never
  split on "&" automatically.
- Keep a sort name per author (`Last, First`), generated and editable.
- Authors are entities: one identity can own many books. Merging two entries
  rewrites every book and every stats grouping.
- Roles are preserved. A translator is not an author.

### Series

- File metadata first, title patterns second, the reader last.
- Title-pattern detection is a suggestion, never a silent write. Patterns
  include "Book 3", "#3", "Volume 3", and parenthetical numbering.
- Index is numeric with decimals allowed; non-numeric positions keep a display
  string.
- A series with gaps shows the gaps; the model never renumbers to hide them.

### Titles

- Preserve the publisher's capitalization. Never auto-titlecase.
- Strip control characters, collapse whitespace, trim.
- Fallback title is the file name without extension, with underscores and
  hyphens turned into spaces and obvious suffixes kept (they are often the only
  differentiator between two files).

### Identifiers

- Normalize ISBN formatting (remove hyphens and spaces) but keep the original
  string for display when it differs.
- Validate the ISBN-13 check digit; an invalid value is kept and flagged, not
  discarded.
- One book may hold several identifiers. Duplicate scheme entries are not
  allowed.

### Language

- BCP-47 tags. Legacy two-letter codes are valid.
- Unknown is `und`, displayed as "Unspecified", never guessed from the title.
- Language drives hyphenation, sort-title article stripping, and the
  language breakdown in stats.

### Duplicates and identity

- Identical content (same fingerprint) is a duplicate: Skip, Replace, or Keep
  both.
- Same ISBN with different content is a **possible** duplicate: prompt, never
  merge automatically.
- Replacing a book keeps its id, position, bookmarks, and stats, and refreshes
  file-derived metadata while respecting locked fields.
- Deleting a book with "keep stats" keeps the stats record keyed by fingerprint,
  so a later re-import reattaches to it.

### Covers

- Embedded cover wins; a PDF's first page is rendered only when no embedded
  cover exists.
- Placeholder covers are generated from title and author and are marked
  `placeholder` so the UI can offer a real one later.
- Covers are cached; replacing a file regenerates the cover.

### Completeness

Tiers, used by the metadata health view and by import summaries:

| Tier | Fields | Meaning |
|------|--------|---------|
| Core | title, at least one author or "Unknown", cover (including placeholder), language or "Unspecified", format | Usable in the library |
| Standard | core plus publisher, publication date, description, tags, page or word count, series when applicable, ISBN when applicable | Good enough for browsing and stats grouping |
| Rich | standard plus subjects, imprint, edition statement, original language, rights, full identifier set, accessibility metadata | Complete record |

A book is never blocked for being below a tier. Health is advisory, and derived
values count separately from file-supplied ones.

## Future metadata lookup

Not built in v1. The model is shaped so that adding it does not break anything:

- A lookup returns **proposals** per field, with a source, a confidence, and a
  timestamp.
- The reader sees a field-by-field diff and accepts or rejects individually, or
  accepts all unlocked fields at once.
- Locked fields are never changed without an explicit unlock.
- Every accepted value records its source as `service`, so it can be traced and
  reverted.
- Lookups never run automatically on import. They are an action the reader
  takes, and the app works fully without them.
- Merging editions of a work uses the reserved `work_id`; stats can then
  aggregate across editions without changing book identity.

## Metadata and statistics

Which fields each stat depends on, and what happens without them:

| Stat | Required fields | Without them |
|------|-----------------|--------------|
| Time left in book | `word_count` (EPUB) or file page count (PDF), pace | Fallback pace, labelled as an estimate |
| Pages or words read | furthest position, `word_count` | Pages only; words shown as unknown |
| Per-author totals | author entities | Grouped as "Unknown author" |
| Series progress and completion | `series_name`, `series_index`, `series_total` | Book counted individually |
| Genre and subject breakdowns | `tags`, `subjects` | Grouped as "Untagged" |
| Language breakdown | `language` | Grouped as "Unspecified" |
| Publication-era breakdown | `publish_date` | Excluded from era grouping |
| Finish rate and finish dates | `status`, `finished_at` | Finish rate unavailable for that book |
| Reading pace | session progress deltas | Fallback pace only |

Nothing here is allowed to be silently wrong. If a stat depends on a field that
is missing, the interface says so or omits the stat; it never displays a zero
that looks like real data.
