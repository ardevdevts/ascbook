import 'package:galley/galley.dart';

import '../../l10n/strings.dart';
import 'book_metadata.dart';
import 'metadata_probe.dart';

/// Reads EPUB metadata and the embedded cover with Galley.
class EpubProbe implements MetadataProbe {
  const EpubProbe();

  @override
  Future<ProbedBook> probe(String filePath) async {
    final info = await EpubBook.readInfo(filePath, withCover: true);
    if (info.drmProtected) {
      throw const MetadataProbeException(AppStrings.drmProtected);
    }
    final metadata = info.metadata;
    final cover = info.coverImage;

    return ProbedBook(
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
        isbn: normalizeText(metadata.isbn),
      ),
      cover: (cover != null && cover.isRaster)
          ? BookCover(
              bytes: cover.bytes,
              extension: extensionForMediaType(cover.mediaType),
            )
          : null,
    );
  }
}
