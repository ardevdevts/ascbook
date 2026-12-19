import 'package:galley/galley.dart';
import 'package:pdfrx/pdfrx.dart';

import '../settings/app_settings.dart';
import 'sentence_splitter.dart';
import 'tts_controller.dart';

/// Maps saved speech settings to Galley's speech options.
SpeechOptions speechOptionsFor(TtsSettings settings) => SpeechOptions(
  skipNotes: settings.skipNotes,
  skipRubyAnnotations: settings.skipRuby,
  readImageAlt: settings.readImageAlt,
);

/// Speaks an EPUB through Galley's sentence reader and paints the spoken
/// range with `showSpoken`.
class EpubTtsSource implements TtsSource {
  EpubTtsSource({required this.controller, required this.reader});

  final GalleyController controller;
  final SentenceReader reader;

  @override
  Future<TtsUtterance?> next() async {
    final sentence = await reader.next();
    if (sentence == null) return null;
    return TtsUtterance(
      text: sentence.text,
      language: sentence.language,
      chapter: sentence.start.spineIndex,
      token: sentence,
    );
  }

  @override
  Future<void> show(
    TtsUtterance? utterance, {
    required bool follow,
    bool highlight = true,
  }) async {
    if (utterance == null) {
      controller.clearSpoken();
      return;
    }
    final sentence = utterance.token;
    if (sentence is! Sentence) return;
    await controller.showSpoken(sentence.start, sentence.end, follow: follow);
    if (!highlight) controller.clearSpoken();
  }

  @override
  Future<void> dispose() => reader.dispose();
}

/// Speaks plain text and Markdown. The reader gets the sentence to scroll to
/// through [onShow].
class TextTtsSource implements TtsSource {
  TextTtsSource({
    required String text,
    required int fromOffset,
    required this.onShow,
  }) : _sentences = TextSentenceIterator(text) {
    final offset = fromOffset < 0 ? 0 : fromOffset;
    var next = _sentences.next();
    while (next != null && next.end <= offset) {
      next = _sentences.next();
    }
    _next = next;
  }

  final Future<void> Function(TextSentence? sentence, bool follow) onShow;
  final TextSentenceIterator _sentences;
  TextSentence? _next;

  @override
  Future<TtsUtterance?> next() async {
    final sentence = _next ?? _sentences.next();
    if (sentence == null) return null;
    _next = null;
    return TtsUtterance(text: sentence.text, token: sentence);
  }

  @override
  Future<void> show(
    TtsUtterance? utterance, {
    required bool follow,
    bool highlight = true,
  }) async {
    final sentence = utterance?.token;
    await onShow(sentence is TextSentence ? sentence : null, follow);
  }

  @override
  Future<void> dispose() async {}
}

/// A PDF sentence together with the 1-based page it came from.
class PdfSentenceRange {
  const PdfSentenceRange({required this.page, required this.sentence});

  final int page;
  final TextSentence sentence;
}

/// Speaks the text layer of a PDF, page by page.
///
/// Pages without text are skipped; [onEmptyPage] fires once so the reader can
/// show a single notice. [onPage] turns the viewer to the page being spoken.
class PdfTtsSource implements TtsSource {
  PdfTtsSource({
    required PdfDocument document,
    required int startPage,
    required this.onPage,
    this.onEmptyPage,
  }) : _document = document,
       _page = startPage.clamp(1, document.pages.length);

  final PdfDocument _document;
  final void Function(int page) onPage;
  final void Function()? onEmptyPage;

  final List<TextSentence> _queue = [];
  int _queueIndex = 0;
  int _page;
  int? _shownPage;
  bool _noticedEmptyPage = false;

  @override
  Future<TtsUtterance?> next() async {
    final pageCount = _document.pages.length;
    while (_page <= pageCount) {
      if (_queueIndex >= _queue.length) {
        _queue.clear();
        _queueIndex = 0;
        final text = await _pageText(_page);
        final sentences = splitTextSentences(text ?? '');
        if (sentences.isEmpty) {
          if (!_noticedEmptyPage) {
            _noticedEmptyPage = true;
            onEmptyPage?.call();
          }
          _page++;
          continue;
        }
        _queue.addAll(sentences);
      }
      final sentence = _queue[_queueIndex++];
      return TtsUtterance(
        text: sentence.text,
        chapter: _page,
        token: PdfSentenceRange(page: _page, sentence: sentence),
      );
    }
    return null;
  }

  Future<String?> _pageText(int pageNumber) async {
    try {
      final page = await _document.pages[pageNumber - 1].ensureLoaded();
      final raw = await page.loadText();
      return raw?.fullText;
    } on Object {
      return null;
    }
  }

  @override
  Future<void> show(
    TtsUtterance? utterance, {
    required bool follow,
    bool highlight = true,
  }) async {
    final token = utterance?.token;
    if (token is! PdfSentenceRange) return;
    if (token.page == _shownPage) return;
    _shownPage = token.page;
    onPage(token.page);
  }

  @override
  Future<void> dispose() async {}
}
