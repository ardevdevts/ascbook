import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:galley/galley.dart' show DocumentPosition;

import '../settings/app_settings.dart';
import 'soundtrack_audio.dart';
import 'soundtrack_client.dart';
import 'soundtrack_library.dart';
import 'soundtrack_models.dart';

const Duration _soundtrackCrossfade = Duration(milliseconds: 1200);
const Duration _soundtrackFadeIn = Duration(milliseconds: 900);
const Duration _soundtrackFadeOut = Duration(milliseconds: 500);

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

/// Local approximation of what indexing the whole book will send and cost.
class SoundtrackIndexEstimate {
  const SoundtrackIndexEstimate({
    required this.totalChapters,
    required this.alreadyIndexed,
    required this.requests,
    required this.blankChapters,
    required this.estimatedInputTokens,
    required this.estimatedUsd,
    required this.isFree,
    required this.provider,
    required this.model,
  });

  /// Items in the EPUB spine.
  final int totalChapters;

  /// Chapters whose stored plan already matches the book text and can be
  /// reused (zero when re-analyzing everything).
  final int alreadyIndexed;

  /// Network requests the index run will make.
  final int requests;

  /// Spine items with no readable text; skipped without a request.
  final int blankChapters;

  /// Approximate total input tokens across [requests].
  final int estimatedInputTokens;

  /// Estimated USD cost, `0` for the free Jev route, `null` when the
  /// OpenAI-compatible provider's pricing is unknown.
  final double? estimatedUsd;

  final bool isFree;
  final SoundtrackDecisionProvider provider;
  final String model;
}

/// Progress and last result of a full-book indexing run.
class SoundtrackIndexProgress {
  const SoundtrackIndexProgress({
    this.running = false,
    this.finished = false,
    this.processed = 0,
    this.total = 0,
    this.planned = 0,
    this.reused = 0,
    this.skippedBlank = 0,
    this.currentTitle,
    this.error,
  });

  final bool running;

  /// True once a run has stopped (successfully or with [error]).
  final bool finished;

  /// Spine items processed so far.
  final int processed;

  /// Total spine items in the book.
  final int total;

  /// Chapters newly sent to the planner and stored in this run.
  final int planned;

  /// Chapters whose stored, up-to-date plan was reused.
  final int reused;

  /// Blank or non-text spine items skipped without a request.
  final int skippedBlank;

  final String? currentTitle;
  final String? error;

  bool get hasResult => finished && !running;
}

/// Coordinates chapter planning, persistence, cue lookup, and music playback.
///
/// Plans the current chapter, pre-plans the next readable chapter, and can
/// index every readable chapter in the EPUB with bounded concurrency. Transient
/// planner failures are retried with exponential backoff. Plans are saved
/// through [planStore] when one is supplied, so reopening the book reuses them.
/// Playback runs while the reading position is inside a planned cue, and when
/// continuous background music is enabled it also plays mood-matched random
/// library tracks outside cues with crossfades between them.
class SoundtrackController extends ChangeNotifier {
  SoundtrackController({
    required AppSettingsController settings,
    required this.bookTitle,
    required this.chapterCount,
    required this.loadChapter,
    required this.resolveCueRange,
    this.planStore,
    this.bookId,
    SoundtrackPlanner? planner,
    this.audioFactory,
    SoundtrackLibrary? library,
    this.indexConcurrency = 4,
    this.plannerMaxAttempts = 4,
    this.plannerRetryBaseDelay = const Duration(milliseconds: 300),
    math.Random? random,
  }) : assert(indexConcurrency > 0),
       assert(plannerMaxAttempts > 0),
       _random = random ?? math.Random(),
       _settingsController = settings,
       _library = library ?? SoundtrackLibrary.bundledOnly(),
       _planner = planner ?? RoutingSoundtrackPlanner() {
    _settingsSnapshot = settings.soundtrack;
    settings.addListener(_onSettingsChanged);
    _library.addListener(_onLibraryChanged);
    _loadStoredPlans();
  }

  final AppSettingsController _settingsController;
  final SoundtrackLibrary _library;
  final math.Random _random;

  /// Unified downloadable catalog and custom track library.
  SoundtrackLibrary get library => _library;
  final String bookTitle;
  final int chapterCount;
  final SoundtrackChapterLoader loadChapter;
  final SoundtrackCueRangeResolver resolveCueRange;

  /// Optional persistence for chapter plans.
  final SoundtrackPlanStore? planStore;

  /// Id of the book in [planStore].
  final String? bookId;
  final SoundtrackPlanner _planner;

  /// Creates the audio player on first playback; `null` uses `audioplayers`.
  final SoundtrackAudio Function()? audioFactory;

  /// Maximum number of chapter planner requests in flight during full-book
  /// indexing.
  final int indexConcurrency;

