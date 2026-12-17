# 04 — User stories

Stories are grouped by epic and written from the reader's side. Each one names
the requirements it covers; the acceptance criteria are what "done" means.
Priorities follow [the conventions](README.md). Quantitative rules — session
length, streaks, pace — are defined in [06](06-reading-stats.md) and not
restated here.

Personas: **Mira** the commuter, **Daniel** the researcher, **Priya** the series
reader, **Sam** the low-vision reader ([02](02-personas-and-journeys.md)).

---

## Epic 1 — Getting books in

### US-IMP-01 · Import a batch of books
*As Mira, I want to add several books at once, so that setting up my library is one action.*

**Covers:** FR-IMP-01 · FR-IMP-06 · FR-IMP-09 · **Priority:** Must

- Multi-select of 20 mixed PDF/EPUB files imports every supported file; each file gets its own result line.
- Overall progress and the current file are visible; the library stays usable throughout.
- One failed file does not stop the batch; it appears in the summary with a reason.

### US-IMP-02 · Import from wherever the file is
*As Daniel, I want to drag files onto the window or open them from my file manager, so that I do not hunt for an import button.*

**Covers:** FR-IMP-02 · FR-IMP-03 · **Priority:** Must

- Dropping files anywhere on the library window imports them, with a visible drop target while dragging.
- "Open with" AscBook from the OS imports and opens the book; the mobile share sheet does the same.
- Choosing a folder shows how many supported files were found, then imports them recursively after confirmation.

### US-IMP-03 · Duplicate safety
*As Priya, I want to be told when a book is already in my library, so that I do not end up with three copies and split stats.*

**Covers:** FR-IMP-05 · **Priority:** Must

- Given *Dune.epub* is in my library
- When I import a file with identical content under a different name
- Then I see a duplicate notice naming the existing book
- And I can Skip, Replace, or Keep both
- And no second copy is created unless I choose Keep both
- Replacing keeps the existing position and stats and updates the file.
- Keeping both creates a separate book with its own position and stats.

### US-IMP-04 · Files that will not open
*As any reader, I want a clear reason when a file cannot be opened, so that I know whether to fix the file or move on.*

**Covers:** FR-IMP-07 · FR-IMP-08 · **Priority:** Must

- A DRM-protected EPUB is rejected with a plain explanation that the seller locked it; no bypass is attempted.
- A password-protected PDF prompts for the password, retries on error, and imports on success; the password is not stored.
- Corrupt or truncated files are rejected by name with a reason, and the rest of the batch continues.
- No rejected file leaves a partial book behind.

### US-IMP-05 · My library owns the file
*As Mira, I want imported books to keep working after I tidy my downloads folder, so that my library does not break.*

**Covers:** FR-IMP-04 · FR-IMP-10 · **Priority:** Must

- Import copies the file into the library location; moving or deleting the original has no effect on reading.
- The book keeps its original file name and import date in its details.
- Library size is visible, and deleting a book offers to remove its file.

### US-IMP-06 · Long imports and watched folders
*As Daniel, I want to cancel a big import and have new files appear automatically, so that a folder drop does not trap me.*

**Covers:** FR-IMP-11 · FR-IMP-12 · **Priority:** Should

- Cancelling stops the batch, removes any partial book, and keeps everything already imported.
- On desktop, a watched folder imports new files, notifies me, and offers undo for the last batch.
- Duplicate detection applies to watched imports.

---

## Epic 2 — The library

### US-LIB-01 · Browse my books
*As Mira, I want to see my books as covers, so that I can find one by sight.*

**Covers:** FR-LIB-01 · FR-LIB-12 · **Priority:** Must

- Grid and list views; the choice survives restarts.
- Covers are sharp at display size, with a clean placeholder when missing.
- An empty library explains the next step and offers it directly.
- Long-press or right-click opens actions without opening the book.

### US-LIB-02 · Find a book
*As Priya, I want to sort, filter, and search, so that a 2,000-book library is not a haystack.*

**Covers:** FR-LIB-02 · FR-LIB-03 · FR-LIB-04 · **Priority:** Must

- Sorting by any listed key; series sorts by index inside the series.
- Status, format, collection, tag, and author filters combine, with one visible "clear all".
- Search matches title, author, series, and tag as I type, with no perceptible lag at 2,000 books.
- A no-results state offers to clear filters and repeats the query.

