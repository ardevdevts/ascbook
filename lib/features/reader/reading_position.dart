import 'package:galley/galley.dart';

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
