import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../l10n/strings.dart';
import '../metadata/book_metadata.dart';
import '../metadata/epub_probe.dart';
import '../metadata/metadata_probe.dart';
import '../metadata/pdf_probe.dart';
import 'book_record.dart';
import 'library_store.dart';

/// Finds supported book files inside [folderPath] recursively, sorted by path.
Future<List<String>> findSupportedBookFiles(String folderPath) async {
  final root = Directory(folderPath);
  if (!await root.exists()) return const [];
  final files = <String>[];
  await for (final entity in root.list(
    recursive: true,
    followLinks: false,
  )) {
    if (entity is! File) continue;
    final extension = p.extension(entity.path).toLowerCase();
    if (extension == '.epub' || extension == '.pdf') {
      files.add(entity.path);
    }
  }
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
  });

  final BookRecord? book;
  final String? errorMessage;
  final bool isDuplicate;
  final ProbedBook? probed;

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
  };

  final LibraryStore _store;
  final Map<BookFormat, MetadataProbe> _probes;

  static const _uuid = Uuid();

  Future<ImportResult> importFile(String sourcePath) async {
    final extension = p.extension(sourcePath).toLowerCase();
    final format = switch (extension) {
      '.epub' => BookFormat.epub,
      '.pdf' => BookFormat.pdf,
      _ => null,
    };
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
      final probed = await probe.probe(destination.path);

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
      await destination.delete();
      return ImportResult(errorMessage: error.message);
    } on Object catch (error) {
      await destination.delete();
      return ImportResult(errorMessage: '${AppStrings.importFailed}: $error');
    }
  }

  Future<String> _hashFile(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }
}
