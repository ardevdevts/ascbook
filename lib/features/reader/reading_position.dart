import 'dart:math' as math;

import 'package:galley/galley.dart';

import '../annotations/book_note.dart' hide HighlightStyle;
import '../library/book_record.dart';

/// Resume position for an EPUB that has progress but no usable saved position.
///
/// Readest backups store a CFI, which Galley cannot open directly. Falling back
/// to the chapter matching the imported progress is much closer than starting
/// at the first page, and the reader replaces this with an exact position as
/// soon as it settles.
DocumentPosition? resumePositionForEpub(BookRecord book, List<String> hrefs) {
  if (book.progress <= 0 || hrefs.isEmpty) return null;
  final index = (book.progress * hrefs.length).floor().clamp(
    0,
    hrefs.length - 1,
  );
  return DocumentPosition(index, 0, 0, href: hrefs[index]);
}

/// Chapter position for a Readest CFI, used to jump to a note's section.
///
/// Readest stores `epubcfi(/6/4...)`, where the second CFI index is the 1-based
/// spine item (even numbers). Galley cannot resolve a CFI, so this opens the
/// matching chapter at its first node.
DocumentPosition? epubPositionFromCfi(String cfi, List<String> hrefs) {
  if (hrefs.isEmpty) return null;
  final match = RegExp(r'epubcfi\(/\d+/(\d+)').firstMatch(cfi);
  if (match == null) return null;
  final ordinal = int.tryParse(match.group(1)!) ?? 0;
  if (ordinal < 2 || ordinal.isOdd) return null;
  final index = ordinal ~/ 2 - 1;
  if (index >= hrefs.length) return null;
  return DocumentPosition(index, 0, 0, href: hrefs[index]);
}

/// Encodes an annotated range for a note's `positionJson`: the flat versioned
/// start position (so note navigation can read it back with
/// [DocumentPosition.fromJson], which ignores extra keys) plus the end
/// position under `'end'`.
Map<String, Object?> annotationRangeJson(
  DocumentPosition start,
  DocumentPosition end,
) => {...start.toJson(), 'end': end.toJson()};

/// The range stored by [annotationRangeJson], or `null` when the map carries
/// no valid end position (single-position notes and bookmarks).
({DocumentPosition start, DocumentPosition end})? annotationRange(
  Map<String, Object?>? json,
) {
  if (json == null || json['end'] == null) return null;
  try {
    return (
      start: DocumentPosition.fromJson(json),
      end: DocumentPosition.fromJson(json['end']),
    );
  } on Object {
    return null;
  }
}

/// Whether an existing highlight fully covers the selected document range.
/// Range containment avoids creating a duplicate when the user selects the
/// same passage again or selects a smaller part of an existing highlight.
bool isRangeAlreadyHighlighted(
  DocumentPosition start,
  DocumentPosition end,
  Iterable<BookNote> notes,
) {
  if (start > end) (start, end) = (end, start);
  for (final note in notes) {
    if (!note.isHighlight) continue;
    final range = annotationRange(note.positionJson);
    if (range == null) continue;
    var existingStart = range.start;
    var existingEnd = range.end;
    if (existingStart > existingEnd) {
      (existingStart, existingEnd) = (existingEnd, existingStart);
    }
    if (existingStart <= start && existingEnd >= end) return true;
  }
  return false;
}

/// Translucent ARGB for a stored highlight color: a palette name from
/// [defaultHighlightColors], a `#RRGGBB`/`#AARRGGBB` hex string, or the
/// yellow default.
int highlightColorArgb(String? color) {
  const palette = <String, int>{
    'red': 0x4DFF5252,
    'yellow': 0x4DFFEB3B,
    'green': 0x4D69F0AE,
    'blue': 0x4D40C4FF,
    'violet': 0x4DB388FF,
  };
  final named = palette[color];
  if (named != null) return named;
  if (color != null && color.startsWith('#')) {
    final value = int.tryParse(color.substring(1), radix: 16);
    if (value != null) {
      return color.length == 7 ? value | 0x4D000000 : value;
    }
  }
  return palette['yellow']!;
}

/// The Galley highlight painted for a stored highlight note, or `null` when
/// the note paints nothing (not a highlight, or no saved range).
Highlight? galleyHighlight(BookNote note) {
  if (!note.isHighlight) return null;
  final range = annotationRange(note.positionJson);
  if (range == null) return null;
  final argb = highlightColorArgb(note.color);
  return Highlight(
    id: note.id,
    start: range.start,
    end: range.end,
    // Stored style names are the app HighlightStyle values; Galley paints
    // background or underline (squiggly falls back to background).
    style: note.style == 'underline'
        ? HighlightStyle.underline(argb)
        : HighlightStyle.background(argb),
  );
}

/// Resume page for a PDF, using progress when no page was saved.
///
/// Readest stores `(currentPage, totalPages)` in `config.json`, so restores
/// use that as `positionJson['page']`; this covers archives that only carried
/// the fraction.
int resumePageForPdf(BookRecord book) {
  final saved = book.positionJson?['page'];
  if (saved is int && saved >= 1) return saved;
  if (saved is num && saved >= 1) return saved.toInt();
  final pages = book.pageCount;
  if (book.progress > 0 && pages != null && pages > 1) {
    return (book.progress * (pages - 1)).round() + 1;
  }
  return 1;
}

/// Remaining pages in the chapter containing [page].
///
/// [chapterStartPages] are the 1-based start pages of the document's
/// chapters, in any order. When there is no later chapter start, the chapter
/// runs to [pageCount].
int remainingPagesInChapter({
  required int page,
  required int pageCount,
  required List<int> chapterStartPages,
}) {
  if (pageCount <= 0) return 0;
  final current = page.clamp(1, pageCount);
  var nextStart = pageCount + 1;
  for (final start in chapterStartPages) {
    if (start > current && start < nextStart) nextStart = start;
  }
  final chapterEnd = math.min(pageCount, nextStart - 1);
  return math.max(0, chapterEnd - current);
}
