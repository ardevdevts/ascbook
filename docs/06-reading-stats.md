# 06 — Reading statistics

The promise of this product is that the numbers mean something. That requires
rules that are written down, applied consistently, and visible to the reader
when they matter. This document is the single source of truth for every
statistic in the app. If a screen disagrees with this document, the screen is
wrong.

Three commitments:

1. **Time is measured, not assumed.** A minute counts when a person is in the
   book, in the foreground, interacting or reading. It does not count when the
   app is behind another window, when the screen is off, or when the device sat
   idle for ten minutes.
2. **Progress never punishes re-reading.** Flipping back a chapter does not
   reduce progress, because progress is based on the furthest point reached.
3. **Every number can explain itself.** Each stat drills down to the sessions
   that produced it, and every estimate states its basis.

## Definitions

| Term | Definition |
|------|------------|
| **Session** | A contiguous period of reading, from entering the reader to leaving it, interrupted only by gaps shorter than the idle threshold |
| **Active reading time** | Foreground time inside a session, with idle gaps excluded. The unit of every time stat |
| **Idle threshold** | 180 seconds. A gap longer than this is excluded and ends the session |
| **Minimum session** | 30 seconds of active time. Shorter sessions are discarded |
| **Reading day** | A local calendar day with at least 60 seconds of active reading time |
| **Progress** | Percentage through the current read-through, from the furthest position |
| **Furthest position** | The furthest point reached in the current read-through. Never decreases except on an explicit reset |
| **Read-through** | One pass through a book. Finishing and starting again begins a new read-through |
| **Reference page** | A layout-independent page for EPUB: 300 words. Used only for display and cross-book comparison, never as a physical page |
| **Pace** | Reading speed for a format: words per hour for EPUB, pages per hour for PDF |
| **Jump** | A navigation action that skips content: TOC, slider, page-number entry, search hit, bookmark, footnote return |
| **Goal day** | A local day whose active reading time meets or exceeds the goal that was active that day |

## Sessions

### Lifecycle

1. A session starts when a book becomes visible in the foreground reader.
2. Every interaction that indicates reading resets the idle timer: page turn,
   scroll, tap, selection, bookmark, search, settings change.
3. A gap of 180 seconds or less counts in full. A gap longer than 180 seconds
   is excluded entirely, and the session ends; resuming starts a new session.
4. The session ends when the reader closes, the app backgrounds, the screen
   locks or sleeps, another window takes focus, or the idle threshold passes.
5. A session with less than 30 seconds of active time is discarded. Its
   progress and position are still saved; it simply does not appear in stats.

### What counts and what does not

| Situation | Counted? |
|-----------|----------|
| Reader visible and foreground | Yes |
| App backgrounded, screen locked, device asleep | No, immediately |
| Another window focused on desktop | No |
| Two books open side by side | Only the focused book counts; focus changes split sessions |
| Gap under 180 s (a page read slowly, a pause to think) | Yes, in full |
| Gap over 180 s (a phone call, lunch) | No, excluded; the session splits |
| Book open, device idle, screen on, nobody reading | Only up to the threshold, then no |
| Reading the same page for four minutes without interaction | The first 180 s count; the rest is excluded (known limitation, see OQ-1) |
| Re-reading a chapter | Yes, time counts; progress does not change |

### Recorded fields

Each session stores: book, start and end (UTC plus the local date at the time),
active duration, start position, end position, furthest position, pages read,
words read, jumps, device, and how it ended (closed, backgrounded, screen off,
idle, app exit, crash recovery).

### Crash and clock safety

- Sessions checkpoint every 30 seconds and on every page turn, so a crash loses
  at most 30 seconds.
- Durations use a monotonic clock. Wall-clock time is used only for labeling.
- A session with a negative or impossible duration is discarded, not repaired.
- Clock changes, manual time changes, and daylight-saving shifts never create
  or destroy reading days: days are derived from the local date at each event.

## Progress

### Computation

| Format | Progress | Notes |
|--------|----------|-------|
| EPUB | Word offset ÷ total words × 100 | Layout-independent; survives font and window changes |
| PDF | (Page − 1) ÷ (Pages − 1) × 100 | Page 1 is 0%, the last page is 100% |

