import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:galley/galley.dart' show DocumentPosition;

import '../settings/app_settings.dart';
import 'soundtrack_audio.dart';
import 'soundtrack_client.dart';
import 'soundtrack_models.dart';

/// Loads the readable text and title of one EPUB spine item.
class SoundtrackChapterContent {
  const SoundtrackChapterContent({
    required this.spineIndex,
    required this.title,
    required this.text,
  });

  final int spineIndex;
  final String title;

  /// The chapter's reading text, used for passage offsets and planning.
  final String text;
}

/// Character-offset range resolved to positions in the open EPUB.
class SoundtrackCueRange {
  const SoundtrackCueRange({required this.start, required this.end});

  final DocumentPosition start;

  /// Exclusive end.
  final DocumentPosition end;
}

typedef SoundtrackChapterLoader = Future<SoundtrackChapterContent?> Function(
  int spineIndex,
);

typedef SoundtrackCueRangeResolver = Future<SoundtrackCueRange?> Function(
  int spineIndex,
  int startOffset,
  int endOffset,
);

/// Lifecycle of the soundtrack plan for one chapter.
enum SoundtrackPlanPhase { idle, loading, ready, empty, failed }

/// Visible state of one chapter's plan.
class SoundtrackPlanState {
  const SoundtrackPlanState._(this.phase, this.plan, this.error);

  const SoundtrackPlanState.idle()
    : this._(SoundtrackPlanPhase.idle, null, null);

  const SoundtrackPlanState.loading()
    : this._(SoundtrackPlanPhase.loading, null, null);

  const SoundtrackPlanState.ready(ChapterSoundtrackPlan plan)
    : this._(SoundtrackPlanPhase.ready, plan, null);

  const SoundtrackPlanState.empty([ChapterSoundtrackPlan? plan])
    : this._(SoundtrackPlanPhase.empty, plan, null);

  const SoundtrackPlanState.failed(String error)
    : this._(SoundtrackPlanPhase.failed, null, error);

  final SoundtrackPlanPhase phase;
  final ChapterSoundtrackPlan? plan;
  final String? error;

  bool get isLoading => phase == SoundtrackPlanPhase.loading;
  bool get hasCues => plan?.cues.isNotEmpty ?? false;
}

/// The cue currently audible (or fading in).
class SoundtrackPlayingCue {
  const SoundtrackPlayingCue({required this.spineIndex, required this.cue});

  final int spineIndex;
  final SoundtrackCue cue;

  String get key =>
      '$spineIndex:${cue.startOffset}:${cue.endOffset}:${cue.trackId}';
}

/// Coordinates chapter planning, cue lookup, and music playback for a reader.
///
/// Plans the current chapter and pre-plans the next readable chapter with the
/// LLM. Playback only runs while the reading position is inside a planned cue.
class SoundtrackController extends ChangeNotifier {
  SoundtrackController({
    required AppSettingsController settings,
    required this.bookTitle,
    required this.chapterCount,
    required this.loadChapter,
    required this.resolveCueRange,
    SoundtrackPlanner? planner,
    this.audioFactory,
  }) : _settingsController = settings,
       _planner = planner ?? RoutingSoundtrackPlanner() {
    _settingsSnapshot = settings.soundtrack;
    settings.addListener(_onSettingsChanged);
  }

  final AppSettingsController _settingsController;
  final String bookTitle;
  final int chapterCount;
  final SoundtrackChapterLoader loadChapter;
  final SoundtrackCueRangeResolver resolveCueRange;
  final SoundtrackPlanner _planner;

  /// Creates the audio player on first playback; `null` uses `audioplayers`.
  final SoundtrackAudio Function()? audioFactory;
  SoundtrackAudio? _audioInstance;

  SoundtrackAudio get _audio =>
      _audioInstance ??= audioFactory?.call() ?? AudioPlayersSoundtrackAudio();

  late SoundtrackSettings _settingsSnapshot;
  bool _disposed = false;

  final Map<int, SoundtrackChapterContent?> _chapters = {};
  final Map<int, SoundtrackPlanState> _states = {};
  final Map<int, ChapterSoundtrackPlan> _plans = {};
  final Map<int, List<_ResolvedCue>> _resolvedCues = {};
  final Map<int, ChapterSoundtrackPlan> _resolvedPlan = {};
  final Map<int, Future<void>> _inFlight = {};

  int? _currentSpine;
  DocumentPosition? _position;
  int? _nextSpine;
  int _upcomingToken = 0;
  int _evaluateSequence = 0;
  int _playToken = 0;
  bool _audioActive = false;
  bool _lifecycleSuspended = false;
  bool _speechActive = false;
  SoundtrackPlayingCue? _playingCue;
  String? _dismissedCueKey;
  String? _playbackError;

