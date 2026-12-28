enum BookFormat { epub, pdf, text }

extension BookFormatX on BookFormat {
  String get label => switch (this) {
    BookFormat.epub => 'EPUB',
    BookFormat.pdf => 'PDF',
    BookFormat.text => 'Text',
  };

  static BookFormat fromName(String name) => switch (name) {
    'pdf' => BookFormat.pdf,
    'text' => BookFormat.text,
    _ => BookFormat.epub,
  };
}

/// Plain text extensions the app can open, stored without the leading dot.
///
/// Markdown is included: it is plain text with an alternate rendered view.
const Set<String> textFileExtensions = {
  'txt',
  'text',
  'md',
  'markdown',
  'mdown',
  'mkd',
  'mdx',
  'rst',
  'adoc',
  'org',
  'log',
  'csv',
  'tsv',
  'json',
  'xml',
  'yaml',
  'yml',
  'toml',
  'ini',
  'cfg',
  'conf',
  'properties',
  'srt',
  'vtt',
};

/// Extensions offered by the file picker, without the leading dot.
const List<String> supportedBookExtensions = [
  'epub',
  'pdf',
  ...textFileExtensions,
];

/// Normalizes `.MD`, `md`, and ` Md ` to `md`.
String normalizeFileExtension(String extension) =>
    extension.trim().toLowerCase().replaceFirst(RegExp(r'^\.'), '');

/// Format for [extension] (with or without a dot), or null when unsupported.
BookFormat? bookFormatForExtension(String extension) {
  return switch (normalizeFileExtension(extension)) {
    'epub' => BookFormat.epub,
    'pdf' => BookFormat.pdf,
    final ext when textFileExtensions.contains(ext) => BookFormat.text,
    _ => null,
  };
}

bool isSupportedBookExtension(String extension) =>
    bookFormatForExtension(extension) != null;

/// Markdown extensions get the rendered preview in the text reader.
bool isMarkdownExtension(String extension) => const {
  'md',
  'markdown',
  'mdown',
  'mkd',
  'mdx',
}.contains(normalizeFileExtension(extension));

/// One book in the local library.
///
/// [fileRelativePath] and [coverRelativePath] are relative to the app documents
/// directory, so the library folder can move as a unit.
class BookRecord {
  const BookRecord({
    required this.id,
    required this.title,
    required this.authors,
    required this.format,
    required this.fileRelativePath,
    required this.originalFileName,
    required this.fileSizeBytes,
    required this.sha256,
    required this.addedAt,
    this.subtitle,
    this.publisher,
    this.language,
    this.publishedYear,
    this.description,
    this.seriesName,
    this.seriesPosition,
    this.seriesIndex,
    this.isbn,
    this.status = 'unread',
    this.tags = const [],
    this.collectionIds = const [],
    this.coverRelativePath,
    this.wordCount,
    this.pageCount,
    this.lastOpenedAt,
    this.progress = 0,
    this.positionJson,
    this.cloudOnly = false,
  });

  final String id;
  final String title;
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

  /// `unread`, `reading`, `finished`, or `abandoned`.
  final String status;
  final List<String> tags;
  final List<String> collectionIds;
  final BookFormat format;
  final String fileRelativePath;
  final String? coverRelativePath;
  final String originalFileName;
  final int fileSizeBytes;
  final String sha256;
  final int? wordCount;
  final int? pageCount;
  final DateTime addedAt;
  final DateTime? lastOpenedAt;

  /// Layout-independent progress in `[0, 1]` (see docs/05-reading-stats.md).
  final double progress;

  /// Serialized engine position (Galley `DocumentPosition.toJson()`), if any.
  final Map<String, Object?>? positionJson;

  /// True when the book is in Google Drive but its file is not downloaded.
  final bool cloudOnly;

  String get displayAuthor => authors.join(', ');

