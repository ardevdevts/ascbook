import 'dart:io';

import 'package:ascbook/core/db/app_database.dart';
import 'package:ascbook/features/library/book_record.dart';
import 'package:ascbook/features/library/library_repository.dart';
import 'package:ascbook/features/library/library_store.dart';
import 'package:ascbook/features/library/reading_status.dart';
import 'package:flutter_test/flutter_test.dart';

BookRecord _book(
  String id, {
  double progress = 0,
  String status = 'unread',
  DateTime? lastOpenedAt,
}) {
  return BookRecord(
    id: id,
    title: 'Title $id',
    authors: const ['Jane Doe'],
    format: BookFormat.epub,
    fileRelativePath: 'library/$id.epub',
    originalFileName: '$id.epub',
    fileSizeBytes: 100,
    sha256: 'hash-$id',
    addedAt: DateTime(2026, 12, 1),
    status: status,
    progress: progress,
    lastOpenedAt: lastOpenedAt,
  );
}

void main() {
  group('automaticStatusForProgress', () {
    test('maps progress to unread, reading, and finished', () {
      expect(automaticStatusForProgress(0, 'unread'), 'unread');
      expect(automaticStatusForProgress(0.01, 'unread'), 'reading');
      expect(automaticStatusForProgress(0.5, 'reading'), 'reading');
      expect(automaticStatusForProgress(1, 'reading'), 'finished');
      expect(automaticStatusForProgress(1, 'unread'), 'finished');
    });

    test('preserves the current status at zero progress', () {
      expect(automaticStatusForProgress(0, 'reading'), 'reading');
      expect(automaticStatusForProgress(0, 'finished'), 'finished');
      expect(automaticStatusForProgress(0, 'abandoned'), 'abandoned');
    });

    test('lowers finished status when progress drops below completion', () {
      expect(automaticStatusForProgress(0.5, 'finished'), 'reading');
      expect(automaticStatusForProgress(0.5, 'abandoned'), 'reading');
    });
  });

  group('LibraryRepository status automation', () {
    late AppDatabase db;
    late LibraryRepository repo;

    setUp(() {
      db = AppDatabase.inMemory();
      repo = LibraryRepository(db);
    });

    tearDown(() => db.close());

    test('progress updates move status through reading and finished', () {
      repo.insertBook(_book('book-1'));
      expect(repo.loadBookDetails('book-1')!.status, 'unread');

      repo.updateProgress(_book('book-1', progress: 0.25));
      var details = repo.loadBookDetails('book-1')!;
      expect(details.status, 'reading');
      expect(details.startedAt, isNotNull);
      expect(details.finishedAt, isNull);

      repo.updateProgress(_book('book-1', progress: 1));
      details = repo.loadBookDetails('book-1')!;
      expect(details.status, 'finished');
      expect(details.finishedAt, isNotNull);

      repo.updateProgress(_book('book-1', progress: 0.5));
      details = repo.loadBookDetails('book-1')!;
      expect(details.status, 'reading');
      expect(details.finishedAt, isNull);
    });

    test('reading a book again revives it from abandoned', () {
      repo.insertBook(_book('book-1'));
      repo.updateProgress(_book('book-1', progress: 0.4));
      repo.setReadingStatus('book-1', 'abandoned');
      expect(repo.loadBookDetails('book-1')!.status, 'abandoned');

      repo.updateProgress(_book('book-1', progress: 0.5));
      final details = repo.loadBookDetails('book-1')!;
      expect(details.status, 'reading');
      final row = db.raw.select(
        'SELECT abandoned_at FROM reading_state WHERE book_id = ?',
        ['book-1'],
      );
      expect(row.single['abandoned_at'], isNull);
    });

    test('marks reading books abandoned after seven days without reading', () {
      final now = DateTime.now();
      repo.insertBook(_book('old'));
      repo.insertBook(_book('recent'));
      repo.insertBook(_book('finished'));
      repo.insertBook(_book('unread'));
      repo.updateProgress(
        _book(
          'old',
          progress: 0.4,
          lastOpenedAt: now.subtract(const Duration(days: 8)),
        ),
      );
      repo.updateProgress(
        _book(
          'recent',
          progress: 0.4,
          lastOpenedAt: now.subtract(const Duration(days: 6)),
        ),
      );
      repo.updateProgress(
        _book(
          'finished',
          progress: 1,
          lastOpenedAt: now.subtract(const Duration(days: 8)),
        ),
      );
      repo.updateProgress(
        _book(
          'unread',
          progress: 0,
          lastOpenedAt: now.subtract(const Duration(days: 8)),
        ),
      );

      expect(repo.markAbandonedBooks(now: now), 1);
      expect(repo.loadBookDetails('old')!.status, 'abandoned');
      expect(repo.loadBookDetails('recent')!.status, 'reading');
      expect(repo.loadBookDetails('finished')!.status, 'finished');
      expect(repo.loadBookDetails('unread')!.status, 'unread');
      expect(repo.markAbandonedBooks(now: now), 0);
    });

    test('manual reading status resets the abandonment clock', () {
      final now = DateTime.now();
      repo.insertBook(_book('book-1'));
      repo.updateProgress(
        _book(
          'book-1',
          progress: 0.4,
          lastOpenedAt: now.subtract(const Duration(days: 8)),
        ),
      );
      repo.setReadingStatus('book-1', 'reading');
      expect(repo.markAbandonedBooks(now: now), 0);
      expect(repo.loadBookDetails('book-1')!.status, 'reading');
    });
  });

  test('LibraryStore.replace updates the in-memory status', () async {
    final dir = await Directory.systemTemp.createTemp('ascbook_status_test');
    addTearDown(() => dir.delete(recursive: true));
    final store = LibraryStore(dir);
    await store.load();
    addTearDown(store.close);
    final book = _book('book-1');
    store.add(book);
    expect(store.books.single.status, 'unread');
    store.replace(book.copyWith(progress: 0.5, lastOpenedAt: DateTime.now()));
    expect(store.books.single.status, 'reading');
    store.replace(book.copyWith(progress: 1, lastOpenedAt: DateTime.now()));
    expect(store.books.single.status, 'finished');
  });

  test('LibraryStore.load marks stale reading books abandoned', () async {
    final dir = await Directory.systemTemp.createTemp('ascbook_status_load');
    addTearDown(() => dir.delete(recursive: true));
    final store = LibraryStore(dir);
    await store.load();
    final book = _book('book-1');
    store.add(book);
    store.replace(
      book.copyWith(
        progress: 0.4,
        lastOpenedAt: DateTime.now().subtract(const Duration(days: 8)),
      ),
    );
    store.close();

    final reopened = LibraryStore(dir);
    await reopened.load();
    addTearDown(reopened.close);
    expect(reopened.books.single.status, 'abandoned');
  });
}
