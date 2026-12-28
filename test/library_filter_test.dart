import 'package:ascbook/core/db/app_database.dart';
import 'package:ascbook/features/library/book_record.dart';
import 'package:ascbook/features/library/library_filter.dart';
import 'package:ascbook/features/library/library_repository.dart';
import 'package:ascbook/features/settings/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';

BookRecord makeBook(
  String id, {
  String? title,
  List<String> authors = const ['Jane Doe'],
  String? seriesName,
  double? seriesIndex,
  String status = 'unread',
  Set<String> tags = const {},
  Set<String> collections = const {},
  BookFormat format = BookFormat.epub,
  double progress = 0,
  int? publishedYear,
  int fileSize = 100,
  DateTime? addedAt,
  DateTime? lastOpenedAt,
}) {
  return BookRecord(
    id: id,
    title: title ?? 'Title $id',
    authors: authors,
    format: format,
    fileRelativePath: 'library/$id.epub',
    originalFileName: '$id.epub',
    fileSizeBytes: fileSize,
    sha256: 'hash-$id',
    addedAt: addedAt ?? DateTime(2026, 1, 1),
    seriesName: seriesName,
    seriesIndex: seriesIndex,
    status: status,
    tags: tags.toList(),
    collectionIds: collections.toList(),
    progress: progress,
    publishedYear: publishedYear,
    lastOpenedAt: lastOpenedAt,
  );
}

void main() {
  test('search and filters combine across fields', () {
    final books = [
      makeBook(
        '1',
        title: 'The Hobbit',
        authors: const ['Tolkien'],
        seriesName: 'Middle-earth',
        status: 'reading',
        tags: {'Fantasy'},
        collections: {'favorites'},
        progress: 0.5,
      ),
      makeBook(
        '2',
        title: 'Dune',
        authors: const ['Herbert'],
        status: 'finished',
        tags: {'Sci-Fi'},
        format: BookFormat.pdf,
      ),
      makeBook(
        '3',
        title: 'El Quijote',
        authors: const ['Cervantes'],
        status: 'unread',
        tags: {'Classic'},
      ),
    ];

    // Search matches title, author, series, and tag, ignoring case.
    expect(
      applyLibraryFilter(books, const LibraryFilter(query: 'hobbit')).length,
      1,
    );
    expect(
      applyLibraryFilter(
        books,
        const LibraryFilter(query: 'cervantes'),
      ).single.id,
      '3',
    );
    expect(
      applyLibraryFilter(books, const LibraryFilter(query: 'middle')).single.id,
      '1',
    );
    expect(
      applyLibraryFilter(books, const LibraryFilter(query: 'sci-fi')).single.id,
      '2',
    );

    // Filters combine.
    final combined = applyLibraryFilter(
      books,
      const LibraryFilter(
        status: 'reading',
        format: BookFormat.epub,
        collectionId: 'favorites',
        tag: 'fantasy',
        author: 'tolkien',
      ),
    );
    expect(combined.single.id, '1');

    expect(
      applyLibraryFilter(
        books,
        const LibraryFilter(status: 'finished'),
      ).single.id,
      '2',
    );
    expect(
      applyLibraryFilter(
        books,
        const LibraryFilter(format: BookFormat.pdf),
      ).single.id,
      '2',
    );
    expect(
      applyLibraryFilter(books, const LibraryFilter(tag: 'Classic')).single.id,
      '3',
    );
    expect(const LibraryFilter().isActive, isFalse);
    expect(const LibraryFilter(status: 'reading').isActive, isTrue);
  });

  test('series filter keeps only books in that series', () {
    final books = [
      makeBook('1', seriesName: 'Saga', seriesIndex: 1),
      makeBook('2', seriesName: 'saga', seriesIndex: 2),
      makeBook('3', seriesName: 'Chronicles'),
      makeBook('4'),
    ];
    final inSaga = applyLibraryFilter(
      books,
      const LibraryFilter(series: 'Saga'),
    );
    expect(inSaga.map((book) => book.id), ['1', '2']);
    expect(const LibraryFilter(series: 'Saga').isActive, isTrue);
  });

  test('sorting covers title, series, recent, published, and size', () {
    final a = makeBook(
      'a',
      title: 'The Alpha',
      seriesName: 'Saga',
      seriesIndex: 2,
      addedAt: DateTime(2026, 1, 1),
      publishedYear: 2000,
      fileSize: 50,
    );
    final b = makeBook(
      'b',
      title: 'Beta',
      seriesName: 'Saga',
      seriesIndex: 1,
      addedAt: DateTime(2026, 2, 1),
      publishedYear: 1990,
      fileSize: 300,
      lastOpenedAt: DateTime(2026, 3, 1),
    );
    final c = makeBook(
      'c',
      title: 'Gamma',
      addedAt: DateTime(2026, 3, 1),
      publishedYear: 2010,
      fileSize: 150,
      progress: 0.8,
    );

    List<String> ids(List<BookRecord> list) => [for (final b in list) b.id];

    expect(ids(sortLibraryBooks([a, b, c], LibrarySort.title)), [
      'a',
      'b',
      'c',
    ]);
    expect(ids(sortLibraryBooks([c, a, b], LibrarySort.added)), [
      'c',
      'b',
      'a',
    ]);
    expect(ids(sortLibraryBooks([a, c, b], LibrarySort.series)), [
      'b',
      'a',
      'c',
    ]);
    expect(ids(sortLibraryBooks([c, a, b], LibrarySort.recent)), [
      'b',
      'a',
      'c',
    ]);
    expect(ids(sortLibraryBooks([a, b, c], LibrarySort.published)), [
      'c',
      'a',
      'b',
    ]);
    expect(ids(sortLibraryBooks([a, b, c], LibrarySort.size)), ['b', 'c', 'a']);
    expect(ids(sortLibraryBooks([a, b, c], LibrarySort.progress)), [
      'c',
      'a',
      'b',
    ]);
  });

  test('library prefs persist, and loaded books carry filter data', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final repo = LibraryRepository(db);
    repo.insertBook(
      makeBook(
        '1',
        title: 'Tagged Book',
        status: 'reading',
        tags: {'Fantasy'},
        collections: {'fav'},
      ),
    );
    final collectionId = repo.createCollection('Favourites');
    repo.addBookToCollection(collectionId, '1');
    repo.setBookTags('1', ['Fantasy']);
    final loaded = repo.loadBooks().single;
    expect(loaded.status, 'unread');
    expect(loaded.tags, ['Fantasy']);
    expect(loaded.collectionIds, [collectionId]);

    final settings = AppSettingsController();
    await settings.load(repo);
    expect(settings.libraryPrefs.viewMode, 'grid');
    expect(settings.libraryPrefs.sort, 'recent');
    settings.setLibraryViewMode('list');
    settings.setLibraryListSize(96);
    settings.setLibraryColumns(6);
    settings.setLibraryCoverOnly(true);
    settings.setLibrarySort('title');

    final reloaded = AppSettingsController();
    await reloaded.load(repo);
    expect(reloaded.libraryPrefs.viewMode, 'list');
    expect(reloaded.libraryPrefs.listSize, 96);
    expect(reloaded.libraryPrefs.gridColumns, 6);
    expect(reloaded.libraryPrefs.gridCoverOnly, isTrue);
    expect(reloaded.libraryPrefs.sort, 'title');
  });
}
