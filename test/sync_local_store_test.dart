import 'dart:convert';

import 'package:ascbook/core/db/app_database.dart';
import 'package:ascbook/features/annotations/book_note.dart';
import 'package:ascbook/features/library/book_record.dart';
import 'package:ascbook/features/library/library_repository.dart';
import 'package:ascbook/features/sync/google_drive_sync.dart';
import 'package:ascbook/features/sync/sync_local_store.dart';
import 'package:flutter_test/flutter_test.dart';

BookRecord _book(String id, {String title = 'Sync Book'}) {
  return BookRecord(
    id: id,
    title: title,
    authors: const ['Jane Doe'],
    format: BookFormat.epub,
    fileRelativePath: 'library/$id.epub',
    originalFileName: 'sync-book.epub',
    fileSizeBytes: 10,
    sha256: 'sha-$id',
    addedAt: DateTime(2026, 12, 1),
  );
}

({LibraryRepository repository, SyncLocalStore store}) _newStore() {
  final repository = LibraryRepository(AppDatabase.inMemory());
  return (repository: repository, store: SyncLocalStore(repository));
}

void main() {
  test('local mutations become clocked outbox operations', () {
    final a = _newStore();
    a.repository.insertBook(_book('book-1'));
    a.repository.setBookTags('book-1', ['Fav']);
    a.store.materialize();
    final pending = a.store.pendingOutbox();
    expect(pending.where((row) => row.kind == 'book'), isNotEmpty);
    final bookRow = pending.lastWhere((row) => row.kind == 'book');
    expect(bookRow.payload['deleted'], false);
    final book = bookRow.payload['book'] as Map;
    expect(book['title'], 'Sync Book');
    expect((book['tags'] as List), ['Fav']);
    expect(a.store.clockFor('book', 'book-1'), bookRow.clock);
  });

  test('flagship fingerprint polling is replaced by pending work', () {
    final a = _newStore();
    a.repository.insertBook(_book('book-1'));
    a.store.materialize();
    a.store.markBatchUploaded([
      for (final row in a.store.pendingOutbox()) row.seq,
    ], 1);
    expect(a.repository.hasPendingSyncChanges(), isFalse);
    a.repository.updateProgress(
      a.repository.loadBooks().first.copyWith(progress: 0.5),
    );
    expect(a.repository.hasPendingSyncChanges(), isTrue);
    a.store.materialize();
    final rows = a.store.pendingOutbox();
    expect(rows, isNotEmpty);
    expect((rows.last.payload['book'] as Map)['progress'], 0.5);
  });

  test('remote snapshot merges notes and keeps newer local progress', () {
    final a = _newStore();
    final b = _newStore();
    a.repository.insertBook(_book('book-1'));
    a.repository.saveBookNotes('book-1', [
      BookNote(
        id: 'n1',
        bookHash: null,
        cfi: '/1',
        note: 'remote older',
        createdAt: 100,
        updatedAt: 100,
      ),
    ]);
    a.repository.updateProgress(
      a.repository.loadBooks().first.copyWith(progress: 0.9),
    );
    b.repository.insertBook(_book('book-1'));
    b.repository.saveBookNotes('book-1', [
      BookNote(
        id: 'n1',
        cfi: '/1',
        note: 'local newer',
        createdAt: 100,
        updatedAt: 500,
      ),
      BookNote(
        id: 'n2',
        cfi: '/2',
        note: 'only local',
        createdAt: 200,
        updatedAt: 200,
      ),
    ]);

    final snapshot = a.repository.syncBookSnapshot('book-1')!;
    b.repository.applySyncBookSnapshot(
      snapshot: snapshot,
      filePath: 'library/book-1.epub',
    );
    final notes = b.repository.bookNotes('book-1');
    expect(notes.firstWhere((n) => n.id == 'n1').note, 'local newer');
    expect(notes.any((n) => n.id == 'n2'), isTrue);
    final local = b.repository.loadBooks().first;
    expect(local.progress, closeTo(0.9, 0.001));
  });

  test('statistics events are unioned and keep the longer duration', () {
    final a = _newStore();
    final b = _newStore();
    a.repository.insertBook(_book('book-1'));
    b.repository.insertBook(_book('book-1'));
    a.repository.recordPageEvent(
      bookId: 'book-1',
      page: 1,
      startTime: 1000,
      duration: 30,
      totalPages: 10,
    );
    b.repository.recordPageEvent(
      bookId: 'book-1',
      page: 1,
      startTime: 1000,
      duration: 90,
      totalPages: 10,
    );
    a.store.materialize();
    final eventOp = a.store.pendingOutbox().firstWhere(
      (row) => row.kind == 'stat_event',
    );
    expect(eventOp.payload['duration'], 30);

    final applied = b.repository.mergeSyncStatEvent(
      bookId: 'book-1',
      page: 1,
      startTime: 1000,
      duration: 30,
      totalPages: 10,
    );
    expect(applied, isTrue);
    final rows = b.repository.database.raw.select(
      'SELECT duration FROM reading_events WHERE book_id = ?',
      ['book-1'],
    );
    expect((rows.first['duration'] as num).toInt(), 90);
  });

  test('selection operations are clocked and applied', () {
    final a = _newStore();
    a.store.enqueueSelection({'h1', 'h2'});
    a.store.materialize();
    final op = a.store.pendingOutbox().firstWhere(
      (row) => row.kind == 'selection',
    );
    expect(jsonEncode(op.payload['hashes']), jsonEncode(['h1', 'h2']));
    final b = _newStore();
    final applied = b.store.applyRemoteSelection(op.payload);
    expect(applied, {'h1', 'h2'});
    expect(b.store.localSelection(), {'h1', 'h2'});
  });

  test('auto download defaults off and persists', () {
    final a = _newStore();
    final config = DriveSyncConfig.load(a.repository);
    expect(config.autoDownload, isFalse);
    config.autoDownload = true;
    config.save(a.repository);
    expect(DriveSyncConfig.load(a.repository).autoDownload, isTrue);
  });

  test('deleting a book materializes a tombstone operation', () {
    final a = _newStore();
    a.repository.insertBook(_book('book-1'));
    a.store.materialize();
    a.repository.hardDeleteBook('book-1');
    a.store.materialize();
    final pending = a.store.pendingOutbox();
    final deleted = pending.where(
      (row) => row.kind == 'book' && row.payload['deleted'] == true,
    );
    expect(deleted, isNotEmpty);
  });
}
