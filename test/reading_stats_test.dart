import 'package:ascbook/features/stats/reading_stats.dart';
import 'package:ascbook/features/stats/reading_stats_event.dart';
import 'package:flutter_test/flutter_test.dart';

int _seconds(DateTime local) => local.toUtc().millisecondsSinceEpoch ~/ 1000;

ReadingStatsEvent _event({
  required String bookId,
  required int start,
  required int duration,
  String? sessionId,
  String? title,
}) => ReadingStatsEvent(
  bookId: bookId,
  bookTitle: title ?? bookId,
  startTime: start,
  duration: duration,
  sessionId: sessionId,
);

void main() {
  test('splits events across local midnight for daily totals', () {
    final start = DateTime(2026, 1, 1, 23, 50);
    final events = [
      _event(
        bookId: 'a',
        start: _seconds(start),
        duration: 20 * 60,
        sessionId: 's1',
      ),
    ];
    final totals = readingDailyTotals(
      events,
      start: null,
      end: DateTime(2026, 1, 3),
    );
    expect(totals[DateTime(2026, 1, 1)], 10 * 60);
    expect(totals[DateTime(2026, 1, 2)], 10 * 60);
  });

  test('daily totals clip events to the selected window', () {
    final events = [
      _event(
        bookId: 'a',
        start: _seconds(DateTime(2026, 1, 1, 23, 50)),
        duration: 20 * 60,
        sessionId: 's1',
      ),
    ];
    final totals = readingDailyTotals(
      events,
      start: DateTime(2026, 1, 2),
      end: DateTime(2026, 1, 3),
    );
    expect(totals[DateTime(2026, 1, 1)], isNull);
    expect(totals[DateTime(2026, 1, 2)], 10 * 60);
  });

  test('summarizes time, sessions, averages, goals, and top books', () {
    final day = DateTime(2026, 1, 10, 9);
    final events = [
      _event(
        bookId: 'a',
        title: 'Alpha',
        start: _seconds(day),
        duration: 60,
        sessionId: 's1',
      ),
      _event(
        bookId: 'a',
        title: 'Alpha',
        start: _seconds(day.add(const Duration(minutes: 2))),
        duration: 60,
        sessionId: 's1',
      ),
      _event(
        bookId: 'b',
        title: 'Beta',
        start: _seconds(day.add(const Duration(hours: 1))),
        duration: 30,
        sessionId: 's2',
      ),
    ];
    final summary = summarizeReadingEvents(
      events,
      start: DateTime(2026, 1, 10),
      end: DateTime(2026, 1, 11),
      goalMinutesForDay: (date) => date.day == 10 ? 2 : 20,
    );
    expect(summary.totalSeconds, 150);
    expect(summary.sessionCount, 2);
    expect(summary.averageSessionSeconds, 75);
    expect(summary.activeDays, 1);
    expect(summary.bestDaySeconds, 150);
    expect(summary.goalDays, 1);
    expect(summary.topBooks.map((book) => book.bookId), ['a', 'b']);
    expect(summary.topBooks.first.seconds, 120);
  });

  test('goal days use the goal active on each day', () {
    final events = [
      _event(
        bookId: 'a',
        start: _seconds(DateTime(2026, 1, 9, 10)),
        duration: 20 * 60,
        sessionId: 's1',
      ),
      _event(
        bookId: 'a',
        start: _seconds(DateTime(2026, 1, 10, 10)),
        duration: 20 * 60,
        sessionId: 's2',
      ),
    ];
    final summary = summarizeReadingEvents(
      events,
      start: DateTime(2026, 1, 9),
      end: DateTime(2026, 1, 11),
      goalMinutesForDay: (date) => date.day == 9 ? 30 : 20,
    );
    expect(summary.goalDays, 1);
  });

  test('current streak tolerates today before reading and breaks on gaps', () {
    final today = DateTime(2026, 1, 10);
    final daily = {DateTime(2026, 1, 8): 60, DateTime(2026, 1, 9): 120};
    expect(currentReadingStreak(daily, today), 2);
    daily[today] = 30;
    expect(currentReadingStreak(daily, today), 2);
    daily[today] = 60;
    expect(currentReadingStreak(daily, today), 3);
    daily[DateTime(2026, 1, 7)] = 59;
    expect(currentReadingStreak(daily, today), 3);
    expect(longestReadingStreak(daily), 3);
    daily[DateTime(2026, 1, 1)] = 100;
    daily[DateTime(2026, 1, 2)] = 100;
    daily[DateTime(2026, 1, 3)] = 100;
    daily[DateTime(2026, 1, 4)] = 100;
    expect(longestReadingStreak(daily), 4);
  });

  test('day sessions group by session id and clip to the day', () {
    final events = [
      _event(
        bookId: 'a',
        start: _seconds(DateTime(2026, 1, 1, 23, 50)),
        duration: 20 * 60,
        sessionId: 's1',
      ),
      _event(
        bookId: 'b',
        start: _seconds(DateTime(2026, 1, 2, 8)),
        duration: 40 * 60,
        sessionId: 's1',
      ),
    ];
    final sessions = readingDaySessions(events, DateTime(2026, 1, 2));
    final total = sessions.fold<int>(
      0,
      (sum, session) => sum + session.seconds,
    );
    expect(total, 10 * 60 + 40 * 60);
    expect(sessions.any((session) => session.bookId == 'b'), isTrue);
  });

  test('heat levels bucket reading time', () {
    expect(readingHeatLevel(0), 0);
    expect(readingHeatLevel(60), 1);
    expect(readingHeatLevel(15 * 60), 2);
    expect(readingHeatLevel(30 * 60), 3);
    expect(readingHeatLevel(60 * 60), 4);
  });

  test('week helpers return Monday through Sunday', () {
    final wednesday = DateTime(2026, 1, 7);
    expect(readingWeekStart(wednesday), DateTime(2026, 1, 5));
    expect(readingWeekStart(DateTime(2026, 1, 11)), DateTime(2026, 1, 5));
    expect(readingWeekStart(DateTime(2026, 1, 12)), DateTime(2026, 1, 12));
    expect(readingWeekDays(wednesday), [
      for (var day = 5; day <= 11; day++) DateTime(2026, 1, day),
    ]);
  });

  test('week chart axis scales to a nice time ceiling', () {
    expect(readingWeekChartMaxSeconds(0), 20 * 60);
    expect(readingWeekChartMaxSeconds(10 * 60), 20 * 60);
    expect(readingWeekChartMaxSeconds(25 * 60), 30 * 60);
    expect(readingWeekChartMaxSeconds(35 * 60), 40 * 60);
    expect(readingWeekChartMaxSeconds(60 * 60), 60 * 60);
    expect(readingWeekChartMaxSeconds(61 * 60), 120 * 60);
    expect(readingWeekChartMaxSeconds(5 * 3600), 360 * 60);
  });

  test('granularity ranges resolve current and past periods', () {
    final now = DateTime(2026, 1, 7, 12);
    final day = readingStatsRange(
      ReadingStatsGranularity.day,
      DateTime(2026, 1, 7),
      now: now,
    );
    expect(day.start, DateTime(2026, 1, 7));
    expect(day.end, now);
    expect(day.exclusiveEnd, DateTime(2026, 1, 8));
    expect(day.isCurrent, isTrue);

    final pastDay = readingStatsRange(
      ReadingStatsGranularity.day,
      DateTime(2026, 1, 6),
      now: now,
    );
    expect(pastDay.end, DateTime(2026, 1, 7));
    expect(pastDay.isCurrent, isFalse);

    final week = readingStatsRange(
      ReadingStatsGranularity.week,
      DateTime(2026, 1, 7),
      now: now,
    );
    expect(week.start, DateTime(2026, 1, 5));
    expect(week.exclusiveEnd, DateTime(2026, 1, 12));
    expect(week.end, now);
    expect(week.isCurrent, isTrue);

    final pastWeek = readingStatsRange(
      ReadingStatsGranularity.week,
      DateTime(2025, 12, 31),
      now: now,
    );
    expect(pastWeek.start, DateTime(2025, 12, 29));
    expect(pastWeek.end, DateTime(2026, 1, 5));
    expect(pastWeek.isCurrent, isFalse);

    final month = readingStatsRange(
      ReadingStatsGranularity.month,
      DateTime(2026, 1, 7),
      now: now,
    );
    expect(month.start, DateTime(2026, 1));
    expect(month.exclusiveEnd, DateTime(2026, 2));
    expect(month.isCurrent, isTrue);

    final pastMonth = readingStatsRange(
      ReadingStatsGranularity.month,
      DateTime(2025, 12, 15),
      now: now,
    );
    expect(pastMonth.start, DateTime(2025, 12));
    expect(pastMonth.end, DateTime(2026, 1));
    expect(pastMonth.isCurrent, isFalse);

    final year = readingStatsRange(
      ReadingStatsGranularity.year,
      DateTime(2026, 1, 7),
      now: now,
    );
    expect(year.start, DateTime(2026));
    expect(year.exclusiveEnd, DateTime(2027));
    expect(year.isCurrent, isTrue);

    final pastYear = readingStatsRange(
      ReadingStatsGranularity.year,
      DateTime(2025, 6, 1),
      now: now,
    );
    expect(pastYear.start, DateTime(2025));
    expect(pastYear.end, DateTime(2026));
    expect(pastYear.isCurrent, isFalse);

    final allTime = readingStatsRange(
      ReadingStatsGranularity.allTime,
      DateTime(2025, 6, 1),
      now: now,
    );
    expect(allTime.start, isNull);
    expect(allTime.end, now);
    expect(allTime.exclusiveEnd, isNull);
    expect(allTime.isCurrent, isTrue);
  });

  test('granularity anchors shift by one period', () {
    expect(
      readingStatsShiftAnchor(
        ReadingStatsGranularity.day,
        DateTime(2026, 1, 7),
        1,
      ),
      DateTime(2026, 1, 8),
    );
    expect(
      readingStatsShiftAnchor(
        ReadingStatsGranularity.week,
        DateTime(2026, 1, 7),
        -1,
      ),
      DateTime(2025, 12, 31),
    );
    expect(
      readingStatsShiftAnchor(
        ReadingStatsGranularity.month,
        DateTime(2026, 1, 31),
        1,
      ),
      DateTime(2026, 2, 28),
    );
    expect(
      readingStatsShiftAnchor(
        ReadingStatsGranularity.year,
        DateTime(2024, 2, 29),
        1,
      ),
      DateTime(2025, 2, 28),
    );
  });
}
