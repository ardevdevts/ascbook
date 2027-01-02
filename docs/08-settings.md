# 08 — Settings

Settings split into four scopes:

- **App appearance** — theme mode.
- **Global reader defaults** — reader light/dark mode, themes, typography, and
  reading behavior.
- **Library preferences** — view mode and sort.
- **Per-book overrides** — an optional override of the reader defaults for one
  book.

Global settings are stored as JSON in the `settings` table, one key per group.
Per-book overrides are stored in `book_settings`. Backup snapshots include every
group listed below except where noted.

| Key | Group |
|-----|-------|
| `app.theme_mode` | App shell light / dark / system |
| `reader.theme_mode` | Reader light / dark / system |
| `reader.themes` | Saved reader themes |
| `reader.selected_theme` | Active reader theme |
| `reader.typography` | Global typography |
| `reader.reading` | Dim, keep-awake, auto-hide, orientation, margin |
| `reader.gestures` | Tap, swipe, and edge gesture bindings |
| `reader.status_bar` | Status-bar items |
| `reader.tts` | Read-aloud settings |
| `reader.soundtrack` | Optional reading soundtrack provider, endpoint, API key, model, switch, and volume (key not backed up) |
| `reader.imported_fonts` | Imported font files (not backed up) |
| `library.view` | Grid/list, columns, cover-only, row size, sort |
| `stats.reading_goal` | Daily minutes goal and its history |

## App appearance

- **Theme mode** — light, dark, or system. Default is light.
- **Accent** — fixed monochrome accent: white in dark mode and near-black in
  light mode. Selected/active fills use a lighter neutral surface instead of
  the accent color. It is not user-selectable. Legacy palette/accent settings
  and backup keys are ignored.

## Reading settings

| Setting | Values | Default |
|---------|--------|---------|
| Orientation | System, portrait, landscape (mobile only) | System |
| Keep awake | On/off | On |
| Auto-hide chrome | 0, 3, 5, 10 seconds | 3 seconds |
| Dim level | 0–70% | 0 |

Orientation is applied as soon as it changes. Dimming is a page overlay, not a
system setting.

## Reader gestures

Settings → Reader gestures configures tap zones, horizontal page swipes, and
left/right edge slides. Tap zones and swipes can run page navigation, controls,
Quick Actions, bookmark, contents, search, or read-aloud. Edge slides can run
brightness, volume, Quick Actions, or one-shot reader actions. A master switch
turns customized gestures off; **Reset gestures** restores the defaults.

Defaults are tap left/right for previous/next page, tap center to toggle
controls, horizontal swipes for page turns, left edge for brightness, and right
edge for volume. Bindings are global across books and formats, persist under
`reader.gestures`, and are included in backups.

## Reader themes

Reader light/dark mode is independent of the app theme: light, dark, or system
(default light). It picks which variant of the active reader theme and the
Dynamic accent theme the reader uses. Data saved before this setting existed
migrates the reader mode from the app theme mode.

Built-in themes: **Default**, **Sepia**, and **Black**, plus **Dynamic** when
platform colors are available. Each theme defines separate light and dark page
background and text colors.

Custom themes can be created and edited:

- Name plus light and dark background/foreground hex colors.
- Live preview and color swatches.
- A contrast warning when a combination falls below the 4.5:1 WCAG ratio.
- The last remaining theme cannot be deleted.

The active theme is a global default; a book can select a different one as an
override.

## Typography

Typography is global and applies to EPUB and text readers. Null values mean
"use the book's own style".

| Control | Notes |
|---------|-------|
| Font family | Any system font, an imported font, or the book's font |
| Preserve heading fonts | Keep the book's heading family when changing body text |
| Weight | Body weight override |
| Size scale | Relative text size |
| Line height | |
| Paragraph spacing | |
| Text indent | |
| Alignment | Start, left, center, right, justified |
| Hyphenation | |
| Letter spacing | |
| Word spacing | |

Fonts are imported from the reader's font drawer. The app reads the font's
family name from its name table, copies the file into device-local storage, and
registers it with Flutter. Imported fonts are not portable and are not included
in backups.

## Reading layout

- **EPUB** — single page, two-page spread, or scroll, plus page margin.
- **PDF** — margin is not applicable; the layout drawer explains that instead.

## Status bar

The reader status bar is a slim strip with optional items:

- Time left
- Remaining pages
- Progress
- Battery

The default set is time left, remaining pages, and progress. Remaining pages
counts the pages left in the current chapter. Battery is polled once a minute
and only when that item is enabled. The status bar is mounted in the EPUB and
PDF readers. Its item selection is not part of the backup snapshot.

## Read-aloud

