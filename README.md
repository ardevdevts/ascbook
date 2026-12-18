# AscBook

AscBook is a local-first library and reader for EPUB and PDF books. It brings both formats, reading progress, organization, and reading statistics together in one app.

## Features

- Import and organize EPUB and PDF books in a managed library.
- Browse books in grid or list views; search, sort, and filter by status, format, collection, tag, or author.
- Read reflowable EPUBs and fixed-layout PDFs with saved reading positions.
- Adjust reader typography, layout, and themes, with per-book settings where supported.
- Use the table of contents, PDF outline, in-book navigation, and bookmarks.
- Add EPUB notes and highlights, and look up selected words in installed dictionaries.
- Track reading time, sessions, activity by day, and most-read books.
- Edit book metadata and organize books with collections, tags, and reading statuses.
- Back up and restore library data, reading positions, statistics, and settings.
- Import StarDict dictionaries and browse the optional FreeDict catalog.

Book files, library data, and reading history are stored locally. Dictionary catalog browsing and downloads require a network connection; reading does not require an account or cloud service.

## Platforms

The project includes Flutter targets for Android, iOS, Windows, and Linux. macOS is not currently a committed or verified target. There is no web app.

## Getting started

Install Flutter, then run:

```sh
flutter pub get
flutter run
```

See the [Flutter installation guide](https://docs.flutter.dev/get-started/install) for platform setup requirements.

## Roadmap

These are future candidates, not promises or committed release dates. The detailed product roadmap and open questions are in [docs/08-roadmap-and-open-questions.md](docs/08-roadmap-and-open-questions.md).

- Text-to-speech and spoken-position navigation.
- Online metadata lookup and grouping multiple editions of the same work.
- Optional multi-device sync, after privacy, account, and conflict-handling decisions.
- Fixed-layout EPUB and CBZ/comic support.
- OPDS catalog browsing and library sharing.
- Reading-year summaries and exportable recaps.
- Home-screen widgets and quick resume.
- Manually recorded reading sessions.

## License

Original AscBook source code is licensed under [CC BY-NC-SA 4.0](LICENSE.md). You may copy and adapt it for noncommercial purposes with attribution. If you share adaptations, they must use CC BY-NC-SA 4.0 or a Creative Commons-approved compatible license.

This is source-available, not an OSI-approved Open Source license, because it restricts commercial use. Creative Commons does not recommend its licenses for software. CC BY-NC-SA also does not require publishing private changes or providing source code for a distributed binary. If those are requirements, this license does not guarantee them.

This license applies to original AscBook code only. Third-party dependencies and vendored components, including [`packages/galley`](packages/galley), remain under their own licenses. Review their notices and the in-app third-party license list before redistributing them.
