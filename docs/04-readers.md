# 04 — Readers and annotations

Every reader is opened from the library with a resolved `BookRecord`. All three
share the same shell: a docked top bar, a docked bottom bar that auto-hides,
theme and layout drawers, a font drawer for reflowable text, a dim overlay,
keep-awake, and the mobile orientation preference.

## Reading surface

| Control | Behavior |
|---------|----------|
| Chrome | Docked top bar and bottom bar fade out while reading and return on a tap or key. Auto-hide is configurable (off, 3, 5, or 10 seconds). |
| Theme | A reader mode (light, dark, or system) chooses the light or dark variant independently of the app theme. A reader theme sets page background and text color. Built-ins are Default, Sepia, and Black, plus an Accent theme derived from the reader mode colors. Custom themes can be created. |
| Typography | Font family, heading-font preservation, weight, size scale, line height, paragraph spacing, text indent, alignment, hyphenation, letter spacing, and word spacing. EPUB and text only. |
| Layout | EPUB reading mode (single page, spread, scroll) and page margin. |
| Dim | A dim overlay above the page, 0–70%. |
| Keep awake | Keeps the screen on while the reader is open (default on). |
| Orientation | System, portrait, or landscape on Android and iOS. |
| Status bar | A slim strip with optional time left, remaining pages in the current chapter, progress, and battery. Mounted in the EPUB and PDF readers. |
| Per-book overrides | Opening a drawer from a book writes book-scoped settings. A visible override bar resets them to the global defaults. |

Reader colors are checked for WCAG contrast in the theme editor; combinations
under 4.5:1 get a warning.

## Reader gestures

All three readers share configurable gesture navigation. Defaults follow
Readest: tap the left or right side to turn the page, tap the center to toggle
reader chrome, swipe left or right to turn the page, slide along the left edge
for brightness, and slide along the right edge for volume.

| Trigger | Default action |
|---------|----------------|
| Tap left zone | Previous page |
| Tap center | Show or hide controls |
| Tap right zone | Next page |
| Swipe left | Next page |
| Swipe right | Previous page |
| Slide on left edge | Brightness |
| Slide on right edge | Volume |

Each trigger can be rebound in Settings → Reader gestures to another action:
nothing, page navigation, controls, brightness, volume, bookmark, contents,
in-book search, read-aloud, or Quick Actions. Actions a format does not support
are ignored or report that they are unavailable for that book. Turning reader
gestures off restores the standard EPUB edge taps and page swipes.

Edge slides reserve 10% of the width on each side, activate only on a vertical
dominant drag, and show a transient capsule at that edge with the current
percentage and fill bar. Slide up to increase, down to decrease.

On Android and iOS, brightness controls the reader window's screen brightness
and releases the override when the reader closes or the app backgrounds;
volume controls media volume. On platforms without native controls, brightness
falls back to page dimming and volume falls back to the read-aloud speech
volume. The Quick Actions sheet exposes both sliders plus the book's available
quick actions, and is also reachable from the bottom bar's More menu in EPUB
and PDF, and from the app bar in Text.

## EPUB reader

Powered by the vendored Galley engine.

- **Reading modes** — single page, two-page spread, and continuous scroll.
- **Navigation** — nested table of contents from the book, with the current
  entry marked and an estimated page number. When a book has no TOC, a
  spine-derived list is used.
- **Search in book** — `Ctrl`/`Cmd` + `F` or the bottom bar opens search with a
  350 ms debounce. Results stream in with chapter labels, excerpts, and
  in-book highlighting, capped at 200 results. Selecting a hit jumps to it;
  closing the sheet clears the highlight.
- **Bookmarks** — saved for the current position and deduplicated by position.
- **Footnotes and links** — tapping a footnote call opens the note in a
  popup with the book's formatting. **Go to footnote** jumps to the note's
  location in the book. Other in-book links navigate to their target, and
  external links open in the system browser.
- **Highlights and notes** — select text to open the selection toolbar with
  Highlight, Note, Dictionary, and Copy. Highlights use one of five colors;
  notes are highlights with a body. Overlapping/contained ranges are rejected.
