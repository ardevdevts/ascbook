import 'dart:convert';
import 'dart:io';

import 'package:ascbook/core/db/app_database.dart';
import 'package:ascbook/features/library/book_record.dart';
import 'package:ascbook/features/library/library_repository.dart';
import 'package:ascbook/features/settings/app_settings.dart';
import 'package:ascbook/features/soundtrack/soundtrack_audio.dart';
import 'package:ascbook/features/soundtrack/soundtrack_catalog.dart';
import 'package:ascbook/features/soundtrack/soundtrack_client.dart';
import 'package:ascbook/features/soundtrack/soundtrack_controller.dart';
import 'package:ascbook/features/soundtrack/soundtrack_library.dart';
import 'package:ascbook/features/soundtrack/soundtrack_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galley/galley.dart' show DocumentPosition;

class _CapturePlanner implements SoundtrackPlanner {
  _CapturePlanner(this.cuesFor);

  final List<SoundtrackCue> Function(List<SoundtrackTrack> catalog, int chapter)
  cuesFor;
  final List<List<String>> catalogIds = [];
  final List<int> chapters = [];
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
    final tracks = catalog ?? soundtrackTracks;
    chapters.add(chapterNumber);
    catalogIds.add([for (final track in tracks) track.id]);
    return cuesFor(tracks, chapterNumber);
  }

  @override
  void close() => closed = true;
}

class _FakeAudio implements SoundtrackAudio {
  final List<String> playedAssets = [];
  final List<String> playedFiles = [];
  final List<double> volumes = [];

  @override
  Future<void> playAsset(
    String assetPath, {
    required double volume,
    Duration fadeIn = Duration.zero,
    Duration crossfade = Duration.zero,
  }) async {
    playedAssets.add(assetPath);
    volumes.add(volume);
  }

  @override
  Future<void> playFile(
    String filePath, {
    required double volume,
    Duration fadeIn = Duration.zero,
    Duration crossfade = Duration.zero,
  }) async {
    playedFiles.add(filePath);
    volumes.add(volume);
  }

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> stop({Duration fadeOut = Duration.zero}) async {}

  @override
  Future<void> dispose() async {}
}

SoundtrackTrack _customTrack() => SoundtrackTrack(
  id: 'custom-test',
  title: 'My Custom Track',
  composer: 'Me',
  year: '',
  performer: 'Me',
  mood: 'Eerie · ominous',
  moodGroup: 'eerie',
  description: 'A local test track.',
  traits: const ['eerie', 'slow'],
  instrumentation: '',
  useFor: 'quiet scenes',
  avoidFor: 'action',
  energy: 2,
  warmth: 3,
  defaultVolume: 0.5,
  cueReason: 'A custom track matched this moment.',
  sourceName: 'My music',
  sourceUrl: '',
  license: 'Personal use (local file)',
  attribution: 'Local only.',
  source: SoundtrackTrackSource.custom,
  localPath: '/tmp/custom-test.mp3',
  includeInPlans: true,
);

SoundtrackTrack _catalogTrack(String id, {double loopSeconds = 95}) =>
    SoundtrackTrack(
  id: id,
  title: 'Catalog $id',
  composer: 'Composer',
  year: '1900',
  performer: 'Performer',
  mood: 'Wondrous · hopeful',
  moodGroup: 'wondrous',
  description: 'A catalog test track.',
  traits: const ['hopeful'],
  instrumentation: 'solo piano',
  useFor: 'hope',
  avoidFor: 'danger',
  energy: 3,
  warmth: 4,
  defaultVolume: 0.5,
  cueReason: 'A hopeful moment.',
  sourceName: 'Wikimedia Commons',
  sourceUrl: 'https://commons.wikimedia.org/wiki/File:Test.ogg',
  license: 'CC0 1.0',
  licenseUrl: 'https://creativecommons.org/publicdomain/zero/1.0/',
  attribution: 'Test attribution.',
  source: SoundtrackTrackSource.catalog,
  downloadUrl: 'https://example.com/$id.mp3',
  fileName: '$id.mp3',
  sha256: List.filled(64, 'b').join(),
  sizeBytes: 10,
  loopSeconds: loopSeconds,
  localPath: '/tmp/$id.mp3',
  includeInPlans: true,
);

