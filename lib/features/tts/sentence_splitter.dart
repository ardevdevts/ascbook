/// One sentence of plain text and its range in the source string.
class TextSentence {
  const TextSentence({
    required this.text,
    required this.start,
    required this.end,
  });

  /// Text to speak, with whitespace collapsed to single spaces.
  final String text;

  /// Index of the first source character of the sentence.
  final int start;

  /// Index just after the last source character of the sentence.
  final int end;
}

final RegExp _whitespacePattern = RegExp(r'\s+');

/// Splits plain text into speakable sentences without a natural-language
/// dependency.
///
/// Sentence ends at `.`, `!`, `?`, `…`, or a line break, followed by
/// whitespace or the end of the text. Closing quotes and brackets stay with the
/// sentence. A punctuation mark followed by a lowercase letter or digit does
/// not end a sentence, so common abbreviations and decimals stay together.
/// Very long sentences are split at a whitespace near [maxLength].
List<TextSentence> splitTextSentences(String text, {int maxLength = 600}) {
  final iterator = TextSentenceIterator(text, maxLength: maxLength);
  final result = <TextSentence>[];
  for (
    var sentence = iterator.next();
    sentence != null;
    sentence = iterator.next()
  ) {
    result.add(sentence);
  }
  return result;
}

/// Lazily yields sentences from [text] without materializing the full list.
class TextSentenceIterator {
  TextSentenceIterator(this._text, {this.maxLength = 600});

  final String _text;
  final int maxLength;
  int _cursor = 0;

  /// Returns the next sentence, or null when the text is exhausted.
  TextSentence? next() {
    final text = _text;
    final length = text.length;
    var i = _cursor;
    while (i < length) {
      while (i < length && _isSpace(text.codeUnitAt(i))) {
        i++;
      }
      if (i >= length) break;
      final start = i;
      var end = -1;
      var i1 = i;
      while (i1 < length) {
        final code = text.codeUnitAt(i1);
        if (code == 0x0A || code == 0x0D) {
          end = i1 + 1;
          break;
        }
        final isStop =
            code == 0x2E || // .
            code == 0x21 || // !
            code == 0x3F || // ?
            code == 0x2026; // …
        if (isStop) {
          var j = i1 + 1;
          while (j < length) {
            final next = text.codeUnitAt(j);
            final punctuation =
                next == 0x2E ||
                next == 0x21 ||
                next == 0x3F ||
                next == 0x2026 ||
                next == 0x2026;
            final closing =
                next == 0x22 || // "
                next == 0x27 || // '
                next == 0x2019 || // ’
                next == 0x201D || // ”
                next == 0x29 || // )
                next == 0x5D; // ]
            if (punctuation || closing) {
              j++;
            } else {
              break;
            }
          }
          var k = j;
          while (k < length && _isSpace(text.codeUnitAt(k))) {
            k++;
          }
          final atEnd = k >= length;
          final nextLowerOrDigit =
              !atEnd && _isLowerOrDigit(text.codeUnitAt(k));
          if (atEnd || !nextLowerOrDigit) {
            end = k;
            break;
          }
        }
        if (i1 - start + 1 >= maxLength) {
          end = _splitLong(text, start, i1);
          break;
        }
        i1++;
      }
      if (end < 0) end = length;
      if (end > length) end = length;
      if (end <= start) {
        i = start + 1;
        continue;
      }
      final raw = text.substring(start, end);
      final cleaned = raw.replaceAll(_whitespacePattern, ' ').trim();
      i = end;
      if (cleaned.isNotEmpty) {
        _cursor = i;
        return TextSentence(text: cleaned, start: start, end: end);
      }
    }
    _cursor = i;
    return null;
  }
}

int _splitLong(String text, int start, int limitIndex) {
  var split = limitIndex;
  while (split > start && !_isSpace(text.codeUnitAt(split))) {
    split--;
  }
  if (split <= start) return limitIndex + 1;
  return split + 1;
}

bool _isSpace(int code) =>
    code == 0x20 ||
    code == 0x09 ||
    code == 0x0A ||
    code == 0x0D ||
    code == 0xA0 ||
    code == 0x2000 ||
    code == 0x2001 ||
    code == 0x2002 ||
    code == 0x2003 ||
    code == 0x2009 ||
    code == 0x202F ||
    code == 0x3000;

bool _isLowerOrDigit(int code) =>
    (code >= 0x61 && code <= 0x7A) || (code >= 0x30 && code <= 0x39);
