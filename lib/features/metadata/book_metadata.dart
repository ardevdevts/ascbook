/// Format-neutral bibliographic metadata extracted from a book file.
///
/// Probes (EPUB, PDF, and later formats) fill this model; the importer and the
/// library only see this model, never format-specific fields.
class BookMetadata {
  const BookMetadata({
    this.title,
    this.subtitle,
    this.authors = const [],
    this.publisher,
    this.language,
    this.publishedYear,
    this.description,
    this.seriesName,
    this.seriesPosition,
    this.seriesIndex,
    this.isbn,
    this.subjects = const [],
    this.identifiers = const [],
    this.originalTitle,
    this.collections = const [],
  });

  final String? title;
  final String? subtitle;
  final List<String> authors;
  final String? publisher;
  final String? language;
  final int? publishedYear;
  final String? description;
  final String? seriesName;
  final String? seriesPosition;
  final double? seriesIndex;
  final String? isbn;
  final List<String> subjects;
  final List<BookIdentifier> identifiers;
  final String? originalTitle;

  /// Names of collections the file declares (EPUB series and sets).
  final List<String> collections;
}

/// A bibliographic identifier such as ISBN-10, ISBN-13, or DOI.
class BookIdentifier {
  const BookIdentifier({
    required this.scheme,
    required this.value,
    required this.normalized,
    this.isValid,
  });

  final String scheme;
  final String value;
  final String normalized;
  final bool? isValid;
}

/// A cover image produced by a probe.
class BookCover {
  const BookCover({
    required this.bytes,
    required this.extension,
    this.source = 'embedded',
  });

  final List<int> bytes;

  /// File extension with the leading dot, e.g. `.jpg`.
  final String extension;

  /// `embedded` or `rendered` (PDF first page).
  final String source;
}

/// Everything a probe returns for one book file.
class ProbedBook {
  const ProbedBook({
    required this.metadata,
    this.cover,
    this.pageCount,
    this.wordCount,
  });

  final BookMetadata metadata;
  final BookCover? cover;
  final int? pageCount;
  final int? wordCount;
}

/// Thrown by a probe with a message that can be shown to the user.
class MetadataProbeException implements Exception {
  const MetadataProbeException(
    this.message, {
    this.needsPassword = false,
    this.wrongPassword = false,
  });

  final String message;
  final bool needsPassword;
  final bool wrongPassword;

  @override
  String toString() => message;
}

/// Trims [value] and returns null when it is empty.
String? normalizeText(String? value) {
  final trimmed = value?.trim();
  return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
}

/// Reads a four-digit year from the start of a date string.
int? parseYear(String? raw) {
  if (raw == null) return null;
  final match = RegExp(r'^(\d{4})').firstMatch(raw.trim());
  return match == null ? null : int.tryParse(match.group(1)!);
}

/// Maps an image MIME type to a file extension.
String extensionForMediaType(String mediaType) => switch (mediaType) {
  'image/png' => '.png',
  'image/gif' => '.gif',
  'image/webp' => '.webp',
  _ => '.jpg',
};