A single-page document has no range to divide, so it stays at 0% until its end
is reached and is then 100%.

- Progress uses the furthest position in the current read-through.
- Moving backwards changes the current position, not progress.
- Opening a book for the first time and reading the first page shows 0%; that is
  correct, and the UI presents it as "started", not as no data.

### Pages and words read

- EPUB: words read = furthest word offset advance; pages read = words ÷ 300.
- PDF: pages read = furthest page advance.
- **Jumps are excluded.** Content skipped by a jump is not counted as read, and
  does not inflate pace. The jump is recorded so a reader who searches and jumps
  around does not look like a speed reader.
- Backtracking and re-reading add time, never progress.

### Finishing

A book is finished when any of these is true:

1. The reader advances sequentially to at least 98% and then to the end.
2. The reader reaches the last page by normal navigation.
3. The reader marks it finished manually.

A jump to the end never auto-finishes. It offers "Mark as finished?" instead.

- Finishing records the finish date in the reader's local calendar.
- Auto-finish fires once per read-through and is undoable from the confirmation.
- Changing status to finished manually is always allowed and never double-counts.
- Starting a new read-through resets progress to 0% and keeps the previous
  finish in history (`finish_count` increments only on the next finish).
- A book marked abandoned stays out of "books finished" but its time still
  counts toward time totals and breakdowns.

## Goals

- A goal is either minutes per day or pages per day. Default: 20 minutes.
- The goal applies from the moment it is set. Each reading day stores the goal
  that was active that day, so changing the goal never rewrites history.
- Goal progress for today updates live while reading.
- A day is a goal day when active time (or pages read) meets that day's goal.
- Pages-based goals use pages read, not reference pages, and do not count
  jumped-over content.

## Streaks

- A day counts when active reading time is at least 60 seconds. The goal is not
  required for a streak; the rule is stated in the interface.
- Current streak: consecutive reading days ending today, or ending yesterday if
  today has no reading yet. It breaks when a full day passes with no reading.
- Longest streak: the longest run ever recorded.
- Days are local calendar days. Timezone travel does not fabricate or destroy
  days; each day is evaluated with the local date of its sessions.
- A session that crosses midnight is split at local midnight for daily totals,
  apportioned by duration. The whole session still belongs to one book and one
  pace calculation.

## Pace and time left

### Measured pace

- Window: the last 30 days of sessions for the book, ignoring sessions shorter
  than 2 minutes and sessions with no positive progress delta.
- EPUB: words read ÷ hours, weighted by session duration.
- PDF: pages read ÷ hours.
- Jumps and skipped content are excluded from both numerator and denominator.
- A book with too little data falls back to the format default, and the
  interface says so.

| Format | Fallback pace | Basis |
|--------|---------------|-------|
| EPUB | 250 words per minute (15,000 words/hour) | Common adult reading speed |
| PDF | 40 pages per hour | About 90 seconds per page, including figures and notes |

### Time left

```
EPUB: remaining_words ÷ measured_words_per_hour
PDF:  remaining_pages ÷ measured_pages_per_hour
```

- `remaining = total × (1 − progress ÷ 100)`, using word count for EPUB and
  page count for PDF.
- Recalculated at session end, on open, and when progress changes.
- Display rules: under one minute, "less than a minute"; under an hour, rounded
  to 5 minutes; otherwise rounded to 10 minutes. Never negative, never beyond
  999 hours.
- When total words or pages are unknown, time left is hidden rather than guessed.

### Calibration

No manual calibration in v1. Pace is learned from real sessions, per book and
per format, and improves with use. A reader who reads a 900-page PDF slowly will
see a longer estimate than one who skims it, which is the point.

## Aggregation

| Period | Boundary |
|--------|----------|
| Today | Local midnight to now |
| This week | Start of the local week to now; the first day follows the locale |
| This month | First of the local month to now |
| This year | 1 January local to now |
| All time | First recorded session to now |

Dashboard metrics, all computed from session records:

