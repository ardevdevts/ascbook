import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:ascbook/features/settings/app_settings.dart';
import 'package:ascbook/features/soundtrack/soundtrack_audio.dart';
import 'package:ascbook/features/soundtrack/soundtrack_catalog.dart';
import 'package:ascbook/features/soundtrack/soundtrack_client.dart';
import 'package:ascbook/features/soundtrack/soundtrack_controller.dart';
import 'package:ascbook/features/soundtrack/soundtrack_library.dart';
import 'package:ascbook/features/soundtrack/soundtrack_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galley/galley.dart' show DocumentPosition;

class FakePlanner implements SoundtrackPlanner {
  FakePlanner(this.cuesByChapter);

  final Map<int, List<SoundtrackCue>> cuesByChapter;
  final List<int> requestedChapters = [];
  final Set<int> failingChapters = {};
  final Map<int, List<Object>> failuresByChapter = {};
  final Map<int, Object> failingErrors = {};
  final Map<int, int> attemptsByChapter = {};
  bool closed = false;

  @override
  Future<List<SoundtrackCue>> planChapter({
    required SoundtrackSettings settings,
    required String bookTitle,
    required int chapterNumber,
    required String chapterTitle,
    required String chapterText,
    List<SoundtrackTrack>? catalog,
  }) async {
    requestedChapters.add(chapterNumber);
    attemptsByChapter[chapterNumber] =
        (attemptsByChapter[chapterNumber] ?? 0) + 1;
    final queued = failuresByChapter[chapterNumber];
    if (queued != null && queued.isNotEmpty) {
      throw queued.removeAt(0);
    }
    final failingError = failingErrors[chapterNumber];
    if (failingError != null) {
      throw failingError;
    }
    if (failingChapters.contains(chapterNumber)) {
      throw const SoundtrackClientException(
        'The endpoint rejected the API key (401).',
      );
    }
    return cuesByChapter[chapterNumber] ?? const [];
  }

  @override
  void close() {
    closed = true;
  }
}

class BlockingPlanner implements SoundtrackPlanner {
  final List<int> requestedChapters = [];
  final Set<int> activeChapters = {};
  final Map<int, Completer<List<SoundtrackCue>>> _gates = {};
  int inFlight = 0;
  int maxInFlight = 0;
  bool autoComplete = false;
  bool closed = false;

  @override
  Future<List<SoundtrackCue>> planChapter({
    required SoundtrackSettings settings,
    required String bookTitle,
    required int chapterNumber,
    required String chapterTitle,
    required String chapterText,
    List<SoundtrackTrack>? catalog,
  }) async {
    requestedChapters.add(chapterNumber);
    inFlight++;
    if (inFlight > maxInFlight) maxInFlight = inFlight;
    activeChapters.add(chapterNumber);
    try {
      if (autoComplete) return const [];
      final gate = _gates.putIfAbsent(
        chapterNumber,
        () => Completer<List<SoundtrackCue>>(),
      );
      return await gate.future;
    } finally {
      inFlight--;
      activeChapters.remove(chapterNumber);
    }
  }

  void complete(int chapterNumber, [List<SoundtrackCue> cues = const []]) {
    final gate = _gates.putIfAbsent(
      chapterNumber,
      () => Completer<List<SoundtrackCue>>(),
    );
    if (!gate.isCompleted) gate.complete(cues);
  }

  void releaseAll() {
    autoComplete = true;
    for (final gate in _gates.values) {
      if (!gate.isCompleted) gate.complete(const []);
    }
  }

  @override
  void close() {
    closed = true;
  }
}

class FakePlanStore implements SoundtrackPlanStore {
  final Map<String, Map<int, StoredSoundtrackPlan>> byBook = {};
  int saves = 0;

  @override
  Map<int, StoredSoundtrackPlan> loadSoundtrackPlans(String bookId) =>
      Map<int, StoredSoundtrackPlan>.of(byBook[bookId] ?? const {});

  @override
  void saveSoundtrackPlan(String bookId, StoredSoundtrackPlan plan) {
    saves++;
    byBook.putIfAbsent(bookId, () => {})[plan.plan.spineIndex] = plan;
  }
}

class FakeAudio implements SoundtrackAudio {
  final List<String> playedAssets = [];
  final List<double> playedVolumes = [];
  final List<double> volumeChanges = [];
  final List<Duration> crossfades = [];
  final List<Duration> fadeIns = [];
  int stops = 0;
  bool disposed = false;
  Object? playError;

  @override
  Future<void> playAsset(
    String assetPath, {
    required double volume,
    Duration fadeIn = Duration.zero,
    Duration crossfade = Duration.zero,
  }) async {
    final error = playError;
    if (error != null) throw error;
    playedAssets.add(assetPath);
    playedVolumes.add(volume);
    fadeIns.add(fadeIn);
    crossfades.add(crossfade);
  }

  @override
  Future<void> playFile(
    String filePath, {
    required double volume,
    Duration fadeIn = Duration.zero,
    Duration crossfade = Duration.zero,
  }) async {
    final error = playError;
    if (error != null) throw error;
    playedAssets.add(filePath);
    playedVolumes.add(volume);
    fadeIns.add(fadeIn);
    crossfades.add(crossfade);
  }

  @override
  Future<void> setVolume(double volume) async {
    volumeChanges.add(volume);
  }

