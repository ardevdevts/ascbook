# 03 — Functional requirements

The v1 contract. Each requirement is testable and has one owner area. Stories
in [04](04-user-stories.md) reference these IDs; definitions for anything
quantitative live in [06](06-reading-stats.md).

Reading note: `Must` is the release gate. `Should` is committed but droppable.
`Could` is backlog and is not covered by stories.

---

## Import and files (IMP)

| ID | Requirement | Priority |
|----|-------------|----------|
| FR-IMP-01 | Import one or more PDF/EPUB files through the system file picker, including multi-select, with no limit on batch size beyond device storage | Must |
| FR-IMP-02 | Import by dragging files onto the library window (desktop) and through the OS "open with" / share sheet (mobile) | Must |
| FR-IMP-03 | Import every supported file in a chosen folder, recursively, with a clear count of what will be imported before it starts | Must |
| FR-IMP-04 | Copy imported files into a library-managed location so books stay readable when the original file is moved, renamed, or deleted | Must |
| FR-IMP-05 | Detect duplicates by file content, not file name, and offer **Skip**, **Replace**, or **Keep both**; never create a silent duplicate | Must |
| FR-IMP-06 | Show overall import progress and a per-file result: imported, skipped as duplicate, needs password, unsupported, or failed with a reason | Must |
| FR-IMP-07 | Reject unsupported, corrupt, and DRM-protected files with a specific, non-technical explanation; never attempt to strip DRM | Must |
| FR-IMP-08 | Prompt for a password on password-protected PDFs and retry on entry; do not store the password | Must |
| FR-IMP-09 | Keep the library usable during import; a large import must not block reading or navigation | Must |
| FR-IMP-10 | Preserve the original file name and the import date on the book, even after the file is renamed inside the library | Must |
| FR-IMP-11 | Cancel an in-progress import without leaving a half-imported book in the library | Should |
| FR-IMP-12 | Watch a chosen folder on desktop and import new files automatically, with a notification and an undo | Should |

## Library and organization (LIB)

| ID | Requirement | Priority |
|----|-------------|----------|
| FR-LIB-01 | Library home with grid and list views, cover thumbnails, and a view choice that persists | Must |
| FR-LIB-02 | Sort by recently read, recently added, title, author, series (index order), progress, publication date, and file size | Must |
| FR-LIB-03 | Filter by reading status, format, collection, tag, and author; filters combine and are clearable in one action | Must |
| FR-LIB-04 | Search the library by title, author, series, and tag, with results as you type and no perceptible lag at 2,000 books | Must |
| FR-LIB-05 | Book detail view: cover, full metadata, progress, reading status, stats summary, and actions (read, edit metadata, bookmark list, add to collection, delete) | Must |
| FR-LIB-06 | Collections: create, rename, reorder, delete, and add or remove books; a book may belong to many | Must |
| FR-LIB-07 | Smart collections defined by a rule (status, tag, author, series, format) that update automatically as books change | Should |
| FR-LIB-08 | Set reading status manually (unread, reading, finished, abandoned) and edit start and finish dates | Must |
| FR-LIB-09 | Delete a book with confirmation, choosing whether to also delete the file and whether to keep or discard its stats | Must |
| FR-LIB-10 | A "Continue reading" row on the library home with the most recent books, their progress, and a single-action resume | Must |
| FR-LIB-11 | Bulk selection with add-to-collection, set-status, tag, and delete actions | Should |
| FR-LIB-12 | Empty states that explain the next action, and first-run guidance that is not a marketing page | Must |
| FR-LIB-13 | Show progress and time left for in-progress books in grid and list views | Should |
| FR-LIB-14 | Series view grouping books by series in index order, including gaps and unread entries | Should |

## PDF reading (PDF)

