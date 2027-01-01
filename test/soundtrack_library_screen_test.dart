import 'dart:io';

import 'package:ascbook/features/settings/app_settings.dart';
import 'package:ascbook/features/soundtrack/soundtrack_audio.dart';
import 'package:ascbook/features/soundtrack/soundtrack_catalog.dart';
import 'package:ascbook/features/soundtrack/soundtrack_library.dart';
import 'package:ascbook/features/soundtrack/soundtrack_library_screen.dart';
import 'package:ascbook/features/soundtrack/soundtrack_models.dart';
import 'package:ascbook/l10n/strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

const _sha =
    'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

SoundtrackTrack _catalogTrack(
  String id, {
  String title = 'Catalog Track',
  String moodGroup = 'eerie',
  int sizeBytes = 1024,
}) => SoundtrackTrack(
  id: id,
  title: title,
  composer: 'Test Composer',
  year: '1900',
  performer: 'Test Performer',
  mood: soundtrackMoodLabel(moodGroup),
  moodGroup: moodGroup,
  description: 'A catalog test track.',
  traits: const ['eerie', 'slow'],
  instrumentation: 'piano',
  useFor: 'testing',
  avoidFor: 'nothing',
  energy: 3,
  warmth: 2,
  defaultVolume: 0.5,
  cueReason: 'Test cue.',
  sourceName: 'Wikimedia Commons',
  sourceUrl: 'https://commons.wikimedia.org/wiki/File:Test.ogg',
  license: 'CC0 1.0',
  licenseUrl: 'https://creativecommons.org/publicdomain/zero/1.0/',
  attribution: 'Test attribution.',
  source: SoundtrackTrackSource.catalog,
  downloadUrl: 'https://example.com/$id.mp3',
  fileName: '$id.mp3',
  sha256: _sha,
  sizeBytes: sizeBytes,
  loopSeconds: 38,
);

SoundtrackCatalog _catalog(List<SoundtrackTrack> tracks) => SoundtrackCatalog(
  version: 1,
  releaseTag: 'test-v1',
  tracks: tracks,
);

class _FakePreviewAudio implements SoundtrackAudio {
  final List<String> playedAssets = [];
  final List<String> playedFiles = [];
  final List<double> volumes = [];
  int stops = 0;
  bool disposed = false;

  @override
  Future<void> playAsset(
    String assetPath, {
    required double volume,
    Duration fadeIn = Duration.zero,
  }) async {
    playedAssets.add(assetPath);
    volumes.add(volume);
  }