  /// Maximum attempts for one chapter planner call, including the first, when
  /// the planner does not retry transient failures itself.
  final int plannerMaxAttempts;

  /// Delay before the first retry of a transient planner failure; it doubles
  /// for each later retry.
  final Duration plannerRetryBaseDelay;

  SoundtrackAudio? _audioInstance;

  SoundtrackAudio get _audio =>
      _audioInstance ??= audioFactory?.call() ?? AudioPlayersSoundtrackAudio();

  late SoundtrackSettings _settingsSnapshot;
  bool _disposed = false;

  final Map<int, SoundtrackChapterContent?> _chapters = {};
  final Map<int, SoundtrackPlanState> _states = {};
  final Map<int, ChapterSoundtrackPlan> _plans = {};
  final Set<int> _validatedSpines = {};
  final Map<int, List<_ResolvedCue>> _resolvedCues = {};
  final Map<int, ChapterSoundtrackPlan> _resolvedPlan = {};
  final Map<int, Future<void>> _inFlight = {};
  final Set<Timer> _retryTimers = {};
  final Set<Completer<void>> _retryWaiters = {};
  final Completer<void> _disposedSignal = Completer<void>();

  int? _currentSpine;
  DocumentPosition? _position;
  int? _nextSpine;
  int _upcomingToken = 0;
  int _evaluateSequence = 0;
  int _playToken = 0;
  bool _audioActive = false;
  bool _lifecycleSuspended = false;
  bool _speechActive = false;
  bool _indexing = false;
  SoundtrackPlayingCue? _playingCue;
  SoundtrackTrack? _playingBackgroundTrack;
  Timer? _backgroundRotationTimer;
  String? _backgroundRotationTrackId;
  String? _lastPlayedTrackId;
  String? _dismissedCueKey;
  bool _backgroundDismissed = false;
  String? _playbackError;
  SoundtrackIndexProgress _indexProgress = const SoundtrackIndexProgress();

  /// Currently visible chapter, or `null` before the reader settles.
  int? get currentSpine => _currentSpine;

  /// The next non-empty chapter being pre-planned, if any.
  int? get nextSpine => _nextSpine;

  /// Cue currently playing, or `null` when the reader is in a silent stretch
  /// or listening to continuous background music.
  SoundtrackPlayingCue? get playingCue => _playingCue;

  /// Random background track currently playing outside planned cues, or
  /// `null` when continuous background music is off, paused, or silent.
  SoundtrackTrack? get playingBackgroundTrack => _playingBackgroundTrack;

  /// Latest audio playback error, if any.
  String? get playbackError => _playbackError;

  /// Whether the feature is enabled and fully configured.
  bool get isActive => _settingsController.soundtrack.isActive;

  SoundtrackSettings get settings => _settingsController.soundtrack;

  /// Progress and result of full-book indexing.
  SoundtrackIndexProgress get indexProgress => _indexProgress;

  /// Number of chapters that currently have a plan (stored or in memory).
  int get indexedChapterCount => _plans.length;

  /// Resolves a track id against the current library.
  SoundtrackTrack? trackById(String id) => _library.trackById(id);

  /// Resolves the track for [cue], falling back to the bundled lookup only
  /// for legacy callers. Returns `null` when neither has the track.
  SoundtrackTrack? trackForCue(SoundtrackCue cue) =>
      _library.trackById(cue.trackId) ?? cue.track;

  /// Whether a full-book index run is in progress.
  bool get isIndexing => _indexing;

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

  void _loadStoredPlans() {
    final store = planStore;
    final id = bookId;
    if (store == null || id == null) return;
    try {
      final stored = store.loadSoundtrackPlans(id);
      for (final entry in stored.values) {
        final spine = entry.plan.spineIndex;
        if (spine < 0 || spine >= chapterCount) continue;
        if (entry.plan.cues.any(
          (cue) => _library.trackById(cue.trackId) == null,
        )) {
          // A stored plan with a track missing on this device is skipped so
          // the chapter can be planned again when the soundtrack is active.
          continue;
        }
        _plans[spine] = entry.plan;
        _states[spine] = entry.plan.cues.isEmpty
            ? SoundtrackPlanState.empty(entry.plan)
            : SoundtrackPlanState.ready(entry.plan);
      }
    } on Object {
      // A corrupt or unavailable plan table should not block reading.
    }
  }

