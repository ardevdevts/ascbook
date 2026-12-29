import 'dart:math' as math;

import 'reading_pace.dart';
import 'reading_stats_event.dart';

/// Minimum active seconds for a local day to count as a reading day.
const int readingDayMinimumSeconds = 60;

DateTime readingDateOnly(DateTime date) =>
    DateTime(date.year, date.month, date.day);

/// Monday of the local week containing [day].
DateTime readingWeekStart(DateTime day) =>
    DateTime(day.year, day.month, day.day - (day.weekday - 1));

/// The seven local days (Monday through Sunday) of [day]'s week.
List<DateTime> readingWeekDays(DateTime day) {
  final start = readingWeekStart(day);
  return [
    for (var i = 0; i < 7; i++)
      DateTime(start.year, start.month, start.day + i),
  ];
}

/// Nice upper bound in seconds for a seven-day reading-time chart axis.
int readingWeekChartMaxSeconds(int maxSeconds) {
  final target = math.max(maxSeconds, 20 * 60);
  const stepMinutes = [
    5,
    10,
    15,
    20,
    30,
    60,
    90,
    120,
    180,
    240,
    360,
    480,
    720,
    1440,
  ];
  for (final minutes in stepMinutes) {
    final step = minutes * 60;
    if (step * 2 >= target) return step * 2;
  }
  final step = ((target / 2) / 3600).ceil() * 3600;
  return step * 2;
}

enum ReadingStatsGranularity { day, week, month, year, allTime }

/// Resolved local range for a granularity and anchor date.
class ReadingStatsRange {
  const ReadingStatsRange({
    required this.start,
    required this.end,
    required this.exclusiveEnd,
    required this.isCurrent,
  });

  /// Local inclusive start, or null for all-time.
  final DateTime? start;

  /// Local effective end used for loading and clipping events.
  final DateTime end;

  /// Local exclusive end of the period, or null for all-time.
  final DateTime? exclusiveEnd;

  /// Whether the range contains today (always true for all-time).
  final bool isCurrent;
}

DateTime _addLocalMonths(DateTime date, int months) {
  final monthStart = DateTime(date.year, date.month + months);
  final lastDay = DateTime(monthStart.year, monthStart.month + 1, 0).day;
  return DateTime(
    monthStart.year,
    monthStart.month,
    math.min(date.day, lastDay),
  );
}

/// Resolves the local date range for [granularity] around [anchor].
ReadingStatsRange readingStatsRange(
  ReadingStatsGranularity granularity,
  DateTime anchor, {
  required DateTime now,
}) {
  final today = readingDateOnly(now);
  switch (granularity) {
    case ReadingStatsGranularity.allTime:
      return ReadingStatsRange(
        start: null,
        end: now,
        exclusiveEnd: null,
        isCurrent: true,
      );
    case ReadingStatsGranularity.day:
      final start = readingDateOnly(anchor);
      final exclusiveEnd = DateTime(start.year, start.month, start.day + 1);
      final isCurrent = start == today;
      return ReadingStatsRange(
        start: start,
        end: isCurrent ? now : exclusiveEnd,
        exclusiveEnd: exclusiveEnd,
        isCurrent: isCurrent,
      );
    case ReadingStatsGranularity.week:
      final start = readingWeekStart(anchor);
      final exclusiveEnd = DateTime(start.year, start.month, start.day + 7);
      final isCurrent = start == readingWeekStart(today);
      return ReadingStatsRange(
        start: start,
        end: isCurrent ? now : exclusiveEnd,
        exclusiveEnd: exclusiveEnd,
        isCurrent: isCurrent,
      );
    case ReadingStatsGranularity.month:
      final start = DateTime(anchor.year, anchor.month);
      final exclusiveEnd = DateTime(anchor.year, anchor.month + 1);
      final isCurrent = today.year == start.year && today.month == start.month;
      return ReadingStatsRange(
        start: start,
        end: isCurrent ? now : exclusiveEnd,
        exclusiveEnd: exclusiveEnd,
        isCurrent: isCurrent,
      );
    case ReadingStatsGranularity.year:
      final start = DateTime(anchor.year);
      final exclusiveEnd = DateTime(anchor.year + 1);
      final isCurrent = today.year == start.year;
      return ReadingStatsRange(
        start: start,
        end: isCurrent ? now : exclusiveEnd,
        exclusiveEnd: exclusiveEnd,
        isCurrent: isCurrent,
      );
  }
}

