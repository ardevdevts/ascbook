# 02 — Personas and journeys

Four personas carry the requirements. They are not market segments; they are
pressure tests. If a feature works for all four, it works.

## Persona A — Mira, the commuter

**Context.** 29, reads 20–40 minutes a day in fragments: a queue, a bus seat,
five minutes before sleep. Phone only. Often one-handed, often in poor light,
sometimes on a crowded train where a stray tap costs her her place.

**Goals.** Open the app and be back in her book in one tap. Read comfortably at
arm's length in dim light. Never lose her place. Finish more books this year
than last.

**Frustrations.** Apps that greet her with a home screen of recommendations.
Readers where changing the font size takes four menus. Losing her position
after the app is killed in the background.

**What v1 must nail.** Resume in one action; thumb-reachable controls; large
tap targets; dark theme that is actually dark; brightness dimming below system
minimum; position that survives being killed.

## Persona B — Daniel, the researcher

**Context.** 34, PhD student. Reads 3–5 PDFs a week on a Windows laptop, often
two side by side, plus one EPUB per month for pleasure. Works in a library with
no reliable Wi-Fi.

**Goals.** Jump to a section by outline, not by scrubbing. Search inside a
300-page PDF and land on the hit. Keep a bookmark per chapter he is citing.
Trust that the author, year, and title in his library are right.

**Frustrations.** PDF viewers that render at low resolution when zoomed. Tools
that lose zoom and position when the window resizes. Metadata that says
"Microsoft Word - draft_final_v3.docx" for the author.

**What v1 must nail.** Sharp rendering at any zoom; outline and page jump;
in-book search; bookmarks that can be named; keyboard navigation; exact
position restore including zoom; metadata editing that sticks.

## Persona C — Priya, the series reader

**Context.** 41, reads 60–90 books a year, mostly series fiction on a tablet.
Tracks her reading in a spreadsheet today. Cares about pace, streaks, and how
long until the next book is done.

**Goals.** See series order at a glance. Know her pace and estimated finish
time. Keep a streak. Look back at a year of reading and see it.

**Frustrations.** Stats that count time when the tablet was asleep. "Pages" that
change when she changes the font. Streaks broken by a timezone or midnight
rounding bug. Series books scattered because the series name was never parsed.

**What v1 must nail.** Series grouping and ordering; per-book pace and time
left; honest session tracking with idle exclusion; streak rules she can
understand; per-author and per-series totals.

## Persona D — Sam, the low-vision reader

**Context.** 58, low vision, reads on a large tablet and a desktop with a
screen reader. Uses 200% OS scaling and a high-contrast theme.

**Goals.** Read long-form text at a size that works without losing their place
when the layout changes. Navigate the whole app by keyboard or screen reader.
Not be blinded by a white page at night.

**Frustrations.** Readers that ignore OS text scaling. Custom color pickers
that let you choose unreadable combinations without warning. Icon-only buttons
with no labels. EPUBs that advertise accessibility features that the reader
ignores.

**What v1 must nail.** Respect OS font scaling; keyboard-complete navigation;
labeled controls; contrast-checked themes; accessible reading position that
holds when the layout reflows; EPUB accessibility metadata shown on the book
page.

---

## Journeys

Each journey is a path we test end to end. The checkpoints are pass/fail; if a
checkpoint fails, the journey fails, regardless of how many requirements pass in
isolation.

### J1 — First run to first page (Mira, phone)

1. Installs and opens the app. Sees a library that explains itself, not a
   marketing screen.
2. Taps **Add books**, picks three files: two EPUBs, one PDF.
3. Sees import progress, then three books with covers, titles, and authors.
   One EPUB has no cover and shows a clean placeholder.
4. Taps a book. It opens at the first page in under two seconds.
5. Reads. Chrome fades out. A tap at the right edge turns the page; a tap in the
   middle brings the controls back.
6. Closes the app from the task switcher, reopens it. The book is on the home
   row at the exact page, with a progress bar.