  void _persistPlan(ChapterSoundtrackPlan plan) {
    final store = planStore;
    final id = bookId;
    if (store == null || id == null) return;
    final settings = _settingsController.soundtrack;
    store.saveSoundtrackPlan(
      id,
      StoredSoundtrackPlan(
        plan: plan,
        provider: settings.provider.name,
        model: settings.model,
        updatedAt: DateTime.now().toUtc().millisecondsSinceEpoch,
      ),
    );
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
      _backgroundDismissed = false;
      _playbackError = null;
      final continuous =
          _settingsController.soundtrack.isActive &&
          _settingsController.soundtrack.backgroundMusic;
      if (continuous &&
          (_playingCue != null || _playingBackgroundTrack != null)) {
        _evaluateSequence++;
        _playToken++;
      } else {
        _clearPlayback(notify: false);
      }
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

  /// Stops the current cue for the rest of its section. When no cue is
  /// playing, stops continuous background music for the rest of the chapter.
  /// Planned cues still play, and a chapter change or plan refresh clears the
  /// dismissal.
  void stopCurrentCue() {
    final playing = _playingCue;
    if (playing != null) {
      _dismissedCueKey = playing.key;
      _clearPlayback();
      return;
    }
    if (_playingBackgroundTrack != null) {
      _backgroundDismissed = true;
      _clearPlayback();
    }
  }

  /// Forces a fresh plan for the current chapter and the next readable one.
  void refreshPlans() {
    if (_disposed || _currentSpine == null || !isActive) return;
    _dismissedCueKey = null;
    _backgroundDismissed = false;
    _playbackError = null;
    _syncUpcoming(forceFirst: true);
  }

  /// Locally estimates the requests, tokens, and cost of indexing the full
  /// book. Reads chapter text through [loadChapter] but never calls the
  /// planner or the network.
  Future<SoundtrackIndexEstimate> estimateFullIndex({
    bool force = false,
  }) async {
    final settings = _settingsController.soundtrack;
    final plannable = _library.plannableTracks;
    var requests = 0;
    var reusable = 0;
    var blanks = 0;
    var tokens = 0;
    for (var spine = 0; spine < chapterCount; spine++) {
      if (_disposed) break;
      final content = await _chapter(spine);
      if (_disposed) break;
      final text = content?.text ?? '';
      final fingerprint = soundtrackFingerprint(text);
      final existing = _plans[spine];
      final matchesExisting =
          existing != null &&
          existing.fingerprint == fingerprint &&
          existing.chapterLength == text.length;
      if (!force && matchesExisting) {
        reusable++;
        continue;
      }
      if (content == null || text.trim().isEmpty) {
        blanks++;
        continue;
      }
      final passages = buildSoundtrackPassages(text);
      if (passages.isEmpty) {
        blanks++;
        continue;
      }
      if (plannable.isEmpty) {
        continue;
      }
      requests++;
      final int chars;
      if (settings.provider == SoundtrackDecisionProvider.jev) {
        final scenes = buildSoundtrackScenes(passages);
        chars = jsonEncode(
          buildJevSystemOneRequest(
            model: settings.model.trim(),
            bookTitle: bookTitle,
            chapterNumber: spine + 1,
            chapterTitle: content.title,
            passages: passages,
            scenes: scenes,
            catalog: plannable,
          ),
        ).length;
      } else {
        chars = jsonEncode(
          buildOpenAiSoundtrackRequest(
            settings: settings,
            bookTitle: bookTitle,
            chapterNumber: spine + 1,
            chapterTitle: content.title,
            passages: passages,
            catalog: plannable,
          ),
        ).length;
      }
      tokens += math.max(1, (chars / soundtrackApproxCharsPerToken).ceil());
    }
    final isJev = settings.provider == SoundtrackDecisionProvider.jev;
    final isFree =
        isJev && isSoundtrackFreeJevRoute(settings.endpoint, settings.model);
    final double? usd;
    if (!isJev) {
      usd = null;
    } else if (isFree) {
      usd = 0;
    } else {
      usd = tokens / 1000000 * soundtrackJevInputUsdPerMillionTokens;
    }
    return SoundtrackIndexEstimate(
      totalChapters: chapterCount,
      alreadyIndexed: reusable,
      requests: requests,
      blankChapters: blanks,
      estimatedInputTokens: tokens,
      estimatedUsd: usd,
      isFree: isFree,
      provider: settings.provider,
      model: settings.model,
    );
  }

  /// Plans and stores every readable chapter in the book with bounded
  /// concurrency.
  ///
  /// Up to [indexConcurrency] chapter planner requests run at once. Transient
  /// failures (timeouts, rate limits, 5xx, network errors) are retried with
  /// exponential backoff: built-in clients retry the HTTP request, while other
  /// planners are retried up to [plannerMaxAttempts] attempts per chapter.
  /// With [force] false, chapters whose stored plan still matches their text
  /// are reused at no request cost. With [force] true every readable chapter
  /// is sent to the planner again. A chapter that still fails is recorded in
  /// [indexProgress] without aborting the remaining chapters, and every plan
  /// already saved is kept.
  Future<void> indexFullBook({bool force = false}) async {
    if (_disposed || _indexing || !isActive) return;
    _indexing = true;
    var processed = 0;
    var planned = 0;
    var reused = 0;
    var skippedBlank = 0;
    var nextSpine = 0;
    var currentTitle = titleFor(_currentSpine);
    String? error;
    _indexProgress = SoundtrackIndexProgress(
      running: true,
      total: chapterCount,
      currentTitle: currentTitle,
    );
    notifyListeners();

    void report({String? title}) {
      if (_disposed) return;
      if (title != null) currentTitle = title;
      _indexProgress = SoundtrackIndexProgress(
        running: true,
        processed: processed,
        total: chapterCount,
        planned: planned,
        reused: reused,
        skippedBlank: skippedBlank,
        currentTitle: currentTitle,
      );
      notifyListeners();
    }

    Future<void> processNext() async {
      while (true) {
        if (_disposed) return;
        if (!isActive) {
          error ??= 'The soundtrack was turned off.';
          return;
        }
        if (nextSpine >= chapterCount) return;
        final spine = nextSpine++;
        SoundtrackChapterContent? content;
        try {
          content = await _chapter(spine);
        } on Object catch (loadError) {
          if (_disposed) return;
          final message = _messageFor(loadError);
          error ??= message;
          _states[spine] = SoundtrackPlanState.failed(message);
          processed++;
          report();
          continue;
        }
        if (_disposed) return;
        if (!isActive) {
          error ??= 'The soundtrack was turned off.';
          return;
        }
        final title = content?.title ?? 'Chapter ${spine + 1}';
        report(title: title);
        if (_disposed) return;

        final text = content?.text ?? '';
        final fingerprint = soundtrackFingerprint(text);
        final existing = _plans[spine];
        final matchesExisting =
            existing != null &&
            existing.fingerprint == fingerprint &&
            existing.chapterLength == text.length;
        if (!force && matchesExisting) {
          _validatedSpines.add(spine);
          _states[spine] = existing.cues.isEmpty
              ? SoundtrackPlanState.empty(existing)
              : SoundtrackPlanState.ready(existing);
          reused++;
          processed++;
          report();
          continue;
        }
        if (content == null || text.trim().isEmpty) {
          if (content != null) {
            final blankPlan = ChapterSoundtrackPlan(
              spineIndex: spine,
              chapterTitle: content.title,
              fingerprint: fingerprint,
              chapterLength: content.text.length,
              cues: const [],
            );
            _persistPlan(blankPlan);
            _plans[spine] = blankPlan;
            _resolvedCues.remove(spine);
            _states[spine] = SoundtrackPlanState.empty(blankPlan);
            _validatedSpines.add(spine);
          } else {
            _plans.remove(spine);
            _resolvedCues.remove(spine);
            _states[spine] = const SoundtrackPlanState.empty();
            _validatedSpines.remove(spine);
          }
          skippedBlank++;
          processed++;
          report();
          continue;
        }

        try {
          await _ensureChapter(spine, force: true);
        } on Object catch (planError) {
          if (_disposed) return;
          final message = _messageFor(planError);
          error ??= message;
          _states[spine] = SoundtrackPlanState.failed(message);
          processed++;
          report();
          continue;
        }
        if (_disposed) return;
        final state = stateFor(spine);
        if (state.phase == SoundtrackPlanPhase.failed) {
          error ??= state.error;
        } else {
          planned++;
        }
        processed++;
        report();
        if (!isActive) {
          error ??= 'The soundtrack was turned off.';
          return;
        }
      }
    }

    try {
      final workers = math.min(
        math.max(1, indexConcurrency),
        math.max(1, chapterCount),
      );
      final run = Future.wait([
        for (var worker = 0; worker < workers; worker++) processNext(),
      ]);
      unawaited(run.then<void>((_) {}, onError: (Object _) {}));
      await Future.any<void>([run, _disposedSignal.future]);
    } on Object catch (indexError) {
      if (!_disposed) error ??= _messageFor(indexError);
    } finally {
      _indexing = false;
      if (!_disposed) {
        _indexProgress = SoundtrackIndexProgress(
          finished: true,
          processed: processed,
          total: chapterCount,
          planned: planned,
          reused: reused,
          skippedBlank: skippedBlank,
          error: error,
        );
        notifyListeners();
        if (error == null) {
          _syncUpcoming();
        } else {
          unawaited(_evaluate());
        }
      }
    }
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
      final plan = state.plan;
      final readableChapter =
          state.phase == SoundtrackPlanPhase.ready ||
          state.phase == SoundtrackPlanPhase.failed ||
          // A readable chapter with no cues keeps an empty plan with a
          // positive length; blank spine items have length 0 and are skipped.
          (state.phase == SoundtrackPlanPhase.empty &&
              plan != null &&
              plan.chapterLength > 0);
      if (readableChapter) return;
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
        state.phase != SoundtrackPlanPhase.failed &&
        _validatedSpines.contains(spine)) {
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
      if (content == null) {
        _plans.remove(spine);
        _resolvedCues.remove(spine);
        _states[spine] = const SoundtrackPlanState.empty();
        _validatedSpines.add(spine);
        return;
      }
      final fingerprint = soundtrackFingerprint(content.text);
      final existing = _plans[spine];
      if (!force &&
          existing != null &&
          existing.fingerprint == fingerprint &&
          existing.chapterLength == content.text.length) {
        _validatedSpines.add(spine);
        _resolvedCues.remove(spine);
        _states[spine] = existing.cues.isEmpty
            ? SoundtrackPlanState.empty(existing)
            : SoundtrackPlanState.ready(existing);
        return;
      }
      if (content.text.trim().isEmpty) {
        final blankPlan = ChapterSoundtrackPlan(
          spineIndex: spine,
          chapterTitle: content.title,
          fingerprint: fingerprint,
          chapterLength: content.text.length,
          cues: const [],
        );
        _persistPlan(blankPlan);
        _plans[spine] = blankPlan;
        _resolvedCues.remove(spine);
        _states[spine] = SoundtrackPlanState.empty(blankPlan);
        _validatedSpines.add(spine);
        return;
      }
      final catalog = _library.plannableTracks;
      if (catalog.isEmpty) {
        final silentPlan = ChapterSoundtrackPlan(
          spineIndex: spine,
          chapterTitle: content.title,
          fingerprint: fingerprint,
          chapterLength: content.text.length,
          cues: const [],
        );
        _persistPlan(silentPlan);
        _plans[spine] = silentPlan;
        _resolvedCues.remove(spine);
        _states[spine] = SoundtrackPlanState.empty(silentPlan);
        _validatedSpines.add(spine);
        return;
      }
      final rawCues = await _planWithRetries(
        settings: settings,
        spine: spine,
        content: content,
      );
      if (_disposed) return;
      final cues = [
        for (final cue in rawCues)
          if (_library.trackById(cue.trackId) != null) cue,
      ];
      final plan = ChapterSoundtrackPlan(
        spineIndex: spine,
        chapterTitle: content.title,
        fingerprint: fingerprint,
        chapterLength: content.text.length,
        cues: List.unmodifiable(cues),
      );
      _persistPlan(plan);
      _plans[spine] = plan;
      _resolvedCues.remove(spine);
      _validatedSpines.add(spine);
      _states[spine] = cues.isEmpty
          ? SoundtrackPlanState.empty(plan)
          : SoundtrackPlanState.ready(plan);
    } on Object catch (error) {
      if (_disposed) return;
      _states[spine] = SoundtrackPlanState.failed(_messageFor(error));
    }
  }

