# 10 — Text-to-speech

Status: Draft v0.1 · Last updated 2026-12-19

This document is the design spec for adding read-aloud to AscBook after v1.
It supersedes the "deferred" note for TTS in
[01](01-vision-and-scope.md) and the decision D8 in
[09](09-technology-proposal.md). It keeps the local-first promise of
`FR-DAT-04`: speech runs fully offline.

## 1. Goal and scope

**Goal.** The reader can listen to a book with the speech engine and voices
installed on the device. The app makes no network request for speech, and the
reader controls voice and playback settings inside the app.

**In scope**

- Reading aloud in the EPUB reader, the plain text/Markdown reader, and the
  PDF reader when the PDF has a text layer.
- Playback controls in the reader and a configuration sheet in the reader and
  in app Settings.
- Settings saved on the device and included in backup and restore.
- Android and iOS first. Windows and macOS use the installed system voices
  (`Should`). Linux shows TTS as unavailable until a local engine is chosen.

**Out of scope**

- Online or cloud speech services, account voices, and downloadable voice
  packs. Voice installation stays in the operating system settings.
- OCR for scanned PDFs. A page with no text layer is skipped and reported.
- Audio export, audio books, podcasts, and sharing speech files.
- DRM circumvention.
- Reading aloud in the library or on any screen outside a reader.

## 2. Functional requirements (TTS)

### Playback

| ID | Requirement | Priority |
|----|-------------|----------|
| FR-TTS-01 | Start reading aloud from the current reading position in EPUB, plain text/Markdown, and PDF documents with a text layer | Must |
| FR-TTS-02 | Speak in reading order across chapter and page boundaries until the end of the book or until the reader stops it | Must |
| FR-TTS-03 | Show a mini player in the reader while a speech session is active: play/pause, stop, speed shortcut, and settings. Previous and next sentence are included | Must (prev/next: Should) |
| FR-TTS-04 | Pause playback and resume it. Resume speaks the current sentence again; it never loses the place | Must |
| FR-TTS-05 | Stop at the end of the book and show a short message. Stop and release the engine when the reader closes, the user leaves the reader, or the book closes | Must |
| FR-TTS-06 | Pause on audio focus loss, a phone call, or another app taking over audio; do not resume automatically | Must |
| FR-TTS-07 | Keep speaking while the screen is locked or the app is in the background on Android and iOS, as long as the process lives. Media notification controls are optional | Must (controls: Should) |
| FR-TTS-08 | When the reader manually navigates during playback, move speech to the visible position and keep the play/pause state. Save the new position as usual | Must |
| FR-TTS-09 | Highlight the sentence being spoken and turn the page or scroll to keep it on screen. EPUB is the baseline; PDF and text highlight is best effort | Must (PDF/text highlight: Should) |
| FR-TTS-10 | Skip pages or sections that have no speakable text, show a short notice, and continue with the next speakable text | Must |
| FR-TTS-11 | Use the book language to choose a voice when one is installed; otherwise use the device default voice and show a one-time note | Should |

### Configuration

All controls below belong to the app. None requires editing OS files or
restarting the app.

| ID | Requirement | Priority |
|----|-------------|----------|
| FR-TTS-12 | Choose a voice from the voices installed on the device. Show voice name, language, and quality when the engine reports them. Let the reader show all voices or only voices for the book language | Must |
| FR-TTS-13 | Preview the selected voice with a short sample from the current settings sheet | Must |
| FR-TTS-14 | Adjust speech speed from 0.5× to 2.5× (default 1.0×), pitch from 0.5 to 2.0 (default 1.0), and volume from 0% to 100% (default 100%) with sliders and numeric values | Must |
| FR-TTS-15 | Toggle spoken content options: skip footnotes and endnotes (default on), skip ruby annotations (default on), and read image alternative text (default off) | Must |
| FR-TTS-16 | Toggle sentence highlight (default on) and following the spoken text (default on) | Must |
| FR-TTS-17 | Sleep timer: off, 5, 15, 30, 45, or 60 minutes, or end of current chapter | Should |
| FR-TTS-18 | Apply speed, pitch, volume, and content changes to a running session without leaving the book. A voice change restarts the current sentence with the new voice. A highlight or follow toggle applies to the next sentence | Must |
| FR-TTS-19 | Persist all speech settings globally across restarts, include them in backup and restore, and offer "Reset speech settings" | Must |
| FR-TTS-20 | Reach speech settings from the reader mini player in one action and from app Settings in a "Speech" section | Must |