### US-LIB-03 · Everything about a book in one place
*As Daniel, I want one page per book, so that I can judge it before reading and fix it if needed.*

**Covers:** FR-LIB-05 · **Priority:** Must

- Shows cover, title, authors, series and index, publisher, dates, language, identifiers, tags, collections, description, file details, and accessibility metadata when present.
- Shows status, progress, last read, total time, and pace.
- Offers read/resume, edit metadata, bookmarks, add to collection, and delete.
- Values the app inferred are visually distinct from values I set.

### US-LIB-04 · Collections I define
*As Priya, I want shelves of my own, so that "Series TBR" and "Book club" do not mix.*

**Covers:** FR-LIB-06 (Must) · FR-LIB-07 (Should) · **Priority:** Must / Should

- Create, rename, reorder, and delete collections; deleting a collection never deletes books.
- A book can belong to many collections, editable from the book and in bulk.
- Smart collections update automatically and show their rule in plain language.
- Collection counts are accurate.

### US-LIB-05 · Status that matches reality
*As any reader, I want to mark a book unread, reading, finished, or abandoned, so that my library and stats stay honest.*

**Covers:** FR-LIB-08 · **Priority:** Must

- Status is settable from detail, the library menu, and bulk actions.
- Start and finish dates are set automatically on status change and remain editable.
- Marking an already-finished book finished again does not double-count.
- Abandoned books stay visible and are distinguishable in stats.

### US-LIB-06 · Remove a book
*As Daniel, I want to delete a book and decide what happens to its file and stats, so that cleanup does not cost me history.*

**Covers:** FR-LIB-09 · **Priority:** Must

- Confirmation names the book and states exactly what will be removed.
- I choose whether to keep or delete the file, and whether to keep or discard stats.
- Deletion is immediate but undoable for a short window.
- The book disappears from search, collections, and continue reading.

### US-LIB-07 · Continue reading
*As Mira, I want my current books on the home screen, so that resuming is one tap.*

**Covers:** FR-LIB-10 · **Priority:** Must

- Up to eight in-progress books, most recent first, with cover, title, progress, and time left.
- One tap opens at the exact position.
- Finished and abandoned books leave the row.
- The row is hidden when empty rather than shown as an empty shell.

### US-LIB-08 · Bulk actions
*As Daniel, I want to act on many books at once, so that tagging 40 PDFs is not 40 dialogs.*

**Covers:** FR-LIB-11 · **Priority:** Should

- Select mode with range selection, select all, and a visible count.
- Add to collection, set status, add or remove a tag, delete.
- Results are summarized and destructive actions are undoable.

### US-LIB-09 · Series and progress at a glance
*As Priya, I want series grouped and progress visible, so that I know what is next.*

**Covers:** FR-LIB-13 · FR-LIB-14 · **Priority:** Should

- Series view groups by series in index order, shows gaps such as a missing index 3, and marks unread entries.
- Books without a series appear under "No series".
- Grid and list show a progress bar and time left for in-progress books.
- Series name and index can be corrected from the series view.

---

## Epic 3 — Reading EPUB

### US-EPUB-01 · Read a reflowable book
*As Mira, I want the text to fit my screen, so that I read instead of pinch-zooming.*

**Covers:** FR-EPUB-01 · FR-EPUB-02 · **Priority:** Must

- EPUB 2 and EPUB 3 books open in correct reading order, including cover and title pages.
- Paginated and scrolling modes both work, and the choice is remembered per book.
- Text reflows on window resize, orientation change, and font change without a reload.

### US-EPUB-02 · The publisher's design or mine
*As Sam, I want the book's own design when it is good and mine when it is not, so that I am not stuck with 9 pt grey text.*

**Covers:** FR-EPUB-03 · FR-EPUB-14 · **Priority:** Must

- Publisher styling is on by default: headings, emphasis, lists, basic tables, images, embedded fonts.
- One toggle switches to reader styling, where my typography applies and embedded fonts are ignored.
- The choice is per book and remembered.
- Switching preserves the reading position.

### US-EPUB-03 · Table of contents and chapter progress
*As Daniel, I want to jump to a chapter and see where I am, so that I can navigate a 40-chapter book.*

**Covers:** FR-EPUB-04 · FR-EPUB-12 · **Priority:** Must