| ID | Requirement | Priority |
|----|-------------|----------|
| FR-PDF-01 | Render pages faithfully — text, images, and vectors — at device resolution at every zoom level, without blurring | Must |
| FR-PDF-02 | Two view modes, continuous vertical scroll and single-page paged, remembered per book | Must |
| FR-PDF-03 | Zoom by pinch, `Ctrl` + scroll, and on-screen controls, with fit-width and fit-page shortcuts and double-tap to toggle | Must |
| FR-PDF-04 | Pan smoothly when zoomed, with no accidental page turn or edge-swipe navigation during a pan | Must |
| FR-PDF-05 | Jump to a page by number and scrub with a visible page indicator | Must |
| FR-PDF-06 | Show the document outline when present, and page thumbnails for fast scanning | Should |
| FR-PDF-07 | Restore the exact position on reopen: page, scroll offset, zoom level, and view mode | Must |
| FR-PDF-08 | Search inside the document, listing hits with page numbers and context, and highlight the hit on the page | Should |
| FR-PDF-09 | Select text and copy it, preserving line breaks sensibly | Should |
| FR-PDF-10 | Open large documents (300+ pages, 200 MB) without freezing the UI, loading pages progressively | Must |
| FR-PDF-11 | Two-page spread on wide screens, with correct even/odd page pairing | Should |
| FR-PDF-12 | Open scanned, image-only PDFs and track progress by page, with no OCR requirement | Must |

## EPUB reading (EPUB)

| ID | Requirement | Priority |
|----|-------------|----------|
| FR-EPUB-01 | Open EPUB 2 and EPUB 3 reflowable books and render content in correct reading order | Must |
| FR-EPUB-02 | Offer paginated and scrolling modes, remembered per book | Must |
| FR-EPUB-03 | Honor publisher CSS (headings, emphasis, lists, basic tables, images) with a one-toggle switch to reader styling | Must |
| FR-EPUB-04 | Navigate by nested table of contents and jump to any chapter | Must |
| FR-EPUB-05 | Open footnote and endnote links in a dismissible overlay that returns to the exact source, and open external links only after confirmation | Must |
| FR-EPUB-06 | Scale images and SVG to the page, keep captions attached, and never overflow horizontally | Must |
| FR-EPUB-07 | Restore a stable text position that survives font, spacing, theme, window size, and orientation changes | Must |
| FR-EPUB-08 | Search inside the book across chapters, with snippets and jump-to-hit | Should |
| FR-EPUB-09 | Select text and copy it | Should |
| FR-EPUB-10 | Detect DRM-protected EPUBs and explain that they cannot be opened, without attempting to bypass protection | Must |
| FR-EPUB-11 | Support right-to-left books and publisher page-progression direction | Should |
| FR-EPUB-12 | Show chapter-level progress alongside book-level percentage | Must |
| FR-EPUB-13 | Render malformed books as far as possible, with a non-blocking warning listing what failed | Must |
| FR-EPUB-14 | Respect embedded fonts when publisher styling is on, and ignore them when it is off | Must |

## Typography and appearance (TYP)

Appearance controls apply to EPUB. For PDF, only the controls marked as
PDF-relevant apply; the rest are visibly disabled with an explanation, not
hidden.

| ID | Requirement | Priority |
|----|-------------|----------|
| FR-TYP-01 | Choose a font family from bundled serif, sans-serif, and dyslexia-friendly options, plus fonts installed on the device | Must |
| FR-TYP-02 | Adjust font size on a continuous scale with a live sample, remembering the value globally | Must |
| FR-TYP-03 | Adjust line height independently of font size | Must |
| FR-TYP-04 | Adjust letter spacing and word spacing | Must |
| FR-TYP-05 | Adjust paragraph spacing and toggle first-line indentation | Must |
| FR-TYP-06 | Adjust left and right margins and top and bottom padding independently | Must |
| FR-TYP-07 | Choose left-aligned or justified text, and toggle hyphenation | Must |
| FR-TYP-08 | Choose Light, Sepia, Dark, or Black themes, or set custom background and text colors, with a contrast warning and a suggested fix for unreadable combinations | Must |
| FR-TYP-09 | Apply typography and theme as global defaults, with a per-book override that is clearly marked and resettable to global | Must |
| FR-TYP-10 | Apply every appearance change live, without losing the reading position and without a full reload | Must |
| FR-TYP-11 | For PDF, provide page fit, spread, and a night-dimming option that preserves legibility | Should |
| FR-TYP-12 | Import custom font files, with a note that the reader is responsible for the font's license | Should |
| FR-TYP-13 | Set the app's own interface theme independently of the page theme (light, dark, or follow system) | Should |
| FR-TYP-14 | Two-column layout for wide screens, with a readable line length and a toggle | Should |
| FR-TYP-15 | A reading focus aid that dims or masks all but the current lines, adjustable and dismissible | Could |

