import 'dart:convert';
import 'dart:io';

import 'package:ascbook/core/db/app_database.dart';
import 'package:ascbook/features/library/book_details.dart';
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

  test(
    'reader metadata edits lock fields and update authors, series, tags',
    () {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final repo = LibraryRepository(db);
      BookRecord makeBook(String id, String hash, List<String> authors) =>
          BookRecord(
            id: id,
            title: 'Old Title',
            authors: authors,
            language: 'en',
            format: BookFormat.epub,
            fileRelativePath: 'library/$id.epub',
            originalFileName: '$id.epub',
            fileSizeBytes: 100,
            sha256: hash,
            addedAt: DateTime(2026, 12, 17),
          );
      repo.insertBook(makeBook('book-1', 'hash1', ['Jane Doe']));
      repo.insertBook(makeBook('book-2', 'hash2', ['J. Doe']));

      repo.saveReaderMetadata(
        'book-1',
        const BookMetadataEdits(
          title: 'New Title',
          subtitle: 'A Subtitle',
          authors: [
            AuthorEntry(name: 'Jane Doe', role: 'author'),
            AuthorEntry(name: 'Trans One', role: 'translator'),
          ],
          seriesName: 'Saga',
          seriesIndex: 2.5,
          seriesIndexDisplay: '2.5',
          seriesTotal: 3,
          publisher: 'Test Press',
          publishDate: '1965',
          publishDatePrecision: 'year',
          language: 'de',
          description: 'A description',
          tags: ['Fav', 'Sci-Fi'],
        ),
      );

      final details = repo.loadBookDetails('book-1')!;
      expect(details.title, 'New Title');
      expect(details.subtitle, 'A Subtitle');
      expect(details.displayAuthors.map((a) => a.name), ['Jane Doe']);
      expect(details.authors.map((a) => a.role), ['author', 'translator']);
      expect(details.seriesName, 'Saga');
      expect(details.seriesIndex, 2.5);
      expect(details.seriesIndexDisplay, '2.5');
      expect(details.seriesTotal, 3);
      expect(details.publishDate, '1965');
      expect(details.publishDatePrecision, 'year');
      expect(details.language, 'de');
      expect(details.tags, containsAll(['Fav', 'Sci-Fi']));
      expect(details.provenance['title'], 'reader');
      expect(details.locks, containsAll(['title', 'authors', 'seriesName']));

      // A later file update must not overwrite the reader's edit.
      repo.metadata.setFileFields('book-1', {'title': 'File Title'});
      expect(repo.loadBookDetails('book-1')!.title, 'New Title');
      expect(repo.searchBookIds('sci-fi'), contains('book-1'));
      expect(
        repo.listTags().map((t) => t.name),
        containsAll(['Fav', 'Sci-Fi']),
      );

      // Rename an author across books, then merge duplicate entries.
      final authors = repo.listAuthors();
      final jane = authors.firstWhere((a) => a.name == 'Jane Doe');
      expect(jane.count, 1);
      repo.metadata.renameAuthor(jane.id, 'Jane A. Doe');
      expect(repo.loadBooks().first.authors, ['Jane A. Doe']);
      final renamed = repo.listAuthors().firstWhere(
        (a) => a.name == 'Jane A. Doe',
      );
      final initial = repo.listAuthors().firstWhere((a) => a.name == 'J. Doe');
      repo.metadata.mergeAuthors(initial.id, renamed.id);
      expect(repo.listAuthors().map((a) => a.name), isNot(contains('J. Doe')));
      final book2 = repo.loadBooks().firstWhere((b) => b.id == 'book-2');
      expect(book2.authors, ['Jane A. Doe']);
    },
  );

  test('deleting a book keeps or removes the row, stats, and file', () async {
    final dir = await Directory.systemTemp.createTemp('ascbook_delete_test');
    addTearDown(() => dir.delete(recursive: true));
    final libraryDir = Directory('${dir.path}/library');
    libraryDir.createSync(recursive: true);
    final file = File('${libraryDir.path}/book-1.epub');
    file.writeAsStringSync('book bytes');

    final store = LibraryStore(dir);
    await store.load();
    addTearDown(store.close);
    store.add(
      BookRecord(
        id: 'book-1',
        title: 'Delete Me',
        authors: const ['Jane Doe'],
        format: BookFormat.epub,
        fileRelativePath: 'library/book-1.epub',
        originalFileName: 'delete-me.epub',
        fileSizeBytes: 10,
        sha256: 'deletehash',
        addedAt: DateTime(2026, 12, 17),
      ),
    );

    // Keep stats and file: the book hides and can be restored.
    await store.deleteBook('book-1', keepStats: true, deleteFile: false);
    expect(store.books, isEmpty);
    expect(store.containsHash('deletehash'), isFalse);
    expect(file.existsSync(), isTrue);
    expect(store.restoreBook('book-1'), isTrue);
    expect(store.books, hasLength(1));

    // Discard stats and delete the file: nothing stays.
    await store.deleteBook('book-1', keepStats: false, deleteFile: true);
    expect(store.books, isEmpty);
    expect(file.existsSync(), isFalse);
    expect(store.restoreBook('book-1'), isFalse);
  });
}