/// Moves [anchor] by [direction] periods of [granularity].
DateTime readingStatsShiftAnchor(
  ReadingStatsGranularity granularity,
  DateTime anchor,
  int direction,
) {
  return switch (granularity) {
    ReadingStatsGranularity.day => DateTime(
      anchor.year,
      anchor.month,
      anchor.day + direction,
    ),
    ReadingStatsGranularity.week => DateTime(
      anchor.year,
      anchor.month,
      anchor.day + direction * 7,
    ),
    ReadingStatsGranularity.month => _addLocalMonths(anchor, direction),
    ReadingStatsGranularity.year => _addLocalMonths(anchor, direction * 12),
    ReadingStatsGranularity.allTime => anchor,
  };
}

/// The part of [event] inside `[start, end)`, or null when it does not overlap.
({DateTime start, DateTime end})? readingEventInterval(
  ReadingStatsEvent event, {
  required DateTime? start,
  required DateTime end,
}) {
  final eventStart = DateTime.fromMillisecondsSinceEpoch(
    event.startTime * 1000,
    isUtc: true,
  ).toLocal();
  final eventEnd = eventStart.add(Duration(seconds: event.duration));
  final clippedStart = start != null && eventStart.isBefore(start)
      ? start
      : eventStart;
  final clippedEnd = eventEnd.isAfter(end) ? end : eventEnd;
  if (!clippedStart.isBefore(clippedEnd)) return null;
  return (start: clippedStart, end: clippedEnd);
}

/// Active seconds per local calendar day, splitting events at midnight.
Map<DateTime, int> readingDailyTotals(
  List<ReadingStatsEvent> events, {
  required DateTime? start,
  required DateTime end,
}) {
  final totals = <DateTime, int>{};
  for (final event in events) {
    final interval = readingEventInterval(event, start: start, end: end);
    if (interval == null) continue;
    var cursor = interval.start;
    while (cursor.isBefore(interval.end)) {
      final nextDay = DateTime(cursor.year, cursor.month, cursor.day + 1);
      final segmentEnd = interval.end.isBefore(nextDay)
          ? interval.end
          : nextDay;
      final seconds = segmentEnd.difference(cursor).inSeconds;
      if (seconds > 0) {
        final day = readingDateOnly(cursor);
        totals[day] = (totals[day] ?? 0) + seconds;
      }
      cursor = segmentEnd;
    }
  }
  return totals;
}

class ReadingBookTotal {
  const ReadingBookTotal({
    required this.bookId,
    required this.title,
    required this.seconds,
  });

  final String bookId;
  final String title;
  final int seconds;
}

class ReadingSummary {
  const ReadingSummary({
    required this.totalSeconds,
    required this.sessionCount,
    required this.activeDays,
    required this.bestDaySeconds,
    required this.averageSessionSeconds,
    required this.goalDays,
    required this.topBooks,
  });

  final int totalSeconds;
  final int sessionCount;
  final int activeDays;
  final int bestDaySeconds;
  final int averageSessionSeconds;
  final int goalDays;
  final List<ReadingBookTotal> topBooks;
}

typedef GoalMinutesForDay = int Function(DateTime day);

ReadingSummary summarizeReadingEvents(
  List<ReadingStatsEvent> events, {
  required DateTime? start,
  required DateTime end,
  required GoalMinutesForDay goalMinutesForDay,
}) {
  final dailyTotals = readingDailyTotals(events, start: start, end: end);
  final secondsByBook = <String, ReadingBookTotal>{};
  final sessionIds = <String>{};
  final lastLegacyEndByBook = <String, int>{};
  var legacySessionCount = 0;
  var totalSeconds = 0;

  for (final event in events) {
    final interval = readingEventInterval(event, start: start, end: end);
    if (interval == null) continue;
    final seconds = interval.end.difference(interval.start).inSeconds;
    if (seconds <= 0) continue;
    totalSeconds += seconds;
    final current = secondsByBook[event.bookId];
    secondsByBook[event.bookId] = ReadingBookTotal(
      bookId: event.bookId,
      title: event.bookTitle,
      seconds: (current?.seconds ?? 0) + seconds,
    );
    final sessionId = event.sessionId;
    if (sessionId != null) {
      sessionIds.add(sessionId);
    } else {
      final previousEnd = lastLegacyEndByBook[event.bookId];
      if (previousEnd == null || event.startTime - previousEnd > 180) {
        legacySessionCount++;
      }
      final eventEnd = event.startTime + event.duration;
      if (previousEnd == null || eventEnd > previousEnd) {
        lastLegacyEndByBook[event.bookId] = eventEnd;
      }
    }
  }

  final sessionCount = sessionIds.length + legacySessionCount;
  var activeDays = 0;
  var goalDays = 0;
  var bestDaySeconds = 0;
  for (final entry in dailyTotals.entries) {
    final seconds = entry.value;
    if (seconds >= readingDayMinimumSeconds) activeDays++;
    if (seconds >= goalMinutesForDay(entry.key) * 60) goalDays++;
    if (seconds > bestDaySeconds) bestDaySeconds = seconds;
  }
  final topBooks = secondsByBook.values.toList()
    ..sort((a, b) => b.seconds.compareTo(a.seconds));

  return ReadingSummary(
    totalSeconds: totalSeconds,
    sessionCount: sessionCount,
    activeDays: activeDays,
    bestDaySeconds: bestDaySeconds,
    averageSessionSeconds: sessionCount == 0 ? 0 : totalSeconds ~/ sessionCount,
    goalDays: goalDays,
    topBooks: topBooks.take(5).toList(),
  );
}

