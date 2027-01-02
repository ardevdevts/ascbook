# 02 — Architecture

Mestiora is a Flutter application. It uses a small set of direct dependencies
rather than a framework stack: plain `ChangeNotifier` state, imperative
navigation, raw SQLite through `sqlite3`, and a vendored EPUB engine.

## Repository layout

| Path | Contents |
|------|----------|
| `lib/main.dart` | App entry, `MaterialApp`, theme construction, dynamic color |
| `lib/core/` | Shared infrastructure: database, icons, surfaces, device controls, external imports, performance monitor |
| `lib/features/` | Feature modules: `library`, `metadata`, `reader`, `text`, `annotations`, `stats`, `settings`, `dictionary`, `backup`, `tts`, `soundtrack`, `about` |
| `lib/l10n/strings.dart` | The single `AppStrings` class holding all user-visible copy |
| `packages/galley/` | Vendored EPUB engine (pinned upstream release) |
| `test/` | Unit and widget tests for settings, backup, notes, the database, filters, probes, readers, stats, and TTS |
| `tool/` | `generate_app_icons.py` (platform icons and splash assets) |
| `.github/workflows/release.yml` | Release build workflow |

Platform folders exist for `android/`, `ios/`, `windows/`, and `linux/`.

## Dependencies

| Concern | Package |
|---------|---------|
| EPUB rendering | `galley` (vendored, path dependency) |
| PDF rendering | `pdfrx` + `pdfium_dart` |
| Database | `sqlite3` (no ORM) |
| File picking | `file_picker` |
| Images and covers | `image` |
| Archive and backup | `archive`, `crypto` |
| Dictionary | `dict_reader` |
| Text-to-speech | `flutter_tts` |
| Soundtrack playback | `audioplayers` |
| Icons | `material_symbols_icons` |
| Dynamic color | `dynamic_color` |
| Battery status | `battery_plus` |
| External links | `url_launcher` |

The Dart SDK constraint is `^3.14.0`.

## Startup, state, and navigation

`main()` initializes bindings, sizes the image cache, initializes `pdfrx`, and
runs `AscBookApp` with a single `AppSettingsController`. The controller is a
`ChangeNotifier`; a `ListenableBuilder` rebuilds `MaterialApp` when settings
change. There is no provider package, service locator, or router.

`LibraryScreen` is both the root screen and the shell for three tabs: Library,
Search, and Statistics, plus a floating extra-options menu above the navigation
pill. Screens are pushed with `MaterialPageRoute`
(settings, about, book detail, readers, management dialogs). The library store
and repository are created after the storage root resolves and passed down
explicitly.

Localization is English-only. `AppStrings` is a hand-written constants class,
not Flutter's generated l10n pipeline, and there are no translation bundles.

## Storage layout

The library root is a folder the reader owns. On desktop, the first run offers
the default folder or a chosen one; on mobile, the app documents directory is
used.

| Path | Contents |
|------|----------|
| `<documents>/.ascbook/location.json` | Saved library root on desktop |
| `<root>/.ascbook/library.db` | SQLite database (WAL mode) |
| `<root>/library/` | Imported book files, named by UUID |
| `<root>/library/<uuid>-cover.<ext>` | Extracted or rendered covers |
| `<root>/backups/` | Backup archives |
| `<root>/.ascbook/soundtracks/catalog/` | Downloaded catalog MP3s (device-local, not backed up) |
| `<root>/.ascbook/soundtracks/custom/` | Imported My music audio (device-local, not backed up) |
| `<root>/.ascbook/soundtracks/tmp/` | Partial downloads and imports (cleaned on startup) |
| `<root>/.ascbook/dictionaries/` | Installed StarDict packages and `catalog.json` |
| `<app documents>/.ascbook/fonts/` | Imported font files (device-local) |

The settings screen can show used space, move the library to another folder,
or switch to an empty folder on desktop. Deleting all data removes the
database and the library folder.

## Database

`lib/core/db/app_database.dart` opens the database, enables foreign keys and
WAL, and runs numbered migrations. The current schema version is 8. Migration
2 added Readest hash support and `reading_events`; migration 3 replaced the old
`bookmarks` table with the unified `book_notes` table and copied existing
bookmarks into it; migrations 5–6 added the sync and cloud-book tables;
migration 7 added `soundtrack_plans`; migration 8 added `soundtrack_downloads`
and `soundtrack_custom_tracks` (with a unique SHA-256 index on custom tracks).

The schema groups into:

- **Books** — bibliographic columns plus file, cover, reserved metadata, and
  denormalized progress columns.
- **Relations** — `authors`, `book_authors` (with role and position),
  `identifiers`, `series`, `tags`, `book_tags`, `collections`,
  `collection_books`, `book_subjects`.
- **Metadata governance** — `metadata_provenance`, `metadata_locks`.
- **Reading** — `reading_state`, `read_throughs`, `book_notes`,
  `reading_events`.
