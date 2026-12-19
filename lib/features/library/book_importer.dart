import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../l10n/strings.dart';
import '../metadata/book_metadata.dart';
import '../metadata/epub_probe.dart';
import '../metadata/metadata_probe.dart';
import '../metadata/pdf_probe.dart';
import '../metadata/text_probe.dart';
import 'book_record.dart';
import 'library_store.dart';

/// Finds supported book files inside [folderPath] recursively, sorted by path.
///
/// Hidden folders (`.ascbook`, `.git`, and similar) are skipped so importing a
/// library or project folder does not pull in its data files.
Future<List<String>> findSupportedBookFiles(String folderPath) async {
  final root = Directory(folderPath);
  if (!await root.exists()) return const [];
  final files = <String>[];
  Future<void> walk(Directory directory) async {
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is Directory) {
        if (p.basename(entity.path).startsWith('.')) continue;
        await walk(entity);
      } else if (entity is File &&
          isSupportedBookExtension(p.extension(entity.path))) {
        files.add(entity.path);
      }
    }
  }

  await walk(root);
  files.sort();
  return files;
}

/// Outcome of importing one picked file.
class ImportResult {
  const ImportResult({
    this.book,
    this.errorMessage,
    this.isDuplicate = false,
    this.probed,
    this.requiresPassword = false,
    this.wrongPassword = false,
  });

  final BookRecord? book;
  final String? errorMessage;
  final bool isDuplicate;
  final ProbedBook? probed;
  final bool requiresPassword;
  final bool wrongPassword;

  bool get isSuccess => book != null;
}

/// Copies a picked file into the library, fingerprints it, and probes its
/// metadata and cover through the format's [MetadataProbe].
class BookImporter {
  BookImporter(this._store, {Map<BookFormat, MetadataProbe>? probes})
    : _probes = probes ?? defaultProbes;

  static const Map<BookFormat, MetadataProbe> defaultProbes = {
    BookFormat.epub: EpubProbe(),
    BookFormat.pdf: PdfProbe(),
    BookFormat.text: TextProbe(),
  };

  final LibraryStore _store;
  final Map<BookFormat, MetadataProbe> _probes;

  static const _uuid = Uuid();

  Future<ImportResult> importFile(String sourcePath, {String? password}) async {
    final extension = p.extension(sourcePath).toLowerCase();
    final format = bookFormatForExtension(extension);
    if (format == null) {
      return const ImportResult(errorMessage: AppStrings.unsupportedFile);
    }

    final source = File(sourcePath);
    if (!await source.exists()) {
      return const ImportResult(errorMessage: AppStrings.importFailed);
    }

    final id = _uuid.v4();
    final libraryDir = _store.libraryDirectory;
    await libraryDir.create(recursive: true);
    final storedName = '$id$extension';
    final destination = File(p.join(libraryDir.path, storedName));
    await source.copy(destination.path);

    final originalFileName = p.basename(sourcePath);

    try {
      final sha256Hex = await _hashFile(destination);
      if (_store.containsHash(sha256Hex)) {
        await destination.delete();
        return const ImportResult(isDuplicate: true);
      }
      final size = await destination.length();
      final probe = _probes[format];
      if (probe == null) {
        await destination.delete();
        return const ImportResult(errorMessage: AppStrings.unsupportedFile);
      }
      final probed = await probe.probe(destination.path, password: password);

      String? coverRelativePath;
      final cover = probed.cover;
      if (cover != null) {
        final coverName = '$storedName-cover${cover.extension}';
        final coverFile = File(p.join(libraryDir.path, coverName));
        await coverFile.writeAsBytes(cover.bytes, flush: true);
        coverRelativePath = p.join('library', coverName);
      }

      final metadata = probed.metadata;
      final record = BookRecord(
        id: id,
        title:
            normalizeText(metadata.title) ??
            p.basenameWithoutExtension(originalFileName),
        subtitle: normalizeText(metadata.subtitle),
        authors: [
          for (final author in metadata.authors)
            if (normalizeText(author) != null) author.trim(),
        ],
        publisher: normalizeText(metadata.publisher),
        language: normalizeText(metadata.language),
        publishedYear: metadata.publishedYear,
        description: normalizeText(metadata.description),
        seriesName: normalizeText(metadata.seriesName),
        seriesPosition: normalizeText(metadata.seriesPosition),
        isbn: normalizeText(metadata.isbn),
        format: format,
        fileRelativePath: p.join('library', storedName),
        coverRelativePath: coverRelativePath,
        originalFileName: originalFileName,
        fileSizeBytes: size,
        sha256: sha256Hex,
        wordCount: probed.wordCount,
        pageCount: probed.pageCount,
        addedAt: DateTime.now(),
      );
      return ImportResult(book: record, probed: probed);
    } on MetadataProbeException catch (error) {
      await _deleteIfExists(destination);
      return ImportResult(
        errorMessage: error.message,
        requiresPassword: error.needsPassword,
        wrongPassword: error.wrongPassword,
      );
    } on Object catch (error) {
      await _deleteIfExists(destination);
      return ImportResult(errorMessage: '${AppStrings.importFailed}: $error');
    }
  }

  Future<void> _deleteIfExists(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on Object {
      // Best effort cleanup; no book row is created from this file.
    }
  }

  Future<String> _hashFile(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }
}
