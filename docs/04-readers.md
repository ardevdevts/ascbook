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
