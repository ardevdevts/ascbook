import 'package:ascbook/features/reader/reader_ribbon.dart';
import 'package:ascbook/features/settings/app_settings.dart';
import 'package:ascbook/features/soundtrack/reader_soundtrack_sheet.dart';
import 'package:ascbook/features/soundtrack/soundtrack_audio.dart';
import 'package:ascbook/features/soundtrack/soundtrack_client.dart';
import 'package:ascbook/features/soundtrack/soundtrack_controller.dart';
import 'package:ascbook/features/soundtrack/soundtrack_library.dart';
import 'package:ascbook/features/soundtrack/soundtrack_models.dart';
import 'package:ascbook/l10n/strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galley/galley.dart' show DocumentPosition;
import 'package:material_ui/material_ui.dart';

const _colors = ReaderColors(background: '#FFFFFF', foreground: '#111111');

class _FakePlanner implements SoundtrackPlanner {
  _FakePlanner(this.cues);

  final Map<int, List<SoundtrackCue>> cues;
  int calls = 0;

  @override
  Future<List<SoundtrackCue>> planChapter({
    required SoundtrackSettings settings,
    required String bookTitle,
    required int chapterNumber,
    required String chapterTitle,
    required String chapterText,
    List<SoundtrackTrack>? catalog,
  }) async {
    calls++;
    return cues[chapterNumber] ?? const [];
  }

  @override
  void close() {}
}

class _FakeAudio implements SoundtrackAudio {
  final List<String> played = [];

  @override
  Future<void> playAsset(
    String assetPath, {
    required double volume,
    Duration fadeIn = Duration.zero,
    Duration crossfade = Duration.zero,
  }) async {
    played.add(assetPath);
  }

  @override
  Future<void> playFile(
    String filePath, {
    required double volume,
    Duration fadeIn = Duration.zero,
    Duration crossfade = Duration.zero,
  }) async {
    played.add(filePath);
  }

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> stop({Duration fadeOut = Duration.zero}) async {}

  @override
  Future<void> dispose() async {}
}

String _chapter(String prefix) => List.generate(
  10,
  (i) => '$prefix paragraph ${i + 1} has a few words in it.',
).join('\n');

SoundtrackCue _cue(String text, int start, int end, String trackId) {
  final passages = buildSoundtrackPassages(text);
  return SoundtrackCue(
    startPassage: start,
    endPassage: end,
    trackId: trackId,
    volume: 0.5,
    reason: 'A fitting moment.',
    startOffset: passages[start - 1].startOffset,
    endOffset: passages[end - 1].endOffset,
  );
}

SoundtrackTrack _bundledTrack(
  String id,
  String title,
  String assetPath,
) => SoundtrackTrack(
  id: id,
  title: title,
  composer: 'Test Composer',
  year: '1900',
  performer: 'Test Performer',
  mood: 'Eerie · ominous',
  moodGroup: 'eerie',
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
);

SoundtrackLibrary _fixtureLibrary() => SoundtrackLibrary.bundledOnly(
  bundledTracks: [
    _bundledTrack(
      'gymnopedie-no-1',
      'Gymnopédie No. 1',
      'audio/gymnopedie_no_1.mp3',
    ),
    _bundledTrack('canon-in-d', 'Canon in D', 'audio/canon_in_d.mp3'),
  ],
);

SoundtrackController _controller({
  required AppSettingsController settings,
  required _FakePlanner planner,
  required _FakeAudio audio,
  required Map<int, String> chapters,
  SoundtrackLibrary? library,
}) {
  final resolvedLibrary = library ?? _fixtureLibrary();
  addTearDown(resolvedLibrary.dispose);
  return SoundtrackController(
    settings: settings,
    bookTitle: 'A Test Book',
    chapterCount: chapters.length,
    loadChapter: (spine) async {
      final text = chapters[spine];
      if (text == null) return null;
      return SoundtrackChapterContent(
        spineIndex: spine,
        title: 'Chapter ${spine + 1}',
        text: text,
      );
    },
    resolveCueRange: (spine, startOffset, endOffset) async =>
        SoundtrackCueRange(
          start: DocumentPosition(spine, startOffset, 0),
          end: DocumentPosition(spine, endOffset, 0),
        ),
    planner: planner,
    audioFactory: () => audio,
    library: resolvedLibrary,
  );
}

