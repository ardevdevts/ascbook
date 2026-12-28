# 03 — Library and metadata

The library is one folder with one SQLite database. Books are copied into it,
so moving or deleting the original file does not break anything.

## Formats

| Format | Extensions |
|--------|------------|
| EPUB | `epub` |
| PDF | `pdf` |
| Text | `txt`, `text`, `md`, `markdown`, `mdown`, `mkd`, `mdx`, `rst`, `adoc`, `org`, `log`, `csv`, `tsv`, `json`, `xml`, `yaml`, `yml`, `toml`, `ini`, `cfg`, `conf`, `properties`, `srt`, `vtt` |

Markdown extensions (`md`, `markdown`, `mdown`, `mkd`, `mdx`) get a rendered
preview in the text reader in addition to the raw text.

## Getting books in

| Entry point | Behavior |
|-------------|----------|
| Add books | System file picker with multi-select, filtered to supported extensions |
| Import folder | Recursive scan that skips hidden directories, with a confirmation count before importing |
| Drag and drop | Dropping files on the library window imports them |
| OS "open with" | Opens the file in place as a transient book; it is not added to the library |

The importer copies each file into `library/<uuid><ext>`, hashes it with
SHA-256, and refuses content that is already in the library. Duplicate
detection is content-based, not name-based. A duplicate is reported and
skipped; there is no replace or "keep both" flow.

Password-protected PDFs prompt for a password and retry; the password is not
stored. DRM-protected EPUBs are rejected with an explanation and are never
unwrapped. Unsupported or unreadable files produce an error for that file
without stopping the rest of the batch.

## Library UI

`LibraryScreen` is the home screen and hosts three tabs plus an extra-options menu:

- **Library** — the shelf, with an optional facet sidebar on wide windows and a
  circular glass add-books button to the right of the navigation pill for Add
  books and Import folder.
- **Search** — the same filtering over the whole library, focused on the query
  field.
- **Statistics** — the stats dashboard, embedded without its own app bar.
- **Extra options** — a floating menu that grows out of and covers the
  navigation pill, with Library, Search, Statistics, Manage authors, Manage
  tags, Manage collections, Settings, and About me.

### Views

Grid and list views are both available. Grid columns (1–8), a cover-only grid
mode, and list row height are adjustable and persist. The library also shows a
horizontal "continue reading" row above the shelf when books have progress.

Books show a cover, title, authors, a reading-status pill, and progress. A book
without a usable cover gets a generated placeholder tile.

### Filtering and sorting

Facets combine: reading status (unread, reading, finished, abandoned), format
(EPUB, PDF, Text), collection, tag, and author, each with counts. A filter text
field narrows the facet lists. All filters can be cleared together.

Sort orders: recently read, recently added, title, author, series, progress,
published date, and file size.

Search matches title, subtitle, authors, series, tags, and ISBN/identifiers as
you type. It is an in-memory filter over the loaded library.

### Book menu

The per-book menu opens details, edits metadata, changes status, adds the book
to a collection, adds a tag, adds an author, or removes the book. Book detail
collects the cover, metadata with provenance labels, reading summary, bookmarks,
collections, and file details in one screen.

Deleting a book asks whether to delete the file and whether to keep reading
statistics. Deleting with stats kept keeps the statistics record; it is not
automatically reattached to a future import.

## Organization

| Concept | Behavior |
|---------|----------|
| Authors | Stored as entities with a name and sort name, linked to books with a role (`author`, `editor`, `translator`, `illustrator`, `contributor`) and order. Authors can be renamed or merged. |
| Series | Stored as entities with a name and numeric index. The index may be fractional; a display label is kept for non-numeric positions. |
| Tags | Free-form reader labels. Create, rename, merge, and delete; renaming onto an existing name merges them. |
| Collections | Reader-created shelves, ordered. Create, rename, merge, and delete. A book can be in many. |
| Epub collections | The library can scan EPUB package metadata and attach declared collections/sets to each book. |
| Reading status | `unread`, `reading`, `finished`, `abandoned`. Progress updates status automatically: non-zero progress marks `reading`, full progress marks `finished`, and a `reading` book becomes `abandoned` after 7 days without reading. The reader can still change status manually. |