Settings → Speech opens the same sheet as the reader's mini player. Voice,
rate, pitch, volume, sentence highlight, follow speech, skip notes/ruby, image
alternative text, and the sleep timer are described in
[04](04-readers.md#read-aloud).

Speech settings are global and persisted under `reader.tts`. The sleep timer is
session-only.

## Reading soundtrack

Settings → Soundtrack configures an optional, off-by-default gimmick for EPUB
reading. See [04](04-readers.md#reading-soundtrack) for how planning and
playback work.

| Setting | Default | Notes |
|---------|---------|-------|
| Reading soundtrack | Off | While off, no chapter text leaves the device and no audio is prepared. |
| Continuous background music | Off | While the reading soundtrack is active, plays a mood-matched random library track outside planned cues and crossfades into and out of cues. Only applies while the soundtrack itself is on. |
| Decision API | Jev (free test) | Switches between Jev System One and OpenAI-compatible Chat Completions. Changing the provider resets the endpoint and model to that provider's defaults. |
| Endpoint URL (Jev) | `https://opencode.ai/inference/systemone/v1/systemone` | OpenCode Zen's Jev System One endpoint. A TypeSafe endpoint such as `https://api.typesafe.ai/v1/systemone` can be entered instead. |
| Model (Jev) | `jev-1.13-free` | Free limited-time test model on OpenCode Zen; paid models such as `jev-1.14` also work with a key. |
| Endpoint URL (OpenAI-compatible) | `https://api.openai.com/v1` | Base URL; a full `/chat/completions` URL is also accepted. |
| Model (OpenAI-compatible) | `gpt-4o-mini` | Sent as the `model` field. |
| API key | Empty | Optional for Jev (the free test model is keyless); required for OpenAI-compatible. Stored locally in `reader.soundtrack`. |
| Music volume | 55% | Overall multiplier, 10–100%, applied on top of each cue's volume or background track's default volume. |

The app ships no bundled music, so there is no bundled preview section in
Settings. The **Music library** row opens a unified screen with two tabs:
**Downloads** (the downloadable catalog grouped by mood, with storage usage,
download all, mood packs, installed state, include-in-plans switches,
previews, and delete) and **My music** (import local audio, edit metadata,
include in AI plans, preview, and remove). Previews stop automatically after 24
seconds and release the audio player when the screen closes. The source &
license action opens the recording's source page. The curated catalog in
`tool/soundtrack_catalog_spec.ts` has 30 sparse instrumental tracks, five per
mood and one or two instruments each, sourced from Wikimedia Commons, ccMixter,
and Jamendo under public domain, CC0, or CC BY licenses only, with loop lengths
from 50 to 195 seconds. The manifest at `assets/soundtrack/catalog.json` lists
the tracks that have been built and published. The **Soundtrack catalog**
GitHub Actions workflow (`.github/workflows/soundtrack-catalog.yml`) builds all
30 tracks on a GitHub-hosted runner, uploads them to the
`soundtrack-catalog-v1` release, removes stale release assets, and commits the
refreshed manifest and README back to the branch. If a release asset is
missing, tapping Download reports a download failure.

Downloaded catalog files are stored under
`<library root>/.ascbook/soundtracks/catalog/`; imported My music files are
copied under `<library root>/.ascbook/soundtracks/custom/` and deduped by
SHA-256. Both are device-local: they are never bundled in the app, uploaded, or
included in backups. Imported tracks start excluded from plans until a title,
mood group, at least one trait, energy/warmth (1–5), and default volume
(10–80%) are set. Deleting a downloaded or custom track removes its audio file
and registry row and clears stored plans that reference it. Only track metadata
from the plannable catalog is sent to planners.

Settings saved before the provider selector existed are read as
OpenAI-compatible, since that is what their endpoint and model meant.

The API key is omitted from backup snapshots. Restoring a backup keeps the key
already stored on that device while applying the backed-up provider, switch,
continuous background mode, endpoint, model, and volume.

Soundtrack plans are per-book data, not settings: they live in
`soundtrack_plans` (schema version 7; schema v8 adds the music registry tables
`soundtrack_downloads` and `soundtrack_custom_tracks`) with the chapter
fingerprint, cues, provider, model, and save time. Every normal plan is stored
automatically; **Index full book** in the reader's Soundtrack sheet plans every
remaining chapter at once after showing an approximate request/token/cost
estimate that includes the current plannable catalog metadata. Plans are
included in book backup snapshots and validated against chapter text when
reopened; restore drops a plan that references a track missing on the device so
the chapter can be planned again. **Refresh plans** replaces the current and
next chapters only.

## Daily goal

A minutes-per-day goal, 5–120 minutes in five-minute steps, default 20. Each
change is recorded with the date it took effect, so past days keep the goal
they had. See [05](05-reading-stats.md#goals).

## Library preferences

- Grid or list view (default grid)
- Grid columns (1–8) and cover-only mode
- List row height
- Sort order

The view choice and sort are part of the backup snapshot.

## Library storage

The settings screen shows the library folder and its used space. On desktop it
also allows changing the location:

- **Move library** — copies the database and library folder to the new
  location, updates the saved path, and reloads.
- **Use empty library** — switches to the chosen folder without moving the
  existing data.

On mobile the library stays in the app documents directory and the location
cannot be changed.

## Per-book overrides

A book can override:

- Typography
- Reader theme
- Reading preferences (dim, keep awake, auto-hide, orientation, margin)

Overrides are written when a reader drawer is opened with a book selected. The
drawer shows an override bar with a reset action. Resetting removes the book
record and returns the book to the global defaults.

Per-book overrides are cached in memory (up to 32 entries) and persisted in
`book_settings`. They are included in the backup snapshot.

## Backup, debug, and data deletion

- **Create backup / Restore backup** — see [07](07-backup-and-restore.md).
- **Debug** — a developer screen showing runtime and performance information.
- **Delete all data** — permanently removes the database and library folder,
  then resets settings. The confirmation lists book, session, and note counts.

## Not backed up

- Imported font files and their registrations.
- Reader status-bar item selection.
- Installed dictionaries.
- The read-aloud sleep timer.
- The soundtrack API key (portable fields are backed up; the key is local).
- Downloaded catalog audio, imported My music audio, and their registry rows.
  Book backup snapshots keep soundtrack plans, but audio is never included;
  plans referencing tracks missing on the restoring device are rejected.

Imported fonts are device-specific; the others are either derivable or not
worth carrying across installs.