- **Statistics** — `sessions`, `session_days`, `reading_days`, `book_stats`.
- **Settings and search** — `settings`, `book_settings`, `book_search`.
- **Reading soundtrack** — `soundtrack_plans`, one persisted plan per
  `(book_id, spine_index)` with the chapter fingerprint, title, length, cues
  JSON, provider/model that generated it, and save time; plus the device-local
  music registry: `soundtrack_downloads` (installed catalog track id, relative
  path, SHA-256, size, enabled flag, install time) and
  `soundtrack_custom_tracks` (imported track metadata, relative path, SHA-256,
  size, default volume, include flag, timestamps). Plan rows cascade with the
  book; `deleteAllBooks` clears them explicitly. Removing a downloaded or
  custom track clears plans that reference it. Full-book restore replaces a
  book's plans from its backup snapshot when that field is present and rejects
  any plan whose cues reference a track not known on the device (installed
  catalog or imported custom).

`reading_events` and the written subset of `book_stats` are the live source of
statistics. The richer session tables (`sessions`, `session_days`,
`reading_days`, `read_throughs`) exist in the schema but are not written or
read by current features. Many columns on `books` are reserved for features
that do not exist yet (`work_id`, `rating`, `audience`, accessibility,
external ids, and so on); see [03](03-library-and-metadata.md).

## Import pipeline

1. The library screen resolves paths from the file picker, a recursive folder
   scan, drag and drop, or the OS "open with" channel (`ExternalImports`).
2. `BookImporter` copies the file into `library/<uuid><ext>`, computes a
   SHA-256 fingerprint, and rejects content already in the library.
3. The format probe extracts metadata and a cover: `EpubProbe`, `PdfProbe`, or
   `TextProbe`. Password-protected PDFs prompt and retry.
4. `LibraryRepository.insertBook` writes the book, its authors, series,
   identifiers, subjects, collections, provenance, and search row in one
   transaction.

Files opened through the OS "open with" path are shown as transient records
(id `external:<path>`) and read in place; they are not copied into the library.

## Readers

All three readers are pushed from the library with the resolved `BookRecord`
and share the reader chrome: docked top bar, docked bottom bar, theme and font drawers,
dim overlay, keep-awake, and orientation. They also share `ReaderGestureLayer`:
configurable tap zones, horizontal swipe detection, edge brightness/volume
slides with a transient HUD, and the Quick Actions sheet. Native brightness and
media volume go through the `ascbook/power` method channel on Android and iOS,
with page-dim and speech-volume fallbacks elsewhere. Positions are stored as
per-format JSON:

- **EPUB** — Galley `DocumentPosition` JSON.
- **PDF** — `{page, pageCount, zoom, paging}`.
- **Text** — `{offset}`.

Progress is saved on position changes through the library screen; status
follows progress automatically (non-zero marks `reading`, full progress marks
`finished`) and `reading` books become `abandoned` after 7 days without
reading. There is no furthest-position tracking. See [04](04-readers.md).

## Read-aloud

