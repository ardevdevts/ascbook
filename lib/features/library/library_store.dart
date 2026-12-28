import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../core/db/app_database.dart';
import '../metadata/book_metadata.dart';
import 'book_record.dart';
import 'library_location.dart';
import 'library_repository.dart';
import 'reading_status.dart';

/// Owns the library index backed by SQLite (`.ascbook/library.db`).
///
/// Book files and covers stay under `library/` in [rootDirectory]. A legacy
/// `library_index.json` is imported once on first open.
class LibraryStore {
  LibraryStore(this.rootDirectory);

  /// Library root folder. The database lives in `.ascbook/` inside it and
  /// book files live under `library/`.
  Directory rootDirectory;

  final List<BookRecord> _books = [];

  AppDatabase? _db;
  LibraryRepository? _repository;

  List<BookRecord> get books => List.unmodifiable(_books);

  LibraryRepository? get repository => _repository;

  Directory get libraryDirectory =>
      Directory(p.join(rootDirectory.path, 'library'));

  File get _legacyIndexFile =>
      File(p.join(rootDirectory.path, 'library_index.json'));

  Future<void> load() async {
    _books.clear();
    final db = AppDatabase.open(rootDirectory);
    _db = db;
    final repository = LibraryRepository(db);
    _repository = repository;

    await _migrateLegacyIndex(repository);
    repository.markAbandonedBooks();

    _books.addAll(repository.loadBooks());
  }

  Future<void> _migrateLegacyIndex(LibraryRepository repository) async {
    final legacy = _legacyIndexFile;
    if (!await legacy.exists()) return;
    // Only migrate when the database has no books yet.
    final existing = db.raw.select('SELECT COUNT(*) AS c FROM books');
    if ((existing.first['c'] as num).toInt() > 0) return;
    try {
      final decoded = jsonDecode(await legacy.readAsString());
      if (decoded is! List<dynamic>) return;
      db.transaction(() {
        for (final entry in decoded) {
          if (entry is! Map<String, dynamic>) continue;
          try {
            final record = BookRecord.fromJson(entry);
            repository.insertBook(record);
          } on Object {
            // Skip a corrupt entry rather than losing the whole library.
          }
        }
      });
      await legacy.rename('${legacy.path}.migrated');
    } on Object {
      // Leave the legacy file in place if it cannot be read.
    }
  }

  AppDatabase get db {
    final value = _db;
    if (value == null) {
      throw StateError('LibraryStore.load() must run before using the store');
    }
    return value;
  }

  /// Kept for callers of the old JSON store; SQLite writes commit at once.
  Future<void> save() async {}

  void add(BookRecord book, {ProbedBook? probed}) {
    _repository!.insertBook(book, probed: probed);
    _books.add(
      book.copyWith(
        status: automaticStatusForProgress(book.progress, 'unread'),
      ),
    );
  }

  /// Reloads the in-memory list after metadata or entity changes.
  void reload() {
    final repository = _repository;
    if (repository == null) return;
    repository.markAbandonedBooks();
    _books
      ..clear()
      ..addAll(repository.loadBooks());
  }

  void replace(BookRecord book) {
    final index = _books.indexWhere((b) => b.id == book.id);
    final status = _repository!.updateProgress(book);
    final updated = book.copyWith(status: status);
    if (index >= 0) _books[index] = updated;
  }

  /// Soft-deletes the book: the row and stats stay for a later re-import.
  void remove(String id) {
    _repository!.softDeleteBook(id);
    _books.removeWhere((b) => b.id == id);
  }

  /// Deletes a book with the reader's choices (FR-LIB-09).
  ///
  /// [keepStats] keeps the row (soft delete) so stats survive a later import.
  /// [deleteFile] removes the copied book file and its cover from the library
  /// folder.
  Future<void> deleteBook(
    String id, {
    required bool keepStats,
    required bool deleteFile,
  }) async {
    final repository = _repository!;
    final index = _books.indexWhere((b) => b.id == id);
    final book = index < 0 ? null : _books[index];
    if (keepStats) {
      repository.softDeleteBook(id);
    } else {
      repository.hardDeleteBook(id);
    }
    _books.removeWhere((b) => b.id == id);
    if (deleteFile && book != null) {
      await _deleteRelative(book.fileRelativePath);
      final cover = book.coverRelativePath;
      if (cover != null) await _deleteRelative(cover);
    }
  }

  bool restoreBook(String id) {
    final restored = _repository!.restoreBook(id);
    if (restored) reload();
    return restored;
  }

  Future<void> _deleteRelative(String relativePath) async {
    final file = File(p.join(rootDirectory.path, relativePath));
    if (await file.exists()) await file.delete();
  }

  bool containsHash(String sha256) {
    if (sha256.isEmpty) return false;
    final repository = _repository;
    if (repository != null) return repository.containsFingerprint(sha256);
    return _books.any((b) => b.sha256 == sha256);
  }

  /// Total bytes used by the database and copied book files.
  Future<int> usedSpaceBytes() async {
    var total = 0;
    for (final directory in [
      libraryDirectory,
      Directory(p.join(rootDirectory.path, '.ascbook')),
    ]) {
      if (!await directory.exists()) continue;
      try {
        await for (final entity in directory.list(
          recursive: true,
          followLinks: false,
        )) {
          if (entity is File) total += await entity.length();
        }
      } on Object {
        // Ignore unreadable files in the total.
      }
    }
    return total;
  }

  /// Copies library data to [newRoot] and reopens the library there.
  Future<void> moveTo(Directory newRoot) async {
    if (p.equals(rootDirectory.path, newRoot.path)) return;
    await newRoot.create(recursive: true);
    try {
      for (final name in const ['.ascbook', 'library']) {
        final source = Directory(p.join(rootDirectory.path, name));
        if (!await source.exists()) continue;
        await _copyDirectory(source, Directory(p.join(newRoot.path, name)));
      }
    } on Object {
      throw const FileSystemException('Could not copy the library.');
    }
    close();
    rootDirectory = newRoot;
    await LibraryLocation.savePath(newRoot.path);
    await load();
  }

  /// Switches to [newRoot] without copying existing data.
  Future<void> switchTo(Directory newRoot) async {
    if (p.equals(rootDirectory.path, newRoot.path)) return;
    await newRoot.create(recursive: true);
    close();
    rootDirectory = newRoot;
    await LibraryLocation.savePath(newRoot.path);
    await load();
  }

  Future<void> _copyDirectory(Directory source, Directory target) async {
    await target.create(recursive: true);
    await for (final entity in source.list(followLinks: false)) {
      final name = p.basename(entity.path);
      final destination = p.join(target.path, name);
      if (entity is Directory) {
        await _copyDirectory(entity, Directory(destination));
      } else if (entity is File) {
        await entity.copy(destination);
      }
    }
  }

  /// Deletes every copied book file, the database, dictionaries, and settings.
  Future<void> deleteAllData() async {
    close();
    for (final name in const ['.ascbook', 'library']) {
      final directory = Directory(p.join(rootDirectory.path, name));
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    }
    await load();
  }

  void close() {
    _db?.close();
    _db = null;
    _repository = null;
  }
}
