import 'package:ascbook/features/stats/reading_pace.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('EPUB time left uses word count and words-per-hour pace', () {
    const pace = BookReadingPace(
      valuePerHour: 15000,
      unit: 'words',
      isFallback: true,
    );
    final minutes = estimatedTimeLeftMinutes(
      format: 'epub',
      progress: 0.5,
      wordCount: 10000,
      pageCount: 100,
      pace: pace,
    );
    expect(minutes, 20);
  });

  test('PDF time left uses page count and pages-per-hour pace', () {
    const pace = BookReadingPace(
      valuePerHour: 40,
      unit: 'pages',
      isFallback: true,
    );
    final minutes = estimatedTimeLeftMinutes(
      format: 'pdf',
      progress: 0.5,
      pageCount: 100,
      pace: pace,
    );
    expect(minutes, 80);
  });

  test('EPUB pace falls back to words per hour without sessions', () {
    final pace = estimateBookPace(events: const [], format: 'epub');
    expect(pace.unit, 'words');
    expect(pace.valuePerHour, epubFallbackWordsPerHour);
    expect(pace.isFallback, isTrue);
  });
}