### Availability, errors, and stats

| ID | Requirement | Priority |
|----|-------------|----------|
| FR-TTS-21 | Detect when the device has no speech engine, no voices, or no voice for the needed language. Explain how to install voices in the operating system settings | Must |
| FR-TTS-22 | When the saved voice is no longer installed, fall back to a compatible installed voice, keep playing, and tell the reader once | Must |
| FR-TTS-23 | On an engine error, stop playback, keep the reading position, and show a non-technical message with a retry action | Must |
| FR-TTS-24 | Speech counts as reading activity while the app is in the foreground. Background and screen-off time are not counted, per `FR-STA-14`. Saved position follows speech | Must |
| FR-TTS-25 | When a format or platform cannot read aloud, show the Listen control as disabled with an explanation, not hidden | Must |
| FR-TTS-26 | All speech controls have screen-reader names, roles, and states. Play/pause state is shown by icon and text, not color alone | Must |

## 3. User experience

### Starting a session

- Each reader gets a **Listen** action in its bottom bar, with a headphones
  icon. It appears with the other primary actions.
- Starting speech speaks the first sentence at or after the visible reading
  position: the current page start for EPUB and PDF, the first visible block
  for text.
- When speech starts, the mini player replaces the Listen action and remains
  visible while chrome is hidden, above the reader status bar. It is 44 px
  high and uses the reader theme colors.
- The mini player shows: headphones or speaking indicator, one line of the
  current sentence (ellipsized), previous sentence, play/pause, next sentence,
  speed label (for example `1.0×`), stop, and settings.

### During playback

- The page follows the spoken sentence when following is on. A manual page
  turn or scroll moves the speech start to the new visible position and
  continues from there without changing play/pause.
- Tapping play/pause pauses at the current sentence. Resuming speaks that
  sentence again from its start.
- Tapping the mini player text or the settings icon opens the **Speech sheet**:
  voice picker, preview, speed, pitch, volume, content toggles, highlight and
  follow toggles, sleep timer, reset, and a short "Voices come from your
  device's settings" note.
- Changing the voice opens a list with the installed voices. The list marks
  the book-language voices, shows a "Show all voices" switch, and shows a
  preview button per selected voice. Installing a voice is not part of the
  app.
- At the end of the book, speech stops and returns to the idle Listen state.
  The mini player closes.
- Leaving the reader or closing the book stops speech immediately.

### App settings

A new **Speech** section in app Settings holds the same settings as the sheet,
in the same order. It has no "current book" dependency: voice preview uses a
fixed sample sentence. Defaults are shown in section 4.

### Sleep timer

When the timer expires, speech pauses and the mini player stays open with the
paused state. "End of chapter" pauses when speech finishes the current EPUB
spine item. The timer is not restored after the app restarts.

## 4. Saved settings

Stored as one JSON value under the existing settings key `reader.tts` through
`AppSettingsController`. Unknown or invalid fields fall back to defaults. The
backup snapshot gains a `tts` object.

| Field | Type | Default | Rule |
|-------|------|---------|------|
| `voiceId` | string? | null (device default) | Best-effort identifier: platform voice id or name plus locale. Re-resolved when the engine starts |
| `voiceName` | string? | null | Shown when the voice is unavailable |
| `voiceLocale` | string? | null | BCP-47 style tag, e.g. `en-US` |
| `rate` | number | 1.0 | Clamp 0.5 to 2.5, step 0.05 |
| `pitch` | number | 1.0 | Clamp 0.5 to 2.0, step 0.05 |
| `volume` | number | 1.0 | Clamp 0.0 to 1.0 |
| `highlightSentence` | bool | true | |
| `followSpeech` | bool | true | |
| `skipNotes` | bool | true | Maps to `SpeechOptions.skipNotes` |
| `skipRuby` | bool | true | Maps to `SpeechOptions.skipRubyAnnotations` |
| `readImageAlt` | bool | false | Maps to `SpeechOptions.readImageAlt` |

The sleep timer, the "Show all voices" filter, and the current playback state
are not saved.

## 5. Technical design

This section describes the intended implementation in this repository.

### 5.1 Speech engine

- Use the device speech engine through `flutter_tts` (4.2.5 as of this draft;
  confirm the version when implementing). It supports Android (system
  `TextToSpeech` service), iOS (`AVSpeechSynthesizer`), macOS, Windows, and
  web. It does not support Linux.