  Future<List<SoundtrackCue>> _planWithRetries({
    required SoundtrackSettings settings,
    required int spine,
    required SoundtrackChapterContent content,
  }) async {
    // Built-in clients retry transient HTTP failures themselves.
    final attempts = _planner is RetryingSoundtrackPlanner
        ? 1
        : math.max(1, plannerMaxAttempts);
    for (var attempt = 1; ; attempt++) {
      try {
        return await _planner.planChapter(
          settings: settings,
          bookTitle: bookTitle,
          chapterNumber: spine + 1,
          chapterTitle: content.title,
          chapterText: content.text,
          catalog: _library.plannableTracks,
        );
      } on Object catch (error) {
        if (_disposed) rethrow;
        if (attempt >= attempts || !isTransientSoundtrackError(error)) {
          rethrow;
        }
        await _waitBeforeRetry(_retryDelayFor(attempt - 1));
        if (_disposed) rethrow;
        if (!_settingsController.soundtrack.isActive) {
          throw const SoundtrackClientException(
            'The soundtrack was turned off.',
          );
        }
      }
    }
  }

  Duration _retryDelayFor(int retryIndex) {
    final baseMicros = plannerRetryBaseDelay.inMicroseconds;
    if (baseMicros <= 0) return Duration.zero;
    final factor = 1 << math.min(retryIndex, 10);
    const maxMicros = 30 * Duration.microsecondsPerSecond;
    return Duration(microseconds: math.min(baseMicros * factor, maxMicros));
  }