  /// Currently visible chapter, or `null` before the reader settles.
  int? get currentSpine => _currentSpine;

  /// The next non-empty chapter being pre-planned, if any.
  int? get nextSpine => _nextSpine;

  /// Cue currently playing, or `null` when the reader is in a silent stretch.
  SoundtrackPlayingCue? get playingCue => _playingCue;

  /// Latest audio playback error, if any.
  String? get playbackError => _playbackError;

  /// Whether the feature is enabled and fully configured.
  bool get isActive => _settingsController.soundtrack.isActive;

  SoundtrackSettings get settings => _settingsController.soundtrack;

  /// State of the plan for [spine]; [SoundtrackPlanState.idle] if unknown.
  SoundtrackPlanState stateFor(int? spine) {
    if (spine == null) return const SoundtrackPlanState.idle();
    return _states[spine] ?? const SoundtrackPlanState.idle();
  }

  /// Chapter title learned while planning, when available.
  String? titleFor(int? spine) {
    if (spine == null) return null;
    return _states[spine]?.plan?.chapterTitle ?? _chapters[spine]?.title;
  }

  /// Tells the controller which spine item and page start the reader shows.
  void setReadingPosition(int spineIndex, DocumentPosition? position) {
    if (_disposed) return;
    final spineChanged = spineIndex != _currentSpine;
    final positionChanged = position != _position;
    if (!spineChanged && !positionChanged) return;
    _currentSpine = spineIndex;
    _position = position;
    if (spineChanged) {
      _dismissedCueKey = null;
      _playbackError = null;
      _clearPlayback(notify: false);
      _upcomingToken++;
      _nextSpine = spineIndex + 1 < chapterCount ? spineIndex + 1 : null;
      if (isActive) _syncUpcoming(notifySearch: false);
      notifyListeners();
    }
    unawaited(_evaluate());
  }

  /// Pauses playback while the app is in the background; resumes the cue when
  /// the reader returns if the page is still inside it.
  void setLifecycleSuspended(bool suspended) {
    if (_disposed || _lifecycleSuspended == suspended) return;
    _lifecycleSuspended = suspended;
    if (suspended) {
      _clearPlayback();
    } else {
      unawaited(_evaluate());
    }
  }

  /// Pauses soundtrack playback while read-aloud is speaking.
  void setSpeechActive(bool active) {
    if (_disposed || _speechActive == active) return;
    _speechActive = active;
    if (active) {
      _clearPlayback();
    } else {
      unawaited(_evaluate());
    }
  }

  /// Stops the current cue for the rest of its section. Music stays silent
  /// until a later cue or a re-plan.
  void stopCurrentCue() {
    final playing = _playingCue;
    if (playing == null) return;
    _dismissedCueKey = playing.key;
    _clearPlayback();
  }

  /// Forces a fresh plan for the current chapter and the next readable one.
  void refreshPlans() {
    if (_disposed || _currentSpine == null || !isActive) return;
    _dismissedCueKey = null;
    _playbackError = null;
    _syncUpcoming(forceFirst: true);
  }

  void _syncUpcoming({bool forceFirst = false, bool notifySearch = true}) {
    final current = _currentSpine;
    if (current == null || !isActive) return;
    final token = ++_upcomingToken;
    _nextSpine = current + 1 < chapterCount ? current + 1 : null;
    if (notifySearch) notifyListeners();
    unawaited(_ensureChapter(current, force: forceFirst));
    unawaited(_findNext(current, token, forceFirst: forceFirst));
  }

  Future<void> _findNext(
    int current,
    int token, {
    bool forceFirst = false,
  }) async {
    var force = forceFirst;
    for (var candidate = current + 1; candidate < chapterCount; candidate++) {
      if (_staleUpcoming(current, token)) return;
      _nextSpine = candidate;
      notifyListeners();
      await _ensureChapter(candidate, force: force);
      force = false;
      if (_staleUpcoming(current, token)) return;
      final state = stateFor(candidate);
      final readableChapter =
          state.phase == SoundtrackPlanPhase.ready ||
          state.phase == SoundtrackPlanPhase.failed ||
          // A readable chapter with no planned cues keeps its empty plan;
          // a chapter with no readable text has no plan and is skipped.
          (state.phase == SoundtrackPlanPhase.empty && state.plan != null);
      if (readableChapter) return;
      // Blank or non-text spine items are skipped to find the next real
      // chapter to pre-plan.
    }
    if (_staleUpcoming(current, token)) return;
    _nextSpine = null;
    notifyListeners();
  }