  @override
  Future<void> stop({Duration fadeOut = Duration.zero}) async {
    stops++;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

String chapterText(String prefix, [int paragraphs = 12]) => List.generate(
  paragraphs,
  (i) => '$prefix ${i + 1}: the quick brown fox jumps over the lazy dog.',
).join('\n');

SoundtrackCue cueOn(
  String text, {
  required int start,
  required int end,
  required String trackId,
  double volume = 0.5,
}) {
  final passages = buildSoundtrackPassages(text);
  return SoundtrackCue(
    startPassage: start,
    endPassage: end,
    trackId: trackId,
    volume: volume,
    reason: 'A fitting moment.',
    startOffset: passages[start - 1].startOffset,
    endOffset: passages[end - 1].endOffset,
  );
}

DocumentPosition at(int spine, int characterOffset) =>
    DocumentPosition(spine, characterOffset, 0);

SoundtrackTrack _fixtureTrack(
  String id,
  String title,
  String assetPath, {
  String moodGroup = 'eerie',
  double loopSeconds = 0,
}) => SoundtrackTrack(
      id: id,
      title: title,
      composer: 'Test Composer',
      year: '1900',
      performer: 'Test Performer',
      mood: soundtrackMoodLabel(moodGroup),
      moodGroup: moodGroup,
      description: 'A test track.',
      traits: const ['eerie', 'slow'],
      instrumentation: 'solo piano',
      useFor: 'testing',
      avoidFor: 'nothing',
      energy: 2,
      warmth: 2,
      defaultVolume: 0.5,
      cueReason: 'A fitting moment.',
      sourceName: 'Wikimedia Commons',
      sourceUrl: 'https://commons.wikimedia.org/wiki/File:Test.ogg',
      license: 'CC0 1.0',
      assetPath: assetPath,
      loopSeconds: loopSeconds,
    );

final _fixtureBundledTracks = [
  _fixtureTrack(
    'gymnopedie-no-1',
    'Gymnopédie No. 1',
    'audio/gymnopedie_no_1.mp3',
  ),
  _fixtureTrack('danse-macabre', 'Danse Macabre', 'audio/danse_macabre.mp3'),
  _fixtureTrack('morning-mood', 'Morning Mood', 'audio/morning_mood.mp3'),
  _fixtureTrack('canon-in-d', 'Canon in D', 'audio/canon_in_d.mp3'),
  _fixtureTrack(
    'sugar-plum-fairy',
    'Dance of the Sugar Plum Fairy',
    'audio/sugar_plum_fairy.mp3',
  ),
  _fixtureTrack(
    'mountain-king',
    'In the Hall of the Mountain King',
    'audio/mountain_king.mp3',
  ),
];

class Harness {
  Harness({
    required this.ctrl,
    required this.planner,
    required this.audio,
    required this.settings,
    required this.chapters,
    required this.store,
  });

  final SoundtrackController ctrl;
  final SoundtrackPlanner planner;
  final FakeAudio audio;
  final AppSettingsController settings;
  final Map<int, String?> chapters;
  final FakePlanStore store;
}

Harness buildHarness({
  required Map<int, String?> chapters,
  required SoundtrackPlanner planner,
  FakeAudio? audio,
  FakePlanStore? store,
  String? bookId,
  bool enabled = true,
  bool backgroundMusic = false,
  double volume = 0.55,
  math.Random? random,
  int indexConcurrency = 4,
  int plannerMaxAttempts = 4,
  Duration plannerRetryBaseDelay = const Duration(milliseconds: 300),
  SoundtrackLibrary? library,
}) {
  final resolvedLibrary =
      library ??
      SoundtrackLibrary.bundledOnly(bundledTracks: _fixtureBundledTracks);
  addTearDown(resolvedLibrary.dispose);
  final settings = AppSettingsController()
    ..setSoundtrackEndpoint('http://localhost:11434/v1')
    ..setSoundtrackModel('test-model')
    ..setSoundtrackApiKey('sk-test')
    ..setSoundtrackVolume(volume);
  if (backgroundMusic) settings.setSoundtrackBackgroundMusic(true);
  if (enabled) settings.setSoundtrackEnabled(true);
  final fakeAudio = audio ?? FakeAudio();
  final fakeStore = store ?? FakePlanStore();
  final ctrl = SoundtrackController(
    settings: settings,
    bookTitle: 'A Test Book',
    chapterCount: chapters.length,
    loadChapter: (spine) async => chapters[spine] == null
        ? null
        : SoundtrackChapterContent(
            spineIndex: spine,
            title: 'Chapter ${spine + 1}',
            text: chapters[spine]!,
          ),
    resolveCueRange: (spine, startOffset, endOffset) async =>
        SoundtrackCueRange(
          start: at(spine, startOffset),
          end: at(spine, endOffset),
        ),
    planner: planner,
    audioFactory: () => fakeAudio,
    planStore: store == null && bookId == null ? null : fakeStore,
    bookId: bookId,
    indexConcurrency: indexConcurrency,
    plannerMaxAttempts: plannerMaxAttempts,
    plannerRetryBaseDelay: plannerRetryBaseDelay,
    random: random,
    library: resolvedLibrary,
  );
  addTearDown(ctrl.dispose);
  return Harness(
    ctrl: ctrl,
    planner: planner,
    audio: fakeAudio,
    settings: settings,
    chapters: chapters,
    store: fakeStore,
  );
}

SoundtrackLibrary _moodLibrary({double loopSeconds = 0}) =>
    SoundtrackLibrary.bundledOnly(
      bundledTracks: [
        _fixtureTrack(
          'eerie-one',
          'Eerie One',
          'audio/eerie_one.mp3',
          moodGroup: 'eerie',
          loopSeconds: loopSeconds,
        ),
        _fixtureTrack(
          'eerie-two',
          'Eerie Two',
          'audio/eerie_two.mp3',
          moodGroup: 'eerie',
          loopSeconds: loopSeconds,
        ),
        _fixtureTrack(
          'tender-one',
          'Tender One',
          'audio/tender_one.mp3',
          moodGroup: 'tender',
          loopSeconds: loopSeconds,
        ),
        _fixtureTrack(
          'tender-two',
          'Tender Two',
          'audio/tender_two.mp3',
          moodGroup: 'tender',
          loopSeconds: loopSeconds,
        ),
      ],
    );

Future<void> settle() => pumpEventQueue(times: 30);

void main() {
  test(
    'plans the current and next readable chapter, and plays only in cues',
    () async {
      final c0 = chapterText('Alpha');
      final c2 = chapterText('Gamma');
      final c3 = chapterText('Delta');
      final cue0 = cueOn(c0, start: 5, end: 6, trackId: 'gymnopedie-no-1');
      final cue2 = cueOn(c2, start: 4, end: 5, trackId: 'danse-macabre');
      final cue3 = cueOn(c3, start: 5, end: 6, trackId: 'morning-mood');
      final planner = FakePlanner({
        1: [cue0],
        3: [cue2],
        4: [cue3],
      });
      final h = buildHarness(
        chapters: {0: c0, 1: '', 2: c2, 3: c3},
        planner: planner,
      );

      h.ctrl.setReadingPosition(0, at(0, 0));
      await settle();

      // Spine 1 is blank, so the planner is asked for chapter 1 (current) and
      // spine 2 (chapter 3, the next readable one), skipping the blank item.
      expect(planner.requestedChapters, unorderedEquals([1, 3]));
      expect(h.ctrl.nextSpine, 2);
      expect(h.ctrl.stateFor(0).phase, SoundtrackPlanPhase.ready);
      expect(h.ctrl.stateFor(2).phase, SoundtrackPlanPhase.ready);
      expect(h.audio.playedAssets, isEmpty);
      expect(h.ctrl.playingCue, isNull);

      // Entering the planned section starts music exactly once.
      h.ctrl.setReadingPosition(0, at(0, cue0.startOffset + 2));
      await settle();
      expect(h.audio.playedAssets, ['audio/gymnopedie_no_1.mp3']);
      expect(h.audio.playedVolumes.single, closeTo(0.55 * 0.5, 1e-9));
      expect(h.ctrl.playingCue?.cue.trackId, 'gymnopedie-no-1');

      // Moving within the same cue keeps the same playback going.
      h.ctrl.setReadingPosition(0, at(0, cue0.startOffset + 5));
      await settle();
      expect(h.audio.playedAssets, hasLength(1));

      // Leaving the cue stops it. No music plays in the silent stretch.
      h.ctrl.setReadingPosition(0, at(0, cue0.endOffset));
      await settle();
      expect(h.ctrl.playingCue, isNull);
      expect(h.audio.stops, greaterThanOrEqualTo(1));

      // The next readable chapter was already planned while reading chapter 0.
      h.ctrl.setReadingPosition(2, at(2, cue2.startOffset + 1));
      await settle();
      expect(h.audio.playedAssets.last, 'audio/danse_macabre.mp3');
      expect(planner.requestedChapters.where((c) => c == 3).length, 1);
      expect(h.ctrl.nextSpine, 3);
      // Pre-planning continues for the chapter after the current one.
      expect(planner.requestedChapters, contains(4));
    },
  );

  test(
    'is completely inert while off, then plans and plays when turned on',
    () async {
      final c0 = chapterText('Alpha');
      final cue0 = cueOn(c0, start: 5, end: 6, trackId: 'canon-in-d');
      final planner = FakePlanner({
        1: [cue0],
      });
      final h = buildHarness(
        chapters: {0: c0},
        planner: planner,
        enabled: false,
      );

      h.ctrl.setReadingPosition(0, at(0, cue0.startOffset + 1));
      await settle();
      expect(planner.requestedChapters, isEmpty);
      expect(h.audio.playedAssets, isEmpty);
      expect(h.ctrl.stateFor(0).phase, SoundtrackPlanPhase.idle);
      expect(h.ctrl.nextSpine, isNull);

      h.settings.setSoundtrackEnabled(true);
      await settle();
      expect(planner.requestedChapters, [1]);
      expect(h.audio.playedAssets, ['audio/canon_in_d.mp3']);
      expect(h.ctrl.playingCue, isNotNull);

      // Turning it off stops any cue immediately and leaves plans cached.
      h.settings.setSoundtrackEnabled(false);
      await settle();
      expect(h.ctrl.playingCue, isNull);
      expect(h.audio.stops, greaterThanOrEqualTo(1));
      expect(planner.requestedChapters, [1]);

      h.settings.setSoundtrackEnabled(true);
      await settle();
      expect(h.audio.playedAssets, hasLength(2));
      expect(planner.requestedChapters, [1]);
    },
  );

  test('volume changes retarget the playing cue', () async {
    final c0 = chapterText('Alpha');
    final cue0 = cueOn(
      c0,
      start: 3,
      end: 4,
      trackId: 'sugar-plum-fairy',
      volume: 0.4,
    );
    final h = buildHarness(
      chapters: {0: c0},
      planner: FakePlanner({
        1: [cue0],
      }),
    );
    h.ctrl.setReadingPosition(0, at(0, cue0.startOffset + 1));
    await settle();
    expect(h.audio.playedVolumes.single, closeTo(0.55 * 0.4, 1e-9));

    h.settings.setSoundtrackVolume(0.9);
    await settle();
    expect(h.audio.volumeChanges.last, closeTo(0.9 * 0.4, 1e-9));
    expect(h.audio.playedAssets, hasLength(1));
  });

  test(
    'read-aloud and app backgrounding pause and then resume the cue',
    () async {
      final c0 = chapterText('Alpha');
      final cue0 = cueOn(c0, start: 5, end: 6, trackId: 'mountain-king');
      final h = buildHarness(
        chapters: {0: c0},
        planner: FakePlanner({
          1: [cue0],
        }),
      );
      h.ctrl.setReadingPosition(0, at(0, cue0.startOffset + 1));
      await settle();
      expect(h.ctrl.playingCue, isNotNull);

      h.ctrl.setSpeechActive(true);
      await settle();
      expect(h.ctrl.playingCue, isNull);
      h.ctrl.setReadingPosition(0, at(0, cue0.startOffset + 2));
      await settle();
      expect(h.audio.playedAssets, hasLength(1));

      h.ctrl.setSpeechActive(false);
      await settle();
      expect(h.ctrl.playingCue, isNotNull);
      expect(h.audio.playedAssets, hasLength(2));

      h.ctrl.setLifecycleSuspended(true);
      await settle();
      expect(h.ctrl.playingCue, isNull);
      h.ctrl.setLifecycleSuspended(false);
      await settle();
      expect(h.ctrl.playingCue, isNotNull);
      expect(h.audio.playedAssets, hasLength(3));
    },
  );

  test(
    'manual stop keeps the rest of the cue silent until plans are refreshed',
    () async {
      final c0 = chapterText('Alpha');
      final cue0 = cueOn(c0, start: 5, end: 6, trackId: 'mountain-king');
      final planner = FakePlanner({
        1: [cue0],
      });
      final h = buildHarness(chapters: {0: c0}, planner: planner);
      h.ctrl.setReadingPosition(0, at(0, cue0.startOffset + 1));
      await settle();
      expect(h.ctrl.playingCue, isNotNull);
      expect(h.audio.playedAssets, hasLength(1));

      h.ctrl.stopCurrentCue();
      await settle();
      expect(h.ctrl.playingCue, isNull);
      h.ctrl.setReadingPosition(0, at(0, cue0.startOffset + 2));
      await settle();
      h.settings.setSoundtrackVolume(0.7);
      await settle();
      expect(h.audio.playedAssets, hasLength(1));

      h.ctrl.refreshPlans();
      await settle();
      expect(planner.requestedChapters.where((c) => c == 1).length, 2);
      expect(h.audio.playedAssets, hasLength(2));
      expect(h.ctrl.playingCue, isNotNull);
    },
  );

  test('surfaces planner failures and recovers on refresh', () async {
    final c0 = chapterText('Alpha');
    final c1 = chapterText('Beta');
    final cue0 = cueOn(c0, start: 5, end: 6, trackId: 'canon-in-d');
    final planner = FakePlanner({
      1: [cue0],
      2: const [],
    })..failingChapters.add(1);
    final h = buildHarness(chapters: {0: c0, 1: c1}, planner: planner);
    h.ctrl.setReadingPosition(0, at(0, cue0.startOffset + 1));
    await settle();

    final failed = h.ctrl.stateFor(0);
    expect(failed.phase, SoundtrackPlanPhase.failed);
    expect(failed.error, contains('rejected the API key (401)'));
    expect(h.audio.playedAssets, isEmpty);
    // The next chapter is still planned despite the current failure, and a
    // readable chapter with no cues still counts as the next chapter.
    expect(h.ctrl.stateFor(1).phase, SoundtrackPlanPhase.empty);
    expect(h.ctrl.stateFor(1).plan, isNotNull);
    expect(h.ctrl.nextSpine, 1);

    planner.failingChapters.clear();
    h.ctrl.refreshPlans();
    await settle();
    expect(h.ctrl.stateFor(0).phase, SoundtrackPlanPhase.ready);
    expect(h.audio.playedAssets, ['audio/canon_in_d.mp3']);
  });

  test('playback errors are reported without throwing', () async {
    final c0 = chapterText('Alpha');
    final cue0 = cueOn(c0, start: 5, end: 6, trackId: 'canon-in-d');
    final audio = FakeAudio()..playError = StateError('no audio device');
    final h = buildHarness(
      chapters: {0: c0},
      planner: FakePlanner({
        1: [cue0],
      }),
      audio: audio,
    );
    h.ctrl.setReadingPosition(0, at(0, cue0.startOffset + 1));
    await settle();
    expect(h.ctrl.playingCue, isNull);
    expect(h.ctrl.playbackError, contains('no audio device'));
  });

  test(
    'empty chapters are not sent to the planner and audio stays lazy',
    () async {
      final planner = FakePlanner(const {});
      final h = buildHarness(chapters: {0: '   ', 1: ''}, planner: planner);
      h.ctrl.setReadingPosition(0, at(0, 0));
      await settle();
      expect(planner.requestedChapters, isEmpty);
      expect(h.ctrl.stateFor(0).phase, SoundtrackPlanPhase.empty);
      expect(h.ctrl.nextSpine, isNull);

      h.ctrl.dispose();
      await settle();
      expect(planner.closed, isTrue);
      // Nothing ever needed the audio player, so none was created.
      expect(h.audio.disposed, isFalse);
    },
  );

  test(
    'dispose closes the planner and releases an audio player that was used',
    () async {
      final c0 = chapterText('Alpha');
      final cue0 = cueOn(c0, start: 5, end: 6, trackId: 'canon-in-d');
      final planner = FakePlanner({
        1: [cue0],
      });
      final h = buildHarness(chapters: {0: c0}, planner: planner);
      h.ctrl.setReadingPosition(0, at(0, cue0.startOffset + 1));
      await settle();
      expect(h.ctrl.playingCue, isNotNull);
      expect(h.audio.playedAssets, hasLength(1));

      h.ctrl.dispose();
      await settle();
      expect(planner.closed, isTrue);
      expect(h.audio.disposed, isTrue);
    },
  );

  test(
    'plans are stored while reading and reused when the book reopens',
    () async {
      final c0 = chapterText('Alpha');
      final c1 = chapterText('Beta');
      final cue0 = cueOn(c0, start: 4, end: 5, trackId: 'gymnopedie-no-1');
      final cue1 = cueOn(c1, start: 5, end: 6, trackId: 'canon-in-d');
      final store = FakePlanStore();
      final planner = FakePlanner({
        1: [cue0],
        2: [cue1],
      });
      final first = buildHarness(
        chapters: {0: c0, 1: c1},
        planner: planner,
        store: store,
        bookId: 'book-1',
      );
      first.ctrl.setReadingPosition(0, at(0, 0));
      await settle();
      expect(planner.requestedChapters, unorderedEquals([1, 2]));
      expect(store.byBook['book-1']!.keys.toSet(), {0, 1});
      expect(store.saves, 2);
      expect(store.byBook['book-1']![0]!.provider, 'jev');
      expect(store.byBook['book-1']![0]!.model, 'test-model');
      expect(
        store.byBook['book-1']![0]!.plan.cues.single.trackId,
        'gymnopedie-no-1',
      );

      final reopenedPlanner = FakePlanner(const {});
      final reopened = buildHarness(
        chapters: {0: c0, 1: c1},
        planner: reopenedPlanner,
        store: store,
        bookId: 'book-1',
      );
      reopened.ctrl.setReadingPosition(0, at(0, cue0.startOffset + 1));
      await settle();
      expect(reopenedPlanner.requestedChapters, isEmpty);
      expect(reopened.ctrl.stateFor(0).phase, SoundtrackPlanPhase.ready);
      expect(reopened.ctrl.playingCue?.cue.trackId, 'gymnopedie-no-1');
      expect(reopened.audio.playedAssets, ['audio/gymnopedie_no_1.mp3']);
      expect(reopened.ctrl.nextSpine, 1);
      expect(store.saves, 2);
    },
  );

  test('a stale stored plan is re-planned and overwritten', () async {
    final oldText = chapterText('Old');
    final newText = chapterText('Changed');
    final newCue = cueOn(newText, start: 5, end: 6, trackId: 'morning-mood');
    final store = FakePlanStore();
    store.saveSoundtrackPlan(
      'book-1',
      StoredSoundtrackPlan(
        plan: ChapterSoundtrackPlan(
          spineIndex: 0,
          chapterTitle: 'Chapter 1',
          fingerprint: soundtrackFingerprint(oldText),
          chapterLength: oldText.length,
          cues: [cueOn(oldText, start: 2, end: 3, trackId: 'canon-in-d')],
        ),
        provider: 'jev',
        model: 'old-model',
        updatedAt: 100,
      ),
    );
    final planner = FakePlanner({
      1: [newCue],
    });
    final h = buildHarness(
      chapters: {0: newText},
      planner: planner,
      store: store,
      bookId: 'book-1',
    );
    h.ctrl.setReadingPosition(0, at(0, 0));
    await settle();
    expect(planner.requestedChapters, [1]);
    final saved = store.byBook['book-1']![0]!;
    expect(saved.plan.fingerprint, soundtrackFingerprint(newText));
    expect(saved.plan.cues.single.trackId, 'morning-mood');
    expect(saved.model, 'test-model');
    expect(
      h.ctrl.stateFor(0).plan!.fingerprint,
      soundtrackFingerprint(newText),
    );
  });

  test(
    'estimate reports requests, tokens, and costs without calling the planner',
    () async {
      final c0 = chapterText('Alpha');
      final c2 = chapterText('Gamma');
      final c3 = chapterText('Delta');
      final cue2 = cueOn(c2, start: 4, end: 5, trackId: 'danse-macabre');
      final store = FakePlanStore();
      store.saveSoundtrackPlan(
        'book-1',
        StoredSoundtrackPlan(
          plan: ChapterSoundtrackPlan(
            spineIndex: 2,
            chapterTitle: 'Chapter 3',
            fingerprint: soundtrackFingerprint(c2),
            chapterLength: c2.length,
            cues: [cue2],
          ),
          provider: 'jev',
          model: 'jev-1.13-free',
          updatedAt: 100,
        ),
      );
      final planner = FakePlanner(const {});
      final h = buildHarness(
        chapters: {0: c0, 1: '', 2: c2, 3: c3},
        planner: planner,
        store: store,
        bookId: 'book-1',
      );

      final paid = await h.ctrl.estimateFullIndex();
      expect(planner.requestedChapters, isEmpty);
      expect(paid.totalChapters, 4);
      expect(paid.alreadyIndexed, 1);
      expect(paid.blankChapters, 1);
      expect(paid.requests, 2);
      expect(paid.estimatedInputTokens, greaterThan(0));
      expect(paid.isFree, isFalse);
      expect(
        paid.estimatedUsd,
        closeTo(
          paid.estimatedInputTokens /
              1000000 *
              soundtrackJevInputUsdPerMillionTokens,
          1e-12,
        ),
      );

      h.settings
        ..setSoundtrackEndpoint(soundtrackJevEndpoint)
        ..setSoundtrackModel(soundtrackJevModel);
      final free = await h.ctrl.estimateFullIndex();
      expect(free.isFree, isTrue);
      expect(free.estimatedUsd, 0);

      final forced = await h.ctrl.estimateFullIndex(force: true);
      expect(forced.alreadyIndexed, 0);
      expect(forced.blankChapters, 1);
      expect(forced.requests, 3);
      expect(
        forced.estimatedInputTokens,
        greaterThan(paid.estimatedInputTokens),
      );
      expect(forced.estimatedUsd, 0);

      h.settings
        ..setSoundtrackProvider(SoundtrackDecisionProvider.openAiCompatible)
        ..setSoundtrackApiKey('sk-test');
      final openAi = await h.ctrl.estimateFullIndex();
      expect(openAi.provider, SoundtrackDecisionProvider.openAiCompatible);
      expect(openAi.alreadyIndexed, 1);
      expect(openAi.requests, 2);
      expect(openAi.estimatedInputTokens, greaterThan(0));
      expect(openAi.estimatedUsd, isNull);
      expect(planner.requestedChapters, isEmpty);
    },
  );

  test('full index plans every readable chapter once, stores blanks, and reuses all on reopen', () async {
    final c0 = chapterText('Alpha');
    final c2 = chapterText('Gamma');
    final c3 = chapterText('Delta');
    final cue0 = cueOn(c0, start: 5, end: 6, trackId: 'gymnopedie-no-1');
    final cue2 = cueOn(c2, start: 4, end: 5, trackId: 'danse-macabre');
    final cue3 = cueOn(c3, start: 5, end: 6, trackId: 'mountain-king');
    final store = FakePlanStore();
    final planner = FakePlanner({
      1: [cue0],
      3: [cue2],
      4: [cue3],
    });
    final h = buildHarness(
      chapters: {0: c0, 1: '', 2: c2, 3: c3},
      planner: planner,
      store: store,
      bookId: 'book-1',
    );
    expect(h.ctrl.indexProgress.hasResult, isFalse);

    await h.ctrl.indexFullBook();

    expect(planner.requestedChapters, unorderedEquals([1, 3, 4]));
    expect(store.byBook['book-1']!.keys.toSet(), {0, 1, 2, 3});
    expect(store.byBook['book-1']![1]!.plan.chapterLength, 0);
    expect(store.byBook['book-1']![1]!.plan.cues, isEmpty);
    expect(
      store.byBook['book-1']![2]!.plan.cues.single.trackId,
      'danse-macabre',
    );
    expect(h.ctrl.indexedChapterCount, 4);
    expect(h.ctrl.indexProgress.running, isFalse);
    expect(h.ctrl.indexProgress.finished, isTrue);
    expect(h.ctrl.indexProgress.error, isNull);
    expect(h.ctrl.indexProgress.processed, 4);
    expect(h.ctrl.indexProgress.total, 4);
    expect(h.ctrl.indexProgress.planned, 3);
    expect(h.ctrl.indexProgress.reused, 0);
    expect(h.ctrl.indexProgress.skippedBlank, 1);
    expect(store.saves, 4);

    // A second pass sees every chapter as current and sends nothing.
    await h.ctrl.indexFullBook();
    expect(planner.requestedChapters, unorderedEquals([1, 3, 4]));
    expect(h.ctrl.indexProgress.planned, 0);
    expect(h.ctrl.indexProgress.reused, 4);
    expect(h.ctrl.indexProgress.skippedBlank, 0);
    expect(store.saves, 4);

    // Forcing a re-index sends each readable chapter through the planner again.
    await h.ctrl.indexFullBook(force: true);
    expect(planner.requestedChapters, unorderedEquals([1, 3, 4, 1, 3, 4]));
    expect(h.ctrl.indexProgress.planned, 3);
    expect(h.ctrl.indexProgress.skippedBlank, 1);
    expect(h.ctrl.indexProgress.reused, 0);
    expect(store.byBook['book-1']!.keys.toSet(), {0, 1, 2, 3});

    // Reopening the book needs no planner calls, skips the stored blank item
    // when choosing the next chapter, and still plays the indexed cues.
    final reopenedPlanner = FakePlanner(const {});
    final reopened = buildHarness(
      chapters: {0: c0, 1: '', 2: c2, 3: c3},
      planner: reopenedPlanner,
      store: store,
      bookId: 'book-1',
    );
    reopened.ctrl.setReadingPosition(2, at(2, cue2.startOffset + 1));
    await settle();
    expect(reopenedPlanner.requestedChapters, isEmpty);
    expect(reopened.ctrl.nextSpine, 3);
    expect(reopened.ctrl.stateFor(1).plan?.chapterLength, 0);
    expect(reopened.ctrl.playingCue?.cue.trackId, 'danse-macabre');
    expect(reopened.audio.playedAssets, ['audio/danse_macabre.mp3']);
  });

  test(
    'full index continues past a failed chapter and keeps stored plans',
    () async {
      final c0 = chapterText('Alpha');
      final c1 = chapterText('Beta');
      final c2 = chapterText('Gamma');
      final store = FakePlanStore();
      final planner = FakePlanner({
        1: [cueOn(c0, start: 5, end: 6, trackId: 'gymnopedie-no-1')],
        2: [cueOn(c1, start: 5, end: 6, trackId: 'canon-in-d')],
        3: [cueOn(c2, start: 5, end: 6, trackId: 'morning-mood')],
      })..failingChapters.add(2);
      final h = buildHarness(
        chapters: {0: c0, 1: c1, 2: c2},
        planner: planner,
        store: store,
        bookId: 'book-1',
      );

      await h.ctrl.indexFullBook();

      expect(planner.requestedChapters, unorderedEquals([1, 2, 3]));
      expect(planner.attemptsByChapter[2], 1);
      expect(store.byBook['book-1']!.keys.toSet(), {0, 2});
      expect(h.ctrl.indexProgress.finished, isTrue);
      expect(h.ctrl.indexProgress.running, isFalse);
      expect(h.ctrl.indexProgress.planned, 2);
      expect(h.ctrl.indexProgress.processed, 3);
      expect(
        h.ctrl.indexProgress.error,
        contains('rejected the API key (401)'),
      );
      expect(h.ctrl.stateFor(1).phase, SoundtrackPlanPhase.failed);
      expect(h.ctrl.stateFor(2).phase, SoundtrackPlanPhase.ready);
    },
  );

  test(
    'full index runs chapter planner requests concurrently within the bound',
    () async {
      final chapters = {
        for (var i = 0; i < 8; i++) i: chapterText('Chapter $i'),
      };
      final planner = BlockingPlanner();
      final h = buildHarness(
        chapters: chapters,
        planner: planner,
        indexConcurrency: 4,
      );
      final snapshots = <SoundtrackIndexProgress>[];
      h.ctrl.addListener(() => snapshots.add(h.ctrl.indexProgress));

      final run = h.ctrl.indexFullBook();
      await settle();

      expect(planner.maxInFlight, 4);
      expect(planner.inFlight, 4);
      expect(planner.requestedChapters, unorderedEquals([1, 2, 3, 4]));
      expect(h.ctrl.isIndexing, isTrue);
      expect(h.ctrl.indexProgress.running, isTrue);
      expect(h.ctrl.indexProgress.total, 8);
      expect(h.ctrl.indexProgress.processed, 0);
      expect(
        snapshots.any(
          (progress) => progress.running && progress.currentTitle != null,
        ),
        isTrue,
      );

      // Finishing one chapter frees a slot for the next spine item.
      planner.complete(1);
      await settle();
      expect(h.ctrl.indexProgress.processed, 1);
      expect(h.ctrl.indexProgress.planned, 1);
      expect(planner.inFlight, 4);
      expect(planner.requestedChapters, contains(5));
      expect(planner.maxInFlight, 4);

      planner.releaseAll();
      await run;

      expect(planner.maxInFlight, 4);
      expect(
        planner.requestedChapters,
        unorderedEquals([1, 2, 3, 4, 5, 6, 7, 8]),
      );
      expect(h.ctrl.isIndexing, isFalse);
      expect(h.ctrl.indexProgress.finished, isTrue);
      expect(h.ctrl.indexProgress.running, isFalse);
      expect(h.ctrl.indexProgress.error, isNull);
      expect(h.ctrl.indexProgress.processed, 8);
      expect(h.ctrl.indexProgress.planned, 8);
      expect(h.ctrl.indexedChapterCount, 8);
      expect(
        snapshots.any(
          (progress) =>
              progress.running &&
              progress.processed == 1 &&
              progress.planned == 1,
        ),
        isTrue,
      );
    },
  );

  test('full index retries transient failures with backoff and saves recovered plans', () async {
    final chapters = {for (var i = 0; i < 6; i++) i: chapterText('Chapter $i')};
    final store = FakePlanStore();
    final planner = FakePlanner({
      for (var i = 0; i < 6; i++)
        i + 1: [cueOn(chapters[i]!, start: 5, end: 6, trackId: 'canon-in-d')],
    });
    planner.failuresByChapter
      ..[1] = [
        const SoundtrackClientException('Too many requests', statusCode: 429),
      ]
      ..[2] = [const SoundtrackClientException('Overloaded', statusCode: 529)]
      ..[3] = [const SoundtrackClientException('Server error', statusCode: 503)]
      ..[4] = [TimeoutException('timed out')]
      ..[5] = [SocketException('connection reset')]
      ..[6] = [
        const SoundtrackClientException(
          'Could not reach the endpoint. Check the URL and your connection.',
        ),
      ];
    final h = buildHarness(
      chapters: chapters,
      planner: planner,
      store: store,
      bookId: 'book-1',
      plannerRetryBaseDelay: const Duration(milliseconds: 1),
    );

    await h.ctrl.indexFullBook();

    for (var chapter = 1; chapter <= 6; chapter++) {
      expect(planner.attemptsByChapter[chapter], 2);
    }
    expect(h.ctrl.indexProgress.error, isNull);
    expect(h.ctrl.indexProgress.finished, isTrue);
    expect(h.ctrl.indexProgress.planned, 6);
    expect(h.ctrl.indexProgress.processed, 6);
    expect(store.byBook['book-1']!.keys.toSet(), {0, 1, 2, 3, 4, 5});
    expect(h.ctrl.stateFor(0).phase, SoundtrackPlanPhase.ready);
    expect(h.ctrl.stateFor(5).phase, SoundtrackPlanPhase.ready);
  });

  test('transient planner retries wait with exponential backoff', () async {
    final text = chapterText('Alpha');
    final planner = FakePlanner({
      1: [cueOn(text, start: 5, end: 6, trackId: 'canon-in-d')],
    });
    planner.failuresByChapter[1] = [
      const SoundtrackClientException('Server error', statusCode: 503),
      const SoundtrackClientException('Server error', statusCode: 503),
    ];
    final h = buildHarness(
      chapters: {0: text},
      planner: planner,
      plannerMaxAttempts: 3,
      plannerRetryBaseDelay: const Duration(milliseconds: 25),
    );
    final stopwatch = Stopwatch()..start();
    await h.ctrl.indexFullBook();
    stopwatch.stop();

    expect(planner.attemptsByChapter[1], 3);
    // First retry waits 25 ms and the second waits 50 ms.
    expect(stopwatch.elapsedMilliseconds, greaterThanOrEqualTo(55));
    expect(h.ctrl.stateFor(0).phase, SoundtrackPlanPhase.ready);
    expect(h.ctrl.indexProgress.error, isNull);
  });

  test(
    'a chapter that exhausts retries fails without aborting the run',
    () async {
      final chapters = {
        0: chapterText('Alpha'),
        1: chapterText('Beta'),
        2: chapterText('Gamma'),
      };
      final store = FakePlanStore();
      final planner = FakePlanner({
        1: [cueOn(chapters[0]!, start: 5, end: 6, trackId: 'canon-in-d')],
        3: [cueOn(chapters[2]!, start: 5, end: 6, trackId: 'morning-mood')],
      });
      planner.failingErrors[2] = const SoundtrackClientException(
        'The endpoint returned HTTP 503.',
        statusCode: 503,
      );
      final h = buildHarness(
        chapters: chapters,
        planner: planner,
        store: store,
        bookId: 'book-1',
        plannerMaxAttempts: 3,
        plannerRetryBaseDelay: const Duration(milliseconds: 1),
      );

      await h.ctrl.indexFullBook();

      expect(planner.attemptsByChapter[2], 3);
      expect(planner.attemptsByChapter[1], 1);
      expect(planner.attemptsByChapter[3], 1);
      expect(store.byBook['book-1']!.keys.toSet(), {0, 2});
      expect(h.ctrl.stateFor(1).phase, SoundtrackPlanPhase.failed);
      expect(h.ctrl.stateFor(1).error, 'The endpoint returned HTTP 503.');
      expect(h.ctrl.indexProgress.planned, 2);
      expect(h.ctrl.indexProgress.processed, 3);
      expect(h.ctrl.indexProgress.error, 'The endpoint returned HTTP 503.');
      expect(h.ctrl.indexProgress.finished, isTrue);
    },
  );

  test(
    'disposing during concurrent indexing stops new chapters promptly',
    () async {
      final chapters = {
        for (var i = 0; i < 8; i++) i: chapterText('Chapter $i'),
      };
      final planner = BlockingPlanner();
      final h = buildHarness(
        chapters: chapters,
        planner: planner,
        indexConcurrency: 4,
      );
      final run = h.ctrl.indexFullBook();
      await settle();
      expect(planner.inFlight, 4);
      expect(planner.requestedChapters, hasLength(4));

      h.ctrl.dispose();
      await run.timeout(const Duration(seconds: 1));
      expect(planner.closed, isTrue);
      expect(h.ctrl.isIndexing, isFalse);

      planner.releaseAll();
      await settle();
      expect(planner.requestedChapters, hasLength(4));
    },
  );

  test('disposal cancels a pending retry backoff', () async {
    final text = chapterText('Alpha');
    final planner = FakePlanner(const {});
    planner.failingErrors[1] = const SoundtrackClientException(
      'Server error',
      statusCode: 503,
    );
    final h = buildHarness(
      chapters: {0: text},
      planner: planner,
      plannerRetryBaseDelay: const Duration(seconds: 5),
    );
    final run = h.ctrl.indexFullBook();
    await settle();
    expect(planner.attemptsByChapter[1], 1);

    final stopwatch = Stopwatch()..start();
    h.ctrl.dispose();
    await run.timeout(const Duration(seconds: 1));
    stopwatch.stop();

    expect(planner.attemptsByChapter[1], 1);
    expect(stopwatch.elapsedMilliseconds, lessThan(1000));
    expect(planner.closed, isTrue);
  });

  test(
    'turning the soundtrack off during indexing stops scheduling new chapters',
    () async {
      final chapters = {
        for (var i = 0; i < 8; i++) i: chapterText('Chapter $i'),
      };
      final planner = BlockingPlanner();
      final h = buildHarness(
        chapters: chapters,
        planner: planner,
        indexConcurrency: 4,
      );
      final run = h.ctrl.indexFullBook();
      await settle();
      expect(planner.inFlight, 4);

      h.settings.setSoundtrackEnabled(false);
      planner.releaseAll();
      await run;

      expect(planner.requestedChapters, hasLength(4));
      expect(h.ctrl.indexProgress.finished, isTrue);
      expect(h.ctrl.indexProgress.error, 'The soundtrack was turned off.');
    },
  );

  test(
    'stays silent and skips the planner when no tracks are installed',
    () async {
      final c0 = chapterText('Alpha');
      final cue0 = cueOn(c0, start: 5, end: 6, trackId: 'gymnopedie-no-1');
      final planner = FakePlanner({
        1: [cue0],
      });
      final emptyLibrary = SoundtrackLibrary.bundledOnly();
      final h = buildHarness(
        chapters: {0: c0},
        planner: planner,
        library: emptyLibrary,
      );

      h.ctrl.setReadingPosition(0, at(0, cue0.startOffset + 1));
      await settle();

      expect(planner.requestedChapters, isEmpty);
      expect(h.ctrl.stateFor(0).phase, SoundtrackPlanPhase.empty);
      expect(h.ctrl.stateFor(0).plan?.cues, isEmpty);
      expect(h.ctrl.playingCue, isNull);
      expect(h.audio.playedAssets, isEmpty);
      expect(h.ctrl.trackForCue(cue0), isNull);
    },
  );

  test(
    'continuous background music plays outside cues and crossfades into and out of a cue',
    () async {
      final c0 = chapterText('Alpha');
      final cue0 = cueOn(c0, start: 5, end: 6, trackId: 'tender-one');
      final h = buildHarness(
        chapters: {0: c0},
        planner: FakePlanner({
          1: [cue0],
        }),
        backgroundMusic: true,
        library: _moodLibrary(),
        random: math.Random(1),
      );

      h.ctrl.setReadingPosition(0, at(0, 0));
      await settle();
      expect(h.ctrl.playingCue, isNull);
      expect(h.ctrl.playingBackgroundTrack, isNotNull);
      expect(h.ctrl.playingBackgroundTrack!.moodGroup, 'tender');
      expect(
        h.audio.playedAssets.last,
        anyOf('audio/tender_one.mp3', 'audio/tender_two.mp3'),
      );
      expect(h.audio.crossfades.last, const Duration(milliseconds: 1200));
      expect(h.audio.playedVolumes.last, closeTo(0.55 * 0.5, 1e-9));
      expect(h.audio.stops, 0);
      final beforeCue = h.audio.playedAssets.length;

      // Entering the cue crossfades from the background track to the cue.
      h.ctrl.setReadingPosition(0, at(0, cue0.startOffset + 1));
      await settle();
      expect(h.ctrl.playingCue?.cue.trackId, 'tender-one');
      expect(h.ctrl.playingBackgroundTrack, isNull);
      expect(h.audio.playedAssets, hasLength(beforeCue + 1));
      expect(h.audio.playedAssets.last, 'audio/tender_one.mp3');
      expect(h.audio.crossfades.last, const Duration(milliseconds: 1200));
      expect(h.audio.playedVolumes.last, closeTo(0.55 * 0.5, 1e-9));
      expect(h.audio.stops, 0);

      h.ctrl.setReadingPosition(0, at(0, cue0.startOffset + 3));
      await settle();
      expect(h.audio.playedAssets, hasLength(beforeCue + 1));

      // Leaving the cue crossfades back to a different mood-matched track.
      h.ctrl.setReadingPosition(0, at(0, cue0.endOffset));
      await settle();
      expect(h.ctrl.playingCue, isNull);
      expect(h.ctrl.playingBackgroundTrack, isNotNull);
      expect(h.ctrl.playingBackgroundTrack!.moodGroup, 'tender');
      expect(h.ctrl.playingBackgroundTrack!.id, isNot('tender-one'));
      expect(h.audio.playedAssets, hasLength(beforeCue + 2));
      expect(h.audio.playedAssets.last, isNot('audio/tender_one.mp3'));
      expect(h.audio.crossfades.last, const Duration(milliseconds: 1200));
      expect(h.audio.stops, 0);
    },
  );

  test(
    'background selection follows the nearest planned cue mood and falls back without a signal',
    () async {
      final c0 = chapterText('Alpha');
      final cueTender = cueOn(c0, start: 2, end: 3, trackId: 'tender-one');
      final cueEerie = cueOn(c0, start: 8, end: 9, trackId: 'eerie-one');
      final h = buildHarness(
        chapters: {0: c0},
        planner: FakePlanner({
          1: [cueTender, cueEerie],
        }),
        backgroundMusic: true,
        library: _moodLibrary(),
        random: math.Random(3),
      );

      h.ctrl.setReadingPosition(0, at(0, 0));
      await settle();
      expect(h.ctrl.playingBackgroundTrack?.moodGroup, 'tender');
      expect(h.audio.playedAssets, hasLength(1));

      // Between the cues the next planned cue (eerie) is the nearest signal.
      h.ctrl.setReadingPosition(
        0,
        at(0, (cueTender.endOffset + cueEerie.startOffset) ~/ 2),
      );
      await settle();
      expect(h.ctrl.playingBackgroundTrack?.moodGroup, 'eerie');
      expect(h.audio.playedAssets, hasLength(2));
      expect(h.audio.crossfades.last, const Duration(milliseconds: 1200));

      // Past the last cue the previous cue keeps the mood stable.
      h.ctrl.setReadingPosition(0, at(0, cueEerie.endOffset + 1));
      await settle();
      expect(h.ctrl.playingBackgroundTrack?.moodGroup, 'eerie');
      expect(h.audio.playedAssets, hasLength(2));
    },
  );

  test(
    'continuous background plays before a plan is ready and without a mood signal',
    () async {
      final c0 = chapterText('Alpha');
      final planner = BlockingPlanner();
      final h = buildHarness(
        chapters: {0: c0},
        planner: planner,
        backgroundMusic: true,
        library: _moodLibrary(),
        random: math.Random(4),
      );

      h.ctrl.setReadingPosition(0, at(0, 0));
      await settle();
      expect(h.ctrl.stateFor(0).phase, SoundtrackPlanPhase.loading);
      expect(h.ctrl.playingCue, isNull);
      expect(h.ctrl.playingBackgroundTrack, isNotNull);
      expect(h.audio.playedAssets, hasLength(1));

      planner.releaseAll();
      await settle();
      expect(h.ctrl.stateFor(0).phase, SoundtrackPlanPhase.empty);
      expect(h.ctrl.playingBackgroundTrack, isNotNull);
    },
  );

  test(
    'background rotates after the loop length without repeating the same track',
    () async {
      final c0 = chapterText('Alpha');
      final cue0 = cueOn(c0, start: 5, end: 6, trackId: 'tender-one');
      final h = buildHarness(
        chapters: {0: c0},
        planner: FakePlanner({
          1: [cue0],
        }),
        backgroundMusic: true,
        library: _moodLibrary(loopSeconds: 0.05),
        random: math.Random(2),
      );

      h.ctrl.setReadingPosition(0, at(0, 0));
      await settle();
      expect(h.ctrl.playingBackgroundTrack?.moodGroup, 'tender');
      final tenderStart = h.audio.playedAssets.indexWhere(
        (asset) =>
            asset == 'audio/tender_one.mp3' || asset == 'audio/tender_two.mp3',
      );
      expect(tenderStart, isNonNegative);

      await Future<void>.delayed(const Duration(milliseconds: 170));
      await settle();
      final played = h.audio.playedAssets;
      expect(played.length, greaterThanOrEqualTo(tenderStart + 2));
      for (var i = tenderStart + 1; i < played.length; i++) {
        expect(played[i], isNot(played[i - 1]));
        expect(
          played[i],
          anyOf('audio/tender_one.mp3', 'audio/tender_two.mp3'),
        );
      }
      expect(h.ctrl.playingBackgroundTrack?.moodGroup, 'tender');

      // Turning the option off stops the track and cancels the rotation timer.
      final beforeOff = h.audio.playedAssets.length;
      h.settings.setSoundtrackBackgroundMusic(false);
      await settle();
      expect(h.ctrl.playingBackgroundTrack, isNull);
      expect(h.audio.stops, greaterThanOrEqualTo(1));
      await Future<void>.delayed(const Duration(milliseconds: 140));
      await settle();
      expect(h.audio.playedAssets, hasLength(beforeOff));
    },
  );

  test(
    'continuous background starts only while the soundtrack is active and follows volume changes',
    () async {
      final c0 = chapterText('Alpha');
      final planner = FakePlanner(const {});
      final h = buildHarness(
        chapters: {0: c0},
        planner: planner,
        enabled: false,
        backgroundMusic: true,
        library: _moodLibrary(),
        random: math.Random(5),
      );

      h.ctrl.setReadingPosition(0, at(0, 0));
      await settle();
      expect(h.ctrl.playingBackgroundTrack, isNull);
      expect(h.audio.playedAssets, isEmpty);
      expect(planner.requestedChapters, isEmpty);

      h.settings.setSoundtrackEnabled(true);
      await settle();
      expect(h.ctrl.playingBackgroundTrack, isNotNull);
      expect(h.audio.playedAssets, hasLength(1));
      expect(h.audio.playedVolumes.last, closeTo(0.55 * 0.5, 1e-9));

      h.settings.setSoundtrackVolume(0.9);
      await settle();
      expect(h.audio.volumeChanges.last, closeTo(0.9 * 0.5, 1e-9));
      expect(h.audio.playedAssets, hasLength(1));

      h.settings.setSoundtrackEnabled(false);
      await settle();
      expect(h.ctrl.playingBackgroundTrack, isNull);
      expect(h.audio.stops, greaterThanOrEqualTo(1));
      final beforeDisable = h.audio.playedAssets.length;
      await Future<void>.delayed(const Duration(milliseconds: 120));
      await settle();
      expect(h.audio.playedAssets, hasLength(beforeDisable));
    },
  );

  test(
    'manual stop dismisses continuous background until refresh and silences a dismissed cue section',
    () async {
      final c0 = chapterText('Alpha');
      final cue0 = cueOn(c0, start: 5, end: 6, trackId: 'eerie-one');
      final planner = FakePlanner({
        1: [cue0],
      });
      final h = buildHarness(
        chapters: {0: c0},
        planner: planner,
        backgroundMusic: true,
        library: _moodLibrary(loopSeconds: 0.05),
        random: math.Random(6),
      );

      h.ctrl.setReadingPosition(0, at(0, 0));
      await settle();
      expect(h.ctrl.playingBackgroundTrack, isNotNull);
      final beforeStop = h.audio.playedAssets.length;

      h.ctrl.stopCurrentCue();
      await settle();
      expect(h.ctrl.playingBackgroundTrack, isNull);
      expect(h.audio.stops, greaterThanOrEqualTo(1));
      h.ctrl.setReadingPosition(0, at(0, 2));
      await settle();
      expect(h.audio.playedAssets, hasLength(beforeStop));

      // A plan refresh clears the dismissal and starts background again.
      h.ctrl.refreshPlans();
      await settle();
      expect(h.ctrl.playingBackgroundTrack, isNotNull);
      expect(h.audio.playedAssets, hasLength(beforeStop + 1));

      // Dismissing a cue keeps its section silent, then background resumes
      // after leaving it.
      h.ctrl.setReadingPosition(0, at(0, cue0.startOffset + 1));
      await settle();
      expect(h.ctrl.playingCue?.cue.trackId, 'eerie-one');
      final beforeCueStop = h.audio.playedAssets.length;
      h.ctrl.stopCurrentCue();
      await settle();
      expect(h.ctrl.playingCue, isNull);
      expect(h.ctrl.playingBackgroundTrack, isNull);
      h.ctrl.setReadingPosition(0, at(0, cue0.startOffset + 2));
      await settle();
      expect(h.audio.playedAssets, hasLength(beforeCueStop));
      h.ctrl.setReadingPosition(0, at(0, cue0.endOffset));
      await settle();
      expect(h.ctrl.playingBackgroundTrack, isNotNull);
      expect(h.audio.playedAssets, hasLength(beforeCueStop + 1));
    },
  );

  test(
    'speech, backgrounding, and disposal stop continuous background and cancel its timer',
    () async {
      final c0 = chapterText('Alpha');
      final h = buildHarness(
        chapters: {0: c0},
        planner: FakePlanner(const {}),
        backgroundMusic: true,
        library: _moodLibrary(loopSeconds: 0.05),
        random: math.Random(7),
      );

      h.ctrl.setReadingPosition(0, at(0, 0));
      await settle();
      expect(h.ctrl.playingBackgroundTrack, isNotNull);

      h.ctrl.setSpeechActive(true);
      await settle();
      expect(h.ctrl.playingBackgroundTrack, isNull);
      expect(h.audio.stops, greaterThanOrEqualTo(1));
      h.ctrl.setSpeechActive(false);
      await settle();
      expect(h.ctrl.playingBackgroundTrack, isNotNull);

      h.ctrl.setLifecycleSuspended(true);
      await settle();
      expect(h.ctrl.playingBackgroundTrack, isNull);
      h.ctrl.setLifecycleSuspended(false);
      await settle();
      expect(h.ctrl.playingBackgroundTrack, isNotNull);

      final beforeDispose = h.audio.playedAssets.length;
      h.ctrl.dispose();
      await settle();
      expect(h.audio.disposed, isTrue);
      expect(h.ctrl.playingBackgroundTrack, isNull);
      await Future<void>.delayed(const Duration(milliseconds: 140));
      await settle();
      expect(h.audio.playedAssets, hasLength(beforeDispose));
    },
  );

  test(
    'continuous background stays silent with an empty library and adapts when tracks are deleted',
    () async {
      final c0 = chapterText('Alpha');
      final emptyLibrary = SoundtrackLibrary.bundledOnly();
      final silent = buildHarness(
        chapters: {0: c0},
        planner: FakePlanner(const {}),
        backgroundMusic: true,
        library: emptyLibrary,
        random: math.Random(8),
      );
      silent.ctrl.setReadingPosition(0, at(0, 0));
      await settle();
      expect(silent.ctrl.playingBackgroundTrack, isNull);
      expect(silent.audio.playedAssets, isEmpty);

      final root = await Directory.systemTemp.createTemp('ascbook_bg_delete');
      addTearDown(() => root.delete(recursive: true));
      final store = InMemorySoundtrackTrackStore();
      final library = SoundtrackLibrary(
        store: store,
        rootDirectory: root,
        catalog: const SoundtrackCatalog.empty(),
        bundledTracks: const [],
      );
      final sourceA = File('${root.path}/a.mp3');
      final sourceB = File('${root.path}/b.mp3');
      await sourceA.writeAsBytes([1, 2, 3]);
      await sourceB.writeAsBytes([4, 5, 6]);
      final imported = await library.importCustomFiles([
        sourceA.path,
        sourceB.path,
      ]);
      for (final track in imported.imported) {
        await library.updateCustomTrack(
          id: track.id,
          title: track.title,
          moodGroup: 'eerie',
          traits: const ['eerie'],
          energy: 2,
          warmth: 2,
          defaultVolume: 0.5,
          includeInPlans: true,
        );
      }
      expect(library.plannableTracks, hasLength(2));

      final h = buildHarness(
        chapters: {0: c0},
        planner: FakePlanner(const {}),
        backgroundMusic: true,
        library: library,
        random: math.Random(9),
      );
      h.ctrl.setReadingPosition(0, at(0, 0));
      await settle();
      final first = h.ctrl.playingBackgroundTrack;
      expect(first, isNotNull);
      final beforeDelete = h.audio.playedAssets.length;

      await library.removeCustomTrack(first!.id);
      await settle();
      expect(h.ctrl.playingBackgroundTrack, isNotNull);
      expect(h.ctrl.playingBackgroundTrack!.id, isNot(first.id));
      expect(h.audio.playedAssets, hasLength(beforeDelete + 1));

      await library.removeCustomTrack(h.ctrl.playingBackgroundTrack!.id);
      await settle();
      expect(h.ctrl.playingBackgroundTrack, isNull);
      expect(h.audio.stops, greaterThanOrEqualTo(1));
    },
  );
}
