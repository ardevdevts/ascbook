import 'package:ascbook/features/tts/sentence_splitter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('empty and whitespace-only text has no sentences', () {
    expect(splitTextSentences(''), isEmpty);
    expect(splitTextSentences('  \n\t '), isEmpty);
  });

  test('splits on sentence punctuation and line breaks with offsets', () {
    const text = 'Hello world.\nHow are you? Fine!';
    final sentences = splitTextSentences(text);
    expect(sentences.map((s) => s.text).toList(), [
      'Hello world.',
      'How are you?',
      'Fine!',
    ]);
    expect(sentences.first.start, 0);
    for (final sentence in sentences) {
      expect(
        text.substring(sentence.start, sentence.end).trim(),
        sentence.text,
      );
    }
  });

  test('keeps abbreviations and decimals together', () {
    expect(
      splitTextSentences('e.g. this stays one sentence.').single.text,
      'e.g. this stays one sentence.',
    );
    expect(
      splitTextSentences('Pi is 3.14 today.').single.text,
      'Pi is 3.14 today.',
    );
  });

  test('closing quotes stay with the sentence', () {
    final sentences = splitTextSentences('He said "Go." Then left.');
    expect(sentences.map((s) => s.text).toList(), [
      'He said "Go."',
      'Then left.',
    ]);
  });

  test('long text splits near the maximum length at whitespace', () {
    final text = List.filled(60, 'word').join(' ');
    final sentences = splitTextSentences(text, maxLength: 40);
    expect(sentences.length, greaterThan(1));
    for (final sentence in sentences) {
      expect(sentence.text.length, lessThanOrEqualTo(40));
      expect(sentence.text.trim(), sentence.text);
    }
  });
}
