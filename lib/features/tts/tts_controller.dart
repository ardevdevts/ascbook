import 'dart:async';

import 'package:flutter/foundation.dart';

import '../settings/app_settings.dart';
import 'speech_engine.dart';

/// Playback state of a read-aloud session.
enum TtsPlaybackState { idle, playing, paused }

/// Why a session ended on its own.
enum TtsEndReason { endOfBook, noSpeakableText }

/// One-time notices a session can raise.
enum TtsNotice { voiceUnavailable }

/// One sentence handed to the speech engine.
class TtsUtterance {
  const TtsUtterance({
    required this.text,
    this.language,
    this.chapter,
    this.token,
  });

  /// Text to speak.
  final String text;

  /// Language of this sentence, when the source knows it.
  final String? language;

  /// Chapter or section index, used by the end-of-chapter sleep timer.
  final int? chapter;

  /// Source-specific handle (a Galley sentence, a text range, a page).
  final Object? token;
}

/// Supplies sentences in reading order and paints the one being spoken.
abstract class TtsSource {
  /// The next sentence, or `null` at the end of the document.
  Future<TtsUtterance?> next();

  /// Shows [utterance] in the reader, or clears the highlight when it is
  /// `null`. [follow] scrolls or turns the page to keep it on screen;
  /// [highlight] paints the spoken range when the format supports it.
  Future<void> show(
    TtsUtterance? utterance, {
    required bool follow,
    bool highlight = true,
  });

  /// Releases the source. Pending [next] calls complete with `null`.
  Future<void> dispose();
}

/// Opens a source at [from], or at the reader's visible position when `null`.
typedef TtsSourceFactory = Future<TtsSource?> Function(
  TtsSettings settings,
  TtsUtterance? from,
);

/// Owns one read-aloud session: it asks the source for sentences, speaks
/// them, follows the highlight, and keeps the playback state for the UI.
///
/// The controller is format-agnostic: each reader provides a [TtsSource] and
/// a [TtsSourceFactory]. A generation counter drops callbacks from a session
/// that was stopped, paused, skipped, or restarted.
class TtsController extends ChangeNotifier {
  TtsController({SpeechEngine? engine, this.onEnded, this.onNotice})
    : _engine = engine ?? sharedSpeechEngine();

  final SpeechEngine _engine;

  /// Called when a session ends by itself.
  final ValueChanged<TtsEndReason>? onEnded;

  /// Called for one-time messages, such as a missing saved voice.
  final ValueChanged<TtsNotice>? onNotice;

  TtsSourceFactory? _sourceFactory;
  TtsSource? _source;
  TtsSettings _settings = const TtsSettings();
  List<SpeechVoice> _voices = const [];
  SpeechVoice? _voice;
  String? _bookLanguage;

  TtsUtterance? _current;
  TtsUtterance? _previous;
  int _generation = 0;
  TtsPlaybackState _state = TtsPlaybackState.idle;
  SpeechException? _error;
  bool _hadSpeech = false;
  bool _disposed = false;

  String? _appliedVoiceKey;
  String? _appliedLanguage;

  Timer? _sleepTimer;
  DateTime? _sleepEndsAt;
  bool _sleepAtChapterEnd = false;
  int? _sleepChapter;

  TtsPlaybackState get state => _state;
  bool get isActive => _state != TtsPlaybackState.idle;
  bool get isPlaying => _state == TtsPlaybackState.playing;
  bool get isPaused => _state == TtsPlaybackState.paused;
  TtsUtterance? get current => _current;
  TtsSettings get settings => _settings;
  SpeechVoice? get voice => _voice;
  SpeechException? get error => _error;
  DateTime? get sleepEndsAt => _sleepEndsAt;
  bool get sleepAtChapterEnd => _sleepAtChapterEnd;

  String get currentText => _current?.text ?? '';

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Starts a new session at the reader's visible position.
  Future<void> start({
    required TtsSettings settings,
    required TtsSourceFactory sourceFactory,
    String? bookLanguage,
  }) async {
    await stop();
    _settings = settings;
    _sourceFactory = sourceFactory;
    _bookLanguage = bookLanguage;
    _error = null;
    _hadSpeech = false;
    _current = null;
    _previous = null;
    _appliedVoiceKey = null;
    _appliedLanguage = null;
    try {
      await _engine.init();
      _voices = await _engine.voices();
    } on SpeechException catch (error) {
      _error = error;
      _notify();
      return;
    }
    _voice = resolveSpeechVoice(
      _voices,
      id: settings.voiceId,
      locale: settings.voiceLocale,
      language: bookLanguage,
    );
    if (settings.hasVoice &&
        !speechVoiceMatches(
          _voice,
          id: settings.voiceId,
          locale: settings.voiceLocale,
        )) {
      onNotice?.call(TtsNotice.voiceUnavailable);
    }
    final source = await _openSource(null);
    if (source == null) {
      _notify();
      return;
    }
    _source = source;
    _state = TtsPlaybackState.playing;
    _notify();
    _beginRun();
  }

