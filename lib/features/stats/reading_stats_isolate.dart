import 'dart:io';
import 'dart:isolate';

import '../../core/db/app_database.dart';
import '../library/library_repository.dart';
import 'reading_stats.dart';

/// Loads everything the statistics screen needs on a background isolate.
///
/// The SQLite library ([sqlite3]) is synchronous and blocks whichever thread
/// runs it, so the stats page used to freeze the UI while it queried the
/// database and aggregated every reading event on the main isolate. This
/// opens its own database connection in a background isolate (the same pattern
/// used by [BackupIsolate]) and returns plain, serializable data.
abstract final class ReadingStatsIsolate {
  /// Loads stats for `[startSeconds, endSeconds]`.
  ///
  /// Pass `startSeconds` as `null` for "all time". Returns plain maps, strings,
  /// and numbers so they can cross the isolate boundary.
  static Future<Map<String, Object?>> load({
    required Directory rootDirectory,
    required int? startSeconds,
    required int endSeconds,
    required DateTime today,
  }) =>
      Isolate.run(() => _load(rootDirectory, startSeconds, endSeconds, today));

  static Map<String, Object?> _load(
    Directory rootDirectory,
    int? startSeconds,
    int endSeconds,
    DateTime today,
  ) {
    AppDatabase? db;
    try {
      db = AppDatabase.open(rootDirectory);
      // Reads can block behind concurrent writers; wait briefly instead of
      // failing with SQLITE_BUSY while the page opens.
      db.raw.execute('PRAGMA busy_timeout = 10000');

      final repository = LibraryRepository(db);
      final events = repository.readingEvents(
        startTime: startSeconds,
        endTime: endSeconds,
      );
      final daily = repository.readingDayTotals(endTime: endSeconds);
      final firstStart = repository.firstReadingEventTime();
      final finishedIds = repository.finishedBookIds(
        startTime: startSeconds,
        endTime: endSeconds,
      );
      final books = repository.loadBooks();
      final collectionNames = {
        for (final collection in repository.listCollections())
          collection.id: collection.name,
      };

      final start = startSeconds == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              startSeconds * 1000,
              isUtc: true,
            );
      final end = DateTime.fromMillisecondsSinceEpoch(
        endSeconds * 1000,
        isUtc: true,
      );

      final breakdownBooks = [
        for (final book in books)
          {
            'bookId': book.id,
            'authors': book.authors,
            'seriesName': book.seriesName,
            'tags': book.tags,
            'collections': [
              for (final id in book.collectionIds)
                if (collectionNames[id] != null) collectionNames[id]!,
            ],
            'format': book.format.name,
            'isFinished': finishedIds.contains(book.id),
          },
      ];

      final firstDay = firstStart == null
          ? null
          : readingDateOnly(
              DateTime.fromMillisecondsSinceEpoch(
                firstStart * 1000,
                isUtc: true,
              ).toLocal(),
            );

      return {
        'events': [
          for (final event in events)
            {
              'bookId': event.bookId,
              'bookTitle': event.bookTitle,
              'startTime': event.startTime,
              'duration': event.duration,
              'sessionId': event.sessionId,
              'page': event.page,
              'totalPages': event.totalPages,
              'format': event.format,
            },
        ],
        'daily': {
          for (final entry in daily.entries) _isoDate(entry.key): entry.value,
        },
        'firstDay': firstDay == null ? null : _isoDate(firstDay),
        'longestStreak': longestReadingStreak(daily),
        'finishedBooksCount': finishedIds.length,
        'breakdownBooks': breakdownBooks,
        'start': start?.toIso8601String(),
        'end': end.toIso8601String(),
        'today': _isoDate(today),
      };
    } finally {
      try {
        db?.close();
      } on Object {
        // Best effort; the background isolate is being torn down anyway.
      }
    }
  }

  static String _isoDate(DateTime day) =>
      '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
}
