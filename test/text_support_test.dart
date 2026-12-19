import 'dart:convert';
import 'dart:io';

import 'package:ascbook/features/library/book_record.dart';
import 'package:ascbook/features/library/book_importer.dart';
import 'package:ascbook/features/metadata/text_probe.dart';
import 'package:ascbook/features/reader/markdown_view.dart';
import 'package:ascbook/features/text/plain_text.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  group('book formats', () {
    test('maps supported extensions with or without a dot', () {
      expect(bookFormatForExtension('.EPUB'), BookFormat.epub);
      expect(bookFormatForExtension('pdf'), BookFormat.pdf);
      expect(bookFormatForExtension('.md'), BookFormat.text);
      expect(bookFormatForExtension('json'), BookFormat.text);
      expect(bookFormatForExtension('.png'), isNull);
    });

    test('round-trips every format name', () {
      for (final format in BookFormat.values) {
        expect(BookFormatX.fromName(format.name), format);
      }
    });
  });

  group('plain text', () {
    test('decodes UTF-8 with a BOM', () {
      final bytes = [0xEF, 0xBB, 0xBF, ...utf8.encode('héllo')];
      expect(decodeTextBytes(bytes), 'héllo');
    });

    test('decodes UTF-16 LE with a BOM', () {
      final bytes = <int>[0xFF, 0xFE];
      for (final unit in 'hi'.codeUnits) {
        bytes
          ..add(unit & 0xFF)
          ..add(unit >> 8);
      }
      expect(decodeTextBytes(bytes), 'hi');
    });

    test('falls back to Latin-1 for invalid UTF-8', () {
      expect(decodeTextBytes([0xE9]), 'é');
    });

    test('counts words but not punctuation', () {
      expect(countWords(' one two\nthree '), 3);
      expect(countWords('# Heading\n\n-- *** --'), 1);
      expect(countWords('café 漢字'), 2);
    });

    test('reads the first Markdown heading as a title', () {
      expect(markdownTitle('\nintro\n# Title\n## Sub'), 'Title');
      expect(markdownTitle('plain text'), isNull);
    });
  });

  group('Markdown blocks', () {
    test('parses the supported block types', () {
      final blocks = parseMarkdown('''
# Title

Paragraph with **bold**.

- one
- two

> quote

```dart
code
```

| a | b |
| - | - |
| 1 | 2 |

---
''');
      expect(blocks.whereType<MarkdownHeading>().single.text, 'Title');
      expect(
        blocks.whereType<MarkdownParagraph>().single.text,
        'Paragraph with **bold**.',
      );
      expect(blocks.whereType<MarkdownListItem>().length, 2);
      expect(blocks.whereType<MarkdownQuote>().single.text, 'quote');
      expect(blocks.whereType<MarkdownCodeBlock>().single.code, 'code');
      final table = blocks.whereType<MarkdownTable>().single;
      expect(table.header, ['a', 'b']);
      expect(table.rows.single, ['1', '2']);
      expect(blocks.whereType<MarkdownRule>(), isNotEmpty);
    });

    test('keeps unclosed fenced code as code', () {
      final blocks = parseMarkdown('```\nhello\nworld');
      expect(blocks.single, isA<MarkdownCodeBlock>());
      expect((blocks.single as MarkdownCodeBlock).code, 'hello\nworld');
    });
  });

  group('folder import', () {
    test('finds supported files and skips hidden folders', () async {
      final dir = await Directory.systemTemp.createTemp('ascbook_find_books');
      addTearDown(() => dir.delete(recursive: true));
      final nested = Directory(p.join(dir.path, 'nested'))..createSync();
      final hidden = Directory(p.join(dir.path, '.hidden'))..createSync();
      await File(p.join(dir.path, 'a.txt')).writeAsString('a');
      await File(p.join(dir.path, 'b.png')).writeAsString('b');
      await File(p.join(nested.path, 'd.epub')).writeAsString('d');
      await File(p.join(hidden.path, 'c.md')).writeAsString('c');

      final found = await findSupportedBookFiles(dir.path);

      expect(found, [p.join(dir.path, 'a.txt'), p.join(nested.path, 'd.epub')]);
    });
  });

  group('text probe', () {
    test('reads a title from the Markdown heading and counts words', () async {
      final dir = await Directory.systemTemp.createTemp('ascbook_text_probe');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/notes.md');
      await file.writeAsString('# My Notes\n\nhello world');

      final probed = await const TextProbe().probe(file.path);

      expect(probed.metadata.title, 'My Notes');
      expect(probed.wordCount, 4);
    });

    test('leaves the title empty when there is no heading', () async {
      final dir = await Directory.systemTemp.createTemp('ascbook_text_probe');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/plain.txt');
      await file.writeAsString('just some text');

      final probed = await const TextProbe().probe(file.path);

      expect(probed.metadata.title, isNull);
      expect(probed.wordCount, 3);
    });
  });
}