Future<void> _openSheet(
  WidgetTester tester,
  SoundtrackController controller, {
  VoidCallback? onOpenSettings,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showReaderSoundtrackSheet(
              context,
              controller: controller,
              onOpenSettings: onOpenSettings ?? () {},
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  // Bounded pumps: a plan spinner can legitimately be on screen and would make
  // pumpAndSettle wait forever.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  testWidgets('reader More menu exposes Soundtrack when supported', (
    tester,
  ) async {
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderBottomBar(
            colors: _colors,
            onContents: () {},
            onTheme: () {},
            onLayout: () {},
            onFont: () {},
            onSoundtrack: () => opened++,
          ),
        ),
      ),
    );
    await tester.tap(find.text(AppStrings.moreSection));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.soundtrackAction), findsOneWidget);
    await tester.tap(find.text(AppStrings.soundtrackAction));
    await tester.pumpAndSettle();
    expect(opened, 1);
  });

  testWidgets('transient HUD names the playing track and can be dismissed', (
    tester,
  ) async {
    var stopped = 0;
    final track = _bundledTrack('hud-track', 'Hud Track', 'audio/hud.mp3');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderSoundtrackHud(
            colors: _colors,
            track: track,
            animate: false,
            onStop: () => stopped++,
          ),
        ),
      ),
    );
    expect(
      find.text(AppStrings.soundtrackNowPlaying(track.title)),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip(AppStrings.soundtrackStop));
    expect(stopped, 1);
  });

  testWidgets(
    'soundtrack sheet shows the plan, next chapter, and stops a cue',
    (tester) async {
      tester.view.physicalSize = const Size(700, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final c0 = _chapter('Alpha');
      final c1 = _chapter('Beta');
      final cue = _cue(c0, 4, 5, 'gymnopedie-no-1');
      final settings = AppSettingsController()
        ..setSoundtrackProvider(SoundtrackDecisionProvider.openAiCompatible)
        ..setSoundtrackEndpoint('http://localhost:11434/v1')
        ..setSoundtrackModel('local-model')
        ..setSoundtrackApiKey('sk-test')
        ..setSoundtrackEnabled(true);
      final planner = _FakePlanner({
        1: [cue],
      });
      final audio = _FakeAudio();
      final controller = _controller(
        settings: settings,
        planner: planner,
        audio: audio,
        chapters: {0: c0, 1: c1},
      );
      addTearDown(controller.dispose);
      controller.setReadingPosition(
        0,
        DocumentPosition(0, cue.startOffset + 1, 0),
      );
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(controller.playingCue, isNotNull);

      await _openSheet(tester, controller);

      expect(find.text(AppStrings.soundtrackActiveCueLabel), findsWidgets);
      expect(find.text('Gymnopédie No. 1'), findsWidgets);
      expect(find.text(AppStrings.soundtrackCurrentChapter), findsOneWidget);
      expect(find.text('Chapter 1'), findsOneWidget);
      expect(find.text(AppStrings.soundtrackNextChapter), findsOneWidget);
      expect(find.text('Chapter 2'), findsOneWidget);
      expect(find.text(AppStrings.soundtrackNextNoCues), findsOneWidget);
      expect(find.text(AppStrings.soundtrackCuesPlanned(1)), findsOneWidget);
      expect(find.text('A fitting moment.'), findsWidgets);

      await tester.tap(find.text(AppStrings.speechStop));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(controller.playingCue, isNull);
      expect(find.text(AppStrings.soundtrackActiveCueLabel), findsNothing);
    },
  );

  testWidgets(
    'full-book index dialog shows the free Jev estimate and indexes every chapter',
    (tester) async {
      tester.view.physicalSize = const Size(700, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final c0 = _chapter('Alpha');
      final c1 = _chapter('Beta');
      final cue = _cue(c0, 4, 5, 'canon-in-d');
      final settings = AppSettingsController()..setSoundtrackEnabled(true);
      final planner = _FakePlanner({
        1: [cue],
      });
      final controller = _controller(
        settings: settings,
        planner: planner,
        audio: _FakeAudio(),
        chapters: {0: c0, 1: c1},
      );
      addTearDown(controller.dispose);

      await _openSheet(tester, controller);
      final indexButton = find.byKey(const ValueKey('soundtrack-index-button'));
      expect(indexButton, findsOneWidget);
      await tester.ensureVisible(indexButton);
      await tester.tap(indexButton);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 30));
      }

      expect(find.text(AppStrings.soundtrackIndexDialogTitle), findsOneWidget);
      expect(find.text(AppStrings.soundtrackIndexRequests(2)), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Text &&
              (widget.data ?? '').startsWith('about ') &&
              (widget.data ?? '').contains('input tokens'),
        ),
        findsOneWidget,
      );
      expect(find.text(AppStrings.soundtrackIndexCostFree), findsOneWidget);
      expect(planner.calls, 0, reason: 'estimating must not call the planner');

      await tester.tap(find.byKey(const ValueKey('soundtrack-index-start')));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 30));
      }

      expect(controller.indexProgress.finished, isTrue);
      expect(controller.indexProgress.error, isNull);
      expect(controller.indexProgress.planned, 2);
      expect(controller.indexProgress.total, 2);
      expect(controller.indexedChapterCount, 2);
      expect(planner.calls, 2);
      expect(find.text(AppStrings.soundtrackIndexDoneTitle), findsOneWidget);
      expect(
        find.text(AppStrings.soundtrackIndexDoneBody(2, 0)),
        findsOneWidget,
      );
    },
  );

  testWidgets('soundtrack sheet explains when no tracks are installed', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(700, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final c0 = _chapter('Alpha');
    final settings = AppSettingsController()..setSoundtrackEnabled(true);
    final library = SoundtrackLibrary.bundledOnly();
    final planner = _FakePlanner(const {});
    final controller = _controller(
      settings: settings,
      planner: planner,
      audio: _FakeAudio(),
      chapters: {0: c0},
      library: library,
    );
    addTearDown(controller.dispose);
    controller.setReadingPosition(0, const DocumentPosition(0, 0, 0));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }

    await _openSheet(tester, controller);

    expect(find.text(AppStrings.soundtrackNoTracksAvailable), findsOneWidget);
    expect(planner.calls, 0);
  });

  testWidgets('soundtrack sheet offers setup when the feature is off', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(700, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final c0 = _chapter('Alpha');
    final settings = AppSettingsController();
    final planner = _FakePlanner(const {});
    final controller = _controller(
      settings: settings,
      planner: planner,
      audio: _FakeAudio(),
      chapters: {0: c0},
    );
    addTearDown(controller.dispose);
    controller.setReadingPosition(0, const DocumentPosition(0, 0, 0));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    var openedSettings = 0;

    await _openSheet(
      tester,
      controller,
      onOpenSettings: () => openedSettings++,
    );

    expect(find.text(AppStrings.soundtrackOffTitle), findsOneWidget);
    expect(find.text(AppStrings.soundtrackOffBody), findsOneWidget);
    expect(planner.calls, 0);
    await tester.tap(find.text(AppStrings.soundtrackOpenSettings));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(openedSettings, 1);
  });

  testWidgets('soundtrack sheet shows and stops continuous background music', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(700, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final c0 = _chapter('Alpha');
    final cue = _cue(c0, 4, 5, 'gymnopedie-no-1');
    final settings = AppSettingsController()
      ..setSoundtrackBackgroundMusic(true)
      ..setSoundtrackEnabled(true);
    final controller = _controller(
      settings: settings,
      planner: _FakePlanner({
        1: [cue],
      }),
      audio: _FakeAudio(),
      chapters: {0: c0},
    );
    addTearDown(controller.dispose);
    controller.setReadingPosition(0, const DocumentPosition(0, 0, 0));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(controller.playingCue, isNull);
    expect(controller.playingBackgroundTrack, isNotNull);

    await _openSheet(tester, controller);

    expect(
      find.text(AppStrings.soundtrackSheetBackgroundDescription),
      findsOneWidget,
    );
    expect(
      find.text(AppStrings.soundtrackBackgroundNowPlayingLabel),
      findsOneWidget,
    );
    expect(
      find.text(controller.playingBackgroundTrack!.title),
      findsWidgets,
    );
    await tester.tap(find.text(AppStrings.speechStop));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(controller.playingBackgroundTrack, isNull);
  });
}
