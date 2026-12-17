import 'package:ascbook/features/library/book_record.dart';
import 'package:ascbook/features/reader/reading_position.dart';
import 'package:flutter_test/flutter_test.dart';

BookRecord _book({
  double progress = 0,
  Map<String, Object?>? positionJson,
  int? pageCount,
}) {
  return BookRecord(
    id: 'book',
    title: 'Book',
    authors: const [],
    format: BookFormat.epub,
    fileRelativePath: 'library/book.epub',
    originalFileName: 'book.epub',
    fileSizeBytes: 1,
    sha256: 'hash',
    addedAt: DateTime(2026),
    progress: progress,
    positionJson: positionJson,
    pageCount: pageCount,
  );
}

void main() {
  test('EPUB resumes at the chapter matching imported progress', () {
    final hrefs = ['a.xhtml', 'b.xhtml', 'c.xhtml', 'd.xhtml'];
    expect(resumePositionForEpub(_book(), hrefs), isNull);
    expect(resumePositionForEpub(_book(progress: 0.5), const []), isNull);

    final middle = resumePositionForEpub(_book(progress: 0.5), hrefs)!;
    expect(middle.spineIndex, 2);
    expect(middle.href, 'c.xhtml');
    expect(resumePositionForEpub(_book(progress: 1), hrefs)!.spineIndex, 3);
  });

  test('PDF resumes on the saved page or a page derived from progress', () {
    expect(resumePageForPdf(_book()), 1);
    expect(resumePageForPdf(_book(positionJson: {'page': 7})), 7);
    expect(resumePageForPdf(_book(progress: 0.5, pageCount: 101)), 51);
    expect(resumePageForPdf(_book(progress: 1, pageCount: 101)), 101);
    expect(resumePageForPdf(_book(progress: 0.5)), 1);
  });
}