  BookRecord copyWith({
    String? status,
    DateTime? lastOpenedAt,
    double? progress,
    Map<String, Object?>? positionJson,
  }) {
    return BookRecord(
      id: id,
      title: title,
      subtitle: subtitle,
      authors: authors,
      publisher: publisher,
      language: language,
      publishedYear: publishedYear,
      description: description,
      seriesName: seriesName,
      seriesPosition: seriesPosition,
      seriesIndex: seriesIndex,
      isbn: isbn,
      status: status ?? this.status,
      tags: tags,
      collectionIds: collectionIds,
      format: format,
      fileRelativePath: fileRelativePath,
      coverRelativePath: coverRelativePath,
      originalFileName: originalFileName,
      fileSizeBytes: fileSizeBytes,
      sha256: sha256,
      wordCount: wordCount,
      pageCount: pageCount,
      addedAt: addedAt,
      lastOpenedAt: lastOpenedAt ?? this.lastOpenedAt,
      progress: progress ?? this.progress,
      positionJson: positionJson ?? this.positionJson,
      cloudOnly: cloudOnly,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'subtitle': subtitle,
    'authors': authors,
    'publisher': publisher,
    'language': language,
    'publishedYear': publishedYear,
    'description': description,
    'seriesName': seriesName,
    'seriesPosition': seriesPosition,
    'seriesIndex': seriesIndex,
    'isbn': isbn,
    'status': status,
    'tags': tags,
    'collectionIds': collectionIds,
    'format': format.name,
    'fileRelativePath': fileRelativePath,
    'coverRelativePath': coverRelativePath,
    'originalFileName': originalFileName,
    'fileSizeBytes': fileSizeBytes,
    'sha256': sha256,
    'wordCount': wordCount,
    'pageCount': pageCount,
    'addedAt': addedAt.toIso8601String(),
    'lastOpenedAt': lastOpenedAt?.toIso8601String(),
    'progress': progress,
    'positionJson': positionJson,
    'cloudOnly': cloudOnly,
  };

  factory BookRecord.fromJson(Map<String, dynamic> json) {
    return BookRecord(
      id: json['id'] as String,
      title: json['title'] as String,
      subtitle: json['subtitle'] as String?,
      authors: (json['authors'] as List<dynamic>? ?? const [])
          .map((e) => e as String)
          .toList(),
      publisher: json['publisher'] as String?,
      language: json['language'] as String?,
      publishedYear: json['publishedYear'] as int?,
      description: json['description'] as String?,
      seriesName: json['seriesName'] as String?,
      seriesPosition: json['seriesPosition'] as String?,
      seriesIndex: (json['seriesIndex'] as num?)?.toDouble(),
      isbn: json['isbn'] as String?,
      status: json['status'] as String? ?? 'unread',
      tags: (json['tags'] as List<dynamic>? ?? const [])
          .map((e) => '$e')
          .toList(),
      collectionIds: (json['collectionIds'] as List<dynamic>? ?? const [])
          .map((e) => '$e')
          .toList(),
      format: BookFormatX.fromName(json['format'] as String? ?? 'epub'),
      fileRelativePath: json['fileRelativePath'] as String,
      coverRelativePath: json['coverRelativePath'] as String?,
      originalFileName: json['originalFileName'] as String,
      fileSizeBytes: (json['fileSizeBytes'] as num).toInt(),
      sha256: json['sha256'] as String? ?? '',
      wordCount: json['wordCount'] as int?,
      pageCount: json['pageCount'] as int?,
      addedAt: DateTime.parse(json['addedAt'] as String),
      lastOpenedAt: json['lastOpenedAt'] == null
          ? null
          : DateTime.parse(json['lastOpenedAt'] as String),
      progress: (json['progress'] as num? ?? 0).toDouble(),
      positionJson: (json['positionJson'] as Map<String, dynamic>?)
          ?.cast<String, Object?>(),
      cloudOnly: json['cloudOnly'] == true,
    );
  }
}
