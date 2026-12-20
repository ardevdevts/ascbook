# Mestiora documentation

These documents describe Mestiora as it is implemented, not as it was once
planned. They are written for someone working on the code or trying to
understand a behavior: what the app does, where the behavior lives, and what it
deliberately does not do.

The source of truth is the code. If a document and the code disagree, the code
is right and the document should be corrected.

| # | Document | Covers |
|---|----------|--------|
| 01 | [Overview](01-overview.md) | What the app is, its principles, platforms, feature map, and non-goals |
| 02 | [Architecture](02-architecture.md) | Toolchain, repository layout, state, storage, database, import pipeline, network use |
| 03 | [Library and metadata](03-library-and-metadata.md) | Formats, import, library UI, organization, metadata extraction and rules |
| 04 | [Readers and annotations](04-readers.md) | EPUB, PDF, and text/Markdown readers, positions, navigation, search, notes, read-aloud |
| 05 | [Reading statistics](05-reading-stats.md) | How reading is tracked, what is stored, dashboard, goals, streaks, pace |
| 06 | [Dictionary](06-dictionary.md) | StarDict packages, catalog, lookup, network and privacy |
| 07 | [Backup and restore](07-backup-and-restore.md) | Archive layout, Readest compatibility, merge and replace, limits |
| 08 | [Settings](08-settings.md) | App, reader, library, and per-book settings and where they live |
| 09 | [Roadmap](09-roadmap.md) | Release shape, candidates, known gaps and technical debt |

The design system is separate: [DESIGN.md](../DESIGN.md).

App version: 0.0.7.
