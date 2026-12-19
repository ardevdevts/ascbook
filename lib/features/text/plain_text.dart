import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:typed_data';

import '../library/book_record.dart';

/// Best available monospace family for the current platform.
String get monospaceFontFamily {
  if (Platform.isWindows) return 'Consolas';
  if (Platform.isMacOS) return 'Menlo';
  return 'monospace';
}

/// Decodes a plain text file.
///
/// Handles UTF-8 (with or without a BOM), UTF-16 LE/BE with a BOM, and falls
/// back to Latin-1 for legacy files that are not valid UTF-8.
String decodeTextBytes(List<int> bytes) {
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF) {
    return const Utf8Decoder(allowMalformed: true).convert(bytes, 3);
  }
  if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
    return _decodeUtf16(bytes, littleEndian: true);
  }
  if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
    return _decodeUtf16(bytes, littleEndian: false);
  }
  try {
    return utf8.decoder.convert(bytes);
  } on FormatException {
    return latin1.decode(bytes);
  }
}

String _decodeUtf16(List<int> bytes, {required bool littleEndian}) {
  final count = (bytes.length - 2) ~/ 2;
  final units = Uint16List(count);
  for (var i = 0; i < count; i++) {
    final a = bytes[2 + i * 2];
    final b = bytes[3 + i * 2];
    units[i] = littleEndian ? (a | (b << 8)) : ((a << 8) | b);
  }
  return String.fromCharCodes(units);
}

/// Counts words in [text].
///
/// Tokens made only of punctuation (Markdown markers, separators) are not
/// words. Letters and digits from any script count.
final RegExp _nonWhitespacePattern = RegExp(r'\S+');
final RegExp _wordPattern = RegExp(r'[\p{L}\p{N}]', unicode: true);

int countWords(String text) {
  var count = 0;
  for (final match in _nonWhitespacePattern.allMatches(text)) {
    if (_wordPattern.hasMatch(match.group(0)!)) count++;
  }
  return count;
}

final RegExp _markdownHeadingPattern = RegExp(
  r'^\s{0,3}#{1,6}\s+(.+?)\s*#*\s*$',
);

/// First Markdown heading in [text], used as the book title when present.
String? markdownTitle(String text) {
  final length = text.length;
  var start = 0;
  while (start < length) {
    final newline = text.indexOf('\n', start);
    final carriage = text.indexOf('\r', start);
    var end = newline < 0
        ? (carriage < 0 ? length : carriage)
        : (carriage < 0 ? newline : math.min(newline, carriage));
    if (end < 0) end = length;
    final hash = text.indexOf('#', start);
    if (hash >= 0 && hash < end && hash - start <= 3) {
      final line = text.substring(start, end);
      final match = _markdownHeadingPattern.firstMatch(line);
      if (match != null) {
        final title = match.group(1)!.trim();
        if (title.isNotEmpty) return title;
      }
    }
    if (end >= length) break;
    if (text.codeUnitAt(end) == 0x0D &&
        end + 1 < length &&
        text.codeUnitAt(end + 1) == 0x0A) {
      end++;
    }
    start = end + 1;
  }
  return null;
}

/// End offsets for chunks of [text] of roughly [maxLength] characters.
///
/// Prefers line breaks, then whitespace, so chunked rendering keeps paragraphs
/// together; a single line longer than [maxLength] is split at whitespace.
List<int> textChunkEnds(String text, {int maxLength = 4000}) {
  final length = text.length;
  if (length == 0) return const [];
  final ends = <int>[];
  var start = 0;
  while (start < length) {
    var end = math.min(start + maxLength, length);
    if (end < length) {
      final newline = text.lastIndexOf('\n', end - 1);
      if (newline > start + maxLength ~/ 2) {
        ends.add(newline);
        start = newline + 1;
        continue;
      }
      var split = end - 1;
      while (split > start && !_isChunkWhitespace(text.codeUnitAt(split))) {
        split--;
      }
      if (split > start + maxLength ~/ 2) {
        ends.add(split);
        start = split + 1;
        continue;
      }
    }
    ends.add(end);
    start = end;
  }
  return ends;
}

bool _isChunkWhitespace(int code) =>
    code == 0x20 || code == 0x09 || code == 0x0A || code == 0x0D;

/// True when [path] should open with the Markdown preview available.
bool isMarkdownPath(String path) {
  final dot = path.lastIndexOf('.');
  if (dot < 0) return false;
  return isMarkdownExtension(path.substring(dot + 1));
}