- Wrap the plugin in a `SpeechEngine` interface so the playback logic is
  testable with a fake engine and a future Linux engine can be added without
  touching UI code.
- The interface covers: init and availability, list voices (id, name, locale,
  quality), set voice, set rate/pitch/volume, speak one utterance and complete
  on finish or error, stop, and audio focus/interruption events.
- Android: keep the audio focus behavior so other audio pauses speech and a
  call pauses speech. iOS: configure a playback audio session and the audio
  background mode in `Info.plist` so speech continues with the screen locked.
- Where a platform lacks voices or background speech, degrade as FR-TTS-07 and
  FR-TTS-25 say.

### 5.2 Playback controller

Add `lib/features/tts/`:

- `speech_engine.dart` — interface, voice model, engine exception, and the
  `flutter_tts` implementation.
- `tts_controller.dart` — a `ChangeNotifier` owned by the active reader. State:
  `idle`, `playing`, `paused`. It holds the current utterance (text, range,
  language), the active format source, a generation counter, the sleep timer,
  and the current error.
- `sentence_splitter.dart` — a small pure-Dart splitter for plain text and
  PDF page text (sentence end punctuation, abbreviations, whitespace collapse,
  and a maximum utterance length). EPUB does not use it.

Playback loop: ask the source for the next utterance, apply rate/pitch/volume,
call `showSpoken` when the format supports it, call `speak`, wait for
completion or stop, then advance. A generation counter drops callbacks from an
old session after stop, voice change, or navigation jump.

Pause calls `stop` and keeps the current utterance. Resume speaks that
utterance again. Changing rate, pitch, or volume applies to the engine before
the next utterance; changing voice stops and restarts the current utterance.

Dispose order: cancel timers, stop engine, dispose source, remove listeners.
Handle `BookClosedException` from Galley as a normal stop.

### 5.3 EPUB source

Galley already provides the pieces:

- `GalleyController.sentencesFrom(position, options: SpeechOptions(...))`
  returns a `SentenceReader`. Start from the reader's resume/current position.
- `SentenceReader.next()` returns a `Sentence` with `text`, `language`,
  `start`, `end`, and `positionAt(offset)`.
- `GalleyController.showSpoken(start, end, follow: followSpeech)` paints the
  spoken range and turns or scrolls the page. It emits
  `InteractionKind.speech` and `PageChangeOrigin.speech`, which the existing
  event and stats plumbing already handle.
- Call `showSpoken` before speaking each sentence, and again on pause/stop to
  clear or hold the highlight as appropriate (`clearSpoken` on stop).
- Dispose the `SentenceReader` on stop and reader close. Start a new reader at
  the new visible position after manual navigation, using the position from
  `ReaderState` (`resumePosition`).
- Word-level highlight is a later option: use engine progress offsets and
  `Sentence.positionAt(offset)` to extend the highlight range. The base
  behavior highlights the whole sentence.

### 5.4 PDF source

- Use pdfrx `PdfPage.loadText()` on demand for the current page and following
  pages. Do not preload the whole document.
- Collapse whitespace, split with the shared splitter, and skip pages whose
  text is null or empty. If several pages in a row are empty, show one
  notice and keep scanning for speakable text; stop at the last page.
- The source's position is the 1-based PDF page number. Speech progress turns
  pages through the existing page controller and saves the position through
  the existing reader callbacks.
- Highlight is best effort (`Should`): pdfrx text rects can drive an overlay
  or selection; if not reliable, the highlight stays off for PDF and following
  still works.
- Password-protected or failed documents keep their existing error handling.

### 5.5 Plain text and Markdown source

- Read the loaded document text in the text reader, split with the shared
  splitter, and track character offsets.
- Map the current scroll position to the first visible text offset to choose
  the starting utterance; save progress through the existing text reader
  callbacks.
- Following scrolls the text view to the current sentence. Highlight is
  `Should`, using a text span or overlay; follow alone is `Must`.

### 5.6 UI

- `lib/features/reader/reader_tts_bar.dart`: `ReaderTtsBar` (mini player) and
  `showTtsSheet`. Both use reader theme colors like `ReaderBottomBar` and
  `ReaderStatusBar`, and add with safe-area handling.
- Reserve space above the status bar while the mini player is visible, using
  the same pattern as the status bar height.
- Add the Listen action to `ReaderBottomBar` for EPUB, PDF (when text exists),
  and text readers. Hide the bottom bar's Listen action while a session is
  active because the mini player takes its place.
