import 'package:ascbook/features/stats/reading_pace.dart';
import 'package:ascbook/features/stats/reading_stats_event.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime.utc(2026, 1, 1);
final _base = _now.millisecondsSinceEpoch ~/ 1000 - 3600;

ReadingStatsEvent _event({
  required int page,
  required int duration,
  required int startTime,
  String sessionId = 's1',
  String format = 'epub',
}) => ReadingStatsEvent(
  bookId: 'book-1',
  bookTitle: 'Book',
  startTime: startTime,
  duration: duration,
  sessionId: sessionId,
  page: page,
  format: format,
);

List<ReadingStatsEvent> _visits(
  List<(int page, int seconds)> visits, {
  String sessionId = 's1',
  String format = 'epub',
}) {
  var start = _base;
  return [
    for (final (page, seconds) in visits)
      _event(
        page: page,
        duration: seconds,
        startTime: start += seconds,
        sessionId: sessionId,
        format: format,
      ),
  ];
}

void main() {
  test('EPUB time left uses word count and words-per-hour pace', () {
    const pace = BookReadingPace(
      valuePerHour: 15000,
      unit: 'words',
      isFallback: true,
    );
    final minutes = estimatedTimeLeftMinutes(
      format: 'epub',
      progress: 0.5,
      wordCount: 10000,
      pageCount: 100,
      pace: pace,
    );
    expect(minutes, 20);
  });

  test('PDF time left uses page count and pages-per-hour pace', () {
    const pace = BookReadingPace(
      valuePerHour: 40,
      unit: 'pages',
      isFallback: true,
    );
    final minutes = estimatedTimeLeftMinutes(
      format: 'pdf',
      progress: 0.5,
      pageCount: 100,
      pace: pace,
    );
    expect(minutes, 80);
  });

  test('EPUB pace falls back to words per hour without sessions', () {
    final pace = estimateBookPace(events: const [], format: 'epub');
    expect(pace.unit, 'words');
    expect(pace.valuePerHour, epubFallbackWordsPerHour);
    expect(pace.isFallback, isTrue);
  });

  test('EPUB pace uses valid page visits when there is enough data', () {
    final events = _visits([for (var page = 1; page <= 10; page++) (page, 60)]);
    final pace = estimateBookPace(events: events, format: 'epub', now: _now);
    expect(pace.unit, 'words');
    expect(pace.valuePerHour, closeTo(18000, 0.01));
    expect(pace.isFallback, isFalse);
  });

  test('EPUB pace falls back when there is not enough reading data', () {
    final short = estimateBookPace(
      events: _visits([for (var page = 1; page <= 4; page++) (page, 50)]),
      format: 'epub',
      now: _now,
    );
    expect(short.valuePerHour, epubFallbackWordsPerHour);
    expect(short.isFallback, isTrue);

    final fewPages = estimateBookPace(
      events: _visits([(1, 200), (2, 200)]),
      format: 'epub',
      now: _now,
    );
    expect(fewPages.valuePerHour, epubFallbackWordsPerHour);
    expect(fewPages.isFallback, isTrue);
  });

  test('fast page scrolling does not inflate EPUB pace', () {
    final events = _visits([
      for (var page = 1; page <= 10; page++) (page, 60),
      for (var page = 11; page <= 30; page++) (page, 4),
    ]);
    final pace = estimateBookPace(events: events, format: 'epub', now: _now);
    expect(pace.valuePerHour, closeTo(18000, 0.01));
    expect(pace.isFallback, isFalse);
  });

  test('skipped pages from jumps are not counted as read', () {
    final events = _visits([
      (1, 60),
      (2, 60),
      (3, 60),
      (100, 60),
      (101, 60),
      (102, 60),
    ]);
    final pace = estimateBookPace(events: events, format: 'epub', now: _now);
    expect(pace.valuePerHour, closeTo(18000, 0.01));
  });

  test('checkpoint slices on the same page merge into one visit', () {
    final events = _visits([
      for (var page = 1; page <= 10; page++) ...[(page, 30), (page, 30)],
    ]);
    final pace = estimateBookPace(events: events, format: 'epub', now: _now);
    expect(pace.valuePerHour, closeTo(18000, 0.01));
  });

  test('measured pace is clamped to a plausible human range', () {
    final fast = estimateBookPace(
      events: _visits([for (var page = 1; page <= 30; page++) (page, 12)]),
      format: 'epub',
      now: _now,
    );
    expect(fast.valuePerHour, epubMaxWordsPerHour);
    expect(fast.isFallback, isFalse);

    final pdf = estimateBookPace(
      events: _visits([
        for (var page = 1; page <= 30; page++) (page, 12),
      ], format: 'pdf'),
      format: 'pdf',
      now: _now,
    );
    expect(pdf.valuePerHour, pdfMaxPagesPerHour);
    expect(pdf.isFallback, isFalse);
  });

  test('PDF pace uses page visits and falls back with little data', () {
    final measured = estimateBookPace(
      events: _visits([
        for (var page = 1; page <= 10; page++) (page, 90),
      ], format: 'pdf'),
      format: 'pdf',
      now: _now,
    );
    expect(measured.unit, 'pages');
    expect(measured.valuePerHour, closeTo(40, 0.01));
    expect(measured.isFallback, isFalse);

    final fallback = estimateBookPace(
      events: _visits([(1, 90), (2, 90)], format: 'pdf'),
      format: 'pdf',
      now: _now,
    );
    expect(fallback.valuePerHour, pdfFallbackPagesPerHour);
    expect(fallback.isFallback, isTrue);
  });
}
