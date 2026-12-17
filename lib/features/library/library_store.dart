import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'book_record.dart';

/// Owns the on-disk library index: a JSON manifest of [BookRecord]s in the app
/// documents directory. Book files live under `library/`.
///
/// This is the phase-1 store; the Drift/SQLite schema in docs/09 replaces it
/// without changing [BookRecord].
class LibraryStore {
  LibraryStore(this.rootDirectory);

  /// App documents directory. Book files are stored under `library/` inside it.
  final Directory rootDirectory;

  final List<BookRecord> _books = [];

  List<BookRecord> get books => List.unmodifiable(_books);

  Directory get libraryDirectory =>
      Directory(p.join(rootDirectory.path, 'library'));

  File get _indexFile => File(p.join(rootDirectory.path, 'library_index.json'));

  Future<void> load() async {
    _books.clear();
    final index = _indexFile;
    if (!await index.exists()) return;
    final decoded = jsonDecode(await index.readAsString());
    if (decoded is! List<dynamic>) return;
    for (final entry in decoded) {
      if (entry is Map<String, dynamic>) {
        try {
          _books.add(BookRecord.fromJson(entry));
        } on Object {
          // Skip a corrupt entry rather than losing the whole library.
          continue;
        }
      }
    }
  }

  Future<void> save() async {
    await rootDirectory.create(recursive: true);
    final payload = jsonEncode(_books.map((b) => b.toJson()).toList());
    final temp = File('${_indexFile.path}.tmp');
    await temp.writeAsString(payload);
    await temp.rename(_indexFile.path);
  }

  void add(BookRecord book) => _books.add(book);

  void replace(BookRecord book) {
    final index = _books.indexWhere((b) => b.id == book.id);
    if (index >= 0) _books[index] = book;
  }

  void remove(String id) => _books.removeWhere((b) => b.id == id);

  bool containsHash(String sha256) =>
      sha256.isNotEmpty && _books.any((b) => b.sha256 == sha256);
}