- Nested TOC with indentation and the current chapter highlighted.
- Jumping lands at the chapter start.
- The reader shows the chapter title when available, chapter progress, and book percentage.
- A book without a TOC falls back to a flat chapter list, or hides the panel with an explanation.

### US-EPUB-04 · Footnotes and links
*As Daniel, I want to read a footnote without losing my place, so that I can follow an argument and come back.*

**Covers:** FR-EPUB-05 · **Priority:** Must

- Footnote links open in an overlay with the note and a close action; closing returns to the exact source.
- Back returns to the previous location after a jump.
- External links ask for confirmation and open in the system browser.
- Broken internal links show a non-blocking message.

### US-EPUB-05 · Images and figures
*As any reader, I want figures to fit and stay with their captions.*

**Covers:** FR-EPUB-06 · **Priority:** Must

- Images scale to the text column, keep their aspect ratio, and never overflow horizontally.
- SVG renders.
- Captions stay attached to their figure.
- Images never force a horizontal scrollbar at any font size.

### US-EPUB-06 · My place survives changes
*As Sam, I want my place to survive font and window changes, so that resizing does not lose my sentence.*

**Covers:** FR-EPUB-07 · **Priority:** Must

- Given I am at 60% with a 16 pt font
- When I change to 28 pt and resize the window
- Then the same sentence is at the top of the page
- And the percentage is unchanged
- Position also survives theme changes, orientation, mode switches, and restarts.
- A bookmark made before a layout change lands on the same text afterwards.

### US-EPUB-07 · Search and copy
*As Daniel, I want to search inside a book and copy a passage.*

**Covers:** FR-EPUB-08 · FR-EPUB-09 · **Priority:** Should

- Search covers all chapters and lists hits with chapter, snippet, and count; selecting a hit jumps to it and highlights it.
- Search is case- and accent-insensitive by default.
- Selection offers copy with sensible whitespace and line-break handling.
- Search works offline and shows progress on large books.

### US-EPUB-08 · Books that misbehave
*As Mira, I want a clear outcome when a book is broken or locked, instead of a blank page.*

**Covers:** FR-EPUB-10 · FR-EPUB-13 · **Priority:** Must

- A DRM-protected book is rejected with an explanation, never opened to a blank page.
- A malformed book renders what is readable and warns which parts failed, such as a missing stylesheet or image.
- A book that fails completely returns to the library with an error and is marked unreadable.

### US-EPUB-09 · Right-to-left books
*As a reader of Arabic or Hebrew, I want correct direction and page order.*

**Covers:** FR-EPUB-11 · **Priority:** Should

- Page progression and text direction follow the book; next and previous follow reading direction.
- TOC order and chapter order are correct.
- Margins and alignment respect direction.
- Mixed-direction content (Latin names, numbers) renders without scrambling.

---

## Epic 4 — Reading PDF

### US-PDF-01 · Read a PDF as a PDF
*As Daniel, I want pages sharp and my mode remembered.*

**Covers:** FR-PDF-01 · FR-PDF-02 · **Priority:** Must

- Pages render at native resolution at every zoom, including 400%.
- Continuous and paged modes both work and are remembered per book.
- Rotated pages display upright as the document intends.
- Page content is never upscaled from a low-resolution bitmap.

### US-PDF-02 · Zoom and pan
*As Daniel, I want to inspect a figure closely without losing my place.*

**Covers:** FR-PDF-03 · FR-PDF-04 · **Priority:** Must

- Pinch, `Ctrl` + scroll, and on-screen controls; fit-width and fit-page shortcuts; double-tap toggles.
- Panning while zoomed never turns a page or triggers an edge gesture.
- Zoom level persists per book.
- Panning has momentum and stops cleanly at page edges.

### US-PDF-03 · Navigate the document
*As Daniel, I want the outline, page numbers, and thumbnails.*

**Covers:** FR-PDF-05 (Must) · FR-PDF-06 (Should) · FR-PDF-11 (Should) · **Priority:** Must / Should

- The outline panel appears when the document has one, and selecting an entry jumps to its page.
- Go-to-page accepts a number, rejects out-of-range values with a message, and works while zoomed.
- The scrubber shows current and total pages while dragging.
- Thumbnails load progressively and open the page they show.
- Two-page spread on wide screens pairs pages correctly and can be turned off.

### US-PDF-04 · Return to the exact spot
*As Daniel, I want the same page, zoom, and offset when I come back.*

