import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:ascbook/features/annotations/book_note.dart';
import 'package:ascbook/features/backup/backup_isolate.dart';
import 'package:ascbook/features/backup/backup_service.dart';
import 'package:ascbook/features/backup/readest_hash.dart';
import 'package:ascbook/features/library/book_record.dart';
import 'package:ascbook/features/library/library_repository.dart';
import 'package:ascbook/features/library/library_store.dart';
import 'package:ascbook/features/reader/reading_position.dart';
import 'package:ascbook/features/settings/app_settings.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

typedef _Library = ({
  Directory root,
  LibraryStore store,
  LibraryRepository repository,
  AppSettingsController settings,
});

BookRecord _sampleBook(
  String id, {
  String title = 'The Backup Book',
  int fileSize = 10,
}) {
  return BookRecord(
    id: id,
    title: title,
    subtitle: 'A Subtitle',
    authors: const ['Jane Doe'],
    publisher: 'Test Press',
    language: 'en',
    publishedYear: 1965,
    description: 'A description',
    seriesName: 'Saga',
    seriesPosition: '2',
    format: BookFormat.epub,
    fileRelativePath: 'library/$id.epub',
    coverRelativePath: 'library/$id.epub-cover.jpg',
    originalFileName: 'backup-book.epub',
    fileSizeBytes: fileSize,
    sha256: 'src-hash-$id',
    addedAt: DateTime(2026, 12, 1),
    pageCount: 100,
  );
}

Future<_Library> _createLibrary() async {
  final root = await Directory.systemTemp.createTemp('ascbook_backup');
  final libraryDir = Directory(p.join(root.path, 'library'))
    ..createSync(recursive: true);
  await File(p.join(libraryDir.path, 'book-1.epub'))
      .writeAsString('epub bytes');
  await File(p.join(libraryDir.path, 'book-1.epub-cover.jpg'))
      .writeAsBytes([1, 2, 3]);
  final store = LibraryStore(root);
  await store.load();
  final repository = store.repository!;
  final record = _sampleBook('book-1');
  repository.insertBook(record);
  repository.setBookTags('book-1', ['Fav', 'Sci-Fi']);
  final collectionId = repository.createCollection('Read soon');
  repository.addBookToCollection(collectionId, 'book-1');
  repository.updateProgress(
    record.copyWith(
      lastOpenedAt: DateTime(2026, 12, 2),
      progress: 0.4,
      positionJson: {'cfi': 'epubcfi(/6/2)'},
    ),
  );
  repository.setBookSettings('book-1', {'fontScale': 1.4});
  store.db.raw.execute(
    "UPDATE reading_state SET status = 'finished', started_at = 1000, "
    "finished_at = 2000 WHERE book_id = 'book-1'",
  );
  repository.saveBookNotes('book-1', [
    BookNote(
      id: 'bm-1',
      type: BookNoteType.bookmark.value,
      cfi: 'epubcfi(/6/4)',
      positionJson: {'cfi': 'epubcfi(/6/4)'},
      note: 'Here',
      createdAt: 3000,
      updatedAt: 3000,
    ),
  ]);
  repository.recordPageEvent(
    bookId: 'book-1',
    page: 3,
    startTime: 1700000000,
    duration: 40,
    totalPages: 100,
  );
  repository.recordPageEvent(
    bookId: 'book-1',
    page: 4,
    startTime: 1700000045,
    duration: 30,
    totalPages: 100,
  );
  final settings = AppSettingsController();
  await settings.load(repository);
  settings.setAppThemeMode('dark');
  settings.setReaderThemeMode('light');
  settings.setLibraryViewMode('list');
  return (root: root, store: store, repository: repository, settings: settings);
}

Future<_Library> _createEmptyLibrary() async {
  final root = await Directory.systemTemp.createTemp('ascbook_restore');
  final store = LibraryStore(root);
  await store.load();
  final repository = store.repository!;
  final settings = AppSettingsController();
  await settings.load(repository);
  return (root: root, store: store, repository: repository, settings: settings);
}