/// Consecutive reading days ending today, or yesterday when today is unread.
int currentReadingStreak(Map<DateTime, int> dailyTotals, DateTime today) {
  final start = readingDateOnly(today);
  var cursor = start;
  if ((dailyTotals[cursor] ?? 0) < readingDayMinimumSeconds) {
    cursor = cursor.subtract(const Duration(days: 1));
  }
  var streak = 0;
  while ((dailyTotals[cursor] ?? 0) >= readingDayMinimumSeconds) {
    streak++;
    cursor = cursor.subtract(const Duration(days: 1));
  }
  return streak;
}

int longestReadingStreak(Map<DateTime, int> dailyTotals) {
  final days =
      dailyTotals.entries
          .where((entry) => entry.value >= readingDayMinimumSeconds)
          .map((entry) => readingDateOnly(entry.key))
          .toSet()
          .toList()
        ..sort();
  var longest = 0;
  var run = 0;
  DateTime? previous;
  for (final day in days) {
    if (previous != null && day.difference(previous).inDays == 1) {
      run++;
    } else {
      run = 1;
    }
    longest = math.max(longest, run);
    previous = day;
  }
  return longest;
}

class ReadingDaySession {
  const ReadingDaySession({
    required this.bookId,
    required this.bookTitle,
    required this.seconds,
  });

  final String bookId;
  final String bookTitle;
  final int seconds;
}

/// Sessions that contributed time to one local calendar day.
List<ReadingDaySession> readingDaySessions(
  List<ReadingStatsEvent> events,
  DateTime day,
) {
  final dayStart = readingDateOnly(day);
  final dayEnd = DateTime(dayStart.year, dayStart.month, dayStart.day + 1);
  final byKey = <String, ReadingBookTotal>{};
  for (final event in events) {
    final interval = readingEventInterval(event, start: dayStart, end: dayEnd);
    if (interval == null) continue;
    final seconds = interval.end.difference(interval.start).inSeconds;
    if (seconds <= 0) continue;
    final key = event.sessionId ?? '${event.bookId}:${event.startTime}';
    final current = byKey[key];
    byKey[key] = ReadingBookTotal(
      bookId: event.bookId,
      title: event.bookTitle,
      seconds: (current?.seconds ?? 0) + seconds,
    );
  }
  final sessions = [
    for (final entry in byKey.values)
      ReadingDaySession(
        bookId: entry.bookId,
        bookTitle: entry.title,
        seconds: entry.seconds,
      ),
  ]..sort((a, b) => b.seconds.compareTo(a.seconds));
  return sessions;
}

/// Heatmap intensity bucket: 0 none, 1 under 15m, 2 under 30m, 3 under 1h, 4 more.
int readingHeatLevel(int seconds) {
  if (seconds <= 0) return 0;
  if (seconds < 15 * 60) return 1;
  if (seconds < 30 * 60) return 2;
  if (seconds < 60 * 60) return 3;
  return 4;
}

enum ReadingBreakdownDimension { author, series, tag, collection, format }

/// Current metadata of one book used to group reading history.
class ReadingBreakdownBook {
  const ReadingBreakdownBook({
    required this.bookId,
    required this.authors,
    this.seriesName,
    this.tags = const [],
    this.collections = const [],
    required this.format,
    this.isFinished = false,
  });

  final String bookId;
  final List<String> authors;
  final String? seriesName;
  final List<String> tags;
  final List<String> collections;
  final String format;
  final bool isFinished;
}

class ReadingBreakdownGroup {
  const ReadingBreakdownGroup({
    required this.label,
    required this.seconds,
    required this.booksFinished,
    required this.referencePagesPerHour,
    required this.paceIsFallback,
  });

