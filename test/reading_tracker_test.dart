import 'package:ascbook/core/db/app_database.dart';
import 'package:ascbook/features/library/book_record.dart';
import 'package:ascbook/features/library/library_repository.dart';
import 'package:ascbook/features/stats/reading_tracker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('checkpoints no less often than the production interval', (
    tester,
  ) async {
    final database = AppDatabase.inMemory();
    addTearDown(database.close);
    final repository = LibraryRepository(database);
    repository.insertBook(
      BookRecord(
        id: 'book-1',
        title: 'Tracker test',
        authors: const [],
        format: BookFormat.epub,
        fileRelativePath: 'library/book-1.epub',
        originalFileName: 'book-1.epub',
        fileSizeBytes: 1,
        sha256: 'tracker-test',
        addedAt: DateTime(2026, 12, 1),
      ),
    );
    final tracker = ReadingTracker(repository: repository, bookId: 'book-1');
    addTearDown(tracker.dispose);

    await tester.runAsync(() async {
      tracker.start();
      await Future<void>.delayed(const Duration(seconds: 32));
      expect(repository.readingEvents(), isNotEmpty);
      tracker.dispose();
    });
  });

  testWidgets('does not count while the reader initializes in background', (
    tester,
  ) async {
    final database = AppDatabase.inMemory();
    addTearDown(database.close);
    final repository = LibraryRepository(database);
    repository.insertBook(
      BookRecord(
        id: 'book-1',
        title: 'Tracker test',
        authors: const [],
        format: BookFormat.epub,
        fileRelativePath: 'library/book-1.epub',
        originalFileName: 'book-1.epub',
        fileSizeBytes: 1,
        sha256: 'tracker-test',
        addedAt: DateTime(2026, 12, 1),
      ),
    );
    final tracker = ReadingTracker(
      repository: repository,
      bookId: 'book-1',
      checkpointIntervalSeconds: 3,
    );
    addTearDown(tracker.dispose);

    await tester.runAsync(() async {
      tracker.start(isForeground: false);
      tracker.pageChanged(5, 100);
      await Future<void>.delayed(const Duration(seconds: 4));
      expect(repository.readingEvents(), isEmpty);
      tracker.resume();
      await Future<void>.delayed(const Duration(seconds: 5));
      tracker.dispose();
    });

    final events = repository.readingEvents();
    expect(events, hasLength(1));
    expect(events.single.duration, greaterThanOrEqualTo(3));
  });

  testWidgets('checkpoints reading and splits sessions on backgrounding', (
    tester,
  ) async {
    final database = AppDatabase.inMemory();
    addTearDown(database.close);
    final repository = LibraryRepository(database);
    repository.insertBook(
      BookRecord(
        id: 'book-1',
        title: 'Tracker test',
        authors: const [],
        format: BookFormat.epub,
        fileRelativePath: 'library/book-1.epub',
        originalFileName: 'book-1.epub',
        fileSizeBytes: 1,
        sha256: 'tracker-test',
        addedAt: DateTime(2026, 12, 1),
      ),
    );
    final tracker = ReadingTracker(
      repository: repository,
      bookId: 'book-1',
      checkpointIntervalSeconds: 3,
    );
    addTearDown(tracker.dispose);

    await tester.runAsync(() async {
      tracker.start();
      await Future<void>.delayed(const Duration(seconds: 5));
      final beforePause = repository.readingEvents();
      expect(beforePause, isNotEmpty);
      tracker.pause();
      tracker.resume();
      await Future<void>.delayed(const Duration(seconds: 5));
      tracker.dispose();
    });

    final events = repository.readingEvents();
    expect(events, hasLength(2));
    expect(events.map((event) => event.sessionId).toSet(), hasLength(2));
    expect(events.every((event) => event.duration >= 3), isTrue);
  });
}
