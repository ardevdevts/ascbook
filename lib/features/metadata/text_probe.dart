import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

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
    final summary = await Isolate.run(() => _summarizeFile(filePath));
    return ProbedBook(
      metadata: BookMetadata(title: normalizeText(summary.title)),
      wordCount: summary.wordCount,
    );
  }
}

Future<TextDocumentSummary> _summarizeFile(String filePath) async {
  final file = File(filePath);
  final head = await _readHead(file, 3);
  if (_startsWith(head, const [0xEF, 0xBB, 0xBF])) {
    final accumulator = TextDocumentAccumulator();
    await _consume(
      file.openRead(3).transform(const Utf8Decoder(allowMalformed: true)),
      accumulator,
    );
    return accumulator.finish();
  }
  if (_startsWith(head, const [0xFF, 0xFE])) {
    final accumulator = TextDocumentAccumulator();
    await _consume(
      _decodeUtf16Stream(file.openRead(2), littleEndian: true),
      accumulator,
    );
    return accumulator.finish();
  }
  if (_startsWith(head, const [0xFE, 0xFF])) {
    final accumulator = TextDocumentAccumulator();
    await _consume(
      _decodeUtf16Stream(file.openRead(2), littleEndian: false),
      accumulator,
    );
    return accumulator.finish();
  }
  try {
    final accumulator = TextDocumentAccumulator();
    await _consume(file.openRead().transform(utf8.decoder), accumulator);
    return accumulator.finish();
  } on FormatException {
    final accumulator = TextDocumentAccumulator();
    await _consume(file.openRead().transform(latin1.decoder), accumulator);
    return accumulator.finish();
  }
}

Future<List<int>> _readHead(File file, int count) async {
  final handle = await file.open();
  try {
    return await handle.read(count);
  } finally {
    await handle.close();
  }
}

bool _startsWith(List<int> bytes, List<int> prefix) {
  if (bytes.length < prefix.length) return false;
  for (var i = 0; i < prefix.length; i++) {
    if (bytes[i] != prefix[i]) return false;
  }
  return true;
}

Future<void> _consume(
  Stream<String> stream,
  TextDocumentAccumulator accumulator,
) async {
  await for (final chunk in stream) {
    accumulator.add(chunk);
  }
}

Stream<String> _decodeUtf16Stream(
  Stream<List<int>> bytes, {
  required bool littleEndian,
}) async* {
  var pendingByte = -1;
  int? pendingHigh;
  await for (final chunk in bytes) {
    if (chunk.isEmpty) continue;
    final carry = pendingByte;
    pendingByte = -1;
    final offset = carry >= 0 ? 1 : 0;
    final pairsFromChunk = (chunk.length - offset) ~/ 2;
    final totalPairs = pairsFromChunk + (carry >= 0 ? 1 : 0);
    final units = Uint16List(totalPairs);
    var unitIndex = 0;
    var index = 0;
    if (carry >= 0) {
      final next = chunk[0];
      units[unitIndex++] = littleEndian
          ? (carry | (next << 8))
          : ((carry << 8) | next);
      index = 1;
    }
    for (var n = 0; n < pairsFromChunk; n++) {
      final first = chunk[index];
      final second = chunk[index + 1];
      index += 2;
      units[unitIndex++] = littleEndian
          ? (first | (second << 8))
          : ((first << 8) | second);
    }
    if (index < chunk.length) {
      pendingByte = chunk[index];
    }
    if (units.isEmpty) continue;
    final Uint16List combined;
    if (pendingHigh != null) {
      combined = Uint16List(units.length + 1);
      combined[0] = pendingHigh;
      combined.setRange(1, combined.length, units);
      pendingHigh = null;
    } else {
      combined = units;
    }
    final last = combined.last;
    if (last >= 0xD800 && last <= 0xDBFF) {
      pendingHigh = last;
      if (combined.length > 1) {
        yield String.fromCharCodes(combined, 0, combined.length - 1);
      }
    } else {
      yield String.fromCharCodes(combined);
    }
  }
  if (pendingHigh != null) {
    yield String.fromCharCodes(<int>[pendingHigh]);
  }
}