  bool _staleUpcoming(int current, int token) =>
      _disposed ||
      token != _upcomingToken ||
      current != _currentSpine ||
      !isActive;

  Future<void> _ensureChapter(int spine, {bool force = false}) {
    if (_disposed || !isActive) return Future.value();
    final existing = _inFlight[spine];
    if (existing != null) return existing;
    final state = stateFor(spine);
    if (!force &&
        state.phase != SoundtrackPlanPhase.idle &&
        state.phase != SoundtrackPlanPhase.failed) {
      return Future.value();
    }
    final future = _planChapter(spine, force: force);
    _inFlight[spine] = future;
    return future.whenComplete(() {
      if (identical(_inFlight[spine], future)) _inFlight.remove(spine);
      if (_disposed) return;
      if (spine == _currentSpine || spine == _nextSpine) notifyListeners();
      unawaited(_evaluate());
    });
  }

  Future<void> _planChapter(int spine, {bool force = false}) async {
    final settings = _settingsController.soundtrack;
    if (!settings.isActive) return;
    _states[spine] = const SoundtrackPlanState.loading();
    _notifyIfVisible(spine);
    try {
      final content = await _chapter(spine);
      if (_disposed) return;
      if (content == null || content.text.trim().isEmpty) {
        _plans.remove(spine);
        _resolvedCues.remove(spine);
        _states[spine] = const SoundtrackPlanState.empty();
        return;
      }
      final fingerprint = soundtrackFingerprint(content.text);
      final existing = _plans[spine];
      if (!force &&
          existing != null &&
          existing.fingerprint == fingerprint &&
          existing.chapterLength == content.text.length) {
        _states[spine] = existing.cues.isEmpty
            ? SoundtrackPlanState.empty(existing)
            : SoundtrackPlanState.ready(existing);
        return;
      }
      final cues = await _planner.planChapter(
        settings: settings,
        bookTitle: bookTitle,
        chapterNumber: spine + 1,
        chapterTitle: content.title,
        chapterText: content.text,
      );
      if (_disposed) return;
      final plan = ChapterSoundtrackPlan(
        spineIndex: spine,
        chapterTitle: content.title,
        fingerprint: fingerprint,
        chapterLength: content.text.length,
        cues: List.unmodifiable(cues),
      );
      _plans[spine] = plan;
      _resolvedCues.remove(spine);
      _states[spine] = cues.isEmpty
          ? SoundtrackPlanState.empty(plan)
          : SoundtrackPlanState.ready(plan);
    } on Object catch (error) {
      if (_disposed) return;
      _states[spine] = SoundtrackPlanState.failed(_messageFor(error));
    }
  }

  Future<SoundtrackChapterContent?> _chapter(int spine) async {
    if (_chapters.containsKey(spine)) return _chapters[spine];
    final content = await loadChapter(spine);
    _chapters[spine] = content;
    return content;
  }

  String _messageFor(Object error) {
    if (error is SoundtrackClientException) return error.message;
    return '$error';
  }

  void _onSettingsChanged() {
    if (_disposed) return;
    final previous = _settingsSnapshot;
    final next = _settingsController.soundtrack;
    _settingsSnapshot = next;
    if (!next.isActive) {
      _clearPlayback();
      notifyListeners();
      return;
    }
    if (_playingCue != null && previous.volume != next.volume) {
      final cue = _playingCue!.cue;
      unawaited(
        _audio.setVolume(clampSoundtrackVolume(next.volume * cue.volume)),
      );
    }
    final configChanged =
        previous.provider != next.provider ||
        previous.endpoint != next.endpoint ||
        previous.model != next.model ||
        previous.apiKey != next.apiKey;
    final becameActive = !previous.isActive;
    if (becameActive) {
      _dismissedCueKey = null;
      _syncUpcoming();
    } else if (configChanged) {
      final currentState = stateFor(_currentSpine);
      final nextState = stateFor(_nextSpine);
      final currentFailed = currentState.phase == SoundtrackPlanPhase.failed;
      final nextFailed = nextState.phase == SoundtrackPlanPhase.failed;
      if (currentFailed || nextFailed) {
        _retryFailed(currentFailed ? _currentSpine : _nextSpine);
      }
    }
    unawaited(_evaluate());
    notifyListeners();
  }

  void _retryFailed(int? spine) {
    if (spine == null) return;
    if (spine == _currentSpine) {
      _syncUpcoming(forceFirst: true);
    } else if (spine == _nextSpine) {
      unawaited(_ensureChapter(spine, force: true));
    }
  }