**Checkpoints:** no account prompt; no empty-library dead end; three books
imported with zero manual metadata work; position restored exactly after a
process kill.

### J2 — The commute resume (Mira)

1. 07:40, on the bus. Opens the app; the book she read last night is the first
   item.
2. One tap: back on the page she left. The theme is the dark one she chose last
   week, at the font size she set once.
3. The train is crowded; she reads one-handed with her thumb. A swipe turns the
   page. A long-press does nothing destructive.
4. She drags brightness down. The page dims; the UI does not go grey.
5. At her stop she locks the phone without closing the app.

**Checkpoints:** one action to resume; no settings re-entry; brightness applies
to the page, not just the chrome; no session time counted while the phone is
locked.

### J3 — Study session (Daniel, desktop)

1. Opens a 420-page PDF from the library. It renders at native sharpness.
2. Opens the outline, jumps to chapter 7. The position indicator reads page 213.
3. Zooms to 180% with `Ctrl` + scroll; pans with the trackpad; page turns do not
   fire while panning.
4. `Ctrl+F`, searches "monetary policy", sees eight hits with page numbers and
   snippets, jumps to the fourth.
5. Adds a bookmark named "Ch. 7 — policy rules". Switches to his notes window;
   the reader stays put. Comes back an hour later.
6. Closes the book, reopens it the next morning: page 213, 180%, same scroll
   offset, bookmark present.

**Checkpoints:** outline jump is accurate; search hits land on the right page
with the term visible; bookmark is nameable and persists; zoom and offset
survive close/reopen; no time counted while the app sat in the background.

### J4 — Finishing a book (Priya, tablet)

1. Opens the third book in a series; the series name and index are correct
   without editing.
2. The progress bar shows 78% and "1 h 10 min left", and the estimate moves
   sensibly as she reads faster or slower.
3. Reaches the last page. The book is marked finished with the finish date; a
   small confirmation offers "Undo".
4. Opens **Stats**. Sees this week's time, today's goal ring, the current
   streak, and this book's total time and pace.
5. Filters stats by the series and sees all three books' combined time.
6. Adds the fourth book to the "Series TBR" collection.

**Checkpoints:** auto-finish fires exactly once; finish date is today in her
timezone; time-left estimate is within a sane band; stats match what she just
did; series grouping works from file metadata.

### J5 — Accessibility setup (Sam)

1. Launches with OS scaling at 200%. Nothing clips; nothing is cut off; no
   horizontal scrolling in the library.
2. Tabs through the library to a book, opens it with `Enter`. Focus is visible
   at every step.
3. Opens reading settings with the keyboard, sets font size and a high-contrast
   theme. A custom color combination with poor contrast shows a warning with a
   suggested fix.
4. Turns on the screen reader. Page content is read as text, in order; controls
   announce their names and states.
5. Resizes the window from full screen to a narrow column. The text reflows and
   the position stays on the same sentence.

**Checkpoints:** no clipped UI at 200%; keyboard-only completion of the whole
journey; contrast warning works; screen reader announces reading position;
reflow preserves position.

### J6 — Library maintenance (Daniel, desktop)

1. Imports a folder of 40 mixed PDFs and EPUBs; 3 are duplicates of existing
   books; 1 is password-protected; 1 is a DRM-protected EPUB.
2. Sees a summary: 36 imported, 3 duplicates (skipped), 1 needs a password,
   1 unsupported with the reason "DRM-protected".
3. Fixes the author on four PDFs whose metadata was junk, adds tags, and puts
   them in a "To cite" collection.
4. Sorts by "recently added", filters to "unread", and starts reading.
5. Restores from a backup on a second machine and sees the same library,
   metadata, positions, and stats.

**Checkpoints:** duplicates detected by content, not name; failures explained
per file and non-blocking; edited metadata persists and is marked as
reader-supplied; backup round-trips without loss.