## Navigation and reading flow (NAV)

| ID | Requirement | Priority |
|----|-------------|----------|
| FR-NAV-01 | Save the reading position continuously — on page turn, after scrolling settles, and on backgrounding — so a crash loses at most the current page | Must |
| FR-NAV-02 | Resume at the exact saved position from the library, the continue row, and the app's last-used state | Must |
| FR-NAV-03 | Turn pages by tap zones, swipe, keyboard (`←`/`→`, `Space`, `Page Up`/`Page Down`), mouse wheel, and trackpad gesture, consistently across formats | Must |
| FR-NAV-04 | Hide and show reader chrome with a tap, click, or key, and offer an immersive full-screen mode | Must |
| FR-NAV-05 | Display progress as percentage and, for PDF, page number, with time left; each element is individually toggleable | Must |
| FR-NAV-06 | Create, name, list, and delete bookmarks at the current position, and jump to them | Must |
| FR-NAV-07 | Jump to a location by slider, table of contents, bookmark, or page number | Must |
| FR-NAV-08 | Keep the screen awake while reading, on by default, toggleable in the reader and in settings | Must |
| FR-NAV-09 | Dim the page below system brightness on mobile without washing out the text | Must |
| FR-NAV-10 | Auto-hide controls after inactivity and reveal them on interaction, with the delay configurable | Should |
| FR-NAV-11 | Customize tap-zone mapping and swipe direction, with a reset | Should |
| FR-NAV-12 | Allow or lock screen orientation per book and globally | Must |
| FR-NAV-13 | Preserve position and reflow correctly when a desktop window is resized, maximized, or moved between monitors with different scaling | Must |
| FR-NAV-14 | Reach typography, theme, brightness, bookmarks, and chapter list from the page in at most two actions | Must |
| FR-NAV-15 | Side-by-side reading of two books on wide screens | Could |

## Reading statistics (STA)

Exact definitions — session boundaries, idle handling, streaks, pace, finish
rules — are in [06](06-reading-stats.md) and are normative.

| ID | Requirement | Priority |
|----|-------------|----------|
| FR-STA-01 | Measure active reading time per session, excluding idle gaps, background time, and device sleep | Must |
| FR-STA-02 | Track progress change per session and over time, based on furthest position, so flipping back does not reduce progress | Must |
| FR-STA-03 | Record for each session: book, start and end time, active duration, start and end position, pages turned, and whether the reader was in the app throughout | Must |
| FR-STA-04 | Stats dashboard for today, this week, this month, this year, and all time, showing time, books finished, pages or words read, session count, average session length, and best day | Must |
| FR-STA-05 | A daily reading goal in minutes or pages, with progress for today and a history of goal hits | Must |
| FR-STA-06 | Current and longest reading streak, with the rule visible in the interface | Must |
| FR-STA-07 | Calendar heatmap of reading activity by day | Must |
| FR-STA-08 | Per-book stats: total time, sessions, start and finish dates, pace, and time left, reachable from the book detail view | Must |
| FR-STA-09 | Aggregate stats by author, series, tag, collection, and format | Must |
| FR-STA-10 | Measure reading pace per format and use it for time-left estimates, with a documented fallback when there is not enough data | Must |
| FR-STA-11 | Keep stats attached to a book across re-import, replacement, and file moves | Must |
| FR-STA-12 | Let the reader delete an individual session and correct a start or finish date, with the change reflected in totals | Should |
| FR-STA-13 | Export stats as CSV and JSON | Should |
| FR-STA-14 | Never count time while the app is in the background, the screen is off, or the reader is not visible | Must |
| FR-STA-15 | A shareable summary of a reading year, generated locally | Could |

## Metadata (MET)