**Covers:** FR-PDF-07 · **Priority:** Must

- Given I am on page 213 at 180% zoom, scrolled to a table
- When I close the book and reopen it the next morning
- Then page 213 is shown at 180% with the same scroll offset
- Position is saved on scroll settle, zoom change, page turn, and backgrounding.
- A crash loses at most one page.
- Resizing the window keeps the same page and zoom anchor.

### US-PDF-05 · Search and copy
*As Daniel, I want to find a phrase and copy a quote.*

**Covers:** FR-PDF-08 · FR-PDF-09 · **Priority:** Should

- Search lists hits with page number and snippet; selecting a hit jumps and highlights it.
- I can step through hits forwards and backwards without reopening the list.
- Selection copies with line breaks joined sensibly.
- A scanned PDF reports "no text layer" instead of pretending there are no matches.

### US-PDF-06 · Big and scanned documents
*As Daniel, I want a 200 MB scan to open without freezing.*

**Covers:** FR-PDF-10 · FR-PDF-12 · **Priority:** Must

- A 300+ page, 200 MB file opens to the first page in under three seconds and stays responsive.
- Pages load progressively; fast scrolling shows placeholders, not blank windows.
- Image-only PDFs render, track progress by page, and support bookmarks and page jump.
- Scrolling a 500-page scan stays within the memory budget in [07](07-non-functional-requirements.md).

---

## Epic 5 — Typography and appearance

### US-TYP-01 · Typeface and size
*As Sam, I want a font and size that work for me, everywhere.*

**Covers:** FR-TYP-01 · FR-TYP-02 · **Priority:** Must

- Bundled serif, sans-serif, and dyslexia-friendly fonts, plus fonts installed on the device.
- Size scale with a live sample; changes apply to the open book immediately.
- The choice becomes the global default for new books.
- The sample in settings matches the page.

### US-TYP-02 · Spacing
*As Sam, I want to tune line and letter spacing, so that text is comfortable rather than cramped.*

**Covers:** FR-TYP-03 · FR-TYP-04 · FR-TYP-05 · **Priority:** Must

- Line height is independent of size; letter and word spacing are adjustable.
- Paragraph spacing and first-line indent toggle independently.
- Extreme values cannot break the layout: no clipping, overlap, or lost text.

### US-TYP-03 · Page shape
*As Mira, I want margins and padding that fit a phone held in one hand.*

**Covers:** FR-TYP-06 · **Priority:** Must

- Left/right margins and top/bottom padding adjust independently.
- Changes apply live and keep the reading position.
- Sensible defaults per form factor on first run.
- Each control resets individually, and all reset together.

### US-TYP-04 · Alignment and hyphenation
*As Priya, I want justified text without rivers.*

**Covers:** FR-TYP-07 · **Priority:** Must

- Left or justified alignment, applied immediately.
- Hyphenation uses the book's language; when the language is unknown it stays off with a one-line explanation.
- Neither setting affects PDF.

### US-TYP-05 · Theme and colors
*As Mira, I want a dark page at night and a warm one in daylight.*

**Covers:** FR-TYP-08 · **Priority:** Must

- Light, Sepia, Dark, and Black themes, each with contrast-checked text and controls.
- Custom background and text colors, with a contrast warning and a one-tap suggested fix.
- Changing theme keeps the position and updates the reader's chrome, not just the text.
- Black is true black for OLED screens.

### US-TYP-06 · Set once, override rarely
*As Priya, I want my settings to follow me between books, with a per-book exception.*

**Covers:** FR-TYP-09 · FR-TYP-10 · **Priority:** Must

- Global defaults apply to every book without an override.
- Changing anything in a book creates an override, marked "Using book settings", with a reset.
- Reset returns to global immediately.
- Every change applies live with no reload and no position loss.
- The settings panel is reachable in two actions from the page.

### US-TYP-07 · PDF appearance
*As Daniel, I want to read a PDF at night without white glare.*

**Covers:** FR-TYP-11 · **Priority:** Should

- Night dimming lowers page brightness without inverting colors into unreadability, and is toggleable.
- Typography controls that do not apply to PDF are disabled with a one-line explanation, not hidden.
- PDF appearance choices follow the same global-default and per-book-override rule.

### US-TYP-08 · My own font, my own chrome
*As Sam, I want to load a font I need and keep the app chrome separate from the page.*

