import 'dart:io';

import 'package:path/path.dart' as p;

import '../metadata/epub_probe.dart';
import 'book_record.dart';
import 'library_store.dart';

/// Outcome of one collection detection pass over the library.
class CollectionScanResult {
  const CollectionScanResult({
    required this.scanned,
    required this.updatedBooks,
    required this.newLinks,
  });

  /// EPUB files that could be opened and read.
  final int scanned;

  /// Books that got at least one new collection link.
  final int updatedBooks;

  /// New book-collection links added.
  final int newLinks;
}

/// Reads collection names from every stored EPUB and links matching books.
///
/// Existing links stay. Collections match by name, ignoring case, and new
/// collections are created as needed. PDF books are skipped.
Future<CollectionScanResult> detectBookCollections(
  LibraryStore store, {
  void Function(int done, int total)? onProgress,
}) async {
  final books = store.books;
  final repository = store.repository;
  if (repository == null) {
    return const CollectionScanResult(scanned: 0, updatedBooks: 0, newLinks: 0);
  }
  var scanned = 0;
  var updatedBooks = 0;
  var newLinks = 0;
  for (var i = 0; i < books.length; i++) {
    onProgress?.call(i, books.length);
    final book = books[i];
    if (book.format != BookFormat.epub) continue;
    final file = File(p.join(store.rootDirectory.path, book.fileRelativePath));
    if (!await file.exists()) continue;
    scanned++;
    final List<String> names;
    try {
      names = await readEpubCollections(file.path);
    } on Object {
      continue;
    }
    if (names.isEmpty) continue;
    final added = repository.attachDetectedCollections(book.id, names);
    if (added > 0) {
      updatedBooks++;
      newLinks += added;
    }
  }
  onProgress?.call(books.length, books.length);
  if (updatedBooks > 0) store.reload();
  return CollectionScanResult(
    scanned: scanned,
    updatedBooks: updatedBooks,
    newLinks: newLinks,
  );
}