  void _notifyIfVisible(int spine) {
    if (_disposed) return;
    if (spine == _currentSpine || spine == _nextSpine) notifyListeners();
  }

  Future<void> _evaluate() async {
    if (_disposed) return;
    final settings = _settingsController.soundtrack;
    final spine = _currentSpine;
    final position = _position;
    if (!settings.isActive ||
        spine == null ||
        position == null ||
        _lifecycleSuspended ||
        _speechActive) {
      _clearPlayback();
      return;
    }
    final state = stateFor(spine);
    final plan = state.plan;
    if (state.phase != SoundtrackPlanPhase.ready || plan == null) {
      _clearPlayback();
      return;
    }

    final sequence = ++_evaluateSequence;
    var resolved = _resolvedCues[spine];
    if (resolved == null || !identical(_resolvedPlan[spine], plan)) {
      final list = <_ResolvedCue>[];
      for (final cue in plan.cues) {
        if (_disposed) return;
        try {
          final range = await resolveCueRange(
            spine,
            cue.startOffset,
            cue.endOffset,
          );
          if (range != null) {
            list.add(
              _ResolvedCue(cue: cue, start: range.start, end: range.end),
            );
          }
        } on Object {
          // A cue whose range cannot be resolved is skipped; the rest of the
          // plan can still play.
        }
      }
      if (_disposed) return;
      _resolvedCues[spine] = list;
      _resolvedPlan[spine] = plan;
      resolved = list;
    }
    if (sequence != _evaluateSequence) return;
    if (!settings.isActive ||
        _currentSpine != spine ||
        !identical(stateFor(spine).plan, plan) ||
        _lifecycleSuspended ||
        _speechActive) {
      return;
    }
    final currentPosition = _position;
    if (currentPosition == null) {
      _clearPlayback();
      return;
    }

    _ResolvedCue? match;
    for (final candidate in resolved) {
      if (currentPosition.compareTo(candidate.start) >= 0 &&
          currentPosition.compareTo(candidate.end) < 0) {
        match = candidate;
        break;
      }
    }
    if (match == null) {
      _clearPlayback();
      return;
    }
    final key = _cueKey(spine, match.cue);
    if (key == _dismissedCueKey) {
      _clearPlayback();
      return;
    }
    if (_playingCue?.key == key) return;

    // Switching cues: stop the old one and start the new one.
    _clearPlayback(notify: false, invalidateEvaluation: false);
    final playToken = ++_playToken;
    final playing = SoundtrackPlayingCue(spineIndex: spine, cue: match.cue);
    _playingCue = playing;
    _playbackError = null;
    _audioActive = true;
    notifyListeners();
    try {
      await _audio.playAsset(
        match.cue.track.assetPath,
        volume: clampSoundtrackVolume(settings.volume * match.cue.volume),
        fadeIn: const Duration(milliseconds: 900),
      );
    } on Object catch (error) {
      if (_disposed || playToken != _playToken) return;
      _audioActive = false;
      _playingCue = null;
      _playbackError = _messageFor(error);
      notifyListeners();
      return;
    }
    if (_disposed || playToken != _playToken) {
      unawaited(_audio.stop());
    }
  }

  String _cueKey(int spine, SoundtrackCue cue) =>
      '$spine:${cue.startOffset}:${cue.endOffset}:${cue.trackId}';

  /// Clears the current cue and stops audio. [invalidateEvaluation] is false
  /// only when [_evaluate] immediately replaces one cue with another.
  void _clearPlayback({bool notify = true, bool invalidateEvaluation = true}) {
    final hadCue = _playingCue != null;
    if (invalidateEvaluation) _evaluateSequence++;
    _playToken++;
    _playingCue = null;
    if (_audioActive) {
      _audioActive = false;
      unawaited(_audio.stop(fadeOut: const Duration(milliseconds: 500)));
    }
    if (hadCue && notify) notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _upcomingToken++;
    _evaluateSequence++;
    _playToken++;
    _settingsController.removeListener(_onSettingsChanged);
    _playingCue = null;
    if (_audioActive) {
      _audioActive = false;
      unawaited(_audio.stop());
    }
    _planner.close();
    final audio = _audioInstance;
    _audioInstance = null;
    if (audio != null) unawaited(audio.dispose());
    super.dispose();
  }
}

class _ResolvedCue {
  const _ResolvedCue({
    required this.cue,
    required this.start,
    required this.end,
  });

  final SoundtrackCue cue;
  final DocumentPosition start;
  final DocumentPosition end;
}
