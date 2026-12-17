import 'dart:convert';
import 'dart:io';

import 'package:ascbook/core/db/app_database.dart';
import 'package:ascbook/features/library/book_record.dart';
import 'package:ascbook/features/library/library_repository.dart';
import 'package:ascbook/features/library/library_store.dart';
import 'package:ascbook/features/metadata/book_metadata.dart';
import 'package:ascbook/features/metadata/metadata_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('metadata rules normalize titles, names, dates, and ISBNs', () {
    expect(sortTitle('The Hobbit'), 'Hobbit');
    expect(sortTitle('El Quijote', language: 'es'), 'Quijote');
    expect(authorSortName('Jane Doe'), 'Doe, Jane');
    expect(authorSortName('Doe, Jane'), 'Doe, Jane');
    expect(splitAuthors('A; B and C & D'), ['A', 'B', 'C & D']);
    expect(normalizeLanguage('en_us'), 'en-US');
    expect(normalizeLanguage(null), 'und');
    expect(fallbackTitle('my-book_name.epub'), 'my book name');
    expect(parseDateText('1965')?.precision, 'year');
    expect(parseDateText('1965-02-30'), isNull);
    expect(isValidIsbn13('978-0-306-40615-7'), isTrue);
    expect(isValidIsbn13('978-0-306-40615-8'), isFalse);
    expect(normalizeIdentifier('978-0-306-40615-7'), '9780306406157');
  });

  test('repository stores metadata, provenance, locks, and progress', () {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final repo = LibraryRepository(db);
    final record = BookRecord(
      id: 'book-1',
      title: 'The Test Book',
      authors: const ['Jane Doe', 'John Roe'],
      publisher: 'Test Press',
      language: 'en',
      publishedYear: 1965,
      format: BookFormat.epub,
      fileRelativePath: 'library/book-1.epub',
      originalFileName: 'test.epub',
      fileSizeBytes: 1234,
      sha256: 'abc123',
      addedAt: DateTime(2026, 12, 17),
      pageCount: 200,
      wordCount: 50000,
    );
    final probed = ProbedBook(
      metadata: const BookMetadata(
        title: 'The Test Book',
        authors: ['Jane Doe', 'John Roe'],
        publisher: 'Test Press',
        subjects: ['Fiction'],
        identifiers: [
          BookIdentifier(
            scheme: 'isbn13',
            value: '978-0-306-40615-7',
            normalized: '9780306406157',
            isValid: true,
          ),
        ],
      ),
      pageCount: 200,
    );

    repo.insertBook(record, probed: probed);

    final books = repo.loadBooks();
    expect(books, hasLength(1));
    expect(books.first.title, 'The Test Book');
    expect(books.first.authors, ['Jane Doe', 'John Roe']);
    expect(books.first.isbn, '978-0-306-40615-7');
    expect(books.first.publishedYear, 1965);
    expect(repo.metadata.provenance('book-1')['title'], 'file');
    expect(repo.containsFingerprint('abc123'), isTrue);

    // Reader edit wins over later file updates and locks the field.
    repo.metadata.setReaderField('book-1', 'title', 'My Title');
    repo.metadata.setFileFields('book-1', {'title': 'File Title'});
    expect(repo.loadBooks().first.title, 'My Title');
    expect(repo.metadata.lockedFields('book-1'), contains('title'));
    expect(repo.metadata.provenance('book-1')['title'], 'reader');
    repo.metadata.unlockField('book-1', 'title');
    repo.metadata.setFileFields('book-1', {'title': 'File Title'});
    expect(repo.loadBooks().first.title, 'File Title');

    // Progress persists in reading_state and the hot columns.
    repo.updateProgress(
      record.copyWith(
        progress: 0.42,
        lastOpenedAt: DateTime(2026, 12, 18),
        positionJson: {'spine': 1},
      ),
    );
    final updated = repo.loadBooks().first;
    expect(updated.progress, closeTo(0.42, 0.001));
    expect(updated.positionJson, {'spine': 1});

    // Tags, collections, and search.
    repo.setBookTags('book-1', ['Sci-Fi', 'Favorites']);
    expect(repo.listTags().length, 2);
    expect(repo.searchBookIds('favorites'), ['book-1']);
    final collectionId = repo.createCollection('Read soon');
    repo.addBookToCollection(collectionId, 'book-1');
    expect(repo.listCollections().single.name, 'Read soon');

    // Soft delete hides the book but keeps its row and stats.
    repo.softDeleteBook('book-1');
    expect(repo.loadBooks(), isEmpty);
    expect(repo.containsFingerprint('abc123'), isFalse);
  });

  test('legacy JSON library migrates into SQLite once', () async {
    final dir = await Directory.systemTemp.createTemp('ascbook_store_test');
    addTearDown(() => dir.delete(recursive: true));
    final legacy = File('${dir.path}/library_index.json');
    final record = BookRecord(
      id: 'legacy-1',
      title: 'Legacy Book',
      authors: const ['Old Author'],
      format: BookFormat.pdf,
      fileRelativePath: 'library/legacy-1.pdf',
      originalFileName: 'legacy.pdf',
      fileSizeBytes: 99,
      sha256: 'legacyhash',
      addedAt: DateTime(2026, 1, 1),
      progress: 0.25,
    );
    await legacy.writeAsString(jsonEncode([record.toJson()]));

    final store = LibraryStore(dir);
    await store.load();
    addTearDown(store.close);
    expect(store.books, hasLength(1));
    expect(store.books.first.title, 'Legacy Book');
    expect(store.books.first.progress, 0.25);
    expect(await legacy.exists(), isFalse);
    expect(await File('${legacy.path}.migrated').exists(), isTrue);

    // Reopening loads from SQLite, not the JSON file.
    final reopened = LibraryStore(dir);
    await reopened.load();
    addTearDown(reopened.close);
    expect(reopened.books, hasLength(1));
  });
}