`TtsController` is owned by the active reader. It talks to a `SpeechEngine`
interface implemented over `flutter_tts`, and pulls sentences from a
per-format source: Galley sentences for EPUB, a pure-Dart sentence iterator for
text and PDF pages. Playback settings are global and persisted under the
`reader.tts` key. See [04](04-readers.md#read-aloud).

## Search

Two unrelated things share the word "search":

- **Library search** is in-memory over the loaded book records (title,
  subtitle, authors, series, tags, identifiers). The `book_search` table is
  maintained on writes but is not used by the current UI.
- **In-book search** exists only in the EPUB reader and uses Galley's search
  API. PDF and text readers have no content search.

## Reading soundtrack

`soundtrack` is an optional EPUB feature and is off by default. When the reader
enables it, `SoundtrackController` asks the configured decision backend to pick the
sparse music cues it judges useful for the chapter currently on screen and
pre-plans the next readable chapter; there is no fixed per-chapter cue count. Only the current chapter's reading text
(sampled to a bounded passage budget) and metadata for the plannable catalog
are sent: installed and enabled downloadable catalog tracks and imported custom
tracks with valid metadata and inclusion enabled. Audio is never sent.
`RoutingSoundtrackPlanner` selects one of two clients:

- **Jev (default test option)** — `JevSoundtrackClient` posts to a Jev System
  One endpoint. Fresh installs use OpenCode Zen's keyless `jev-1.13-free`
  route at `https://opencode.ai/inference/systemone/v1/systemone`. The request
  groups passages into three-passage scenes and asks one `choice` question per
  scene, with every supplied plannable track id plus `none` as options. The
  state sends each track's `length_seconds` (loop length) and each criterion
  includes the loop length; question instructions ask the model to match loop
  lengths to the scene's approximate reading time. Choices below the
  confidence floor (0.40) are dropped; the highest-confidence non-adjacent
  scenes win, without a fixed cue-count cap, under the same coverage limits as
  the text path.
- **OpenAI-compatible** — `OpenAiSoundtrackClient` calls Chat Completions and
  parses the JSON cue plan.

Both prompts send the rich metadata for each plannable track, including its
loop length (catalog tracks) or `length: unknown` (imported tracks without a
recorded length); the OpenAI-compatible system prompt also asks the model to
match loop length to cue duration. Returned cues are validated locally: unknown
tracks, overlaps, and cues that would cover too much of the chapter are
discarded. Every completed plan —
including empty, blank-chapter, and no-plannable-tracks plans — is saved to
`soundtrack_plans` as soon as it is created, validated against the chapter
fingerprint on the next reader open, and reused without a planner call while
the fingerprint and chapter length still match. The Soundtrack sheet can index
the whole book in one bounded-concurrency run (up to four chapter planner
requests in flight), retries transient failures with exponential backoff
without letting one failed chapter abort the rest, shows a local
request/token/cost estimate before starting, and saves each chapter as it
finishes. Settings persist under
`reader.soundtrack`. See [04](04-readers.md#reading-soundtrack).

Playback uses two `audioplayers` players over local files for downloaded
catalog and imported custom tracks so tracks can crossfade; the app ships no
bundled audio and no `assets/audio/` directory. When the optional continuous
background mode is enabled, the controller plays mood-matched random tracks
from the plannable library outside cues, rotating after each track's loop
length and crossfading into and out of planned cues. Catalog excerpts are cut
from public-domain, CC0, or CC BY
recordings sourced from Wikimedia Commons, ccMixter, and Jamendo; source links
and attribution are in `assets/soundtrack/catalog.json`,
`assets/soundtrack/README.md`, the Music library screen, and
`soundtrack_models.dart`.

`SoundtrackLibrary` is the unified service over downloadable catalog and
imported custom tracks (the legacy bundled list is empty). It loads the
manifest at `assets/soundtrack/catalog.json` (curated source list in
`tool/soundtrack_catalog_spec.ts`: 30 sparse one- or two-instrument tracks,
five per mood, with pinned loop lengths of 50–195 seconds; the manifest lists
the tracks that have been built), reads/writes the registry through
`SoundtrackTrackStore` (implemented by `LibraryRepository`), and exposes
`plannableTracks` as the only catalog source sent to planners. When
`plannableTracks` is empty, the controller stores empty plans and stays silent
without calling a planner. `SoundtrackDownloadManager` downloads catalog MP3s
over HTTPS (with an insecure-HTTP test seam), verifies size and SHA-256, retries
once, writes partial files under `.ascbook/soundtracks/tmp/`, and atomically
installs verified files. `tool/build_soundtrack_catalog.ts` resolves Commons
files through the Wikimedia API and direct ccMixter/Jamendo URLs, verifies the
license allowlist (public domain, CC0, or CC BY only), cuts each pinned excerpt,
crossfades the loop, normalizes loudness, and encodes MP3s.
`tool/upload_soundtrack_catalog.ts` verifies built files against the manifest,
uploads them, and prunes release assets that are no longer listed. The
`Soundtrack catalog` GitHub Actions workflow
(`.github/workflows/soundtrack-catalog.yml`) runs both on a GitHub-hosted
runner and commits the refreshed manifest and README to the branch.
`SoundtrackLibraryScreen` provides Downloads and My music tabs (the Bundled tab
is rendered only if a build/test supplies bundled tracks); My music imports copy
files into `.ascbook/soundtracks/custom/`, dedupe by SHA-256, and require valid
metadata before inclusion. Removing a track deletes its audio/registry row and
clears stored plans that reference it. A small controller resolves cue offsets
to Galley `DocumentPosition`s and plays only while the page start is inside a
cue. Read-aloud and app backgrounding pause it.

## Network use

Reading stays offline unless the reader opts into a networked feature. The
outbound requests are:

- Fetching the dictionary catalog and downloading a chosen dictionary package
  (HTTPS, with host allowlists and checksum verification).
- Planning soundtrack cues: when the reading soundtrack is on, chapter text and
  plannable track metadata are sent to the endpoint configured in Soundtrack
  settings. By default that is OpenCode Zen's Jev System One endpoint
  (`opencode.ai`, keyless for the free `jev-1.13-free` test model);
  alternatively it is a reader-configured OpenAI-compatible endpoint (HTTP or
  HTTPS, with their API key as a Bearer token). Nothing is sent before the
  reader enables it; turning the feature off prevents new requests and stops
  playback, while a request already in flight may still finish and be cached
  in memory for the session.
- Downloading catalog soundtrack tracks: only when the reader taps Download,
  Download pack, or Download all. Requests go over HTTPS to the GitHub release
  base URL recorded in `assets/soundtrack/catalog.json`; each MP3 is verified
  against the manifest's size and SHA-256 before installation. There is no
  third-party music API at runtime.
- Opening external links from the About screen and Music library source/license
  links.

There is no account system, sync service, analytics, crash upload, or update
checker in the code.

## Backup

Backup and restore live in `BackupService`, with archive work optionally run in
a background isolate. Archives use a Readest-compatible layout and can restore
either Mestiora or Readest backups, in merge or replace mode. Book snapshots
carry stored soundtrack plans, but never catalog or imported audio (or their
device-local registry rows); restore rejects plans whose tracks are missing on
the device. See [07](07-backup-and-restore.md).