- **Keyboard** — `Ctrl`/`Cmd` + `C` copy, `Ctrl`/`Cmd` + `F` search, `Esc` to
  dismiss chrome, arrows, `PgUp`/`PgDn`, space and shift-space.
- **Position** — a Galley `DocumentPosition` (text-based), so font, margin,
  theme, and window changes do not lose the place.
- **Progress** — derived from settled position and page-change events.
- **Read-aloud** — sentences come from Galley, with sentence highlighting and
  follow-page behavior.

## PDF reader

Powered by `pdfrx` over PDFium.

- **Paging** — continuous (default) or paged.
- **Zoom** — pinch/scroll zoom with position reporting; the zoom level is part
  of the saved position.
- **Navigation** — document outline, a go-to-page dialog, and the current page
  indicator. Password-protected documents prompt and reopen.
- **Bookmarks** — one per page, deduplicated, stored as notes.
- **Dictionary** — selected text can be looked up from the context menu.
- **Keyboard** — arrows, `PgUp`/`PgDn`, space, `+`/`-` zoom, `Ctrl` + `0` fit
  page, `Ctrl` + `1` fit width.
- **Position** — `{page, pageCount, zoom, paging}`.
- **Progress** — `(page − 1) / (pages − 1)`; a one-page document stays at 0.
- **Not available** — in-book search and highlights/notes. The PDF reader
  creates bookmarks only.
- **Read-aloud** — reads each page's text layer, skips pages with no text, and
  always moves the viewer to the spoken page. No highlight.

## Text and Markdown reader

- Plain text is shown as a document; Markdown gets a rendered preview toggle.
- **Editing** — the text can be edited in place and saved back to the file,
  with `Ctrl`/`Cmd` + `S` to save and `Esc` to leave edit mode. Unsaved changes
  prompt before closing.
- **Position** — scroll offset; progress is the scrolled fraction.
- **Not available** — in-book search, bookmarks, annotations, time-left, zoom.
- **Read-aloud** — splits text into sentences and follows the spoken text by
  scrolling. No highlight.

## Positions, progress, and status

Each format stores its own position JSON. Position and progress are saved
whenever the reader reports a settled position or page change.

- Progress is the most recent position, **not** a furthest-position record.
  Re-reading an earlier part lowers progress.
- Status follows progress automatically: non-zero progress marks the book
  `reading`, full progress marks it `finished`, and zero progress leaves the
  current status unchanged.
- A `reading` book with no reading activity for 7 days becomes `abandoned`.
- There is no read-through reset and no finish counter.
- For EPUB and text, the tracker maps progress onto synthetic pages at 300
  words per page. PDF uses real pages. This mapping exists for statistics, not
  for display.

## Book notes

Notes live in one table (`book_notes`) and are shared by all formats.

| Type | Used for |
|------|----------|
| `bookmark` | EPUB positions and PDF pages; can be renamed and deleted |
| `annotation` | EPUB highlights and notes, with a range and color |
| `excerpt`, `notebook`, `ink` | Recognized by the model and the navigation list; no creation UI yet |

A note stores its book and meta hashes, CFI, xpointer range, page, text, style,
color, note body, position JSON, timestamps, and a soft-delete tombstone. The
JSON shape accepts Readest fields, which is what makes Readest backups
restorable.

The in-reader navigation screen has four tabs: Contents, Notes, Highlights, and
Bookmarks. Bookmarks can be renamed or deleted there; tapping an item jumps to
its position. Highlights and note bodies cannot be edited or deleted from this
screen yet.

## Dictionary lookup

EPUB selections and PDF text selections can open the dictionary lookup sheet.
It searches the active installed StarDict dictionary. See
[06](06-dictionary.md).

## Read-aloud

Read-aloud uses the device speech engine through `flutter_tts` and runs fully
offline. Settings are global, stored under the `reader.tts` key, and editable
from the mini player's settings sheet and from Settings → Speech.

### Controls

A **Listen** action in the reader starts speech at the visible position. While
speaking, a mini player replaces it: current sentence, previous and next
sentence, play/pause, speed shortcut, stop, and settings.

| Setting | Default |
|---------|---------|
| Voice | Device default |
| Rate | 1.0× (0.5–2.5×) |
| Pitch | 1.0 (0.5–2.0) |
| Volume | 100% |
| Highlight the spoken sentence | On |
| Follow spoken text | On |
| Skip footnotes and endnotes | On |
| Skip ruby annotations | On |
| Read image alternative text | Off |