**Covers:** FR-TYP-12 · FR-TYP-13 · **Priority:** Should

- Importing a TTF or OTF makes it selectable immediately, with a note that I am responsible for its license.
- Removing a font falls back to the previous choice without breaking books.
- The app's light, dark, or system theme is independent of the page theme.
- App theme covers library, settings, stats, and dialogs.

### US-TYP-09 · Two columns on a wide screen
*As Daniel, I want two columns on a wide window, so that lines are not 140 characters long.*

**Covers:** FR-TYP-14 · **Priority:** Should

- Two-column mode appears above a width threshold and is remembered.
- Line length stays in a readable range (about 45–75 characters) at any font size.
- Turning pages moves both columns in reading order.
- The option is disabled with an explanation when the window is too narrow.

---

## Epic 6 — Navigation and reading flow

### US-NAV-01 · My place is saved
*As Mira, I want to reopen exactly where I stopped, even after a crash.*

**Covers:** FR-NAV-01 · FR-NAV-02 · **Priority:** Must

- Position saves on page turn, after scrolling settles, on backgrounding, and on close.
- Resume works from the library, the continue row, and a cold launch.
- A crash loses at most one page.
- The last book survives the app being killed.

### US-NAV-02 · Turn pages with whatever I have
*As any reader, I want page turns to work with touch, keyboard, and mouse.*

**Covers:** FR-NAV-03 · **Priority:** Must

- Tap zones, horizontal swipe, arrow keys, `Space`, `Page Up`/`Page Down`, wheel, and trackpad all turn pages.
- Behavior is consistent between EPUB and PDF and between paged and scrolling modes.
- No page turn while selecting text, while an overlay is open, or during a zoom gesture.
- At the end of a book, a forward action offers to mark it finished instead of doing nothing silently.

### US-NAV-03 · Chrome out of the way
*As Mira, I want the UI to disappear and tell me just enough.*

**Covers:** FR-NAV-04 · FR-NAV-05 · **Priority:** Must

- Tap, click, or key toggles the chrome; immersive mode hides system bars on mobile.
- Progress shows percentage always, page number for PDF, and an optional reference page for EPUB.
- Time left is shown when available; each progress element can be turned off.
- Showing or hiding chrome does not reflow the text.

### US-NAV-04 · Bookmarks and jumping
*As Daniel, I want to mark a spot and get back to it.*

**Covers:** FR-NAV-06 · FR-NAV-07 · **Priority:** Must

- Add a bookmark at the current position with an optional name; the default is chapter or page plus date.
- Bookmarks list in reading order; tap to jump, rename, or delete.
- Slider, TOC, and page-number jumps land immediately.
- Bookmarks survive layout changes on EPUB and zoom changes on PDF.

### US-NAV-05 · Reading comfort
*As Mira, I want the screen to stay on, dim, and rotate the way I hold it.*

**Covers:** FR-NAV-08 · FR-NAV-09 · FR-NAV-12 · **Priority:** Must

- Keep-awake is on by default in the reader and toggleable in both reader and settings.
- Dimming lowers page brightness below system minimum, only while reading.
- Orientation follows the device unless locked; locking is available per book and globally.
- Locking orientation does not change the reading position.

### US-NAV-06 · Controls that get out of the way
*As Mira, I want controls to hide on their own and gestures to match my hand.*

**Covers:** FR-NAV-10 · FR-NAV-11 · **Priority:** Should

- Auto-hide delay is configurable, including never; the default is three seconds.
- Tap-zone mapping is customizable with a reset.
- Swipe direction is invertible.
- Gesture changes apply without restarting.

### US-NAV-07 · Desktop windows behave
*As Daniel, I want resizing and monitor changes to be boring.*

**Covers:** FR-NAV-13 · **Priority:** Must

- Resizing keeps the same text position or page and reflows smoothly.
- Moving between monitors with different scaling keeps text physically readable, without double-scaling.
- Maximize, restore, and full screen keep the position.
- Continuous resize does not stutter or flash.

### US-NAV-08 · Two actions to anything
*As any reader, I want settings and navigation without leaving the page.*

**Covers:** FR-NAV-14 · **Priority:** Must

- One control opens a panel with typography, theme, brightness, bookmarks, and chapters.
- Everything in that panel is reachable in one further action.
- Dismissing the panel changes nothing and keeps the position.
- Desktop has a keyboard shortcut for the panel.

