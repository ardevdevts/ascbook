import '../../l10n/strings.dart';
import 'reading_stats_event.dart';

/// Window of recent sessions used to measure reading pace (FR-STA-10).
const int paceWindowDays = 30;

/// How often open readers refresh the pace used for time left.
const Duration paceRefreshInterval = Duration(seconds: 30);

/// Sessions shorter than this are ignored for pace.
const int minimumPaceSessionSeconds = 120;

/// Page visits shorter than this are treated as skimming or fast scrolling.
const int minimumPacePageSeconds = 10;

/// Minimum valid reading time before a measured pace is used.
const int minimumPaceDataSeconds = 300;

/// Minimum valid page visits before a measured pace is used.
const int minimumPacePageVisits = 3;

/// Fallback pace: average adult reading speed, 250 words per minute.
const int epubFallbackWordsPerHour = 15000;

/// Fallback pace: average adult reading speed, 40 pages per hour.
const int pdfFallbackPagesPerHour = 40;

/// Plausible human pace bounds: 60 to 500 words per minute.
const int epubMinWordsPerHour = 3600;
const int epubMaxWordsPerHour = 30000;

/// Plausible human pace bounds: 12 to 100 pages per hour.
const int pdfMinPagesPerHour = 12;
const int pdfMaxPagesPerHour = 100;

/// Measured or fallback pace for one book.
class BookReadingPace {
  const BookReadingPace({
    required this.valuePerHour,
    required this.unit,
    required this.isFallback,
  });

  /// Words per hour for EPUB, pages per hour for PDF.
  final double valuePerHour;

  /// `words` or `pages`.
  final String unit;
  final bool isFallback;
}

bool _isPdf(String format) => format.toLowerCase() == 'pdf';

/// Unix-second cutoff for the pace window ending at [now].
int paceWindowStartSeconds({DateTime? now}) =>
    (now ?? DateTime.now())
        .subtract(const Duration(days: paceWindowDays))
        .toUtc()
        .millisecondsSinceEpoch ~/
    1000;

/// Estimates reading pace from the last 30 days of [events] for one book.
BookReadingPace estimateBookPace({
  required List<ReadingStatsEvent> events,
  required String format,
  DateTime? now,
}) {
  final pdf = _isPdf(format);
  final cutoff = paceWindowStartSeconds(now: now);
  final recent =
      events.where((e) => e.startTime >= cutoff && e.duration > 0).toList()
        ..sort((a, b) => a.startTime.compareTo(b.startTime));

  final sessions = <String, List<ReadingStatsEvent>>{};
  String? legacyKey;
  var legacyEnd = 0;
  for (final event in recent) {
    final id = event.sessionId;
    if (id != null) {
      sessions.putIfAbsent('id:$id', () => []).add(event);
    } else {
      if (legacyKey == null || event.startTime - legacyEnd > 180) {
        legacyKey = 'legacy:${event.bookId}:${event.startTime}';
      }
      sessions.putIfAbsent(legacyKey, () => []).add(event);
      final end = event.startTime + event.duration;
      if (end > legacyEnd) legacyEnd = end;
    }
  }

  var validSeconds = 0;
  var validPages = 0;
  for (final session in sessions.values) {
    var seconds = 0;
    for (final event in session) {
      seconds += event.duration;
    }
    if (seconds < minimumPaceSessionSeconds) continue;

    final visits = <int>[];
    var visitPage = 0;
    var visitSeconds = 0;
    void closeVisit() {
      if (visitPage > 0) visits.add(visitSeconds);
      visitPage = 0;
      visitSeconds = 0;
    }

    for (final event in session) {
      if (event.page <= 0) {
        closeVisit();
        continue;
      }
      if (event.page == visitPage) {
        visitSeconds += event.duration;
      } else {
        closeVisit();
        visitPage = event.page;
        visitSeconds = event.duration;
      }
    }
    closeVisit();
    if (visits.length < 2) continue;
    for (final visit in visits) {
      if (visit < minimumPacePageSeconds) continue;
      validPages += 1;
      validSeconds += visit;
    }
  }

  if (validPages < minimumPacePageVisits ||
      validSeconds < minimumPaceDataSeconds) {
    return _fallbackPace(pdf);
  }
  final hours = validSeconds / 3600;
  final raw = pdf ? validPages / hours : validPages * 300.0 / hours;
  final min = pdf ? pdfMinPagesPerHour : epubMinWordsPerHour;
  final max = pdf ? pdfMaxPagesPerHour : epubMaxWordsPerHour;
  return BookReadingPace(
    valuePerHour: raw.clamp(min, max).toDouble(),
    unit: pdf ? 'pages' : 'words',
    isFallback: false,
  );
}

BookReadingPace _fallbackPace(bool pdf) => BookReadingPace(
  valuePerHour: (pdf ? pdfFallbackPagesPerHour : epubFallbackWordsPerHour)
      .toDouble(),
  unit: pdf ? 'pages' : 'words',
  isFallback: true,
);

/// Estimated minutes left for a book, or null when totals are unknown.
///
/// Display rounding (FR-STA-10): under one minute returns 0, under an hour
/// rounds to 5 minutes, otherwise to 10 minutes. Clamped to 999 hours.
int? estimatedTimeLeftMinutes({
  required String format,
  required double progress,
  int? wordCount,
  int? pageCount,
  required BookReadingPace pace,
}) {
  final remainingFraction = 1 - progress.clamp(0.0, 1.0);
  final double remaining;
  if (_isPdf(format)) {
    if (pageCount == null || pageCount <= 0) return null;
    remaining = pageCount * remainingFraction;
  } else {
    if (wordCount == null || wordCount <= 0) return null;
    remaining = wordCount * remainingFraction;
  }
  if (pace.valuePerHour <= 0) return null;
  final minutes = remaining / pace.valuePerHour * 60;
  if (minutes < 1) return 0;
  final int rounded;
  if (minutes < 60) {
    rounded = (minutes / 5).round() * 5;
  } else {
    rounded = (minutes / 10).round() * 10;
  }
  final maxMinutes = 999 * 60;
  if (rounded < 5) return 5;
  if (rounded > maxMinutes) return maxMinutes;
  return rounded;
}

String formatPaceValue(BookReadingPace pace) {
  final value = pace.valuePerHour.round();
  return pace.unit == 'words'
      ? AppStrings.statsPaceWordsPerHour(value)
      : AppStrings.statsPacePagesPerHour(value);
}

String formatTimeLeftMinutes(int minutes) {
  if (minutes <= 0) return AppStrings.statsLessThanMinute;
  final hours = minutes ~/ 60;
  final remainder = minutes % 60;
  if (hours > 0) {
    return '$hours${AppStrings.statsHoursShort} '
        '$remainder${AppStrings.statsMinutesShort}';
  }
  return '$remainder${AppStrings.statsMinutesShort}';
}