Sleep timer choices are off, 5, 15, 30, 45, or 60 minutes, and end of chapter.
The end-of-chapter option is offered only in the EPUB reader. The timer is not
persisted and resets to off each time the sheet opens.

### Behavior by format

| Format | Behavior |
|--------|----------|
| EPUB | Sentence highlight and page following; end-of-chapter sleep timer |
| PDF | Reads the page text layer, skips empty pages, always follows, no highlight |
| Text/Markdown | Follow-scroll, no highlight |

Pausing stops the engine; resuming speaks the current sentence again. A voice
change restarts the current sentence; rate, pitch, and volume apply from the
next sentence. Changing content-shaping options (skip notes, highlight) reopens
at the current position. Manual navigation moves speech to the visible
position. Closing the reader stops speech.

### Platforms

Android, iOS, Windows, and macOS are supported by the engine. Linux and web are
not; tapping Listen there shows a "not available on this platform" message.

Audio-focus loss and phone-call interruption are handled only as far as the
plugin does. There are no media notification or lock-screen controls.

### Reading time

Read-aloud does not report reading activity directly. Time accrues only through
the page changes speech causes, under the same tracker rules as manual reading
([05](05-reading-stats.md)). Background or screen-off speech is not counted.

## Reading soundtrack

The reading soundtrack is an optional, deliberately gimmicky EPUB feature. It
is off by default. Fresh installs default to **Jev (free test)** — TypeSafe's
System One decision model reached through OpenCode Zen at
`https://opencode.ai/inference/systemone/v1/systemone` with the limited-time
`jev-1.13-free` model. At the time of writing that free test route needs no API
key. Settings also offers an **OpenAI-compatible** provider that calls Chat
Completions with a reader-supplied endpoint, model, and key. PDF and Text books
do not use the soundtrack.

Settings saved before provider selection existed are read as
OpenAI-compatible, since that is what their fields meant then.

### Planning

When the soundtrack is active, the EPUB reader creates a `SoundtrackController`
after the book opens. For the current spine item it:

1. Reads the chapter's Galley reading text and its TOC title.
2. Splits the text into numbered passages (up to 60 passages of at most 600
   characters, sampled evenly across long chapters, so the input stays under
   about 36,000 characters).