---

## Epic 7 — Reading statistics

Definitions for every rule below live in [06](06-reading-stats.md).

### US-STA-01 · Honest sessions
*As Priya, I want time counted only while I actually read.*

**Covers:** FR-STA-01 · FR-STA-03 · FR-STA-14 · **Priority:** Must

- Time counts only while the reader is visible and in the foreground.
- Gaps longer than the idle threshold are excluded and split the session.
- Locking the screen, backgrounding, or sleeping stops counting immediately.
- Sessions shorter than the minimum are not recorded.

### US-STA-02 · Progress that never goes backwards
*As Priya, I want progress to reflect the furthest point I reached.*

**Covers:** FR-STA-02 · **Priority:** Must

- Flipping back a chapter does not reduce the percentage.
- Percentage is computed from the furthest position, not the current one.
- Pages or words read per session derive from furthest-position advance.
- Re-reading a section adds time but no progress.

### US-STA-03 · A dashboard for any period
*As Priya, I want a summary of my reading for today, this week, this month, this year, and all time.*

**Covers:** FR-STA-04 · **Priority:** Must

- Periods: today, week, month, year, all time.
- Metrics: time, books finished, pages or words, sessions, average session, best day.
- Every number drills down to the sessions that produced it.
- An empty period explains what will appear instead of showing zeros as data.

### US-STA-04 · A daily goal
*As Mira, I want a daily goal to aim at.*

**Covers:** FR-STA-05 · **Priority:** Must

- Goal in minutes or pages; default 20 minutes; adjustable.
- Today's progress shows met, remaining, and percentage.
- History shows which days met the goal.
- Changing the goal applies from today forward; past days keep the outcome they had.

### US-STA-05 · A streak I understand
*As Priya, I want a streak with a rule I can read.*

**Covers:** FR-STA-06 · **Priority:** Must

- Current and longest streak, with a one-line rule shown in the interface.
- Days are local calendar days; a day ends at local midnight.
- Today with no reading yet does not break the streak until midnight passes.
- Timezone changes neither fabricate nor destroy days.

### US-STA-06 · My year at a glance
*As Priya, I want a calendar of my reading.*

**Covers:** FR-STA-07 · **Priority:** Must

- Calendar heatmap by day, intensity by time read, with a legend.
- Selecting a day shows that day's sessions and totals.
- Weeks start according to locale.
- Days before installation look different from days with no reading.

### US-STA-07 · A book's own numbers
*As Priya, I want to see a book's time, pace, and finish date.*

**Covers:** FR-STA-08 · **Priority:** Must

- Total time, sessions, start and finish dates, pace, time left, and progress over time.
- Reachable from book detail and from the reader.
- Numbers reconcile with the dashboard for the same period.
- A book never opened shows "not started", not zeros.

### US-STA-08 · What I read, not just how long
*As Priya, I want totals by author, series, tag, collection, and format.*

**Covers:** FR-STA-09 · **Priority:** Must

- Each grouping shows time, books finished, and average pace.
- Grouping uses current metadata, so renaming an author updates the breakdown.
- Groups with a single session are still listed.

### US-STA-09 · A finish estimate that adjusts
*As Priya, I want a time-left estimate that learns my pace.*

**Covers:** FR-STA-10 · **Priority:** Must

- EPUB pace is measured in words per hour, PDF in pages per hour.
- When there is too little data, the fallback is used and stated in the interface.
- Time left updates while reading and never shows negative or absurd values.
- Pace uses recent sessions, not all-time averages.

### US-STA-10 · Stats survive my file mess
*As Daniel, I want stats to stay with a book when I replace a bad file.*

**Covers:** FR-STA-11 · **Priority:** Must

- Replacing a duplicate keeps its position and stats.
- Re-importing identical content does not create a second stats record.
- Moving the library folder keeps stats.
- Deleting a book with "keep stats" preserves the record and reattaches it on re-import.

### US-STA-11 · Corrections
*As Priya, I want to fix a session that was counted wrong.*

**Covers:** FR-STA-12 · **Priority:** Should

- Sessions are listed per book and per day; deleting one asks for confirmation.
- Deleting updates all totals, streaks, and goal history.
- Start and finish dates are editable, and correcting them moves the book into the right period.
- Corrections show immediately without a restart.

### US-STA-12 · Take my stats with me
*As Daniel, I want my stats out of the app.*