## Metadata model

Metadata is written into the `books` row plus the relation tables. The fields
actually populated by import and editable in the metadata editor are:

| Group | Fields |
|-------|--------|
| Title | `title`, `subtitle`, `sort_title` |
| Attribution | authors (name, sort name, role, order) |
| Publication | `publisher`, `publish_date` with `publish_date_precision`, `language` |
| Description | `description` |
| Series | series name, numeric index, index display label, total |
| Identifiers | ISBN-10, ISBN-13, DOI, URI, and other schemes, with validation state |
| Classification | `subjects` from the file, reader `tags` |
| Structure | word count (EPUB and text), file page count (PDF) |
| Cover | cover file path, cover source (`embedded`, `rendered`, `placeholder`) |
| Reading state | progress, status, started/finished/abandoned dates, last read |

The schema also carries many reserved columns that current features do not
populate: `original_title`, edition fields, imprint, rights, print page count,
audience and age range, rating and review, chapter count, fixed-layout and page
direction flags, embedded fonts, accessibility metadata, parse warnings,
`work_id`/`edition_id`, and the audiobook/annotation JSON columns. They exist so
a later feature can add data without reshaping the database.

### Where values come from

| Format | Extracted |
|--------|-----------|
| EPUB | title, subtitle, authors, publisher, language, publication year, description, series, ISBN/identifiers, subjects, declared collections, word count, embedded raster cover |
| PDF | title, author, subject as description, keywords as subjects, page count, first-page rendered cover |
| Text | title (first Markdown heading, otherwise the file name), word count |

PDF metadata is only as good as the PDF's Info dictionary. Language, publisher,
series, date, and identifiers are not extracted from PDFs.

### Covers

- An EPUB's embedded raster cover wins. It is downscaled to at most 1000 px on
  the long side and re-encoded as JPEG.
- A PDF without an embedded cover gets its first page rendered at 400 px wide.
- A book without a usable cover shows a generated placeholder in the UI.

### Rules

Implemented in `lib/features/metadata/metadata_rules.dart`:

- **Titles.** Whitespace and control characters are cleaned. The reader's
  capitalization is preserved; nothing is auto-titlecased. A missing title
  falls back to the file name without its extension, with underscores and
  hyphens turned into spaces, then to "Untitled".
- **Sort titles.** Leading articles are stripped for common languages and the
  result is used for sorting.
- **Authors.** Structured creators are preferred. String lists are split on
  semicolons, newlines, and " and ". Sort names use `Last, First`.
- **Language.** Normalized to a BCP-47-style tag; unknown is `und`.
- **Dates.** Stored as `YYYY`, `YYYY-MM`, or `YYYY-MM-DD` with a precision
  marker. Invalid dates are rejected at entry; a year is never expanded into a
  fake month or day.
- **Identifiers.** ISBN formatting is normalized, ISBN-10/13 check digits are
  validated, and invalid values are kept but flagged. Identifiers are unique
  per scheme and normalized value.
- **Series.** Taken from file metadata. No title-pattern guessing is performed.
- **Subjects** come from the file; **tags** are the reader's own vocabulary.

## Provenance and field locks

Every reader edit records the field as reader-sourced in
`metadata_provenance` and adds it to `metadata_locks`. Book detail and the
metadata editor show the source per field and whether it is locked; fields can
be unlocked individually or all at once.

The model also defines a `service` source and file/derived refresh paths
(`setFileFields`, `setDerivedFields`, `refreshFromFile`), but no current flow
calls them. Import writes its provenance directly. This exists so a future
metadata lookup can propose changes without overwriting the reader.

## Library-wide management

The extra-options menu links to:

- **Authors** — rename or merge author identities.
- **Tags** — create, rename, merge, delete.
- **Collections** — create, rename, merge, delete, and run EPUB collection
  detection.
- **Settings** and **About**.
