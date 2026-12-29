# 05 — Reading statistics

Statistics are built from reading activity events, not from guessed reading
speed. This document describes exactly what is measured and how each number is
computed.

## What is tracked

The tracker records activity while a reader is open and the app is in the
foreground. Activity is reported on page changes, scrolling, and other reader
interactions.

| Rule | Value |
|------|-------|
| Idle timeout | 180 seconds. A gap longer than this ends the activity run |
| Checkpoint | Accumulated time is flushed every 30 active seconds |
| Minimum recorded slice | 3 seconds; shorter slices are discarded |
| Backgrounded app | No activity is accepted while backgrounded |
| Session identity | A UUID is kept across page changes and checkpoints; it resets on pause, backgrounding, idle timeout, or reader disposal |

Recorded timestamps are wall-clock; durations come from a monotonic stopwatch,
so clock changes do not inflate time.

### Pages

The statistics model counts pages per reading event:

- **PDF** — the real page number.
- **EPUB and text** — synthetic pages from the word count: total pages is
  `ceil(wordCount / 300)` (at least 1), and the current page is
  `1 + round(progress × (total − 1))`.

The 300-words-per-page constant is also used to convert page deltas back into
words for pace. It has no effect on what the reader shows.

## What is stored

Each flushed slice writes or upserts a row in `reading_events`:

| Column | Meaning |
|--------|---------|
| `book_id` | Book |
| `page` | Page at the time |
| `start_time` | Wall-clock start in seconds |
| `duration` | Active seconds in the slice |
| `total_pages` | Page count for the book at that time |
| `session_id` | Tracker session UUID (may be null on legacy/imported events) |

The unique key `(book_id, page, start_time)` means a repeated flush for the same
slice keeps the maximum duration rather than double-counting.

`book_stats` is recomputed per book after each write, but only these columns are
maintained:

- `total_active_seconds`
- `session_count`
- `first_session_at`, `last_session_at`
- `pages_read`

`book_stats.words_read`, `pace_value`, `pace_unit`, `estimated_finish_at`, and
`finish_count` are part of the schema but are never written.

The database also has `sessions`, `session_days`, `reading_days`, and
`read_throughs` tables. They are not written or read; the dashboard derives
sessions from `reading_events` on demand.

## Dashboard

The Statistics tab shows a selected period and computes everything from the
events in that period.

| Period | Boundary |
|--------|----------|
| Today | Local midnight to now |
| Week | Start of the local week (Monday) to now |
| Month | First of the local month to now |
| Year | 1 January local to now |
| All time | First recorded event to now |

Metrics shown:

- Reading time (sum of active seconds)
- Sessions (distinct tracker session ids; events without one are grouped by
  180-second gaps)
- Average session (time ÷ sessions)
- Books finished (books whose status is `finished` with a finish date in the
  period)
- Reading days (days with at least 60 seconds)
- Best day (highest daily total)
- Goal days
- Current streak and longest streak
- Most read: the top five books by time

Every metric is computed from the events inside the selected period. The
Today view shows only single-day metrics and today's goal; multi-day metrics
(reading days, best day, goal days, and streaks) appear for the week, month,
year, and all-time views.

Below the summary, the screen shows breakdowns by author, series, tag,
collection, and format. Each row reports time and finished books, with a pace
figure where one can be estimated. Rows that use the fallback pace are labelled
as estimates. Breakdowns use each book's current metadata, so renaming an
author or series regroups history immediately.

### Calendar

The calendar is hidden on Today. For the other periods it shows only the days
in that period: a one-week grid for This week, a month grid for This month, a
year grid for This year, and a 53-week heatmap for All time. Days are shaded by
active time: 0, under 15 minutes, under 30 minutes, under an hour, and an hour
or more. Tapping a day opens that day's session list with per-book session
entries. Days before the first recorded event are marked "Before tracking".

The day rule is stated in the UI: *"A day counts when you read for at least 1
minute."*

### Book detail

The book detail screen shows total time, sessions, pages read, pace (measured
or fallback), estimated time left while unfinished, and start and finish dates.
Pace is recomputed for the view; it is not read from stored aggregates.

## Goals

The daily goal is **minutes per day only**. The default is 20 minutes and the
setting accepts 5–120 minutes in five-minute steps.

The goal has date-aware history: the goal value is recorded when it is first
set and whenever it changes. A past day is evaluated against the goal that was
active on that day, so raising the goal today does not turn yesterday into a
missed day.

Pages-based goals are not implemented.

## Streaks

- A day qualifies when it has at least 60 seconds of active reading.
- The daily goal is not required for a streak.
- The current streak counts consecutive qualifying days ending today, or
  ending yesterday when today has no reading yet. A full qualifying day that
  passes with no reading breaks it.
- The longest streak is the longest run recorded.

## Pace and time left

### Measured pace

Pace is estimated from the last 30 days of events for the book:

- Slices shorter than 120 seconds are ignored.
- Events on the same page merge into one page visit; visits shorter than
  10 seconds are ignored as fast scrolling or skimming.
- Pages skipped by a jump are not counted as read.
- An estimate requires at least 5 minutes of valid reading time and at least
  3 valid page visits.
- PDF pace is pages per hour.
- EPUB and text pace is words per hour, where each valid page visit is
  converted with 300 words per page.
- Measured pace is clamped to a plausible human range: 3,600–30,000 words per
  hour (60–500 words per minute) or 12–100 pages per hour.
- The estimate is recomputed when a reader opens the book and on book detail.

### Fallbacks

When there is not enough data, the average adult reading speed defaults are
used and the UI marks the value as an estimate:

| Format | Fallback |
|--------|----------|
| EPUB and text | 15,000 words per hour (250 words per minute) |
| PDF | 40 pages per hour |

### Time left

```
remaining = total × (1 − progress)
time left = remaining ÷ pace
```

For EPUB and text, `total` is the word count and the remainder is divided by
words per hour. For PDF, `total` is the page count and the remainder is divided
by pages per hour.

Rounding:

- Under one minute displays as `<1 min`.
- Under an hour rounds to five-minute steps.
- An hour or more rounds to ten-minute steps.
- The result has a five-minute floor and a 999-hour ceiling.

Time left appears in the reader status bar and on book detail. The text reader
does not show it. Open readers refresh the measured pace every 30 seconds and
on resume, so the estimate follows the user's reading speed while a book is
open.

## Backup and restore

Backups export events, not derived aggregates. Each event is written to
`statistics.json` with the book's Readest MD5, page, start time, duration, and
total pages. On restore, events are re-imported, short and invalid events are
skipped, sessions are regrouped with the same 180-second gap rule, and
`book_stats` is recomputed. Original tracker session ids are not preserved
across a backup cycle.

Readest tombstone entries can delete earlier events for a book during restore.

## Known limits

These are current behavior, not goals:

- Progress is the latest position, so flipping back reduces it. There is no
  furthest-position record and no "pages read never decreases" rule.
- Finishing is manual. There is no auto-finish, no read-through model, and no
  finish counter.
- There is no session editing, deletion, or date correction UI. Deleting a book
  can keep or cascade its statistics; deleting all data removes everything.
- There is no CSV or JSON statistics export separate from a full backup.
- The statistics are time-, page-, and session-based. Words read and stored
  pace aggregates are not produced.
