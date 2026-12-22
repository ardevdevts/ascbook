import '../metadata/book_metadata.dart';

/// One creator entry connected to a book, with its role (FR-MET-06).
class AuthorEntry {
  const AuthorEntry({
    this.authorId,
    required this.name,
    this.role = 'author',
    this.sortName,
  });

  final String? authorId;
  final String name;
  final String role;
  final String? sortName;
}

/// One identifier row for display in the book detail view.
class IdentifierRef {
  const IdentifierRef({
    required this.scheme,
    required this.value,
    this.isValid,
  });

  final String scheme;
  final String value;
  final bool? isValid;
}

/// A collection the book belongs to.
class CollectionRef {
  const CollectionRef({required this.id, required this.name});

  final String id;
  final String name;
}

/// Everything the book detail and metadata editor need for one book.
class BookDetails {
  const BookDetails({
    required this.id,
    required this.title,
    this.subtitle,
    required this.authors,
    this.publisher,
    required this.language,
    this.publishDate,
    this.publishDatePrecision,
    this.description,
    this.seriesName,
    this.seriesIndex,
    this.seriesIndexDisplay,
    this.seriesTotal,
    required this.tags,
    required this.collections,
    required this.identifiers,
    required this.subjects,
    required this.provenance,
    required this.locks,
    required this.format,
    required this.originalFileName,
    required this.fileRelativePath,
    required this.coverRelativePath,
    required this.fileSizeBytes,
    required this.addedAt,
    this.lastReadAt,
    this.progress = 0,
    this.status = 'unread',
    this.pageCount,
    this.wordCount,
    this.totalActiveSeconds,
    this.sessionCount,
    this.startedAt,
    this.finishedAt,
    this.pagesRead,
    this.firstSessionAt,
    this.lastSessionAt,
    this.finishCount,
    this.cloudOnly = false,
  });

  final String id;
  final String title;
  final String? subtitle;

  /// All creator rows, including translators and editors.
  final List<AuthorEntry> authors;
  final String? publisher;
  final String language;
  final String? publishDate;
  final String? publishDatePrecision;
  final String? description;
  final String? seriesName;
  final double? seriesIndex;
  final String? seriesIndexDisplay;
  final int? seriesTotal;
  final List<String> tags;
  final List<CollectionRef> collections;
  final List<IdentifierRef> identifiers;
  final List<String> subjects;

  /// Field name to origin (`file`, `derived`, `reader`, `service`).
  final Map<String, String> provenance;

  /// Field names the reader set; automatic sources must not touch them.
  final Set<String> locks;

  final String format;
  final String originalFileName;
  final String fileRelativePath;
  final String? coverRelativePath;
  final int fileSizeBytes;
  final DateTime addedAt;
  final DateTime? lastReadAt;
  final double progress;
  final String status;
  final int? pageCount;
  final int? wordCount;
  final int? totalActiveSeconds;
  final int? sessionCount;
  final DateTime? startedAt;
  final DateTime? finishedAt;
  final int? pagesRead;
  final DateTime? firstSessionAt;
  final DateTime? lastSessionAt;
  final int? finishCount;

  /// True when the book is in Google Drive but its file is not downloaded.
  final bool cloudOnly;

  List<AuthorEntry> get displayAuthors =>
      authors.where((a) => a.role == 'author').toList(growable: false);

  String? get isbn {
    for (final id in identifiers) {
      if (id.scheme == 'isbn13' || id.scheme == 'isbn10') return id.value;
    }
    return null;
  }
}

/// Reader edits from the metadata editor.
class BookMetadataEdits {
  const BookMetadataEdits({
    required this.title,
    this.subtitle,
    required this.authors,
    this.seriesName,
    this.seriesIndex,
    this.seriesIndexDisplay,
    this.seriesTotal,
    this.publisher,
    this.publishDate,
    this.publishDatePrecision,
    required this.language,
    this.description,
    required this.tags,
  });

  final String title;
  final String? subtitle;
  final List<AuthorEntry> authors;
  final String? seriesName;
  final double? seriesIndex;
  final String? seriesIndexDisplay;
  final int? seriesTotal;
  final String? publisher;
  final String? publishDate;
  final String? publishDatePrecision;
  final String language;
  final String? description;
  final List<String> tags;
}

/// Formats a stored partial date for display, e.g. `1965`, `1965-04`.
String formatPublishDate(String? date) => date ?? '';

/// Human-readable label for a provenance source.
String sourceKeyForField(String field) => field;

/// Recognized creator roles for the editor.
const List<String> creatorRoles = [
  'author',
  'editor',
  'translator',
  'illustrator',
  'contributor',
];

/// Parses an identifier from stored text; kept here to avoid a rules import.
String? identifierValue(BookIdentifier id) => id.value;
