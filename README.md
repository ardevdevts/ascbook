# Mestiora

<img width="717" height="1600" alt="image" src="https://github.com/user-attachments/assets/558200eb-4f29-4ba3-ad5d-bb71e054d70b" />



Mestiora is a local-first library and reader for EPUB and PDF books. It brings both formats, reading progress, organization, and reading statistics together in one app.

## Features

- Import and organize EPUB and PDF books in a managed library.
- Browse books in grid or list views; search, sort, and filter by status, format, collection, tag, or author.
- Read reflowable EPUBs and fixed-layout PDFs with saved reading positions.
- Adjust reader typography, layout, and themes, with per-book settings where supported.
- Use the table of contents, PDF outline, in-book navigation, and bookmarks.
- Add EPUB notes and highlights, and look up selected words in installed dictionaries.
- Track reading time, sessions, activity by day, and most-read books.
- Turn on an optional reading soundtrack: a decision model picks a few atmospheric moments in the current and next EPUB chapter, and the app plays sparse 1–2-instrument loops from the optional 30-track downloadable catalog (five tracks per mood, with varied 50–195 second lengths) or your own imported music only inside those sections. The default test setup uses the keyless Jev model through OpenCode Zen; an OpenAI-compatible endpoint is also available. The Soundtrack sheet can index a full book at once after showing an approximate request/token/cost estimate, and saved plans are stored with the book for later reads.
- Edit book metadata and organize books with collections, tags, and reading statuses.
- Back up and restore library data, reading positions, statistics, and settings.
- Import StarDict dictionaries and browse the optional FreeDict catalog.

Book files, library data, and reading history are stored locally. Dictionary catalog browsing and downloads require a network connection. The reading soundtrack is off by default; when enabled, chapter text is sent to the decision endpoint you choose so it can plan music cues. The default test option uses the free Jev model at OpenCode Zen (no key required at the time of writing); an OpenAI-compatible endpoint can be configured instead. Reading never requires an account or cloud service.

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

These are future candidates, not promises or committed release dates. See the [documentation index](docs/README.md) for what the app does and how it
is built. Future candidates, known gaps, and open questions are in
[docs/09-roadmap.md](docs/09-roadmap.md).

- In-book search and highlights for PDF and text documents.
- Progress and finish handling beyond the latest reading position.
- Online metadata lookup and grouping multiple editions of the same work.
- Optional multi-device sync, after privacy, account, and conflict-handling decisions.
- Fixed-layout EPUB and CBZ/comic support.
- OPDS catalog browsing and library sharing.
- Reading-year summaries and exportable recaps.
- Home-screen widgets and quick resume.
- Manually recorded reading sessions.

## License

Original Mestiora source code is licensed under the [GNU General Public License v3.0 or later](LICENSE.md). You may use, modify, and redistribute it, including commercially. If you distribute a modified version or a compiled binary, you must provide the corresponding source under the same terms; see the license text for the exact obligations and the warranty disclaimer.

This license applies to original Mestiora code only. Third-party dependencies and vendored components, including [`packages/galley`](packages/galley), the bundled PDF stack, and [`assets/fonts/GoogleSans.ttf`](assets/fonts/GoogleSans.ttf) (SIL OFL 1.1), remain under their own licenses. Review their notices and the in-app third-party license list before redistributing them.
