import 'dart:io';

import '../text/plain_text.dart';
import 'book_metadata.dart';
import 'metadata_probe.dart';

/// Reads metadata from a plain text or Markdown file.
///
/// There is no embedded cover: the library shows its placeholder. The title
/// comes from the first Markdown heading, and the importer falls back to the
/// file name when there is none.
class TextProbe implements MetadataProbe {
  const TextProbe();

  @override
  Future<ProbedBook> probe(String filePath, {String? password}) async {
    final bytes = await File(filePath).readAsBytes();
    final text = decodeTextBytes(bytes);
    return ProbedBook(
      metadata: BookMetadata(title: normalizeText(markdownTitle(text))),
      wordCount: countWords(text),
    );
  }
}