Future<void> _cleanup(_Library library) async {
  library.store.close();
  await library.root.delete(recursive: true);
}

Uint8List _zipBytes(Archive archive) => ZipEncoder().encodeBytes(archive);

Future<File> _writeZip(String path, Archive archive) {
  return File(path).writeAsBytes(_zipBytes(archive));
}

Future<void> _writePayload(File file, int size, int seed) async {
  final sink = file.openWrite();
  final chunk = Uint8List(64 * 1024);
  var state = seed;
  for (var index = 0; index < chunk.length; index++) {
    state = (state * 1664525 + 1013904223) & 0xffffffff;
    chunk[index] = state >>> 24;
  }
  for (var written = 0; written < size; written += chunk.length) {
    sink.add(chunk);
  }
  await sink.close();
}

Future<void> _expectLibraryKept(_Library library) async {
  expect(library.repository.loadBooks(), hasLength(1));
  expect(
    await File(p.join(library.root.path, 'library/book-1.epub')).readAsString(),
    'epub bytes',
  );
}

void main() {
  test('partial MD5 matches Readest ranges and values', () async {
    expect(readestPartialMd5Ranges(0), isEmpty);
    expect(readestPartialMd5Ranges(500), [(0, 500)]);
    expect(readestPartialMd5Ranges(2048), [(0, 1024), (1024, 2048)]);
    expect(readestPartialMd5Ranges(5000), [
      (0, 1024),
      (1024, 2048),
      (4096, 5000),
    ]);

    final dir = await Directory.systemTemp.createTemp('ascbook_md5');
    addTearDown(() => dir.delete(recursive: true));
    final small = File(p.join(dir.path, 'small.bin'))
      ..writeAsBytesSync(utf8.encode('hello'));
    expect(
      await readestPartialMd5(small),
      md5.convert(utf8.encode('hello')).toString(),
    );

    // Bytes outside the sampled blocks do not change the partial hash.
    final first = File(p.join(dir.path, 'first.bin'))
      ..writeAsBytesSync(List<int>.filled(3000, 1));
    final second = File(p.join(dir.path, 'second.bin'))
      ..writeAsBytesSync([...List<int>.filled(3000, 1)]..[2500] = 9);
    expect(await readestPartialMd5(first), await readestPartialMd5(second));
    expect(readestFallbackMd5('a' * 32), 'a' * 32);
    expect(readestFallbackMd5('hash').length, 32);
  });

  test('creates and restores a Readest-compatible AscBook backup', () async {
    final source = await _createLibrary();
    addTearDown(() => _cleanup(source));
    final repository = source.repository;
    final service = BackupService(
      rootDirectory: source.root,
      repository: repository,
      settings: source.settings,
    );

    final summary = await service.createBackup();
    expect(summary.books, 1);
    expect(summary.events, 2);
    expect(summary.files, 2);
    expect(File(summary.path).existsSync(), isTrue);

    final md5 = repository.readestMd5ForBook('book-1')!;
    final archive = ZipDecoder().decodeBytes(
      File(summary.path).readAsBytesSync(),
    );
    final names = {for (final entry in archive) entry.name};
    expect(
      names,
      containsAll(['library.json', 'settings.json', 'statistics.json']),
    );
    expect(names, contains('$md5/config.json'));
    expect(names, contains('$md5/cover.jpg'));
    expect(
      names.any((name) => name.startsWith('$md5/') && name.endsWith('.epub')),
      isTrue,
    );

    final preview = await BackupService.inspect(File(summary.path));
    expect(preview.books, 1);
    expect(preview.events, 2);
    expect(preview.hasSettings, isTrue);
    expect(preview.hasStatistics, isTrue);
    expect(preview.hasBookFiles, isTrue);
    expect(preview.isReadest, isFalse);

    // Restore into an empty library and verify every portable piece of data.
    final target = await _createEmptyLibrary();
    addTearDown(() => _cleanup(target));
    final result = await BackupService(
      rootDirectory: target.root,
      repository: target.repository,
      settings: target.settings,
    ).restoreBackup(File(summary.path));
    expect(result.booksAdded, 1);
    expect(result.booksUpdated, 0);
    expect(result.booksSkipped, 0);
    expect(result.eventsImported, 2);
    expect(result.settingsRestored, isTrue);
    expect(result.replaced, isFalse);

    final details = target.repository.loadBookDetails('book-1')!;
    expect(details.title, 'The Backup Book');
    expect(details.subtitle, 'A Subtitle');
    expect(details.displayAuthors.map((a) => a.name), ['Jane Doe']);
    expect(details.publisher, 'Test Press');
    expect(details.seriesName, 'Saga');
    expect(details.status, 'finished');
    expect(details.progress, closeTo(0.4, 1e-9));
    expect(details.tags, containsAll(['Fav', 'Sci-Fi']));
    expect(details.collections.map((c) => c.name), contains('Read soon'));
    expect(details.totalActiveSeconds, 70);
    expect(details.sessionCount, 1);

    expect(target.repository.readestMd5ForBook('book-1'), md5);
    expect(jsonDecode(target.repository.getBookSettings('book-1')!), {
      'fontScale': 1.4,
    });
    final notes = target.repository.bookNotes('book-1');
    expect(notes, hasLength(1));
    expect(notes.first.isBookmark, isTrue);
    expect(notes.first.cfi, 'epubcfi(/6/4)');
    expect(notes.first.positionJson, {'cfi': 'epubcfi(/6/4)'});
    expect(notes.first.note, 'Here');
    expect(
      await File(p.join(target.root.path, 'library/book-1.epub'))
          .readAsString(),
      'epub bytes',
    );
    expect(
      await File(p.join(target.root.path, 'library/book-1.epub-cover.jpg'))
          .readAsBytes(),
      [1, 2, 3],
    );
    expect(target.settings.appThemeMode, 'dark');
    expect(target.settings.readerThemeMode, 'light');
    expect(target.settings.libraryPrefs.viewMode, 'list');
  });

  test('streams large book files through backup and restore', () async {
    const bookCount = 4;
    const bookSize = 12 * 1024 * 1024;
    final source = await _createEmptyLibrary();
    addTearDown(() => _cleanup(source));
    final libraryDirectory = Directory(p.join(source.root.path, 'library'));
    await libraryDirectory.create(recursive: true);
    final checksums = <String, String>{};

    for (var index = 0; index < bookCount; index++) {
      final id = 'large-$index';
      final file = File(p.join(libraryDirectory.path, '$id.epub'));
      await _writePayload(file, bookSize, index + 1);
      source.repository.insertBook(_sampleBook(id, fileSize: bookSize));
      checksums[id] = (await sha256.bind(file.openRead()).first).toString();
    }

    final backupProgress = <BackupProgress>[];
    final summary = await BackupService(
      rootDirectory: source.root,
      repository: source.repository,
      settings: source.settings,
    ).createBackup(onProgress: backupProgress.add);
    expect(backupProgress, isNotEmpty);
    expect(
      backupProgress.any((progress) => progress.currentItem != null),
      isTrue,
    );
    expect(backupProgress.last.completed, backupProgress.last.total);
    expect(summary.books, bookCount);
    expect(summary.files, bookCount);
    final preview = await BackupService.inspect(File(summary.path));
    expect(preview.books, bookCount);

    final target = await _createEmptyLibrary();
    addTearDown(() => _cleanup(target));
    final restoreProgress = <BackupProgress>[];
    final result = await BackupService(
      rootDirectory: target.root,
      repository: target.repository,
      settings: target.settings,
    ).restoreBackup(File(summary.path), onProgress: restoreProgress.add);
    expect(restoreProgress, isNotEmpty);
    expect(
      restoreProgress.any((progress) => progress.currentItem != null),
      isTrue,
    );
    expect(restoreProgress.last.completed, restoreProgress.last.total);
    expect(result.booksAdded, bookCount);

    for (var index = 0; index < bookCount; index++) {
      final id = 'large-$index';
      final restored = File(p.join(target.root.path, 'library/$id.epub'));
      expect(await restored.length(), bookSize);
      expect(
        (await sha256.bind(restored.openRead()).first).toString(),
        checksums[id],
      );
    }
  });

  test('restore runs on a background isolate', () async {
    final source = await _createLibrary();
    addTearDown(() => _cleanup(source));
    final summary = await BackupService(
      rootDirectory: source.root,
      repository: source.repository,
      settings: source.settings,
    ).createBackup();

    final data = await BackupIsolate.restore(
      rootPath: source.root.path,
      archivePath: summary.path,
      replace: false,
    );
    expect(data['error'], isNull);
    expect(data['isolate'], isNotNull);
    expect(data['isolate'], isNot(Isolate.current.debugName));
    expect(data['added'], 0);
    expect(data['updated'], 1);
  });

  test(
    'merge restore matches an existing book and keeps other books',
    () async {
      final source = await _createLibrary();
      addTearDown(() => _cleanup(source));
      final summary = await BackupService(
        rootDirectory: source.root,
        repository: source.repository,
        settings: source.settings,
      ).createBackup();

      final target = await _createEmptyLibrary();
      addTearDown(() => _cleanup(target));
      target.repository.insertBook(_sampleBook('local-id', title: 'Old Title'));
      target.repository.setReadestMd5(
        'local-id',
        source.repository.readestMd5ForBook('book-1')!,
      );
      // Merge keeps whichever metadata is newer; this copy is older.
      target.store.db.raw.execute(
        'UPDATE books SET metadata_updated_at = 1000 WHERE id = ?',
        ['local-id'],
      );

      final result = await BackupService(
        rootDirectory: target.root,
        repository: target.repository,
        settings: target.settings,
      ).restoreBackup(File(summary.path));

      expect(result.booksAdded, 0);
      expect(result.booksUpdated, 1);
      expect(target.repository.loadBooks().map((b) => b.id), ['local-id']);
      final details = target.repository.loadBookDetails('local-id')!;
      expect(details.title, 'The Backup Book');
      expect(details.status, 'finished');
      expect(details.fileRelativePath, 'library/local-id.epub');
      expect(
        await File(p.join(target.root.path, 'library/local-id.epub'))
            .readAsString(),
        'epub bytes',
      );
    },
  );

  test(
    'replace restore drops books that are absent from the archive',
    () async {
      final source = await _createLibrary();
      addTearDown(() => _cleanup(source));
      final summary = await BackupService(
        rootDirectory: source.root,
        repository: source.repository,
        settings: source.settings,
      ).createBackup();

      final target = await _createEmptyLibrary();
      addTearDown(() => _cleanup(target));
      target.repository.insertBook(_sampleBook('keep-me', title: 'Going Away'));

      final result = await BackupService(
        rootDirectory: target.root,
        repository: target.repository,
        settings: target.settings,
      ).restoreBackup(File(summary.path), mode: RestoreMode.replace);

      expect(result.replaced, isTrue);
      expect(result.booksAdded, 1);
      expect(target.repository.loadBooks().map((b) => b.id), ['book-1']);
      expect(target.repository.loadBookDetails('keep-me'), isNull);
      expect(
        File(p.join(target.root.path, 'library/keep-me.epub')).existsSync(),
        isFalse,
      );
    },
  );

  test('restores a native Readest backup with config and statistics', () async {
    final md5 = readestFallbackMd5('readest-book');
    final archive = Archive()
      ..add(
        ArchiveFile.string(
          BackupFiles.library,
          jsonEncode([
            {
              'hash': md5,
              'format': 'EPUB',
              'title': 'Readest Book',
              'sourceTitle': 'readest.epub',
              'author': 'Ada Lovelace, Grace Hopper',
              'tags': ['Classic'],
              'readingStatus': 'reading',
              'primaryLanguage': 'en',
              'createdAt': 1000,
              'updatedAt': 2000,
              'progress': [5, 10],
              'metadata': {'title': 'Readest Book'},
            },
          ]),
        ),
      )
      ..add(
        ArchiveFile.string(
          '$md5/${BackupFiles.config}',
          jsonEncode({
            'bookHash': md5,
            'progress': [5, 10],
            'location': 'epubcfi(/6/2)',
            'booknotes': [
              {
                'id': 'note-1',
                'type': 'bookmark',
                'cfi': 'epubcfi(/6/4)',
                'note': 'Readest note',
                'createdAt': 1500,
              },
            ],
          }),
        ),
      )
      ..add(
        ArchiveFile.bytes('$md5/readest.epub', utf8.encode('readest bytes')),
      )
      ..add(ArchiveFile.bytes('$md5/cover.jpg', [9, 8, 7]))
      ..add(
        ArchiveFile.string(
          BackupFiles.statistics,
          jsonEncode({
            'books': [
              {'bookMd5': md5, 'title': 'Readest Book'},
            ],
            'events': [
              {
                'bookMd5': md5,
                'page': 5,
                'startTime': 1700000000,
                'duration': 60,
                'totalPages': 10,
              },
            ],
          }),
        ),
      );

    final dir = await Directory.systemTemp.createTemp('ascbook_readest_zip');
    addTearDown(() => dir.delete(recursive: true));
    final file = await _writeZip(p.join(dir.path, 'readest.zip'), archive);
    final preview = await BackupService.inspect(file);
    expect(preview.books, 1);
    expect(preview.events, 1);
    expect(preview.hasSettings, isFalse);
    expect(preview.hasBookFiles, isTrue);
    expect(preview.isReadest, isTrue);

    final target = await _createEmptyLibrary();
    addTearDown(() => _cleanup(target));
    final result = await BackupService(
      rootDirectory: target.root,
      repository: target.repository,
      settings: target.settings,
    ).restoreBackup(file);

    expect(result.booksAdded, 1);
    expect(result.eventsImported, 1);
    expect(result.settingsRestored, isFalse);
    final books = target.repository.loadBooks();
    expect(books, hasLength(1));
    final details = target.repository.loadBookDetails(books.first.id)!;
    expect(details.title, 'Readest Book');
    expect(details.displayAuthors.map((a) => a.name), [
      'Ada Lovelace',
      'Grace Hopper',
    ]);
    expect(details.tags, contains('Classic'));
    expect(details.status, 'reading');
    expect(details.progress, closeTo(4 / 9, 1e-9));
    expect(details.totalActiveSeconds, 60);
    final notes = target.repository.bookNotes(books.first.id);
    expect(notes, hasLength(1));
    expect(notes.first.isBookmark, isTrue);
    expect(notes.first.cfi, 'epubcfi(/6/4)');
    expect(notes.first.note, 'Readest note');
    expect(
      await File(p.join(target.root.path, books.first.fileRelativePath))
          .readAsString(),
      'readest bytes',
    );
  });

  test('round-trips Readest bookmarks, highlights, and notes', () async {
    final md5 = readestFallbackMd5('all-notes');
    final booknotes = [
      {
        'id': 'bm',
        'type': 'bookmark',
        'cfi': 'epubcfi(/6/2)',
        'note': 'Bookmark',
        'createdAt': 1000,
        'updatedAt': 1000,
      },
      {
        'id': 'hl',
        'type': 'annotation',
        'cfi': 'epubcfi(/6/4,/1:0,/1:20)',
        'xpointer0': '/body/p/text().1',
        'text': 'A passage',
        'style': 'highlight',
        'color': 'green',
        'note': 'Important',
        'createdAt': 1100,
        'updatedAt': 1200,
        'customFlag': 'keep',
      },
      {
        'id': 'nt',
        'type': 'annotation',
        'cfi': 'epubcfi(/6/6)',
        'text': 'Another passage',
        'note': 'Just a note',
        'createdAt': 1300,
        'updatedAt': 1300,
      },
      {
        'id': 'ex',
        'type': 'excerpt',
        'cfi': 'epubcfi(/6/8)',
        'text': 'Copied text',
        'note': '',
        'createdAt': 1400,
        'updatedAt': 1400,
      },
      {
        'id': 'nk',
        'type': 'notebook',
        'cfi': 'epubcfi(/6/10)',
        'note': 'Notebook entry',
        'createdAt': 1500,
        'updatedAt': 1500,
      },
      {
        'id': 'ik',
        'type': 'ink',
        'cfi': 'epubcfi(/6/12)',
        'page': 3,
        'note': '',
        'ink': [
          {
            'points': [1, 2],
          },
        ],
        'createdAt': 1600,
        'updatedAt': 1600,
      },
    ];
    final archive = Archive()
      ..add(
        ArchiveFile.string(
          BackupFiles.library,
          jsonEncode([
            {
              'hash': md5,
              'format': 'EPUB',
              'title': 'Annotated Book',
              'author': 'Ada',
              'metadata': {'title': 'Annotated Book'},
            },
          ]),
        ),
      )
      ..add(
        ArchiveFile.string(
          '$md5/${BackupFiles.config}',
          jsonEncode({
            'schemaVersion': 3,
            'bookHash': md5,
            'booknotes': booknotes,
          }),
        ),
      )
      ..add(ArchiveFile.bytes('$md5/book.epub', utf8.encode('epub')));

    final dir = await Directory.systemTemp.createTemp('ascbook_notes_zip');
    addTearDown(() => dir.delete(recursive: true));
    final file = await _writeZip(p.join(dir.path, 'notes.zip'), archive);
    final target = await _createEmptyLibrary();
    addTearDown(() => _cleanup(target));
    await BackupService(
      rootDirectory: target.root,
      repository: target.repository,
      settings: target.settings,
    ).restoreBackup(file);

    final book = target.repository.loadBooks().single;
    final saved = target.repository.bookNotes(book.id);
    expect(
      saved.map((note) => note.id),
      containsAll(['bm', 'hl', 'nt', 'ex', 'nk', 'ik']),
    );
    final highlight = saved.firstWhere((note) => note.id == 'hl');
    expect(highlight.isHighlight, isTrue);
    expect(highlight.noteType, BookNoteType.annotation);
    expect(highlight.style, 'highlight');
    expect(highlight.color, 'green');
    expect(highlight.note, 'Important');
    expect(highlight.raw['customFlag'], 'keep');
    final ink = saved.firstWhere((note) => note.id == 'ik');
    expect(ink.noteType, BookNoteType.ink);
    expect(ink.page, 3);
    expect(ink.ink, isA<List>());

    final summary = await BackupService(
      rootDirectory: target.root,
      repository: target.repository,
      settings: target.settings,
    ).createBackup();
    final exportedArchive = ZipDecoder().decodeBytes(
      File(summary.path).readAsBytesSync(),
    );
    final configEntry = exportedArchive.files.firstWhere(
      (entry) => entry.name.endsWith('/config.json'),
    );
    final exported =
        (jsonDecode(utf8.decode(configEntry.readBytes()!)) as Map)['booknotes']
            as List;
    expect(exported, hasLength(6));
    final exportedHighlight =
        exported.firstWhere((note) => (note as Map)['id'] == 'hl') as Map;
    expect(exportedHighlight['type'], 'annotation');
    expect(exportedHighlight['style'], 'highlight');
    expect(exportedHighlight['color'], 'green');
    expect(exportedHighlight['note'], 'Important');
    expect(exportedHighlight.containsKey('positionJson'), isFalse);
    expect(exportedHighlight['customFlag'], 'keep');
  });

  test('restores the Readest page so the PDF reader can resume', () async {
    final md5 = readestFallbackMd5('readest-pdf');
    final archive = Archive()
      ..add(
        ArchiveFile.string(
          BackupFiles.library,
          jsonEncode([
            {
              'hash': md5,
              'format': 'PDF',
              'title': 'Readest PDF',
              'author': 'Ada',
              'progress': [12, 40],
              'metadata': {'title': 'Readest PDF'},
            },
          ]),
        ),
      )
      ..add(
        ArchiveFile.string(
          '$md5/${BackupFiles.config}',
          jsonEncode({
            'bookHash': md5,
            'progress': [12, 40],
          }),
        ),
      )
      ..add(ArchiveFile.bytes('$md5/book.pdf', utf8.encode('%PDF-1.4')));

    final dir = await Directory.systemTemp.createTemp('ascbook_readest_pdf');
    addTearDown(() => dir.delete(recursive: true));
    final file = await _writeZip(p.join(dir.path, 'pdf.zip'), archive);
    final target = await _createEmptyLibrary();
    addTearDown(() => _cleanup(target));
    await BackupService(
      rootDirectory: target.root,
      repository: target.repository,
      settings: target.settings,
    ).restoreBackup(file);

    final book = target.repository.loadBooks().single;
    expect(book.format, BookFormat.pdf);
    expect(book.positionJson?['page'], 12);
    expect(resumePageForPdf(book), 12);
  });

  test(
    'metadata-only backup omits book files but restores reading state',
    () async {
      final source = await _createLibrary();
      addTearDown(() => _cleanup(source));
      final summary = await BackupService(
        rootDirectory: source.root,
        repository: source.repository,
        settings: source.settings,
      ).createBackup(options: const BackupOptions(includeBooks: false));
      expect(summary.files, 0);
      expect(summary.includesBooks, isFalse);

      final archive = ZipDecoder().decodeBytes(
        File(summary.path).readAsBytesSync(),
      );
      final names = {for (final entry in archive) entry.name};
      expect(names.any((name) => name.endsWith('.epub')), isFalse);
      final md5 = source.repository.readestMd5ForBook('book-1')!;
      expect(names, contains('$md5/config.json'));
      final preview = await BackupService.inspect(File(summary.path));
      expect(preview.hasBookFiles, isFalse);

      // With no file in the archive, merge needs a matching local book.
      final result = await BackupService(
        rootDirectory: source.root,
        repository: source.repository,
        settings: source.settings,
      ).restoreBackup(File(summary.path));
      expect(result.booksAdded, 0);
      expect(result.booksUpdated, 1);
      await _expectLibraryKept(source);
    },
  );

  test('rejects invalid archives without changing the library', () async {
    final source = await _createLibrary();
    addTearDown(() => _cleanup(source));
    final dir = await Directory.systemTemp.createTemp('ascbook_invalid_zip');
    addTearDown(() => dir.delete(recursive: true));

    final unrelated = await _writeZip(
      p.join(dir.path, 'unrelated.zip'),
      Archive()..add(ArchiveFile.string('notes.txt', 'nothing here')),
    );
    final corrupt = File(p.join(dir.path, 'corrupt.zip'))
      ..writeAsStringSync('not a zip file');
    final unsafe = await _writeZip(
      p.join(dir.path, 'unsafe.zip'),
      Archive()
        ..add(ArchiveFile.string(BackupFiles.library, '[]'))
        ..add(ArchiveFile.string('../escape.json', '{}')),
    );

    final service = BackupService(
      rootDirectory: source.root,
      repository: source.repository,
      settings: source.settings,
    );
    for (final file in [unrelated, corrupt, unsafe]) {
      expect(
        () => BackupService.inspect(file),
        throwsA(isA<BackupFormatException>()),
      );
      expect(
        () => service.restoreBackup(file),
        throwsA(isA<BackupFormatException>()),
      );
    }
    await _expectLibraryKept(source);
  });
}