  Future<void> _waitBeforeRetry(Duration delay) {
    if (_disposed || delay <= Duration.zero) return Future.value();
    final completer = Completer<void>();
    late final Timer timer;
    timer = Timer(delay, () {
      _retryTimers.remove(timer);
      _retryWaiters.remove(completer);
      if (!completer.isCompleted) completer.complete();
    });
    _retryTimers.add(timer);
    _retryWaiters.add(completer);
    return completer.future;
  }

  void _cancelRetryWaits() {
    for (final timer in _retryTimers) {
      timer.cancel();
    }
    _retryTimers.clear();
    for (final waiter in _retryWaiters) {
      if (!waiter.isCompleted) waiter.complete();
    }
    _retryWaiters.clear();
  }

  Future<SoundtrackChapterContent?> _chapter(int spine) async {
    if (_chapters.containsKey(spine)) return _chapters[spine];
    final content = await loadChapter(spine);
    if (!_disposed) _chapters[spine] = content;
    return content;
  }

  String _messageFor(Object error) {
    if (error is SoundtrackClientException) return error.message;
    return '$error';
  }

  void _onLibraryChanged() {
    if (_disposed) return;
    var changed = false;
    final removed = <int>{};
    for (final entry in _plans.entries.toList()) {
      final missing = entry.value.cues.any(
        (cue) => _library.trackById(cue.trackId) == null,
      );
      if (!missing) continue;
      _plans.remove(entry.key);
      _states.remove(entry.key);
      _validatedSpines.remove(entry.key);
      _resolvedCues.remove(entry.key);
      _resolvedPlan.remove(entry.key);
      removed.add(entry.key);
      changed = true;
    }
    final playing = _playingCue;
    if (playing != null && _library.trackById(playing.cue.trackId) == null) {
      _clearPlayback(notify: false);
      changed = true;
    }
    final background = _playingBackgroundTrack;
    if (background != null) {
      final current = _library.trackById(background.id);
      if (current == null ||
          !current.canBePlanned ||
          !_library.isTrackFileAvailable(current)) {
        _clearPlayback(notify: false);
        changed = true;
      }
    }
    if (isActive && _currentSpine != null) {
      if (changed) {
        _syncUpcoming(forceFirst: removed.contains(_currentSpine));
      }
      unawaited(_evaluate());
    }
    if (changed) notifyListeners();
  }