String _chapter(String prefix) => List.generate(
  20,
  (i) => '$prefix paragraph ${i + 1} has a few words in it.',
).join('\n');

SoundtrackCue _cueFor(
  String text,
  String trackId, {
  double volume = 0.5,
}) {
  final passages = buildSoundtrackPassages(text);
  return SoundtrackCue(
    startPassage: 1,
    endPassage: 1,
    trackId: trackId,
    volume: volume,
    reason: 'Test.',
    startOffset: passages.first.startOffset,
    endOffset: passages.first.endOffset,
  );
}

BookRecord _book() => BookRecord(
  id: 'book-1',
  title: 'A Test Book',
  authors: const ['Jane Doe'],
  format: BookFormat.epub,
  fileRelativePath: 'library/book-1.epub',
  originalFileName: 'book.epub',
  fileSizeBytes: 100,
  sha256: 'book-sha',
  addedAt: DateTime(2027, 1, 1),
);

void main() {
  test('Jev requests include only the supplied plannable catalog', () {
    final custom = _customTrack();
    final catalogTrack = _catalogTrack('catalog-one');
    final request = buildJevSystemOneRequest(
      model: 'jev-1.13-free',
      bookTitle: 'Book',
      chapterNumber: 1,
      chapterTitle: 'Chapter',
      passages: buildSoundtrackPassages(_chapter('Alpha')),
      scenes: buildSoundtrackScenes(
        buildSoundtrackPassages(_chapter('Alpha')),
      ),
      catalog: [custom, catalogTrack],
    );
    final state = request['state'] as Map<String, Object?>;
    final stateCatalog = state['track_catalog'] as List<dynamic>;
    expect(stateCatalog.map((entry) => (entry as Map)['id']), [
      'custom-test',
      'catalog-one',
    ]);
    expect((stateCatalog[0] as Map)['length_seconds'], isNull);
    expect((stateCatalog[1] as Map)['length_seconds'], 95);
    final questions = request['questions'] as Map<String, Object?>;
    final firstQuestion = questions['scene_1'] as Map<String, Object?>;
    final instructions = firstQuestion['instructions'] as String;
    expect(instructions, contains('length_seconds'));
    expect(instructions, contains('seconds of reading'));
    final criteria = firstQuestion['criteria'] as Map<String, String>;
    expect(criteria.keys, containsAll(['custom-test', 'catalog-one', 'none']));
    expect(criteria.keys, isNot(contains('danse-macabre')));
    expect(criteria['custom-test'], contains('My Custom Track'));
    expect(criteria['custom-test'], contains('Length unknown.'));
    expect(criteria['catalog-one'], contains('Length 95s loop.'));
    expect(
      (state['note'] as String).toLowerCase(),
      contains('metadata only'),
    );
    expect(state['note'], contains('length_seconds'));
    expect(jsonEncode(request), isNot(contains('/tmp/custom-test.mp3')));
  });

  test('OpenAI requests include only the supplied plannable catalog', () {
    final custom = _customTrack();
    final catalogTrack = _catalogTrack('catalog-one');
    final settings = const SoundtrackSettings(
      provider: SoundtrackDecisionProvider.openAiCompatible,
      apiKey: 'sk-test',
    );
    final request = buildOpenAiSoundtrackRequest(
      settings: settings,
      bookTitle: 'Book',
      chapterNumber: 1,
      chapterTitle: 'Chapter',
      passages: buildSoundtrackPassages(_chapter('Alpha')),
      catalog: [custom, catalogTrack],
    );
    final messages = request['messages'] as List<dynamic>;
    final system = (messages.first as Map)['content'] as String;
    final user = (messages.last as Map)['content'] as String;
    expect(system, contains('User tracks are represented by metadata only'));
    expect(system, contains('Match the loop length to the cue duration'));
    expect(user, contains('id: custom-test'));
    expect(user, contains('id: catalog-one'));
    expect(user, isNot(contains('id: danse-macabre')));
    expect(user, contains('My Custom Track'));
    expect(user, contains('length: unknown'));
    expect(user, contains('length: 95-second loop'));
    expect(user, contains('A local test track.'));
    expect(user, isNot(contains('/tmp/custom-test.mp3')));
  });

  test('cue parsers accept only tracks present in the supplied catalog', () {
    final passages = buildSoundtrackPassages(_chapter('Alpha'));
    final custom = _customTrack();
    final content = jsonEncode({
      'cues': [
        {
          'start': 1,
          'end': 1,
          'track': custom.id,
          'volume': 0.5,
          'reason': 'Custom fit.',
        },
        {
          'start': 1,
          'end': 1,
          'track': 'danse-macabre',
          'volume': 0.5,
          'reason': 'Excluded.',
        },
      ],
    });
    final cues = parseSoundtrackCues(
      content,
      passages: passages,
      chapterLength: _chapter('Alpha').length,
      catalog: [custom],
    );
    expect(cues.map((cue) => cue.trackId), [custom.id]);

    final scenes = buildSoundtrackScenes(passages);
    final jev = parseJevCues(
      {
        'answers': {
          'scene_1': {'choice': custom.id, 'confidence': 0.9},
        },
      },
      passages: passages,
      scenes: scenes,
      chapterLength: _chapter('Alpha').length,
      catalog: [custom],
    );
    expect(jev.map((cue) => cue.trackId), [custom.id]);
  });

  test(
    'controller sends only installed/enabled plannable tracks and plays local files',
    () async {
      final root = await Directory.systemTemp.createTemp('ascbook_ctrl_lib');
      addTearDown(() => root.delete(recursive: true));
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final repository = LibraryRepository(db);
      final catalogTrack = _catalogTrack('catalog-one');
      final library = SoundtrackLibrary(
        store: repository,
        rootDirectory: root,
        catalog: SoundtrackCatalog(
          version: 1,
          releaseTag: 'test',
          tracks: [catalogTrack],
        ),
      );
      addTearDown(library.dispose);
      // Install catalog-one and create a valid custom track.
      final catalogFile = File(
        '${root.path}/.ascbook/soundtracks/catalog/catalog-one.mp3',
      );
      await catalogFile.parent.create(recursive: true);
      await catalogFile.writeAsBytes(List.filled(10, 1));
      repository.saveSoundtrackDownload(
        DownloadedSoundtrackRecord(
          trackId: catalogTrack.id,
          fileRelativePath: '.ascbook/soundtracks/catalog/catalog-one.mp3',
          sha256: catalogTrack.sha256,
          sizeBytes: 10,
          includeInPlans: true,
          installedAt: 1,
        ),
      );
      final source = File('${root.path}/source.mp3');
      await source.writeAsBytes([3, 3, 3]);
      final imported = await library.importCustomFiles([source.path]);
      final custom = imported.imported.single;
      await library.updateCustomTrack(
        id: custom.id,
        title: 'My Custom Track',
        moodGroup: 'eerie',
        traits: ['eerie'],
        includeInPlans: true,
      );
      // Rebuild library so the catalog record and custom track are loaded.
      final loaded = SoundtrackLibrary(
        store: repository,
        rootDirectory: root,
        catalog: SoundtrackCatalog(
          version: 1,
          releaseTag: 'test',
          tracks: [catalogTrack],
        ),
      );
      addTearDown(loaded.dispose);

      final text = _chapter('Alpha');
      final planner = _CapturePlanner(
        (catalog, chapter) => [
          if (catalog.any((track) => track.id == custom.id))
            _cueFor(text, custom.id, volume: 0.4),
        ],
      );
      final audio = _FakeAudio();
      final settings = AppSettingsController()..setSoundtrackEnabled(true);
      final controller = SoundtrackController(
        settings: settings,
        bookTitle: 'Book',
        chapterCount: 1,
        loadChapter: (spine) async => SoundtrackChapterContent(
          spineIndex: spine,
          title: 'Chapter 1',
          text: text,
        ),
        resolveCueRange: (spine, startOffset, endOffset) async =>
            SoundtrackCueRange(
              start: DocumentPosition(spine, startOffset, 0),
              end: DocumentPosition(spine, endOffset, 0),
            ),
        planner: planner,
        audioFactory: () => audio,
        library: loaded,
      );
      addTearDown(controller.dispose);

      controller.setReadingPosition(0, DocumentPosition(0, 0, 0));
      await pumpEventQueue();
      expect(planner.catalogIds, isNotEmpty);
      expect(planner.catalogIds.first, contains(custom.id));
      expect(planner.catalogIds.first, contains(catalogTrack.id));
      expect(planner.catalogIds.first, isNot(contains('danse-macabre')));
      expect(planner.catalogIds.first, isNot(contains('canon-in-d-unknown')));
      expect(controller.playingCue?.cue.trackId, custom.id);
      expect(audio.playedFiles, [custom.localPath]);

      // Disabling the downloaded track removes it from the next planner catalog
      // and lowers the full-book estimate.
      final beforeTokens =
          (await controller.estimateFullIndex(force: true)).estimatedInputTokens;
      loaded.setCatalogTrackEnabled(catalogTrack.id, false);
      await pumpEventQueue();
      final afterTokens =
          (await controller.estimateFullIndex(force: true)).estimatedInputTokens;
      expect(afterTokens, lessThan(beforeTokens));
      controller.refreshPlans();
      await pumpEventQueue();
      expect(planner.catalogIds.last, isNot(contains(catalogTrack.id)));
    },
  );

  test(
    'removing a custom track invalidates its plan and the controller re-plans',
    () async {
      final root = await Directory.systemTemp.createTemp('ascbook_ctrl_remove');
      addTearDown(() => root.delete(recursive: true));
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final repository = LibraryRepository(db);
      repository.insertBook(_book());
      final library = SoundtrackLibrary(
        store: repository,
        rootDirectory: root,
        catalog: const SoundtrackCatalog.empty(),
      );
      addTearDown(library.dispose);
      final source = File('${root.path}/custom.mp3');
      await source.writeAsBytes([6, 6, 6]);
      final imported = await library.importCustomFiles([source.path]);
      final custom = imported.imported.single;
      await library.updateCustomTrack(
        id: custom.id,
        title: 'Custom',
        moodGroup: 'eerie',
        traits: ['eerie'],
        includeInPlans: true,
      );
      final text = _chapter('Beta');
      final planner = _CapturePlanner(
        (catalog, chapter) => [
          if (catalog.any((track) => track.id == custom.id))
            _cueFor(text, custom.id),
        ],
      );
      final settings = AppSettingsController()..setSoundtrackEnabled(true);
      final controller = SoundtrackController(
        settings: settings,
        bookTitle: 'Book',
        chapterCount: 1,
        loadChapter: (spine) async => SoundtrackChapterContent(
          spineIndex: spine,
          title: 'Chapter 1',
          text: text,
        ),
        resolveCueRange: (spine, startOffset, endOffset) async =>
            SoundtrackCueRange(
              start: DocumentPosition(spine, startOffset, 0),
              end: DocumentPosition(spine, endOffset, 0),
            ),
        planner: planner,
        audioFactory: _FakeAudio.new,
        planStore: repository,
        bookId: 'book-1',
        library: library,
      );
      addTearDown(controller.dispose);

      controller.setReadingPosition(0, DocumentPosition(0, 0, 0));
      await pumpEventQueue();
      expect(planner.chapters, [1]);
      expect(
        repository.loadSoundtrackPlans('book-1')[0]!.plan.cues.single.trackId,
        custom.id,
      );

      await library.removeCustomTrack(custom.id);
      await pumpEventQueue();
      expect(planner.chapters, [1]);
      expect(planner.catalogIds.single, contains(custom.id));
      expect(repository.loadSoundtrackPlans('book-1')[0]!.plan.cues, isEmpty);
      expect(controller.stateFor(0).phase, SoundtrackPlanPhase.empty);
    },
  );

  test(
    'controller stays silent without calling the planner when no tracks are plannable',
    () async {
      final text = _chapter('Silent');
      final planner = _CapturePlanner(
        (catalog, chapter) => [_cueFor(text, 'custom-test')],
      );
      final audio = _FakeAudio();
      final library = SoundtrackLibrary.bundledOnly();
      addTearDown(library.dispose);
      final controller = SoundtrackController(
        settings: AppSettingsController()..setSoundtrackEnabled(true),
        bookTitle: 'Book',
        chapterCount: 1,
        loadChapter: (spine) async => SoundtrackChapterContent(
          spineIndex: spine,
          title: 'Chapter 1',
          text: text,
        ),
        resolveCueRange: (spine, startOffset, endOffset) async =>
            SoundtrackCueRange(
              start: DocumentPosition(spine, startOffset, 0),
              end: DocumentPosition(spine, endOffset, 0),
            ),
        planner: planner,
        audioFactory: () => audio,
        library: library,
      );
      addTearDown(controller.dispose);

      controller.setReadingPosition(0, DocumentPosition(0, 0, 0));
      await pumpEventQueue();
      expect(planner.chapters, isEmpty);
      expect(controller.stateFor(0).phase, SoundtrackPlanPhase.empty);
      expect(controller.stateFor(0).plan?.cues, isEmpty);
      expect(controller.playingCue, isNull);
      expect(audio.playedFiles, isEmpty);
      expect(audio.playedAssets, isEmpty);

      final estimate = await controller.estimateFullIndex();
      expect(estimate.requests, 0);
      expect(estimate.estimatedInputTokens, 0);
    },
  );

  test(
    'full-book cost estimate starts at zero without plannable tracks and grows with the catalog',
    () async {
    final root = await Directory.systemTemp.createTemp('ascbook_estimate');
    addTearDown(() => root.delete(recursive: true));
    final text = _chapter('Gamma');
    Future<int> estimateFor(SoundtrackLibrary library) async {
      final controller = SoundtrackController(
        settings: AppSettingsController()..setSoundtrackEnabled(true),
        bookTitle: 'Book',
        chapterCount: 1,
        loadChapter: (spine) async => SoundtrackChapterContent(
          spineIndex: spine,
          title: 'Chapter 1',
          text: text,
        ),
        resolveCueRange: (spine, startOffset, endOffset) async => null,
        planner: _CapturePlanner((_, _) => const []),
        library: library,
      );
      addTearDown(controller.dispose);
      final estimate = await controller.estimateFullIndex();
      return estimate.estimatedInputTokens;
    }

    final bundledOnly = SoundtrackLibrary.bundledOnly();
    addTearDown(bundledOnly.dispose);
    final baseTokens = await estimateFor(bundledOnly);
    expect(baseTokens, 0);

    final store = InMemorySoundtrackTrackStore();
    final catalogTrack = _catalogTrack('catalog-one');
    final catalogFile = File(
      '${root.path}/.ascbook/soundtracks/catalog/catalog-one.mp3',
    );
    await catalogFile.parent.create(recursive: true);
    await catalogFile.writeAsBytes(List.filled(10, 1));
    store.saveSoundtrackDownload(
      DownloadedSoundtrackRecord(
        trackId: catalogTrack.id,
        fileRelativePath: '.ascbook/soundtracks/catalog/catalog-one.mp3',
        sha256: catalogTrack.sha256,
        sizeBytes: 10,
        includeInPlans: true,
        installedAt: 1,
      ),
    );
    final reloaded = SoundtrackLibrary(
      store: store,
      rootDirectory: root,
      catalog: SoundtrackCatalog(
        version: 1,
        releaseTag: 'test',
        tracks: [catalogTrack],
      ),
    );
    addTearDown(reloaded.dispose);
    final source = File('${root.path}/custom.mp3');
    await source.writeAsBytes([4, 5, 6]);
    final imported = await reloaded.importCustomFiles([source.path]);
    final importedTrack = imported.imported.single;
    await reloaded.updateCustomTrack(
      id: importedTrack.id,
      title: 'Custom',
      moodGroup: 'eerie',
      traits: ['eerie'],
      includeInPlans: true,
    );
    final catalogTokens = await estimateFor(reloaded);
    expect(catalogTokens, greaterThan(baseTokens));
  });
}
