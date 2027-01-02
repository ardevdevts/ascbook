# 01 — Overview

Mestiora is a local-first library and reader for books. One Flutter code base
runs on phones, tablets, and desktop, keeps books and reading history in a
folder the reader owns, and opens EPUB, PDF, and plain-text/Markdown documents
in readers built for each format.

There is no account, no server, and no cloud. Network access is optional:
browsing and downloading dictionary packages, and — only when the reader turns
it on — planning reading-soundtrack cues through a decision endpoint. The
default test option is TypeSafe's Jev model via OpenCode Zen; an
OpenAI-compatible endpoint can be configured instead.

## Principles

1. **The page is the product.** The library, settings, and statistics exist to
   get the reader back to the text. Reader chrome auto-hides and comes back on
   a tap or a key.
2. **Each format is read natively.** EPUB reflows through the vendored Galley
   engine; PDF renders fixed pages through PDFium (`pdfrx`); text and Markdown
   render as documents. Neither format is forced to imitate another.
3. **Appearance belongs to the reader.** Typography, theme, margins, dimming,
   and reading behavior are global defaults. A book can override them, the
   override is visible, and it can be reset in one action.
4. **Local by construction.** Books are copied into a managed library folder.
   Metadata, positions, notes, statistics, and settings live in one SQLite
   database next to it. Backup produces a single local archive.
5. **Quiet, complete controls.** Every action has a keyboard path and a
   pointer/touch path, and every icon control carries a label for assistive
   technology.

## Platforms

| Platform | Status |
|----------|--------|
| Android (phone, tablet) | Supported |
| iOS (iPhone, iPad) | Supported |
| Windows | Supported |
| Linux | Supported |
| macOS | No target in the repository; unverified |
| Web | Not supported |

The reader respects the OS text scale, offers a system/portrait/landscape
orientation choice on mobile, and resizes with the window on desktop.

## What the app does

| Area | Summary | Details |
|------|---------|---------|
| Library | Import by picker, folder scan, drag and drop, or OS "open with"; grid and list views; search, sort, filters, collections, tags, authors, reading status | [03](03-library-and-metadata.md) |
| Metadata | Title, authors with roles, series, publisher, date, language, description, ISBN and other identifiers, subjects, cover; reader edits are locked against automatic changes | [03](03-library-and-metadata.md) |
| EPUB reading | Reflow, single/spread/scroll modes, nested TOC, in-book search, highlights and notes, bookmarks, read-aloud | [04](04-readers.md) |
| PDF reading | Continuous and paged modes, zoom, outline, page jump, password-protected files, bookmarks, dictionary lookup, read-aloud for pages with a text layer | [04](04-readers.md) |
| Text and Markdown | Plain-text and Markdown rendering, Markdown preview, in-place editing and save, read-aloud with follow-scroll | [04](04-readers.md) |
| Reading soundtrack | Optional, off by default. A decision model (default: keyless Jev test model via OpenCode Zen; or OpenAI-compatible) decides how many sparse moments to score in the current and next EPUB chapter; loops from the optional 30-track downloadable catalog (five sparse 1–2-instrument pieces per mood) or imported music play only inside those planned sections. | [04](04-readers.md#reading-soundtrack) |
| Reading statistics | Reading time, sessions, daily activity heatmap, goals, streaks, most-read books, breakdowns by author, series, tag, collection, and format | [05](05-reading-stats.md) |
| Dictionary | StarDict packages imported locally; optional catalog with FreeDict and a bundled English dictionary source; selection lookup in EPUB and PDF | [06](06-dictionary.md) |
| Backup | Local zip archive with books, metadata, positions, notes, statistics, and settings; Readest-compatible layout; merge or replace restore | [07](07-backup-and-restore.md) |
| Settings | App theme and dynamic color, reader themes, typography, reading behavior, daily goal, speech, soundtrack endpoint and music library, fonts, library location | [08](08-settings.md) |

## Non-goals

These are not in the app and are not planned around:

- Accounts, cloud sync, or multi-device reading.
- DRM circumvention. Protected books are rejected with an explanation.
- A store, subscriptions, ads, or recommendations.
- Social features, public profiles, or shared progress.
- A web app.
- Online metadata lookup (the model reserves room for it, but nothing calls a
  metadata service).
- AI summarization, chat over books, or recommendation feeds. The optional
  reading soundtrack is the one deliberate, reader-configured AI feature; it
  plans music cues only and keeps chapter text off the network while it is off.

The roadmap lists candidates and known gaps: [09](09-roadmap.md).