  void _onSettingsChanged() {
    if (_disposed) return;
    final previous = _settingsSnapshot;
    final next = _settingsController.soundtrack;
    _settingsSnapshot = next;
    if (!next.isActive) {
      _cancelRetryWaits();
      _clearPlayback();
      notifyListeners();
      return;
    }
    if (previous.volume != next.volume) {
      if (_playingCue != null) {
        final cue = _playingCue!.cue;
        unawaited(
          _audio.setVolume(clampSoundtrackVolume(next.volume * cue.volume)),
        );
      } else if (_playingBackgroundTrack != null) {
        final track = _playingBackgroundTrack!;
        unawaited(
          _audio.setVolume(
            clampSoundtrackVolume(next.volume * track.defaultVolume),
          ),
        );
      }
    }
    final configChanged =
        previous.provider != next.provider ||
        previous.endpoint != next.endpoint ||
        previous.model != next.model ||
        previous.apiKey != next.apiKey;
    final becameActive = !previous.isActive;
    if (becameActive) {
      _dismissedCueKey = null;
      _backgroundDismissed = false;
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
    if (previous.backgroundMusic != next.backgroundMusic &&
        next.backgroundMusic) {
      _backgroundDismissed = false;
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
    final planReady = state.phase == SoundtrackPlanPhase.ready && plan != null;

    final sequence = ++_evaluateSequence;
    var resolved = _resolvedCues[spine] ?? const <_ResolvedCue>[];
    if (planReady &&
        (_resolvedCues[spine] == null ||
            !identical(_resolvedPlan[spine], plan))) {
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
    if (planReady) {
      for (final candidate in resolved) {
        if (currentPosition.compareTo(candidate.start) >= 0 &&
            currentPosition.compareTo(candidate.end) < 0) {
          match = candidate;
          break;
        }
      }
    }
    if (match != null) {
      final key = _cueKey(spine, match.cue);
      if (key == _dismissedCueKey) {
        _clearPlayback();
        return;
      }
      if (_playingCue?.key == key) return;
      await _playCue(spine, match.cue, settings);
      return;
    }

    if (!settings.backgroundMusic) {
      _clearPlayback();
      return;
    }
    if (_backgroundDismissed) {
      _clearPlayback();
      return;
    }
    final candidates = _library.plannableTracks;
    if (candidates.isEmpty) {
      _clearPlayback();
      return;
    }
    final moodGroups = planReady
        ? _backgroundMoodGroups(currentPosition, resolved)
        : const <String>{};
    final currentBackground = _playingBackgroundTrack;
    if (currentBackground != null &&
        _playingCue == null &&
        _isAvailableBackground(currentBackground, candidates) &&
        _backgroundMatchesMood(currentBackground, moodGroups)) {
      _scheduleBackgroundRotation(currentBackground);
      return;
    }
    await _startBackground(
      settings: settings,
      candidates: candidates,
      moodGroups: moodGroups,
      excludeTrackId: _lastPlayedTrackId,
    );
  }

  Future<void> _playCue(
    int spine,
    SoundtrackCue cue,
    SoundtrackSettings settings,
  ) async {
    final playToken = ++_playToken;
    _cancelBackgroundRotation();
    final playing = SoundtrackPlayingCue(spineIndex: spine, cue: cue);
    _playingCue = playing;
    _playingBackgroundTrack = null;
    _lastPlayedTrackId = cue.trackId;
    _playbackError = null;
    _audioActive = true;
    notifyListeners();
    try {
      final track = _library.trackById(cue.trackId);
      if (track == null) {
        throw StateError('The track is no longer in the music library.');
      }
      if (!_library.isTrackFileAvailable(track)) {
        throw StateError('The track audio file is missing.');
      }
      final volume = clampSoundtrackVolume(settings.volume * cue.volume);
      await _playTrack(track, volume: volume);
    } on Object catch (error) {
      if (_disposed || playToken != _playToken) return;
      _audioActive = false;
      _playingCue = null;
      _playbackError = _messageFor(error);
      unawaited(_audio.stop(fadeOut: _soundtrackFadeOut));
      notifyListeners();
      return;
    }
    if (_disposed || playToken != _playToken) {
      if (!_audioActive) unawaited(_audio.stop());
    }
  }

  Future<void> _startBackground({
    required SoundtrackSettings settings,
    required List<SoundtrackTrack> candidates,
    required Set<String> moodGroups,
    String? excludeTrackId,
  }) async {
    if (_disposed) return;
    final track = _pickBackgroundTrack(
      candidates,
      moodGroups,
      excludeTrackId: excludeTrackId,
    );
    if (track == null) {
      _clearPlayback();
      return;
    }
    if (_playingCue == null && _playingBackgroundTrack?.id == track.id) {
      _scheduleBackgroundRotation(track);
      return;
    }
    final playToken = ++_playToken;
    _cancelBackgroundRotation();
    _playingCue = null;
    _playingBackgroundTrack = track;
    _lastPlayedTrackId = track.id;
    _playbackError = null;
    _audioActive = true;
    notifyListeners();
    try {
      final volume = clampSoundtrackVolume(
        settings.volume * track.defaultVolume,
      );
      await _playTrack(track, volume: volume);
    } on Object catch (error) {
      if (_disposed || playToken != _playToken) return;
      _audioActive = false;
      _playingBackgroundTrack = null;
      _playbackError = _messageFor(error);
      unawaited(_audio.stop(fadeOut: _soundtrackFadeOut));
      notifyListeners();
      return;
    }
    if (_disposed || playToken != _playToken) {
      if (!_audioActive) unawaited(_audio.stop());
      return;
    }
    _scheduleBackgroundRotation(track);
  }

  Future<void> _playTrack(SoundtrackTrack track, {required double volume}) {
    if (track.isBundled && track.assetPath.isNotEmpty) {
      return _audio.playAsset(
        track.assetPath,
        volume: volume,
        fadeIn: _soundtrackFadeIn,
        crossfade: _soundtrackCrossfade,
      );
    }
    if (track.localPath != null && track.localPath!.isNotEmpty) {
      return _audio.playFile(
        track.localPath!,
        volume: volume,
        fadeIn: _soundtrackFadeIn,
        crossfade: _soundtrackCrossfade,
      );
    }
    throw StateError('The track has no playable audio source.');
  }

  SoundtrackTrack? _pickBackgroundTrack(
    List<SoundtrackTrack> candidates,
    Set<String> moodGroups, {
    String? excludeTrackId,
  }) {
    if (candidates.isEmpty) return null;
    bool excluded(SoundtrackTrack track) =>
        excludeTrackId != null && track.id == excludeTrackId;
    List<SoundtrackTrack> withoutExcluded(List<SoundtrackTrack> tracks) => [
      for (final track in tracks)
        if (!excluded(track)) track,
    ];
    List<SoundtrackTrack> pool;
    if (moodGroups.isNotEmpty) {
      final matched = [
        for (final track in candidates)
          if (moodGroups.contains(_moodGroupOf(track))) track,
      ];
      final matchedWithoutExcluded = withoutExcluded(matched);
      if (matchedWithoutExcluded.isNotEmpty) {
        pool = matchedWithoutExcluded;
      } else {
        final others = withoutExcluded(candidates);
        pool = others.isNotEmpty ? others : matched;
      }
    } else {
      final others = withoutExcluded(candidates);
      pool = others.isNotEmpty ? others : candidates;
    }
    if (pool.isEmpty) pool = candidates;
    return pool[_random.nextInt(pool.length)];
  }

  String _moodGroupOf(SoundtrackTrack track) =>
      track.moodGroup.trim().toLowerCase();

  bool _backgroundMatchesMood(SoundtrackTrack track, Set<String> moodGroups) =>
      moodGroups.isEmpty || moodGroups.contains(_moodGroupOf(track));

  bool _isAvailableBackground(
    SoundtrackTrack track,
    List<SoundtrackTrack> candidates,
  ) => candidates.any((candidate) => candidate.id == track.id);

  Set<String> _backgroundMoodGroups(
    DocumentPosition position,
    List<_ResolvedCue> resolved,
  ) {
    if (resolved.isEmpty) return const {};
    _ResolvedCue? containing;
    _ResolvedCue? next;
    _ResolvedCue? previous;
    for (final candidate in resolved) {
      if (position.compareTo(candidate.start) < 0) {
        next = candidate;
        break;
      }
      if (position.compareTo(candidate.end) < 0) {
        containing = candidate;
        break;
      }
      previous = candidate;
    }
    final nearest = containing ?? next ?? previous;
    if (nearest == null) return const {};
    final track = _library.trackById(nearest.cue.trackId) ?? nearest.cue.track;
    final group = track == null ? '' : _moodGroupOf(track);
    return group.isEmpty ? const {} : {group};
  }

  void _scheduleBackgroundRotation(SoundtrackTrack track) {
    if (_disposed) return;
    if (_backgroundRotationTimer != null &&
        _backgroundRotationTrackId == track.id) {
      return;
    }
    _cancelBackgroundRotation();
    final seconds = track.loopSeconds;
    if (!seconds.isFinite || seconds <= 0) return;
    final duration = Duration(milliseconds: (seconds * 1000).round());
    if (duration <= Duration.zero) return;
    _backgroundRotationTrackId = track.id;
    _backgroundRotationTimer = Timer(duration, () {
      _backgroundRotationTimer = null;
      _backgroundRotationTrackId = null;
      if (_disposed) return;
      unawaited(_rotateBackground());
    });
  }

  void _cancelBackgroundRotation() {
    _backgroundRotationTimer?.cancel();
    _backgroundRotationTimer = null;
    _backgroundRotationTrackId = null;
  }

  Future<void> _rotateBackground() async {
    if (_disposed) return;
    final settings = _settingsController.soundtrack;
    if (!settings.isActive ||
        !settings.backgroundMusic ||
        _lifecycleSuspended ||
        _speechActive ||
        _playingCue != null ||
        _backgroundDismissed) {
      return;
    }
    final spine = _currentSpine;
    final position = _position;
    if (spine == null || position == null) return;
    final candidates = _library.plannableTracks;
    if (candidates.isEmpty) {
      _clearPlayback();
      return;
    }
    final current = _playingBackgroundTrack;
    if (current != null &&
        !candidates.any((track) => track.id != current.id)) {
      _scheduleBackgroundRotation(current);
      return;
    }
    final state = stateFor(spine);
    final planReady =
        state.phase == SoundtrackPlanPhase.ready && state.plan != null;
    final resolved = planReady
        ? (_resolvedCues[spine] ?? const <_ResolvedCue>[])
        : const <_ResolvedCue>[];
    final moodGroups = planReady
        ? _backgroundMoodGroups(position, resolved)
        : const <String>{};
    await _startBackground(
      settings: settings,
      candidates: candidates,
      moodGroups: moodGroups,
      excludeTrackId: current?.id ?? _lastPlayedTrackId,
    );
  }

  String _cueKey(int spine, SoundtrackCue cue) =>
      '$spine:${cue.startOffset}:${cue.endOffset}:${cue.trackId}';

  /// Clears the current cue or background track and stops audio.
  void _clearPlayback({bool notify = true, bool invalidateEvaluation = true}) {
    final hadAudio = _playingCue != null || _playingBackgroundTrack != null;
    if (invalidateEvaluation) _evaluateSequence++;
    _playToken++;
    _cancelBackgroundRotation();
    _playingCue = null;
    _playingBackgroundTrack = null;
    if (_audioActive) {
      _audioActive = false;
      unawaited(_audio.stop(fadeOut: _soundtrackFadeOut));
    }
    if (hadAudio && notify) notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    if (!_disposedSignal.isCompleted) _disposedSignal.complete();
    _cancelRetryWaits();
    _upcomingToken++;
    _evaluateSequence++;
    _playToken++;
    _cancelBackgroundRotation();
    _settingsController.removeListener(_onSettingsChanged);
    _library.removeListener(_onLibraryChanged);
    _playingCue = null;
    _playingBackgroundTrack = null;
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