3. Sends those passages, the book title, chapter number/title, and the
   plannable catalog to one of two planners. The plannable catalog contains
   installed and enabled downloadable catalog tracks and imported My music
   tracks that have valid metadata and are enabled for plans. Only metadata is
   sent; audio files never leave the device.

   **Jev System One (default test path).** `JevSoundtrackClient` groups passages
   into scenes of three (up to 20 scenes) and posts a single System One
   request. The `state` object contains the book/chapter, the supplied
   plannable track catalog with traits, instrumentation, use/avoid guidance,
   and `length_seconds` (each track's loop length), the numbered passages, and
   the scene ranges. The `questions` map has one `choice` question per scene
   (`scene_1`, `scene_2`, ...) whose criteria are the supplied plannable track
   ids plus `none`, with each track's loop length in its criterion.
   Instructions ask which single track, if any, fits that scene as a sparse
   background bed, matching its dominant tone including danger and pursuit
   and matching the track's loop length to the scene's approximate reading
   time. A keyless request omits the `Authorization` header; when a key is
   configured it is sent as a bearer token. Transient HTTP failures (timeouts,
   408/429/529 rate limits, 5xx, and network errors) are retried up to three
   attempts with exponential backoff (500 ms, then 1 s). Only typed `choice` /
   `confidence` answers are used; Jev never returns free-form text, passage
   offsets, or playback commands.

   **OpenAI-compatible.** `OpenAiSoundtrackClient` sends the same plannable
   catalog and passages to Chat Completions, asks for a JSON object with sparse
   cues, and uses `response_format: json_object`. Each catalog block in the
   prompt includes the track's loop length, and the system prompt asks the
   model to match longer tracks to longer cues and avoid short loops for long
   moments. It retries once without `response_format` if the endpoint returns
   HTTP 400, and uses the same transient-failure retry and backoff policy as
   the Jev client.

4. Pre-plans the next readable, non-empty spine item while the reader reads the
   current one. Blank or non-text spine items are skipped.

Both prompts include rich metadata for every plannable track: composer and
year, recording/performer, mood, description, traits, instrumentation, energy,
warmth, loop length, suitable scenes, scenes to avoid, and default volume. The
30 downloadable catalog tracks are sparse one- or two-instrument pieces whose
mood, instrumentation, and loop length are recorded in the manifest; imported
My music tracks carry only the metadata the reader filled in (their loop length
is shown as unknown), never the audio.

Every completed plan is saved through the repository to the
`soundtrack_plans` table, keyed by book id and spine index, with the chapter
fingerprint, chapter length, cues, provider, model, and save time. Empty cue
plans and blank-chapter plans (`chapterLength` 0) are stored too, so a fully
indexed book needs no planner calls on later opens. On load, a stored plan is
reused only after its SHA-1 fingerprint and chapter length match the chapter's
current reading text; otherwise the chapter is planned again and the row is
overwritten. The planner is never called while the feature is off or not fully
configured. When no plannable tracks are installed, the controller stores an
empty plan for readable chapters and stays silent without calling the planner.

### Indexing the full book

The Soundtrack sheet has an **Index full book** section. It runs only in the
reader, because chapter text comes from the open EPUB. Tapping it opens a
confirmation dialog that first computes a local estimate without calling the
network:

- It loads each chapter's text and builds the same prompt/body the planner
  would send, including the current plannable catalog metadata, then estimates
  tokens at roughly 4 characters per token. Installing or enabling more tracks
  increases the estimate.
- It reports how many chapters are already indexed and reusable, how many API
  requests are needed, and the approximate input tokens.
- For the free Jev route (`*.opencode.ai` endpoint with a `-free` model) the
  estimated cost is `$0`.
- For a paid Jev model it estimates USD at Jev's current list price of $0.042
  per million input tokens (output tokens are free).
- For the OpenAI-compatible provider it shows requests and tokens but leaves
  the dollar amount to the reader, since provider pricing is unknown.
- **Re-analyze chapters that are already indexed** forces every readable
  chapter through the planner again (and updates the estimate to cover them).
- **Start indexing** runs up to four chapter planner requests concurrently
  (bounded concurrency), claiming chapters in spine order. Each finished
  chapter is saved immediately; existing valid plans are reused unless
  re-analysis is on; blank chapters are saved as empty length-0 plans without a
  request.
- Transient planner failures (timeouts, rate limits, 5xx, network errors) are
  retried with exponential backoff before a chapter is marked failed. A chapter
  that still fails is reported in the run error but does not abort the rest of
  the book, and every plan already stored is kept.
- Progress (`Chapter X of Y`, current title, progress bar) stays visible in the
  sheet while the reader remains open. Closing the sheet does not stop the
  run; closing the reader or switching the soundtrack off stops new chapters
  and cancels pending retry waits.
- After a run with failures the sheet shows the error with the processed and
  planned counts. After success it reports how many plans were created and
  reused.

Because plans are saved, reopening an indexed book plays its cues with no
planner calls. Removing the plans happens with the book row (hard delete or
replace restore), while soft-delete keeps them alongside the rest of the
book's data. Removing a downloaded or custom track also clears every stored
plan that references it so those chapters can be planned again. The backup
snapshot carries each book's plans, including the provider/model metadata;
restoring a snapshot replaces that book's plans when the archive contains
them. If a plan references a track that is not available on the restoring
device (a catalog track not downloaded there or a missing custom track), that
plan is rejected and the chapter is planned again later. The API key is never
part of a plan or backup.

### Keeping music rare

The prompts ask for sparse music and leave the number of cues per chapter to
the model. The app enforces these rules after each answer:

- Only tracks present in the supplied plannable catalog are accepted (OpenAI
  cues may also name a supplied track by title); unknown track ids are
  dropped.
- OpenAI passage ranges are reordered if needed and clamped to the supplied
  passages; unknown tracks and invalid ranges are dropped. Jev scene answers
  are already tied to fixed passage ranges.
- Overlapping cues are dropped.
- A single cue may cover at most 35% of the chapter, and all cues together at
  most 45%. Cues that break either limit are dropped rather than shortened.
- Jev choices below 0.40 confidence are ignored. The highest-confidence scenes
  win, and two adjacent scenes are never both chosen, leaving at least one
  silent scene between Jev cues.
- Per-cue volume for OpenAI cues is clamped to 0.2–0.8. Jev cues use the
  track's default volume. Either way it is multiplied by the global soundtrack
  volume (default 55%).

Each cue carries a short reader-facing reason, shown in the soundtrack sheet:
OpenAI supplies one; for Jev the reason comes from the chosen track's
deterministic `cueReason` in the catalog. If the planner returns no cues, the
chapter is explicitly empty/silent rather than retried automatically.

### Playback

Cues are stored as character offsets in the chapter's reading text. When a
chapter has a plan, its offsets are resolved to Galley `DocumentPosition`s with
`positionAfter`, so cues survive font, layout, theme, and window changes and
work in single-page, spread, and scroll modes without depending on page
numbers.

Music starts when the current page start is inside a cue range and stops when
it leaves, unless **Continuous background music** is enabled in Settings →
Soundtrack. Downloaded catalog and imported custom cues play from their local
files under `<library root>/.ascbook/soundtracks/`; the app ships no bundled
audio. The current cue plays at the global volume multiplied by the cue volume.

Continuous background music is off by default and applies only while the
reading soundtrack itself is active. While it is on, the controller plays a
random track from the plannable library whenever the reading position is
outside planned cues, including while a chapter plan is still loading, failed,
or empty. Selection prefers tracks whose `moodGroup` matches the nearest
planned cue in the current chapter (the containing cue, or the next cue after
the position, or the last cue before it); when there is no mood signal it falls
back to all plannable tracks. It never picks the same track twice in a row when
another option exists, and when a track's `loopSeconds` is known a timer
rotates to another mood-matched track after that loop length. Background
tracks play at the global volume multiplied by their default volume.

Playback uses two `audioplayers` players so consecutive tracks overlap during a
1.2-second crossfade: background-to-background on rotation or mood changes,
background-to-cue when entering a cue, and cue-to-background when leaving one.
A cue fades in over 900 ms when nothing else is playing. Turning the feature or
background mode off, opening read-aloud, or backgrounding the app fades out
and stops playback; returning resumes the cue or a fresh background track.
Volume changes retarget whichever track is currently active. Removing a
downloaded or custom track that is playing stops it and picks another available
track, or falls silent when the library is empty.

A transient pill appears for six seconds when a cue starts, showing the track
title and a close action. Closing it silences that cue for the rest of its
section; later cues still play, and with continuous background music on the
background resumes once the reader leaves the dismissed cue section. Stopping
background music while no cue is playing silences the background for the rest
of the chapter while planned cues still play; a chapter change, **Refresh
plans**, or toggling the soundtrack or background option clears that
dismissal. The bottom bar's More menu opens the Soundtrack sheet, which shows
the current plan, the pre-planned next chapter, any error, the playing cue or
continuous background track with a Stop action, and **Refresh plans** to force
fresh requests for the current and next chapters. The sheet also links to Settings when the feature is
off or not configured.

### Downloadable catalog and status

The app ships no bundled music. The downloadable catalog contains 30 sparse
instrumental tracks — five in each of the six mood groups (eerie, tender,
wondrous, whimsical, tense, reflective) — each using one or two instruments
such as solo piano, acoustic guitar, ukulele, music box, kalimba, tabla, or a
soft synth pad. Tracks come from Wikimedia Commons, ccMixter, and Jamendo and
are strictly public domain, CC0, or CC BY (never share-alike, non-commercial,
or no-derivatives); every entry records its artist, source URL, license, and
full attribution.

Loop lengths vary from about 50 to 195 seconds, with short, medium, long, and
extended loops represented in every mood group. The curated source list lives
in `tool/soundtrack_catalog_spec.ts`; each entry pins a `startSeconds` excerpt
and `loopSeconds` length. `tool/build_soundtrack_catalog.ts` resolves Commons
sources through the Wikimedia API and downloads direct sources (ccMixter and
Jamendo URLs, with the ccMixter referer header), verifies the license, cuts the
pinned excerpt, crossfades it into a seamless loop, normalizes loudness, and
encodes a 112 kbps MP3. `assets/soundtrack/catalog.json` holds the built
manifest with each track's metadata, `loopSeconds`, byte size, SHA-256, and
release URL; the build also writes `assets/soundtrack/README.md` with the full
attribution table.

### Music library

Settings → Soundtrack opens a unified **Music library** with two tabs:

- **Downloads** — the downloadable catalog grouped by mood, with storage usage,
  single-track downloads, per-mood packs, **Download all**, progress, retry,
  installed state, include-in-plans switches, previews, and delete actions.
- **My music** — imported local audio with an import picker (MP3, M4A, AAC,
  WAV, OGG, Opus, FLAC), duplicate detection, a metadata editor, include-in-
  plans switches, previews, and removal.

(A legacy **Bundled** tab is rendered only when a test or build supplies
bundled tracks; production builds have none.)

The curated catalog source list in `tool/soundtrack_catalog_spec.ts` contains
30 tracks, five per mood, each with one or two instruments and a pinned loop
length. The manifest at `assets/soundtrack/catalog.json` lists the built and
hosted tracks; the curated entries and attribution notices are in the spec and
in `assets/soundtrack/README.md`. Catalog MP3s are not bundled in the app.
Downloads use HTTPS, verify the manifest's byte size and SHA-256, retry once,
write to a temporary `.part` file, and only then atomically install into
`<library root>/.ascbook/soundtracks/catalog/`. The download base is the GitHub
release
`https://github.com/ardevdevts/ascbook/releases/download/soundtrack-catalog-v1`.

The **Soundtrack catalog** GitHub Actions workflow
(`.github/workflows/soundtrack-catalog.yml`) builds the full 30-track catalog
on a GitHub-hosted runner, uploads every MP3 plus `catalog.json` to that
release, removes stale release assets that are no longer in the manifest, and
commits the refreshed `assets/soundtrack/catalog.json` and
`assets/soundtrack/README.md` back to the branch. Run it manually from
**Actions → Soundtrack catalog → Run workflow**. Using the workflow avoids
downloading the Wikimedia Commons, ccMixter, and Jamendo sources on your own
connection. To build locally instead (roughly 25–30 MB of output audio plus
the source downloads):

```sh
bun tool/build_soundtrack_catalog.ts
bun tool/upload_soundtrack_catalog.ts
```

`tool/upload_soundtrack_catalog.ts --dry-run` verifies every built file against
the manifest offline. If a release asset is missing, the library's download
action reports an error.

Imported My music files are copied into app-managed storage under
`<library root>/.ascbook/soundtracks/custom/`, deduped by SHA-256 against both
custom and installed catalog tracks, and survive deletion of the original
source file. They start excluded from AI plans; the metadata editor validates a
title, mood group, at least one trait, energy and warmth (1–5), and default
volume (10–80%) before the include switch can be enabled. Invalid metadata
automatically turns inclusion off. Custom audio is never uploaded, never
bundled in the app, never sent to a planner, and never written into backups;
only its editable metadata can enter prompts. Deleting a downloaded or custom
track removes its audio file and registry row and clears stored plans that
reference it. Previews use one local audio player; soundtrack playback uses
two overlapping players for crossfades.

Network failures, a rejected key, a timeout, or an invalid response leave the
reader silent and show the error in the Soundtrack sheet, where the reader can
retry with **Refresh plans** (current and next chapter) or **Index full book**.
Jev API keys are optional and, like the OpenAI-compatible key, are stored with
local settings and left out of backups. Stale plans left by a replaced EPUB
file are detected by fingerprint and overwritten; rows with corrupt JSON are
ignored defensively, cues referencing unknown tracks are dropped on load, and
restore rejects a plan that references a track missing on the restoring
device.

The Jev free test route is a limited-time third-party offering and may change
or start requiring an OpenCode key; adding a key to the Jev settings or
switching to the OpenAI-compatible provider recovers without code changes.
Free-model data policies are set by OpenCode, not Mestiora.

The soundtrack has no reading-statistics effect and does not start or stop
reading sessions by itself.
