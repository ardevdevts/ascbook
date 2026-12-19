import 'dart:io';

import 'package:path/path.dart' as p;

import 'book_record.dart';

/// Builds a transient [BookRecord] for a file opened from outside the
/// library, or null when [path] is missing or unsupported.
///
/// The record is never stored. [BookRecord.fileRelativePath] holds the
/// absolute path: readers join it with the library root, and an absolute
/// segment replaces that root, so the file opens in place while dictionaries
/// and settings stay in the library.
Future<BookRecord?> externalDocumentRecord(String path) async {
  final file = File(path);
  try {
    if (!await file.exists()) return null;
    final format = bookFormatForExtension(p.extension(path));
    if (format == null) return null;
    final stat = await file.stat();
    final name = p.basename(path);
    return BookRecord(
      id: 'external:${p.normalize(p.absolute(path))}',
      title: p.basenameWithoutExtension(name),
      authors: const [],
      format: format,
      fileRelativePath: p.absolute(path),
      originalFileName: name,
      fileSizeBytes: stat.size,
      sha256: '',
      addedAt: stat.modified,
    );
  } on FileSystemException {
    return null;
  }
}
