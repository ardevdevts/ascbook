import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:galley/galley.dart';
import 'package:image/image.dart' as img;

import '../../l10n/strings.dart';
import 'book_metadata.dart';
import 'metadata_probe.dart';
import 'metadata_rules.dart';

/// Reads only the EPUB collection names (series and sets) from the OPF.
///
/// Lighter than [EpubProbe.probe]: it skips the cover and word count.
Future<List<String>> readEpubCollections(String filePath) async {
  final info = await EpubBook.readInfo(filePath, withCover: false);
  return [
    for (final collection in info.metadata.collections)
      if (cleanText(collection.name) != null) cleanText(collection.name)!,
  ];
}

/// Reads EPUB metadata and the embedded cover with Galley.
class EpubProbe implements MetadataProbe {
  const EpubProbe();

  @override
  Future<ProbedBook> probe(String filePath, {String? password}) async {
    final info = await EpubBook.readInfo(filePath, withCover: true);
    if (info.drmProtected) {
      throw const MetadataProbeException(AppStrings.drmProtected);
    }
    final metadata = info.metadata;
    final cover = info.coverImage;

    final wordCount = await _countWords(filePath);
    Uint8List? coverBytes;
    if (cover != null && cover.isRaster) {
      final bytes = cover.bytes;
      coverBytes = await Isolate.run(() => _downscaleCoverBytes(bytes));
    }

    return ProbedBook(
      wordCount: wordCount,
      metadata: BookMetadata(
        title: normalizeText(metadata.title),
        subtitle: normalizeText(metadata.subtitle),
        authors: [
          for (final author in metadata.authors)
            if (normalizeText(author.name) != null) author.name.trim(),
        ],
        publisher: normalizeText(metadata.publisher),
        language: normalizeText(metadata.language),
        publishedYear: parseYear(metadata.date?.raw),
        description: normalizeText(metadata.descriptionText),
        seriesName: normalizeText(metadata.series?.name),
        seriesPosition: normalizeText(metadata.series?.positionLabel),
        seriesIndex: metadata.series?.position,
        isbn: normalizeText(metadata.isbn),
        subjects: [
          for (final subject in metadata.subjects)
            if (cleanText(subject.label) != null) cleanText(subject.label)!,
        ],
        collections: [
          for (final collection in metadata.collections)
            if (cleanText(collection.name) != null) cleanText(collection.name)!,
        ],
        identifiers: [
          for (final id in metadata.identifiers)
            if (normalizeIdentifier(id.value).isNotEmpty)
              BookIdentifier(
                scheme: identifierScheme(id.rawScheme, id.value),
                value: id.value.trim(),
                normalized: normalizeIdentifier(id.value),
                isValid: _isbnValid(
                  identifierScheme(id.rawScheme, id.value),
                  normalizeIdentifier(id.value),
                ),
              ),
        ],
      ),
      cover: coverBytes == null
          ? null
          : BookCover(bytes: coverBytes, extension: '.jpg'),
    );
  }

  /// Counts words across linear spine documents (FR-MET-04).
  Future<int?> _countWords(String filePath) async {
    EpubBook? book;
    try {
      book = await EpubBook.open(filePath);
      var words = 0;
      for (final spineItem in book.spine.items) {
        if (!spineItem.linear) continue;
        final item = spineItem.item;
        if (!item.mediaType.contains('html')) continue;
        final raw = await book.resourceText(item.path);
        final text = raw
            .replaceAll(
              RegExp(
                r'<(script|style|nav)\b[^>]*>[\s\S]*?</\1>',
                caseSensitive: false,
              ),
              ' ',
            )
            .replaceAll(RegExp(r'<[^>]*>'), ' ');
        words += RegExp(
          r'[\p{L}\p{N}]+',
          unicode: true,
        ).allMatches(text).length;
      }
      return words;
    } on Object {
      return null;
    } finally {
      await book?.close();
    }
  }

  bool? _isbnValid(String scheme, String normalized) {
    if (scheme == 'isbn13') return isValidIsbn13(normalized);
    if (scheme == 'isbn10') return isValidIsbn10(normalized);
    return null;
  }
}

/// Longest side (px) a downscaled cover may have.
const int _maxCoverSide = 1000;

/// Returns [bytes] downscaled so embedded covers do not cost megabytes of
/// memory when decoded for display. Runs off the UI isolate.
Uint8List _downscaleCoverBytes(Uint8List bytes) {
  final image = img.decodeImage(bytes);
  if (image == null) return bytes;
  final side = math.max(image.width, image.height).toDouble();
  if (side <= _maxCoverSide) return bytes;
  final scale = _maxCoverSide / side;
  final resized = img.copyResize(
    image,
    width: (image.width * scale).round(),
    height: (image.height * scale).round(),
  );
  return img.encodeJpg(resized, quality: 85);
}