  Future<TtsSource?> _openSource(TtsUtterance? from) async {
    final factory = _sourceFactory;
    if (factory == null) return null;
    try {
      final source = await factory(_settings, from);
      if (source == null) {
        _error = const SpeechException(SpeechExceptionKind.noText);
      }
      return source;
    } on Object catch (error) {
      _error = SpeechException(SpeechExceptionKind.failed, '$error');
      return null;
    }
  }

  void _beginRun() {
    final generation = ++_generation;
    unawaited(_run(generation));
  }

  Future<void> _run(int generation) async {
    while (generation == _generation && _state == TtsPlaybackState.playing) {
      var utterance = _current;
      if (utterance == null) {
        final source = _source;
        if (source == null) return;
        try {
          utterance = await source.next();
        } on Object catch (error) {
          if (generation != _generation) return;
          _error = SpeechException(SpeechExceptionKind.failed, '$error');
          _state = TtsPlaybackState.paused;
          _notify();
          return;
        }
        if (generation != _generation) return;
        if (utterance == null) {
          await _finish();
          return;
        }
        _current = utterance;
        _notify();
        if (_sleepAtChapterEnd &&
            _sleepChapter != null &&
            utterance.chapter != null &&
            utterance.chapter != _sleepChapter) {
          _clearSleepTimer();
          _state = TtsPlaybackState.paused;
          _notify();
          return;
        }
      }
      final source = _source;
      if (source == null) return;
      try {
        await source.show(
          utterance,
          follow: _settings.followSpeech,
          highlight: _settings.highlightSentence,
        );
        if (generation != _generation || _state != TtsPlaybackState.playing) {
          return;
        }
        await _engine.configure(
          rate: _settings.rate,
          pitch: _settings.pitch,
          volume: _settings.volume,
        );
        if (generation != _generation || _state != TtsPlaybackState.playing) {
          return;
        }
        final language = utterance.language ?? _bookLanguage;
        final voiceKey = _voice?.stableKey;
        if (voiceKey != _appliedVoiceKey || language != _appliedLanguage) {
          await _engine.setVoice(_voice, language: language);
          _appliedVoiceKey = voiceKey;
          _appliedLanguage = language;
        }
        if (generation != _generation || _state != TtsPlaybackState.playing) {
          return;
        }
        _hadSpeech = true;
        await _engine.speak(utterance.text);
      } on SpeechException catch (error) {
        if (generation != _generation) return;
        _error = error;
        _state = TtsPlaybackState.paused;
        _notify();
        return;
      } on Object catch (error) {
        if (generation != _generation) return;
        _error = SpeechException(SpeechExceptionKind.failed, '$error');
        _state = TtsPlaybackState.paused;
        _notify();
        return;
      }
      if (generation != _generation || _state != TtsPlaybackState.playing) {
        return;
      }
      _previous = utterance;
      _current = null;
      _notify();
    }
  }

  Future<void> _finish() async {
    final source = _source;
    _source = null;
    _state = TtsPlaybackState.idle;
    _current = null;
    _previous = null;
    _clearSleepTimer();
    _notify();
    await _engine.stop();
    if (source != null) {
      try {
        await source.show(null, follow: false);
      } on Object {
        // The reader may already be gone.
      }
      await source.dispose();
    }
    onEnded?.call(
      _hadSpeech ? TtsEndReason.endOfBook : TtsEndReason.noSpeakableText,
    );
  }

  Future<void> pause() async {
    if (_state != TtsPlaybackState.playing) return;
    _generation++;
    _state = TtsPlaybackState.paused;
    _notify();
    await _engine.stop();
  }

  Future<void> resume() async {
    if (_state != TtsPlaybackState.paused) return;
    _error = null;
    _state = TtsPlaybackState.playing;
    _notify();
    _beginRun();
  }

  /// Retries the current sentence after an engine error.
  Future<void> retry() async {
    _error = null;
    await resume();
  }

  /// Stops the session and releases its source. The highlight is cleared.
  Future<void> stop() async {
    _generation++;
    _state = TtsPlaybackState.idle;
    _current = null;
    _previous = null;
    _error = null;
    _hadSpeech = false;
    _clearSleepTimer();
    final source = _source;
    _source = null;
    _notify();
    await _engine.stop();
    if (source != null) {
      try {
        await source.show(null, follow: false);
      } on Object {
        // The reader may already be gone.
      }
      await source.dispose();
    }
  }

  /// Skips to the next sentence, keeping the play/pause state.
  Future<void> nextSentence() async {
    if (!isActive) return;
    _generation++;
    await _engine.stop();
    _previous = _current;
    _current = null;
    if (_state == TtsPlaybackState.playing) {
      _notify();
      _beginRun();
      return;
    }
    await _prime();
  }

