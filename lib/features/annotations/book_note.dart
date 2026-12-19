/// The kinds of note Readest keeps in a book's `config.json`.
///
/// Readest has no literal `highlight` or `note` type: a highlight is an
/// [annotation] carrying a [HighlightStyle] and color, and a note is the
/// [BookNote.note] text on that record.
enum BookNoteType { bookmark, annotation, excerpt, notebook, ink }

extension BookNoteTypeX on BookNoteType {
  String get value => name;

  static BookNoteType? from(Object? value) {
    if (value is! String) return null;
    for (final type in BookNoteType.values) {
      if (type.name == value) return type;
    }
    return null;
  }
}

/// Underline style applied to an annotated passage in Readest.
enum HighlightStyle { highlight, underline, squiggly }

extension HighlightStyleX on HighlightStyle {
  String get value => name;

  static HighlightStyle? from(Object? value) {
    if (value is! String) return null;
    for (final style in HighlightStyle.values) {
      if (style.name == value) return style;
    }
    return null;
  }
}

/// Readest's built-in highlight palette; other colors are allowed as hex.
const List<String> defaultHighlightColors = [
  'red',
  'yellow',
  'green',
  'blue',
  'violet',
];

/// One Readest-compatible bookmark, highlight, or note.
///
/// JSON uses Readest's camelCase keys. Fields this app does not interpret are
/// kept in [raw] so a restore/backup round trip cannot lose them.
class BookNote {
  const BookNote({
    required this.id,
    this.type = 'annotation',
    this.bookHash,
    this.metaHash,
    this.cfi = '',
    this.xpointer0,
    this.xpointer1,
    this.page,
    this.text,
    this.style,
    this.color,
    this.note = '',
    this.global = false,
    this.ink,
    this.crosspoint,
    this.positionJson,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.raw = const <String, Object?>{},
  });

  /// Opaque Readest id.
  final String id;

  /// One of [BookNoteType], kept as text so unknown future kinds survive.
  final String type;

  final String? bookHash;
  final String? metaHash;

  /// Canonical indirect EPUB CFI of the note location.
  final String cfi;
  final String? xpointer0;
  final String? xpointer1;

  /// Page number for fixed-layout books.
  final int? page;

  /// Selected or displayed text.
  final String? text;

  final String? style;
  final String? color;

  /// The user's note body; empty when the note has none.
  final String note;

  /// Whether the passage is annotated everywhere it occurs in the section.
  final bool global;

  /// Handwriting strokes, for `type: 'ink'`.
  final Object? ink;

  /// CrossPoint reader anchor.
  final Object? crosspoint;

  /// AscBook's engine position, used to jump back to a bookmark.
  final Map<String, Object?>? positionJson;

  final int createdAt;
  final int updatedAt;

  /// Tombstone timestamp; Readest omits deleted notes from exports.
  final int? deletedAt;

  /// Unrecognized fields from the source config, preserved verbatim.
  final Map<String, Object?> raw;

  BookNoteType? get noteType => BookNoteTypeX.from(type);
  HighlightStyle? get highlightStyle => HighlightStyleX.from(style);

  bool get isBookmark => type == BookNoteType.bookmark.value;
  bool get isDeleted => deletedAt != null;

  /// Readest's "annotations" tab includes highlights and ink notes.
  bool get isAnnotationEntry =>
      type == BookNoteType.annotation.value || type == BookNoteType.ink.value;

  /// True when the record actually paints a passage.
  bool get isHighlight =>
      type == BookNoteType.annotation.value && highlightStyle != null;

  factory BookNote.fromJson(Object? value, {int? fallbackTime}) {
    final map = _asMap(value) ?? const <String, Object?>{};
    final now = fallbackTime ?? DateTime.now().toUtc().millisecondsSinceEpoch;
    final created = _intOr(map['createdAt'] ?? map['created'], now);
    final raw = <String, Object?>{
      for (final entry in map.entries)
        if (entry.key != 'created' && entry.key != 'modified')
          entry.key: entry.value,
    };
    return BookNote(
      id: _stringOr(map['id'], ''),
      type: _stringOr(map['type'], BookNoteType.annotation.value),
      bookHash: _stringOrNull(map['bookHash']),
      metaHash: _stringOrNull(map['metaHash']),
      cfi: _stringOr(map['cfi'], map['xpointer0']?.toString() ?? ''),
      xpointer0: _stringOrNull(map['xpointer0']),
      xpointer1: _stringOrNull(map['xpointer1']),
      page: _intOrNull(map['page']),
      text: _stringOrNull(map['text']),
      style: _stringOrNull(map['style']),
      color: _stringOrNull(map['color']),
      note: _stringOr(map['note'], ''),
      global: map['global'] == true,
      ink: map['ink'],
      crosspoint: map['crosspoint'],
      positionJson: _asMap(map['positionJson']),
      createdAt: created,
      updatedAt: _intOr(map['updatedAt'] ?? map['modified'], created),
      deletedAt: _intOrNull(map['deletedAt']),
      raw: raw,
    );
  }

  /// Full portable form, including AscBook's engine position extension.
  Map<String, Object?> toJson() => {
    ...raw,
    'id': id,
    'type': type,
    'cfi': cfi,
    if (bookHash != null) 'bookHash': bookHash,
    if (metaHash != null) 'metaHash': metaHash,
    if (xpointer0 != null) 'xpointer0': xpointer0,
    if (xpointer1 != null) 'xpointer1': xpointer1,
    if (page != null) 'page': page,
    if (text != null) 'text': text,
    if (style != null) 'style': style,
    if (color != null) 'color': color,
    'note': note,
    if (global) 'global': true,
    if (ink != null) 'ink': ink,
    if (crosspoint != null) 'crosspoint': crosspoint,
    if (positionJson != null) 'positionJson': positionJson,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    if (deletedAt != null) 'deletedAt': deletedAt,
  };

  /// The exact `booknotes` shape Readest writes into `config.json`.
  Map<String, Object?> toReadestJson() {
    final json = toJson()..remove('positionJson');
    return json;
  }

  BookNote copyWith({
    String? bookHash,
    String? metaHash,
    Map<String, Object?>? positionJson,
    String? note,
    int? updatedAt,
    int? deletedAt,
  }) {
    return BookNote(
      id: id,
      type: type,
      bookHash: bookHash ?? this.bookHash,
      metaHash: metaHash ?? this.metaHash,
      cfi: cfi,
      xpointer0: xpointer0,
      xpointer1: xpointer1,
      page: page,
      text: text,
      style: style,
      color: color,
      note: note ?? this.note,
      global: global,
      ink: ink,
      crosspoint: crosspoint,
      positionJson: positionJson ?? this.positionJson,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      raw: raw,
    );
  }
}

Map<String, Object?>? _asMap(Object? value) {
  if (value is Map<String, Object?>) return value;
  if (value is Map) {
    return {for (final entry in value.entries) '${entry.key}': entry.value};
  }
  return null;
}

String _stringOr(Object? value, String fallback) {
  final text = value?.toString() ?? '';
  return text.isEmpty ? fallback : text;
}

String? _stringOrNull(Object? value) {
  final text = value?.toString() ?? '';
  return text.isEmpty ? null : text;
}

int _intOr(Object? value, int fallback) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

int? _intOrNull(Object? value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}