- `AppSettingsController`: add `TtsSettings`, `tts` getter, `setTtsSettings`,
  `resetTts`, loading from `reader.tts`, reset on new library, and backup
  snapshot round trip.
- Add strings to `lib/l10n/strings.dart` and icons to `lib/core/app_icons.dart`
  (headphones, play, pause, stop, skip back/forward, timer, volume, voice).
- The app Settings screen gets a Speech section that opens the same controls.
- Screen readers: give every icon button a tooltip and semantic label, and
  expose slider values.

### 5.7 Stats, lifecycle, and focus

- `FR-STA-14` stays the rule: existing lifecycle handling pauses the reading
  tracker in the background, and speech does not change that. Foreground
  speech time counts through `InteractionKind.speech` and page changes.
- Keep-awake behavior stays as configured; TTS does not force the screen on.
- App lifecycle: on mobile, backgrounding and screen lock do not stop speech.
  On desktop, closing the window or losing focus does not stop speech unless
  the reader is disposed; leaving the reader always stops speech.
- Audio interruptions pause speech. Resume is user initiated.

### 5.8 Tests and verification

- Unit tests for `TtsSettings` parsing, clamping, persistence, reset, and
  backup round trip.
- Unit tests for the sentence splitter (punctuation, abbreviations, quotes,
  long text, empty text).
- Unit tests for `TtsController` with a fake engine: play through utterances,
  pause/resume repeats the current sentence, stop releases resources, voice
  change restarts, rate/volume apply, end of book, empty pages skipped,
  engine error and retry, sleep timer, and stale callbacks after stop.
- Widget tests for `ReaderTtsBar` and the Speech sheet: controls, disabled
  state, labels, and settings changes.
- App launch, voice quality, screen-lock behavior, and platform audio focus
  remain manual checks on real devices, as project rules say.

## 6. Error and edge cases

| Case | Behavior |
|------|----------|
| No speech engine or no voices | Listen disabled with an explanation and OS settings hint |
| Book language has no installed voice | Use device default; show a one-time note |
| Saved voice no longer installed | Fall back to a compatible voice and notify once |
| Engine fails while speaking | Stop, keep position, show message with Retry |
| PDF page has no text layer | Skip the page, show a notice, continue to next speakable page |
| Whole document has no speakable text | Listen disabled with "No text to read aloud" |
| End of book | Stop, message, return to idle |
| Reader closed or book deleted | Stop immediately and release engine |
| Book closed by another action | Treat `BookClosedException` as stop |
| Device rotates or font changes during speech | Reading position stays; speech continues on the mapped sentence; highlight re-resolves |
| Phone call or other audio | Pause; reader resumes manually |
| Sleep timer ends | Pause and keep mini player visible |
| Linux desktop | Listen disabled with platform explanation |

## 7. Phases and open questions

**Suggested phases**

1. **Foundations and EPUB** — engine wrapper, settings and persistence,
   controller, sentence splitter, EPUB source with highlight and follow, mini
   player and speech sheet, error states, tests.
2. **Other formats** — plain text/Markdown source, PDF text-layer source,
   follow and best-effort highlight, empty-page handling.
3. **Comfort** — sleep timer, media notification controls, word-level
   highlight, per-voice preview samples, and a Linux engine if one is chosen.

**Open questions**

| ID | Question | Why it matters | Lean |
|----|----------|----------------|------|
| OQ-TTS-1 | Should media notification controls ship in phase 1 or later? | Lock-screen playback is expected on phones, but media controls need a media session plugin and extra platform setup | Background speech in phase 1, controls in phase 3 |
| OQ-TTS-2 | Is PDF sentence highlight required for v1 of the feature? | pdfrx exposes text rects, but mapping spoken sentences to reliable overlays needs testing | Best effort, not a gate |
| OQ-TTS-3 | Is word-level highlight worth it? | It needs engine progress callbacks that differ by platform and engine | Later; whole-sentence highlight first |
| OQ-TTS-4 | Should speed remember per book or stay global? | Readers may listen faster to fiction than to papers; global is simpler, per-book doubles the UI | Global first, per-book only if asked |
| OQ-TTS-5 | What should "previous sentence" do after a resume? | Restarting the current sentence is simple; skipping to the previous one while playing needs queue history | Keep one previous sentence in memory |
| OQ-TTS-6 | Does Linux need TTS in the first release of the feature? | `flutter_tts` has no Linux support; a local engine would need another plugin or `speech-dispatcher` calls | Excluded until an engine is chosen |