**Covers:** FR-STA-13 · **Priority:** Should

- CSV for sessions and daily totals; JSON for the full structure.
- Export includes book identity (title, author, format) so it reads outside the app.
- Export works offline and reports where the file was saved.
- No data beyond library content is included.

---

## Epic 8 — Metadata

The field-level schema and rules are in [05](05-metadata-model.md).

### US-MET-01 · The library reads the book
*As Daniel, I want the library to use the metadata inside the file.*

**Covers:** FR-MET-01 · FR-MET-02 · **Priority:** Must

- EPUB: title, subtitle, creators with roles, language, publisher, dates, identifiers, series, subjects, description, rights.
- PDF: document information and XMP where present, plus page count and page size.
- Multiple values stay multiple (authors, subjects, identifiers) rather than being flattened into one string.
- Unparseable fields stay empty rather than filled with junk.

### US-MET-02 · Sensible fallbacks
*As Mira, I want a book with no metadata to still be usable.*

**Covers:** FR-MET-03 · **Priority:** Must

- Title falls back to the cleaned file name without its extension.
- Missing author shows "Unknown" and is editable.
- Missing language shows "Unspecified".
- Fallbacks are marked as derived, so a later edit or lookup can replace them.

### US-MET-03 · Counts that make stats possible
*As Priya, I want word and page counts.*

**Covers:** FR-MET-04 · **Priority:** Must

- EPUB word count is computed from the text, stored, and shown on the book page.
- PDF page count comes from the document; a publisher-stated print page count is kept separately when present.
- Counts refresh when the file is replaced.
- A book with no text layer reports an unknown word count rather than zero.

### US-MET-04 · Every book has a cover
*As Mira, I want every book to have a cover.*

**Covers:** FR-MET-05 · **Priority:** Must

- EPUB uses its embedded cover; PDF uses its first page unless an embedded cover exists.
- A placeholder is generated from title and author when neither exists.
- Covers regenerate when a file is replaced.
- Covers load without flicker while scrolling.

### US-MET-05 · Fix the metadata
*As Daniel, I want to correct what the file got wrong.*

**Covers:** FR-MET-06 · **Priority:** Must

- Edit title, subtitle, authors and roles, series and index, publisher, date, language, description, and tags.
- Dates accept partial precision, such as a year only, and keep it.
- Invalid values (non-numeric series index, impossible date) are blocked with an inline message.
- Saving updates the library, detail view, series view, and stats groupings immediately.

### US-MET-06 · My edits are safe
*As Daniel, I want my corrections to survive future metadata lookups.*

**Covers:** FR-MET-07 · FR-MET-08 · **Priority:** Must

- Given the publisher was extracted from the file
- When I change it manually
- Then the field is marked as set by me
- And a future automatic update must not overwrite it without asking
- Every field records its source and when it last changed.
- Locked fields can be unlocked individually or in bulk.
- The interface distinguishes inferred values from confirmed ones.

### US-MET-07 · Tags I control
*As Priya, I want to manage my own labels.*

**Covers:** FR-MET-12 · **Priority:** Must

- Create, rename, merge, and delete tags; renaming updates every book.
- Autocomplete while typing, with usage counts.
- Deleting a tag removes it from books but never deletes books.
- Tags drive filters and stats breakdowns.

### US-MET-08 · Metadata health
*As Daniel, I want to know which books have bad data.*

**Covers:** FR-MET-09 · **Priority:** Should

- Book detail lists missing core fields.
- The library shows how many books lack a title, author, cover, or language, with a filter to see them.
- Health is advisory; nothing is blocked.
- Derived values are reported separately from file-supplied ones.

### US-MET-09 · One author, not five spellings
*As Daniel, I want author entries merged and renamed once.*

**Covers:** FR-MET-10 · **Priority:** Should

- Multi-author fields split into separate authors with roles.
- Sort names are generated and editable.
- Duplicate author entries can be merged, updating all their books.
- Renaming an author updates every book and every stats breakdown.

### US-MET-10 · Series detection
*As Priya, I want series recognized without typing.*

**Covers:** FR-MET-11 · **Priority:** Should

- Series name and index from file metadata are used first.
- Title patterns such as "Book 3", "#3", or "Volume 3" produce a suggestion, never a silent change.
- Accepting a suggestion records it as reader-confirmed.
- Dismissing a suggestion stops it returning for that book.

