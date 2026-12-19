import 'dart:convert';
import 'dart:io' show Platform;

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
    return utf8.decode(bytes.sublist(3), allowMalformed: true);
  }
  if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
    return _decodeUtf16(bytes.sublist(2), littleEndian: true);
  }
  if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
    return _decodeUtf16(bytes.sublist(2), littleEndian: false);
  }
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return latin1.decode(bytes);
  }
}

String _decodeUtf16(List<int> bytes, {required bool littleEndian}) {
  final units = <int>[];
  for (var i = 0; i + 1 < bytes.length; i += 2) {
    units.add(
      littleEndian
          ? bytes[i] | (bytes[i + 1] << 8)
          : (bytes[i] << 8) | bytes[i + 1],
    );
  }
  return String.fromCharCodes(units);
}

/// Counts words in [text].
///
/// Tokens made only of punctuation (Markdown markers, separators) are not
/// words. Letters and digits from any script count.
int countWords(String text) {
  final wordCharacter = RegExp(r'[\p{L}\p{N}]', unicode: true);
  var count = 0;
  for (final match in RegExp(r'\S+').allMatches(text)) {
    if (wordCharacter.hasMatch(match.group(0)!)) count++;
  }
  return count;
}

/// First Markdown heading in [text], used as the book title when present.
String? markdownTitle(String text) {
  for (final line in const LineSplitter().convert(text)) {
    final match = RegExp(r'^\s{0,3}#{1,6}\s+(.+?)\s*#*\s*$').firstMatch(line);
    if (match != null) {
      final title = match.group(1)!.trim();
      if (title.isNotEmpty) return title;
    }
  }
  return null;
}

/// True when [path] should open with the Markdown preview available.
bool isMarkdownPath(String path) {
  final dot = path.lastIndexOf('.');
  if (dot < 0) return false;
  return isMarkdownExtension(path.substring(dot + 1));
}
