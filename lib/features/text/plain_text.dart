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

/// Title and word count accumulated from streamed text chunks.
class TextDocumentSummary {
  const TextDocumentSummary({required this.title, required this.wordCount});

  final String? title;
  final int wordCount;
}

/// Accumulates the first Markdown heading and word count without keeping the
/// document in memory.
class TextDocumentAccumulator {
  int _wordCount = 0;
  bool _inToken = false;
  bool _tokenHasWord = false;

  String? _title;
  bool _titleDone = false;
  int _lineStage = 0;
  int _leading = 0;
  int _hashes = 0;
  final StringBuffer _rest = StringBuffer();

  /// Adds the next decoded [chunk] of the document.
  void add(String chunk) {
    if (chunk.isEmpty) return;
    _countWords(chunk);
    if (!_titleDone) _scanTitle(chunk);
  }

  /// Finishes accumulation and returns the result.
  TextDocumentSummary finish() {
    if (!_titleDone && _lineStage == 3) _finishHeadingLine();
    if (_inToken && _tokenHasWord) _wordCount++;
    _inToken = false;
    _tokenHasWord = false;
    return TextDocumentSummary(title: _title, wordCount: _wordCount);
  }

  void _countWords(String chunk) {
    final length = chunk.length;
    var i = 0;
    while (i < length) {
      final code = chunk.codeUnitAt(i);
      if (_isProbeWhitespace(code)) {
        if (_inToken) {
          if (_tokenHasWord) _wordCount++;
          _inToken = false;
          _tokenHasWord = false;
        }
        i++;
        continue;
      }
      var end = i + 1;
      while (end < length && !_isProbeWhitespace(chunk.codeUnitAt(end))) {
        end++;
      }
      if (!_inToken) {
        _inToken = true;
        _tokenHasWord = false;
      }
      if (!_tokenHasWord && _wordPattern.hasMatch(chunk.substring(i, end))) {
        _tokenHasWord = true;
      }
      i = end;
    }
  }

  void _scanTitle(String chunk) {
    for (final code in chunk.codeUnits) {
      if (code == 0x0A || code == 0x0D) {
        if (_lineStage == 3) {
          _finishHeadingLine();
          if (_titleDone) return;
        } else {
          _resetLine();
        }
        continue;
      }
      switch (_lineStage) {
        case 0:
          if (_isProbeWhitespace(code)) {
            if (_leading < 3) {
              _leading++;
            } else {
              _lineStage = 4;
            }
          } else if (code == 0x23) {
            _hashes = 1;
            _lineStage = 1;
          } else {
            _lineStage = 4;
          }
        case 1:
          if (code == 0x23) {
            if (_hashes < 6) {
              _hashes++;
            } else {
              _lineStage = 4;
            }
          } else if (_isProbeWhitespace(code)) {
            _rest.clear();
            _lineStage = 3;
          } else {
            _lineStage = 4;
          }
        case 3:
          _rest.writeCharCode(code);
        default:
          break;
      }
    }
  }

  void _finishHeadingLine() {
    final title = _titleFromRest(_rest.toString());
    if (title != null) {
      _title = title;
      _titleDone = true;
    }
    _resetLine();
  }

  void _resetLine() {
    _lineStage = 0;
    _leading = 0;
    _hashes = 0;
    _rest.clear();
  }

  String? _titleFromRest(String rest) {
    final trimmed = rest.trim();
    if (trimmed.isEmpty) return null;
    var end = trimmed.length;
    while (end > 1) {
      final code = trimmed.codeUnitAt(end - 1);
      if (code != 0x23 && !_isProbeWhitespace(code)) break;
      end--;
    }
    final title = trimmed.substring(0, end).trim();
    return title.isEmpty ? null : title;
  }
}

bool _isProbeWhitespace(int code) =>
    (code >= 0x09 && code <= 0x0D) ||
    code == 0x20 ||
    code == 0x85 ||
    code == 0xA0 ||
    code == 0x1680 ||
    (code >= 0x2000 && code <= 0x200A) ||
    code == 0x2028 ||
    code == 0x2029 ||
    code == 0x202F ||
    code == 0x205F ||
    code == 0x3000 ||
    code == 0xFEFF;