| Metric | Definition |
|--------|------------|
| Time | Sum of active reading time |
| Sessions | Count of recorded sessions |
| Average session | Time ÷ sessions; empty when there are none |
| Pages / words read | Sum of per-session values, jumps excluded |
| Books finished | Distinct books with a finish event in the period |
| Best day | Maximum daily active time in the period |
| Goal days | Days meeting that day's goal |
| Streak | Current and longest, as defined above |

Breakdowns — by author, series, tag, collection, format — use the same session
data grouped by current metadata. Renaming an author regroups their history
immediately; no stat stores a copy of a name.

## Screens

| Screen | Content |
|--------|---------|
| Library home | Today's goal ring, current streak, continue reading |
| Stats · Overview | Period selector; time, sessions, pages or words, books finished, average session, best day, goal days |
| Stats · Activity | Calendar heatmap, day detail with sessions |
| Stats · Library | Breakdown by author, series, tag, collection, format |
| Book detail | Total time, sessions, pace, start and finish dates, progress over time, time left |
| Reader | Optional time left and session time; never a dashboard |
| Session list | Per book and per day, with delete and date correction |

## Corrections

- Deleting a session removes its time, pages, and words from every total,
  streak, and goal calculation.
- Editing a book's start or finish date moves the book into the correct period.
- Corrections are immediate and require no restart.
- Corrections are not silently re-derived: if a reader deletes a session, a
  later re-scan of history must not recreate it.

## Export

- **CSV**: one row per session and one row per day, with book title, author,
  format, and identifiers, so the data reads outside the app.
- **JSON**: the full structure, including book metadata needed to interpret the
  numbers.
- Export works offline and reports where the file was saved.
- Export is the only path by which reading data leaves the device.

## Edge cases

| Case | Rule |
|------|------|
| Reader opens a book and leaves after 10 seconds | Discarded; progress still saved |
| Reader falls asleep with the screen on | Counting stops at the idle threshold; the session ends |
| Reader reads across midnight | Split at midnight for daily totals, one session for the book |
| Reader travels across timezones | Each day uses the local date at the time of reading |
| Device clock moves backwards | Affected sessions are discarded, not repaired |
| App crashes mid-session | Recovered up to the last 30-second checkpoint |
| Two books side by side | Only the focused book accrues time |
| Reader jumps to 90% via the slider | No pages read, no pace change, no auto-finish |
| Reader re-reads a finished book | New read-through, progress resets, time counts, finish count waits |
| Book replaced with a new file | Stats and position carry over |
| Book deleted with "keep stats" | Stats record retained; re-import reattaches it |
| Stats exported, then app reinstalled | Nothing is restored automatically; restore comes from backup |

## Worked example

Priya reads for 25 minutes with a 5-minute phone call in the middle.

- Session A: 10 minutes, 14 pages, no jumps.
- Gap: 5 minutes, longer than the idle threshold, excluded.
- Session B: 10 minutes, 12 pages, one TOC jump forward (4 pages skipped).
- Recorded: two sessions, 20 minutes, 26 pages read (the 4 skipped pages are
  not counted).
- Her day total is 20 minutes. If her goal is 20 minutes, the day is a goal day.
- Her streak advances if the day total is at least 60 seconds.

## Verification scenarios

1. **Backgrounding.** Read for 3 minutes, background the app for 10 minutes,
   return and read for 2 minutes. Expected: two sessions, 5 minutes total.
2. **Idle.** Open a book, turn one page, leave the device untouched for 10
   minutes with the screen on. Expected: one session of at most 3 minutes, no
   second session until interaction.
3. **Jump.** Jump from page 10 to page 200 in a PDF, read for 5 minutes, close.
   Expected: progress reflects page 200 onward; pages read excludes 190; no
   auto-finish.
4. **Finish.** Read sequentially to the last page. Expected: finished once, with
   today's date; undo restores "reading" and the previous progress.
5. **Midnight.** Read from 23:50 to 00:10. Expected: 10 minutes on each day, one
   session, the streak counts both days if each side meets the rule.
6. **Font change.** Read to 40%, change the font size, read on. Expected: no
   progress jump, no extra pages read, pace unaffected.
7. **Replacement.** Replace a file with a corrected edition. Expected: position
   and stats intact, cover and metadata refreshed, locked fields preserved.
