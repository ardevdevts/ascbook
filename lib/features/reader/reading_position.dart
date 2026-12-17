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
