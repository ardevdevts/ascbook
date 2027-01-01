# 09 — Roadmap

There are no committed release dates. The app ships when a feature is finished
enough to use, and each release is tagged from `main`.

Current version: **0.0.7**.

The two things Mestiora should be known for are a reading surface that gets out
of the way and statistics the reader can trust. Work that weakens either one is
not worth doing.

## Near-term candidates

Ordered roughly by value, with the prerequisite that makes each one possible.

| Candidate | Why | Prerequisite |
|-----------|-----|--------------|
| PDF in-book search | Research reading depends on finding a term and landing on it | A PDF text-search path; `pdfrx` already exposes page text |
| PDF highlights and notes | The PDF reader is currently bookmark-only | A stable PDF text-range model and an overlay that survives zoom |
| Annotations in the text/Markdown reader | Text reading has no notes at all | Reuse the note model and selection toolbar |
| Editing and deleting highlights and note bodies | Notes can be created but not maintained from the navigation list | Note edit UI; the storage already supports updates and tombstones |
| Progress integrity | Flipping back currently lowers progress; there is no furthest position | Decide whether progress is "where I am" or "how far I got"; the `furthest_json` column is reserved |
| Finish undo and read-throughs | Finishing is automatic at full progress, but there is no undo or read-through reset | A read-through model and the finish counter that the schema reserves |
| Session management and stats export | Statistics cannot be corrected or taken elsewhere | Per-session list/edit/delete plus CSV/JSON export |
| Metadata lookup | Bad EPUB/PDF metadata is the most visible quality problem | A proposal-and-accept flow on top of provenance and field locks |
| Edition and work grouping | Two editions currently split progress and stats | Populate `work_id` and add merge/split UI |
| Read-aloud polish | No highlight in PDF/text, no Linux support, no media controls, no audio-focus handling | Per-format highlighting, a media-session plugin, a Linux engine decision |
| Fixed-layout EPUB and comics (CBZ) | Illustrated books need a page-based path | A page-based EPUB renderer distinct from reflow |
| OPDS catalog browsing | Importing from catalogs without a file picker | Network access rules and a catalog format decision |
| Cloud sync and accounts | Reading across phone and desktop | Conflict rules for position, stats, and metadata, plus a privacy model and a server |
| Home-screen widgets and quick resume | Open straight into the current book | Platform-specific work; no new data |
| Manual reading-session entry | Readers who also read print want one history | A session model that accepts manual entries without corrupting pace |
| macOS target | The code base is cross-platform and the speech engine supports it | Add and verify the macOS target; the repository has no `macos/` folder |
| Localization | The UI is English-only | Replace `AppStrings` constants with the generated l10n pipeline |

## Known gaps and technical debt

These are real limitations of the current code, listed so they are not
rediscovered as bugs.

- **Statistics schema is ahead of the code.** `sessions`, `session_days`,
  `reading_days`, `read_throughs`, and several `book_stats` columns exist but
  are never written. The live path is `reading_events` plus a small
  `book_stats` update. Either the richer model gets used or the dead schema
  should be removed before it misleads.
- **Reserved book columns.** Edition data, audience, rating, accessibility,
  external ids, and annotation JSON columns are reserved but unused. A schema
  cleanup should separate "reserved on purpose" from "forgotten".
- **Readest import is partial.** Identifiers, collections, word count, and page
  count are not imported from Readest backups.
- **Metadata refresh paths are unused.** File- and derived-source refresh
  methods exist but import writes provenance directly, so re-probing a file
  after replacement is not wired up.
- **Search is EPUB-only**, and the `book_search` table is maintained but not
  used by UI search.
- **No crash or error reporting.** Failures are surfaced in the UI; nothing is
  uploaded.
- **One English string table.** Every UI string lives in one constants class
  with no locale handling.

## Explicitly not doing

| Item | Why |
|------|-----|
| DRM circumvention | Protected books are rejected, not opened |
| Ads or sponsored recommendations | Breaks the quiet reading surface |
| A store or subscription | Different product |
| AI summarization, chat over books, or recommendations | Network dependency and a privacy surface the app does not need; the optional, opt-in reading soundtrack is the one deliberate exception and only plans music cues |
| Social profiles and public progress | No accounts, no server, no audience |
| A web app | Native file access and reading performance matter more |

## Open questions

| Question | Why it matters | Working answer |
|----------|----------------|----------------|
| Is progress "where I am" or "how far I got"? | Determines whether flipping back should reduce progress and whether the furthest columns are used | Where I am today; revisit with the progress work |
| Should the 180-second idle threshold change? | Too short loses slow reading; too long inflates time | 180 s; revisit with real usage |
| Should sessions under a minute appear in statistics? | The tracker records slices from 3 seconds but a day only counts at 60 | Keep as is until session management exists |
| Is a pages-based daily goal needed? | Some readers think in pages, not minutes | Minutes only |
| Should the read-aloud sleep timer persist? | It resets to off each time the sheet opens | Session-only unless asked |
| How much of Readest should be imported? | Full fidelity means parsing more of its model | Title, authors, tags, progress, notes, and events for now |
| Is macOS a target? | Same code base, no verified build | Decide before claiming support |
| Which languages ship next? | Affects fonts, layout, and date formatting | English only until l10n work starts |

Decisions should be recorded here when they are made, not left in pull request
threads.
