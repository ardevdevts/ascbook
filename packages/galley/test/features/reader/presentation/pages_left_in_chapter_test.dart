import 'package:flutter_test/flutter_test.dart';
import 'package:galley/src/features/container/domain/epub_book.dart';
import 'package:galley/src/features/reader/presentation/galley_controller.dart';

import '../../../support/controller_harness.dart';
import '../../../support/epub_builder.dart';
import '../../../support/metadata_fixtures.dart' show fakePng;
import '../../../support/reader_fixture.dart';

Future<EpubBook> _bookWithImageInsideChapter() async {
  const nav =
      '<?xml version="1.0" encoding="UTF-8"?>'
      '<html xmlns="http://www.w3.org/1999/xhtml" '
      'xmlns:epub="http://www.idpf.org/2007/ops"><head><title>t</title></head>'
      '<body><nav epub:type="toc"><ol>'
      '<li><a href="ch0.xhtml">Chapter 1</a></li>'
      '<li><a href="ch1.xhtml">Chapter 2</a></li>'
      '</ol></nav></body></html>';
  return EpubBook.fromBytes(
    buildEpub({
      'OEBPS/content.opf': opf3(
        manifest:
            '<item id="nav" href="nav.xhtml" '
            'media-type="application/xhtml+xml" properties="nav"/>'
            '<item id="css" href="style.css" media-type="text/css"/>'
            '<item id="c0" href="ch0.xhtml" '
            'media-type="application/xhtml+xml"/>'
            '<item id="img" href="img.png" media-type="image/png"/>'
            '<item id="c0b" href="ch0b.xhtml" '
            'media-type="application/xhtml+xml"/>'
            '<item id="c1" href="ch1.xhtml" '
            'media-type="application/xhtml+xml"/>',
        spine:
            '<itemref idref="c0"/><itemref idref="img"/>'
            '<itemref idref="c0b"/><itemref idref="c1"/>',
      ),
      'OEBPS/nav.xhtml': nav,
      'OEBPS/style.css': 'img{width:300px;height:200px}',
      'OEBPS/ch0.xhtml': readerChapter('<p>${wordsForLines(20)}</p>'),
      'OEBPS/img.png': fakePng(300, 200),
      'OEBPS/ch0b.xhtml': readerChapter('<p>${wordsForLines(20)}</p>'),
      'OEBPS/ch1.xhtml': readerChapter('<p>${wordsForLines(30)}</p>'),
    }),
  );
}

void main() {
  test(
    'pages left counts through an image spine item in the chapter',
    () async {
      final book = await _bookWithImageInsideChapter();
      final h = ControllerHarness();
      await h.openReady(book);
      await h.drain();
      final index = readerPaginatorOf(h.controller)!.index;
      final ch0 = index.pageCountOf(0);
      final img = index.pageCountOf(1);
      final ch0b = index.pageCountOf(2);
      final ch1 = index.pageCountOf(3);
      expect(ch0, greaterThan(0));
      expect(img, 1);
      expect(ch0b, greaterThan(0));
      expect(ch1, greaterThan(0));

      final lefts = <int>[];
      while (h.state.chapter?.spineIndex != 3) {
        lefts.add(h.state.pagesLeftInChapter!);
        await h.run(h.controller.next);
      }
      expect(lefts.length, ch0 + img + ch0b);
      expect(lefts.first, ch0 - 1 + img + ch0b);
      for (var i = 1; i < lefts.length; i++) {
        expect(lefts[i], lefts[i - 1] - 1);
      }
      expect(lefts.last, 0);
      expect(h.state.pagesLeftInChapter, ch1 - 1);
      await h.close();
      await book.close();
    },
  );
}