  @override
  Future<void> playFile(
    String filePath, {
    required double volume,
    Duration fadeIn = Duration.zero,
  }) async {
    playedFiles.add(filePath);
    volumes.add(volume);
  }

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> stop({Duration fadeOut = Duration.zero}) async {
    stops++;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

Future<void> _setUpView(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

/// Lets real file I/O progress and pumps the widget tree until [condition].
Future<void> _waitFor(WidgetTester tester, bool Function() condition) async {
  for (var i = 0; i < 300 && !condition(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
  expect(condition(), isTrue);
}

void main() {
  testWidgets('bundled tab previews a bundled track and opens source links', (
    tester,
  ) async {
    await _setUpView(tester);
    final root = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('ascbook_library_screen_bundled'),
    ))!;
    addTearDown(() => root.delete(recursive: true));
    final library = SoundtrackLibrary(
      store: InMemorySoundtrackTrackStore(),
      rootDirectory: root,
      catalog: _catalog(const []),
    );
    addTearDown(library.dispose);
    final settings = AppSettingsController()..setSoundtrackVolume(0.4);
    final audio = _FakePreviewAudio();
    final openedLinks = <Uri>[];

    await tester.pumpWidget(
      MaterialApp(
        home: SoundtrackLibraryScreen(
          library: library,
          settings: settings,
          previewAudioFactory: () => audio,
          openLink: (uri) async {
            openedLinks.add(uri);
            return true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final track = soundtrackTracks.first;
    expect(find.text(track.title), findsOneWidget);
    expect(find.text(AppStrings.soundtrackBundledDescription), findsOneWidget);

    await tester.tap(find.byKey(ValueKey('soundtrack-source-${track.id}')));
    await tester.pump();
    expect(openedLinks, [Uri.parse(track.sourceUrl)]);

    await tester.tap(find.byKey(ValueKey('soundtrack-preview-${track.id}')));
    await tester.pumpAndSettle();
    expect(audio.playedAssets, [track.assetPath]);
    expect(audio.playedFiles, isEmpty);
    expect(audio.volumes.single, closeTo(0.4, 1e-9));

    await tester.tap(find.byKey(ValueKey('soundtrack-preview-${track.id}')));
    await tester.pumpAndSettle();
    expect(audio.stops, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'downloads tab shows installed state, previews, toggles inclusion, and deletes a track',
    (tester) async {
      await _setUpView(tester);
      final root = (await tester.runAsync(
        () => Directory.systemTemp.createTemp(
          'ascbook_library_screen_downloads',
        ),
      ))!;
      addTearDown(() => root.delete(recursive: true));
      final store = InMemorySoundtrackTrackStore();
      final installed = _catalogTrack('catalog-one', title: 'Catalog One');
      final other = _catalogTrack(
        'catalog-two',
        title: 'Catalog Two',
        moodGroup: 'wondrous',
      );
      final installedFile = File(
        p.join(
          root.path,
          '.ascbook/soundtracks/catalog/catalog-one.mp3',
        ),
      )..createSync(recursive: true);
      await tester.runAsync(
        () => installedFile.writeAsBytes(List.filled(1024, 1)),
      );
      store.saveSoundtrackDownload(
        DownloadedSoundtrackRecord(
          trackId: installed.id,
          fileRelativePath: '.ascbook/soundtracks/catalog/catalog-one.mp3',
          sha256: _sha,
          sizeBytes: 1024,
          includeInPlans: true,
          installedAt: 1,
        ),
      );
      final library = SoundtrackLibrary(
        store: store,
        rootDirectory: root,
        catalog: _catalog([installed, other]),
      );
      addTearDown(library.dispose);
      final settings = AppSettingsController();
      final audio = _FakePreviewAudio();
      final openedLinks = <Uri>[];
      var notifications = 0;
      library.addListener(() => notifications++);

      await tester.pumpWidget(
        MaterialApp(
          home: SoundtrackLibraryScreen(
            library: library,
            settings: settings,
            previewAudioFactory: () => audio,
            openLink: (uri) async {
              openedLinks.add(uri);
              return true;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppStrings.soundtrackTabDownloads));
      await tester.pumpAndSettle();

      expect(find.text(installed.title), findsOneWidget);
      expect(find.text(other.title), findsOneWidget);
      expect(find.text(AppStrings.soundtrackInstalled), findsOneWidget);
      expect(
        find.textContaining('stored on this device'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('soundtrack-download-catalog-two')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('soundtrack-delete-catalog-one')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('soundtrack-source-catalog-one')),
      );
      await tester.pump();
      expect(openedLinks, [Uri.parse(installed.sourceUrl)]);

      await tester.tap(
        find.byKey(const ValueKey('soundtrack-preview-catalog-one')),
      );
      await tester.pumpAndSettle();
      expect(audio.playedFiles, [installedFile.path]);
      await tester.tap(
        find.byKey(const ValueKey('soundtrack-preview-catalog-one')),
      );
      await tester.pumpAndSettle();
      expect(audio.stops, 1);

      final includeSwitch = find.descendant(
        of: find.byKey(
          const ValueKey('soundtrack-download-include-catalog-one'),
        ),
        matching: find.byType(Switch),
      );
      expect(tester.widget<Switch>(includeSwitch).value, isTrue);
      await tester.tap(includeSwitch);
      await tester.pumpAndSettle();
      expect(
        library.downloadRecordFor('catalog-one')!.includeInPlans,
        isFalse,
      );
      expect(
        library.plannableTracks.map((track) => track.id),
        isNot(contains('catalog-one')),
      );

      final notificationsBeforeDelete = notifications;
      await tester.tap(
        find.byKey(const ValueKey('soundtrack-delete-catalog-one')),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.soundtrackDeleteDownloadedTitle), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('soundtrack-delete-confirm')),
      );
      await tester.pump();
      await _waitFor(
        tester,
        () =>
            !installedFile.existsSync() &&
            notifications > notificationsBeforeDelete,
      );
      await tester.pumpAndSettle();

      expect(installedFile.existsSync(), isFalse);
      expect(library.downloadRecordFor('catalog-one'), isNull);
      expect(store.invalidatedTrackIds, contains('catalog-one'));
      expect(
        find.byKey(const ValueKey('soundtrack-download-catalog-one')),
        findsOneWidget,
      );
      expect(find.text(AppStrings.soundtrackInstalled), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'My music tab imports, dedupes, edits metadata, toggles inclusion, and removes a track',
    (tester) async {
      await _setUpView(tester);
      final root = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('ascbook_library_screen_custom'),
      ))!;
      addTearDown(() => root.delete(recursive: true));
      final sourceDir = (await tester.runAsync(
        () => Directory.systemTemp.createTemp(
          'ascbook_library_screen_sources',
        ),
      ))!;
      addTearDown(() => sourceDir.delete(recursive: true));
      final song = File(p.join(sourceDir.path, 'My Song.mp3'));
      final copy = File(p.join(sourceDir.path, 'Copy.mp3'));
      await tester.runAsync(() async {
        await song.writeAsBytes([1, 2, 3, 4]);
        await copy.writeAsBytes([1, 2, 3, 4]);
      });
      final store = InMemorySoundtrackTrackStore();
      final library = SoundtrackLibrary(
        store: store,
        rootDirectory: root,
        catalog: _catalog(const []),
      );
      addTearDown(library.dispose);
      final settings = AppSettingsController();
      final audio = _FakePreviewAudio();

      await tester.pumpWidget(
        MaterialApp(
          home: SoundtrackLibraryScreen(
            library: library,
            settings: settings,
            previewAudioFactory: () => audio,
            pickImportFiles: () async => [song.path, copy.path],
            openLink: (_) async => true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppStrings.soundtrackTabMyMusic));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.soundtrackMyMusicNote), findsOneWidget);
      expect(find.text(AppStrings.soundtrackNoCustomTracks), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('soundtrack-import-files')),
      );
      await tester.pump();
      await _waitFor(tester, () => library.customTracks.isNotEmpty);
      await tester.pump(const Duration(milliseconds: 300));

      expect(library.customTracks, hasLength(1));
      final imported = library.customTracks.single;
      expect(imported.title, 'My Song');
      expect(
        find.text(AppStrings.soundtrackImportDone(1, 1, 0)),
        findsOneWidget,
      );
      expect(find.text(AppStrings.soundtrackExcludedFromPlans), findsOneWidget);
      expect(find.text(AppStrings.soundtrackMetadataIncomplete), findsWidgets);

      await tester.tap(find.byKey(ValueKey('soundtrack-edit-${imported.id}')));
      await tester.pumpAndSettle();
      expect(
        find.text(AppStrings.soundtrackMetadataEditorTitle),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const ValueKey('soundtrack-metadata-title')),
        'Edited Song',
      );
      await tester.tap(
        find.byKey(const ValueKey('soundtrack-metadata-mood-group')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eerie · ominous').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('soundtrack-metadata-traits')),
        'eerie, slow',
      );
      await tester.pumpAndSettle();
      final includeInDialog = find.descendant(
        of: find.byKey(const ValueKey('soundtrack-metadata-include')),
        matching: find.byType(Switch),
      );
      expect(tester.widget<Switch>(includeInDialog).value, isFalse);
      await tester.tap(includeInDialog);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('soundtrack-metadata-save')),
      );
      await tester.pumpAndSettle();

      expect(
        find.text(AppStrings.soundtrackMetadataEditorTitle),
        findsNothing,
      );
      expect(find.text('Edited Song'), findsOneWidget);
      final edited = library.customTrackById(imported.id)!;
      expect(edited.title, 'Edited Song');
      expect(edited.moodGroup, 'eerie');
      expect(edited.traits, ['eerie', 'slow']);
      expect(edited.includeInPlans, isTrue);
      expect(library.plannableTracks.map((t) => t.id), contains(imported.id));
      expect(find.text(AppStrings.soundtrackIncludedInPlans), findsOneWidget);

      final cardSwitch = find.descendant(
        of: find.byKey(ValueKey('soundtrack-custom-include-${imported.id}')),
        matching: find.byType(Switch),
      );
      expect(tester.widget<Switch>(cardSwitch).value, isTrue);
      await tester.tap(cardSwitch);
      await tester.pumpAndSettle();
      expect(
        library.customTrackById(imported.id)!.includeInPlans,
        isFalse,
      );
      expect(
        library.plannableTracks.map((t) => t.id),
        isNot(contains(imported.id)),
      );
      expect(find.text(AppStrings.soundtrackExcludedFromPlans), findsOneWidget);

      await tester.tap(
        find.byKey(ValueKey('soundtrack-preview-${imported.id}')),
      );
      await tester.pumpAndSettle();
      expect(audio.playedFiles, [edited.localPath]);
      await tester.tap(
        find.byKey(ValueKey('soundtrack-preview-${imported.id}')),
      );
      await tester.pumpAndSettle();
      expect(audio.stops, 1);

      final audioFile = File(edited.localPath!);
      expect(audioFile.existsSync(), isTrue);
      await tester.tap(
        find.byKey(ValueKey('soundtrack-remove-${imported.id}')),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.soundtrackDeleteCustomTitle), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('soundtrack-remove-custom-confirm')),
      );
      await tester.pump();
      await _waitFor(
        tester,
        () => !audioFile.existsSync() && library.customTracks.isEmpty,
      );
      await tester.pumpAndSettle();

      expect(audioFile.existsSync(), isFalse);
      expect(library.customTracks, isEmpty);
      expect(store.invalidatedTrackIds, contains(imported.id));
      expect(find.text(AppStrings.soundtrackNoCustomTracks), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