---

## Epic 9 — Settings, data, and privacy

### US-SET-01 · Preferences that persist
*As any reader, I want my settings to survive restarts and backups.*

**Covers:** FR-SET-01 · FR-SET-02 · FR-SET-03 · FR-SET-04 · **Priority:** Must

- Reading defaults apply to new books and to books without overrides.
- App settings cover interface theme, language, library view, default sort, gestures, keep-awake, brightness behavior, and stats goal.
- Everything persists across restarts and is included in backup.
- Each settings section has its own reset to defaults.

### US-DAT-01 · My library on my drive
*As Daniel, I want to choose where my library lives.*

**Covers:** FR-DAT-01 (Must) · FR-DAT-05 (Should) · **Priority:** Must / Should

- Desktop lets me choose the location at first run and change it later; path and used space are shown.
- Changing location offers to move existing books; positions and stats survive the move.
- If the location is unavailable at launch, the app explains and offers to locate it rather than showing an empty library.
- On mobile, library storage is app-managed with size shown.

### US-DAT-02 · Backup and restore
*As Daniel, I want to move my library to another machine.*

**Covers:** FR-DAT-02 · **Priority:** Must

- Backup produces one archive with metadata, positions, bookmarks, stats, settings, and optionally book files.
- Restore offers merge or replace, with a summary before it starts.
- After restore, books open at the same positions and stats match.
- A corrupt or partial archive fails with a clear error and changes nothing.

### US-DAT-03 · Erase everything
*As any reader, I want a clean exit.*

**Covers:** FR-DAT-03 · **Priority:** Must

- "Delete all data" names what will be removed and how many books and sessions are affected.
- After erasing, the app returns to its first-run state.
- Copied book files are removed along with the data.
- Nothing is left behind in caches.

### US-DAT-04 · Offline and private
*As Daniel, I want the app to work in a library basement.*

**Covers:** FR-DAT-04 · **Priority:** Must

- Import, reading, search, metadata, and stats all work with no network.
- Core features make no network requests; a network trace shows none.
- No telemetry by default; any future telemetry is opt-in and explained.
- Export is the only way reading data leaves the device.

---

## Epic 10 — Accessibility

### US-ACC-01 · Read with a screen reader
*As Sam, I want the app read aloud by my screen reader.*

**Covers:** FR-ACC-01 · FR-ACC-08 · **Priority:** Must

- Library items announce title, author, progress, and status.
- Reader controls announce name, role, and state; icon-only buttons have labels.
- EPUB text is exposed in reading order, and jumps announce the new position.
- PDF pages expose text where a text layer exists and say so when it does not.
- Status is never conveyed by color alone.

### US-ACC-02 · Scaling respected
*As Sam, I want OS scaling to work.*

**Covers:** FR-ACC-02 · **Priority:** Must

- At 200% display scaling, no text clips and no control becomes unreachable.
- The reader's default size follows OS font scaling until I set my own.
- Layouts reflow instead of scrolling horizontally.
- Dialogs and panels remain usable at any scale.

### US-ACC-03 · Keyboard complete
*As Sam, I want to do everything without a mouse.*

**Covers:** FR-ACC-03 · **Priority:** Must

- Tab order follows visual order and focus is always visible.
- Library, settings, stats, and reader functions are all reachable.
- Shortcuts exist for page turn, panel, search, and bookmark, and are discoverable.
- Focus is trapped only in modals, which restore focus when closed.

### US-ACC-04 · Contrast and motion
*As Sam, I want readable colors and no motion I did not ask for.*

**Covers:** FR-ACC-04 · FR-ACC-05 · **Priority:** Must

- Built-in themes meet AA contrast for text and controls.
- Custom colors that fail contrast show a warning and a suggested fix; I can still proceed.
- Reduce-motion removes page-turn animations and chrome fades.
- Focus indicators meet contrast requirements.

### US-ACC-05 · A comfortable setup in one action
*As Sam, I want a dyslexia-friendly setup and to know what a book supports.*

**Covers:** FR-ACC-06 · FR-ACC-07 · **Priority:** Should

- One preset sets a dyslexia-friendly font, larger size, increased spacing, left alignment, and a warm background.
- The preset can be adjusted afterwards and reset.
- Book detail shows EPUB accessibility metadata in plain language when present.
- Missing accessibility metadata reads "not provided", not hidden.
