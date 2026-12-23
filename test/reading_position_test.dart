import 'package:ascbook/features/annotations/book_note.dart'
    hide HighlightStyle;
import 'package:ascbook/features/library/book_record.dart';
import 'package:ascbook/features/reader/reading_position.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galley/galley.dart';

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

  test('annotation ranges round-trip and reject single positions', () {
    final start = DocumentPosition(2, 5, 3, href: 'c.xhtml');
    final end = DocumentPosition(2, 9, 0, href: 'c.xhtml');
    final json = annotationRangeJson(start, end);

    // The flat form still reads back as the start (note navigation).
    expect(DocumentPosition.fromJson(json), start);

    final range = annotationRange(json)!;
    expect(range.start, start);
    expect(range.end, end);

    expect(annotationRange(null), isNull);
    expect(annotationRange(start.toJson()), isNull);
    expect(annotationRange({...start.toJson(), 'end': 'bogus'}), isNull);
  });

  test('stored highlights convert to Galley highlights', () {
    BookNote note({
      String style = 'highlight',
      String? color,
      Map<String, Object?>? positionJson,
    }) {
      return BookNote(
        id: 'n1',
        style: style,
        color: color,
        text: 'hello',
        positionJson: positionJson,
        createdAt: 1,
        updatedAt: 1,
      );
    }

    final range = annotationRangeJson(
      DocumentPosition(0, 1, 0),
      DocumentPosition(0, 3, 5),
    );

    final painted = galleyHighlight(note(positionJson: range))!;
    expect(painted.id, 'n1');
    expect(painted.start, DocumentPosition(0, 1, 0));
    expect(painted.end, DocumentPosition(0, 3, 5));
    expect(painted.style.isBackground, isTrue);
    expect(painted.style.color, highlightColorArgb('yellow'));

    final underlined = galleyHighlight(
      note(style: 'underline', positionJson: range),
    )!;
    expect(underlined.style.isBackground, isFalse);
    expect(galleyHighlight(note(positionJson: null)), null);
    expect(
      galleyHighlight(note(positionJson: DocumentPosition(0, 1, 0).toJson())),
      isNull,
    );
  });

  test('detects selections already covered by saved highlights', () {
    BookNote note({
      String style = 'highlight',
      String type = 'annotation',
      Map<String, Object?>? positionJson,
    }) {
      return BookNote(
        id: 'n1',
        type: type,
        style: style,
        positionJson: positionJson,
        createdAt: 1,
        updatedAt: 1,
      );
    }

    final start = DocumentPosition(0, 2, 0);
    final end = DocumentPosition(0, 5, 0);
    final existing = note(
      positionJson: annotationRangeJson(
        DocumentPosition(0, 1, 0),
        DocumentPosition(0, 6, 0),
      ),
    );

    expect(isRangeAlreadyHighlighted(start, end, [existing]), isTrue);
    expect(isRangeAlreadyHighlighted(end, start, [existing]), isTrue);
    expect(
      isRangeAlreadyHighlighted(start, DocumentPosition(0, 7, 0), [existing]),
      isFalse,
    );
    expect(
      isRangeAlreadyHighlighted(start, end, [
        note(style: 'underline', positionJson: existing.positionJson),
      ]),
      isTrue,
    );
    expect(
      isRangeAlreadyHighlighted(start, end, [
        note(
          type: 'bookmark',
          style: 'highlight',
          positionJson: existing.positionJson,
        ),
      ]),
      isFalse,
    );
    expect(
      isRangeAlreadyHighlighted(start, end, [note(positionJson: null)]),
      isFalse,
    );
  });

  test('highlight colors resolve names, hex, and the default', () {
    expect(highlightColorArgb('red'), 0x4DFF5252);
    expect(highlightColorArgb('#112233'), 0x4D112233);
    expect(highlightColorArgb('#80112233'), 0x80112233);
    expect(highlightColorArgb(null), highlightColorArgb('yellow'));
    expect(highlightColorArgb('bogus'), highlightColorArgb('yellow'));
  });

  test('PDF resumes on the saved page or a page derived from progress', () {
    expect(resumePageForPdf(_book()), 1);
    expect(resumePageForPdf(_book(positionJson: {'page': 7})), 7);
    expect(resumePageForPdf(_book(progress: 0.5, pageCount: 101)), 51);
    expect(resumePageForPdf(_book(progress: 1, pageCount: 101)), 101);
    expect(resumePageForPdf(_book(progress: 0.5)), 1);
  });

  test('remaining pages stop at the next chapter start', () {
    expect(
      remainingPagesInChapter(
        page: 3,
        pageCount: 10,
        chapterStartPages: const [1, 5, 9],
      ),
      1,
    );
    expect(
      remainingPagesInChapter(
        page: 5,
        pageCount: 10,
        chapterStartPages: const [1, 5, 9],
      ),
      3,
    );
    expect(
      remainingPagesInChapter(
        page: 9,
        pageCount: 10,
        chapterStartPages: const [1, 5, 9],
      ),
      1,
    );
    expect(
      remainingPagesInChapter(
        page: 10,
        pageCount: 10,
        chapterStartPages: const [1, 5, 9],
      ),
      0,
    );
  });

  test('remaining pages handle missing, unsorted, and leading chapters', () {
    expect(
      remainingPagesInChapter(
        page: 3,
        pageCount: 10,
        chapterStartPages: const [],
      ),
      7,
    );
    expect(
      remainingPagesInChapter(
        page: 6,
        pageCount: 10,
        chapterStartPages: const [9, 1, 5],
      ),
      2,
    );
    expect(
      remainingPagesInChapter(
        page: 1,
        pageCount: 10,
        chapterStartPages: const [3, 7],
      ),
      1,
    );
    expect(
      remainingPagesInChapter(
        page: 1,
        pageCount: 0,
        chapterStartPages: const [1],
      ),
      0,
    );
  });
}