  final String label;
  final int seconds;
  final int booksFinished;

  /// Average pace in reference pages per hour (300 words per page for EPUB).
  final double referencePagesPerHour;
  final bool paceIsFallback;
}

class _BreakdownAccumulator {
  int seconds = 0;
  final Set<String> finishedBooks = {};
  final Set<String> bookIds = {};
  final Map<String, int> secondsByBook = {};
}

/// Groups period reading time and finished books by current metadata.
List<ReadingBreakdownGroup> readingBreakdownGroups(
  List<ReadingStatsEvent> events, {
  required List<ReadingBreakdownBook> books,
  required ReadingBreakdownDimension dimension,
  required DateTime? start,
  required DateTime end,
  required String unknownAuthor,
  required String noSeries,
  required String untagged,
  required String noCollection,
}) {
  final byId = {for (final book in books) book.bookId: book};
  final groups = <String, _BreakdownAccumulator>{};

  List<String> labelsFor(ReadingBreakdownBook? book) {
    if (dimension == ReadingBreakdownDimension.format) {
      return [(book?.format ?? 'epub').toUpperCase()];
    }
    if (book == null) {
      return switch (dimension) {
        ReadingBreakdownDimension.author => [unknownAuthor],
        ReadingBreakdownDimension.series => [noSeries],
        ReadingBreakdownDimension.tag => [untagged],
        ReadingBreakdownDimension.collection => [noCollection],
        ReadingBreakdownDimension.format => const [],
      };
    }
    return switch (dimension) {
      ReadingBreakdownDimension.author =>
        book.authors.isEmpty ? [unknownAuthor] : book.authors,
      ReadingBreakdownDimension.series => [book.seriesName ?? noSeries],
      ReadingBreakdownDimension.tag =>
        book.tags.isEmpty ? [untagged] : book.tags,
      ReadingBreakdownDimension.collection =>
        book.collections.isEmpty ? [noCollection] : book.collections,
      ReadingBreakdownDimension.format => [book.format.toUpperCase()],
    };
  }

  for (final event in events) {
    final interval = readingEventInterval(event, start: start, end: end);
    if (interval == null) continue;
    final seconds = interval.end.difference(interval.start).inSeconds;
    if (seconds <= 0) continue;
    final book = byId[event.bookId];
    final labels = labelsFor(book).toSet();
    for (final label in labels) {
      final group = groups.putIfAbsent(label, _BreakdownAccumulator.new);
      group.seconds += seconds;
      group.bookIds.add(event.bookId);
      group.secondsByBook[event.bookId] =
          (group.secondsByBook[event.bookId] ?? 0) + seconds;
    }
  }

  for (final book in books) {
    if (!book.isFinished) continue;
    for (final label in labelsFor(book).toSet()) {
      final group = groups.putIfAbsent(label, _BreakdownAccumulator.new);
      group.finishedBooks.add(book.bookId);
      group.bookIds.add(book.bookId);
    }
  }

  final eventsByBook = <String, List<ReadingStatsEvent>>{};
  for (final event in events) {
    eventsByBook.putIfAbsent(event.bookId, () => []).add(event);
  }

  final result = <ReadingBreakdownGroup>[];
  for (final entry in groups.entries) {
    final group = entry.value;
    var weightedPace = 0.0;
    var weight = 0.0;
    var measuredWeight = 0.0;
    for (final bookId in group.bookIds) {
      final book = byId[bookId];
      final eventList = eventsByBook[bookId];
      if (book == null || eventList == null || eventList.isEmpty) continue;
      final bookSeconds = group.secondsByBook[bookId] ?? 0;
      final bookWeight = bookSeconds > 0 ? bookSeconds.toDouble() : 1.0;
      final pace = estimateBookPace(events: eventList, format: book.format);
      final referencePace = pace.unit == 'words'
          ? pace.valuePerHour / 300
          : pace.valuePerHour;
      weightedPace += referencePace * bookWeight;
      weight += bookWeight;
      if (!pace.isFallback) measuredWeight += bookWeight;
    }
    final referencePace = weight > 0 ? weightedPace / weight : 0.0;
    result.add(
      ReadingBreakdownGroup(
        label: entry.key,
        seconds: group.seconds,
        booksFinished: group.finishedBooks.length,
        referencePagesPerHour: referencePace,
        paceIsFallback: measuredWeight <= 0,
      ),
    );
  }
  result.sort((a, b) {
    final bySeconds = b.seconds.compareTo(a.seconds);
    return bySeconds != 0 ? bySeconds : a.label.compareTo(b.label);
  });
  return result;
}