The full field list and rules are in [05](05-metadata-model.md).

| ID | Requirement | Priority |
|----|-------------|----------|
| FR-MET-01 | Extract all standard bibliographic fields present in an EPUB's package document | Must |
| FR-MET-02 | Extract PDF document information and XMP metadata, plus page count and page size | Must |
| FR-MET-03 | Derive missing core fields with visible fallbacks: title from file name, author shown as "Unknown", language as "Unspecified" | Must |
| FR-MET-04 | Compute and store word count for EPUB text and page count for PDFs, keeping any publisher-stated page count separately | Must |
| FR-MET-05 | Provide a cover for every book: embedded cover for EPUB, rendered first page for PDF, clean generated placeholder when neither exists | Must |
| FR-MET-06 | Edit core metadata: title, subtitle, authors and their roles, series and index, publisher, publication date, language, description, and tags | Must |
| FR-MET-07 | Record where every metadata value came from (file, derived, or reader) and never overwrite a reader-edited field automatically | Must |
| FR-MET-08 | Store the full schema for every book, including empty optional fields, so the library is complete rather than sparse | Must |
| FR-MET-09 | Show a metadata health indicator per book and for the library: which core fields are missing or suspect | Should |
| FR-MET-10 | Normalize authors: split multi-author fields, keep sort names, merge duplicate author entries, and rename an author across all their books at once | Should |
| FR-MET-11 | Detect series name and index from file metadata first, and from title patterns as a suggestion that the reader can accept or dismiss | Should |
| FR-MET-12 | Manage tags: create, rename, merge, delete, and autocomplete, with counts | Must |

## Settings (SET)

| ID | Requirement | Priority |
|----|-------------|----------|
| FR-SET-01 | Global reading defaults for typography, theme, layout, and navigation that apply to every new book | Must |
| FR-SET-02 | Per-book overrides for the same settings, marked as overridden, with reset-to-global | Must |
| FR-SET-03 | App settings for interface theme, language, library view, default sort, gestures, keep-awake, brightness behavior, and stats goal | Must |
| FR-SET-04 | Persist all settings across restarts and include them in backup and restore | Must |
| FR-SET-05 | Named presets that bundle appearance settings for quick switching | Could |

## Data, backup, and privacy (DAT)

| ID | Requirement | Priority |
|----|-------------|----------|
| FR-DAT-01 | Choose the library storage location on desktop, with the current location and used space shown | Must |
| FR-DAT-02 | Back up the library — metadata, positions, bookmarks, stats, settings, and optionally book files — to a single archive, and restore it | Must |
| FR-DAT-03 | Delete all app data after an explicit confirmation that names what will be lost | Must |
| FR-DAT-04 | Function fully offline; make no network request for reading, import, metadata, or stats, and send no telemetry unless the reader opts in | Must |
| FR-DAT-05 | Move the library folder on desktop and relink existing books without losing position or stats | Should |
| FR-DAT-06 | Detect when the library folder sits in a cloud-synced directory and warn that concurrent edits may conflict | Could |

## Accessibility (ACC)

Quantitative targets are in [07](07-non-functional-requirements.md).

| ID | Requirement | Priority |
|----|-------------|----------|
| FR-ACC-01 | Expose library, book details, and reader controls to screen readers with names, roles, and states; expose EPUB text as readable content in order | Must |
| FR-ACC-02 | Respect OS font scaling and display scaling throughout the interface and the reader | Must |
| FR-ACC-03 | Make every function reachable by keyboard alone, with a visible focus indicator and a logical focus order | Must |
| FR-ACC-04 | Meet contrast requirements in all built-in themes and warn on custom combinations that fail | Must |
| FR-ACC-05 | Respect the system reduce-motion setting, removing page-turn and chrome animations | Must |
| FR-ACC-06 | Offer a dyslexia-friendly preset: font, size, spacing, and alignment in one action | Should |
| FR-ACC-07 | Show EPUB accessibility metadata (access modes, features, hazards, conformance) on the book detail view when present | Should |
| FR-ACC-08 | Never convey status by color alone; pair it with text or an icon | Must |