  /// Goes back to the previous sentence, keeping the play/pause state.
  Future<void> previousSentence() async {
    if (!isActive) return;
    _generation++;
    await _engine.stop();
    final previous = _previous;
    if (previous != null) {
      _previous = null;
      _current = previous;
      if (_state == TtsPlaybackState.playing) {
        _notify();
        _beginRun();
      } else {
        await _showCurrent();
      }
      return;
    }
    // No history: speak the current sentence again.
    if (_state == TtsPlaybackState.playing) _beginRun();
  }

  Future<void> _prime() async {
    final source = _source;
    if (source == null) return;
    try {
      final utterance = await source.next();
      _current = utterance;
      if (utterance != null) {
        await source.show(
          utterance,
          follow: _settings.followSpeech,
          highlight: _settings.highlightSentence,
        );
      }
    } on Object catch (error) {
      _error = SpeechException(SpeechExceptionKind.failed, '$error');
    }
    _notify();
  }

  Future<void> _showCurrent() async {
    final source = _source;
    final current = _current;
    if (source == null || current == null) return;
    try {
      await source.show(
        current,
        follow: _settings.followSpeech,
        highlight: _settings.highlightSentence,
      );
    } on Object {
      // Best effort while paused.
    }
    _notify();
  }

  /// Applies changed settings. Rate, pitch, and volume apply to the next
  /// sentence; a voice change restarts the current one; content options
  /// reopen the source at the current sentence.
  Future<void> applySettings(TtsSettings next) async {
    final previous = _settings;
    _settings = next;
    final voiceChanged =
        previous.voiceId != next.voiceId ||
        previous.voiceLocale != next.voiceLocale;
    final contentChanged =
        previous.skipNotes != next.skipNotes ||
        previous.skipRuby != next.skipRuby ||
        previous.readImageAlt != next.readImageAlt;
    if (voiceChanged) {
      _voice = resolveSpeechVoice(
        _voices,
        id: next.voiceId,
        locale: next.voiceLocale,
        language: _bookLanguage,
      );
      _appliedVoiceKey = null;
      _appliedLanguage = null;
      if (next.hasVoice &&
          !speechVoiceMatches(
            _voice,
            id: next.voiceId,
            locale: next.voiceLocale,
          )) {
        onNotice?.call(TtsNotice.voiceUnavailable);
      }
      await _restartCurrent();
    } else if (contentChanged && isActive) {
      await _reopen(from: _current);
    }
    _notify();
  }

  /// Moves speech to the reader's visible position, keeping play/pause.
  Future<void> jumpToVisible() => _reopen(from: null);

  Future<void> _reopen({TtsUtterance? from}) async {
    if (!isActive) return;
    _generation++;
    await _engine.stop();
    final old = _source;
    _source = null;
    if (old != null) {
      try {
        await old.show(null, follow: false);
      } on Object {
        // Ignore a source whose reader is gone.
      }
      await old.dispose();
    }
    final source = await _openSource(from);
    if (source == null) {
      _state = TtsPlaybackState.paused;
      _notify();
      return;
    }
    _source = source;
    _current = null;
    if (_state == TtsPlaybackState.playing) {
      _beginRun();
    } else {
      await _prime();
    }
  }

  Future<void> _restartCurrent() async {
    if (!isActive) return;
    _generation++;
    await _engine.stop();
    if (_state == TtsPlaybackState.playing) _beginRun();
  }

  /// Speaks [sample] with the current voice. During a session the current
  /// sentence resumes afterwards.
  Future<void> preview(String sample) async {
    final wasPlaying = _state == TtsPlaybackState.playing;
    if (wasPlaying) await pause();
    try {
      await _engine.init();
      await _engine.configure(
        rate: _settings.rate,
        pitch: _settings.pitch,
        volume: _settings.volume,
      );
      await _engine.setVoice(_voice, language: _bookLanguage);
      await _engine.speak(sample);
    } on SpeechException catch (error) {
      _error = error;
      _notify();
    } finally {
      if (wasPlaying) await resume();
    }
  }

  /// Restarts the current sentence with the latest voice and settings.
  Future<void> restartCurrent() => _restartCurrent();

  /// Sets the sleep timer. Pass `null` for both arguments to turn it off.
  void setSleepTimer(Duration? duration, {bool endOfChapter = false}) {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepEndsAt = null;
    _sleepAtChapterEnd = endOfChapter;
    _sleepChapter = endOfChapter ? _current?.chapter : null;
    if (endOfChapter && _sleepChapter == null) {
      // No chapter information yet: stop at the next chapter boundary seen.
      _sleepChapter = -1;
    }
    if (duration != null) {
      _sleepEndsAt = DateTime.now().add(duration);
      _sleepTimer = Timer(duration, () {
        _sleepTimer = null;
        _sleepEndsAt = null;
        unawaited(pause());
      });
    }
    _notify();
  }

  void _clearSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepEndsAt = null;
    _sleepAtChapterEnd = false;
    _sleepChapter = null;
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _sleepTimer?.cancel();
    final source = _source;
    _source = null;
    unawaited(_engine.stop());
    if (source != null) unawaited(source.dispose());
    super.dispose();
  }
}
