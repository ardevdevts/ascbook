import 'package:ascbook/core/db/app_database.dart';
import 'package:ascbook/features/library/library_repository.dart';
import 'package:ascbook/features/settings/app_settings.dart';
import 'package:ascbook/features/soundtrack/soundtrack_audio.dart';
import 'package:ascbook/features/soundtrack/soundtrack_library.dart';
import 'package:ascbook/features/soundtrack/soundtrack_models.dart';
import 'package:ascbook/features/soundtrack/soundtrack_settings_screen.dart';
import 'package:ascbook/l10n/strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakePreviewAudio implements SoundtrackAudio {
  final List<String> played = [];
  final List<double> volumes = [];
  int stops = 0;
  bool disposed = false;

  @override
  Future<void> playAsset(
    String assetPath, {
    required double volume,
    Duration fadeIn = Duration.zero,
    Duration crossfade = Duration.zero,
  }) async {
    played.add(assetPath);
    volumes.add(volume);
  }

  @override
  Future<void> playFile(
    String filePath, {
    required double volume,
    Duration fadeIn = Duration.zero,
    Duration crossfade = Duration.zero,
  }) async {
    played.add(filePath);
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

void main() {
  test(
    'soundtrack settings persist locally and keep the key out of backups',
    () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final repo = LibraryRepository(db);
      final settings = AppSettingsController();
      await settings.load(repo);
      expect(settings.soundtrack.enabled, isFalse);
      expect(settings.soundtrack.backgroundMusic, isFalse);
      expect(settings.soundtrack.provider, SoundtrackDecisionProvider.jev);
      expect(settings.soundtrack.endpoint, soundtrackJevEndpoint);
      expect(settings.soundtrack.apiKey, isEmpty);

      settings
        ..setSoundtrackProvider(SoundtrackDecisionProvider.openAiCompatible)
        ..setSoundtrackEndpoint(' http://localhost:11434/v1/ ')
        ..setSoundtrackModel(' local-model ')
        ..setSoundtrackApiKey(' sk-local-secret ')
        ..setSoundtrackVolume(0.35)
        ..setSoundtrackBackgroundMusic(true)
        ..setSoundtrackEnabled(true);
      expect(settings.soundtrack.endpoint, 'http://localhost:11434/v1/');
      expect(settings.soundtrack.apiKey, 'sk-local-secret');
      expect(settings.soundtrack.isActive, isTrue);

      final reloaded = AppSettingsController();
      await reloaded.load(repo);
      expect(
        reloaded.soundtrack.provider,
        SoundtrackDecisionProvider.openAiCompatible,
      );
      expect(reloaded.soundtrack.enabled, isTrue);
      expect(reloaded.soundtrack.backgroundMusic, isTrue);
      expect(reloaded.soundtrack.endpoint, 'http://localhost:11434/v1/');
      expect(reloaded.soundtrack.model, 'local-model');
      expect(reloaded.soundtrack.apiKey, 'sk-local-secret');
      expect(reloaded.soundtrack.volume, closeTo(0.35, 1e-9));

      final snapshot = reloaded.backupSnapshot();
      final backupSoundtrack = snapshot['soundtrack'] as Map<String, Object?>;
      expect(backupSoundtrack.containsKey('apiKey'), isFalse);
      expect(backupSoundtrack['provider'], 'openAiCompatible');
      expect(backupSoundtrack['enabled'], isTrue);
      expect(backupSoundtrack['backgroundMusic'], isTrue);
      expect(backupSoundtrack['model'], 'local-model');

      final restored = AppSettingsController()
        ..setSoundtrackApiKey('sk-this-device');
      restored.applyBackupSnapshot({
        ...snapshot,
        'soundtrack': {
          ...backupSoundtrack,
          'endpoint': 'https://api.example.com/v1',
          'model': 'restored-model',
          'volume': 0.8,
          'apiKey': 'sk-from-backup-is-ignored',
        },
      });
      expect(
        restored.soundtrack.provider,
        SoundtrackDecisionProvider.openAiCompatible,
      );
      expect(restored.soundtrack.enabled, isTrue);
      expect(restored.soundtrack.backgroundMusic, isTrue);
      expect(restored.soundtrack.endpoint, 'https://api.example.com/v1');
      expect(restored.soundtrack.model, 'restored-model');
      expect(restored.soundtrack.volume, closeTo(0.8, 1e-9));
      expect(restored.soundtrack.apiKey, 'sk-this-device');

      settings.setSoundtrackProvider(SoundtrackDecisionProvider.jev);
      expect(settings.soundtrack.endpoint, soundtrackJevEndpoint);
      expect(settings.soundtrack.model, soundtrackJevModel);

      settings.setSoundtrackVolume(5);
      expect(settings.soundtrack.volume, 1.0);
      settings.setSoundtrackVolume(-1);
      expect(settings.soundtrack.volume, 0.1);

      settings.resetForNewLibrary(repo);
      expect(settings.soundtrack.enabled, isFalse);
      expect(settings.soundtrack.backgroundMusic, isFalse);
      expect(settings.soundtrack.provider, SoundtrackDecisionProvider.jev);
      expect(settings.soundtrack.apiKey, isEmpty);
      expect(settings.soundtrack.endpoint, soundtrackJevEndpoint);
    },
  );

  testWidgets(
    'settings screen edits connection fields and hides bundled tracks',
    (tester) async {
      tester.view.physicalSize = const Size(900, 3200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final settings = AppSettingsController();
      final audio = _FakePreviewAudio();
      await tester.pumpWidget(
        MaterialApp(
          home: SoundtrackSettingsScreen(
            settings: settings,
            previewAudioFactory: () => audio,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.soundtrackSection), findsWidgets);
      expect(find.text(AppStrings.soundtrackProviderSection), findsOneWidget);
      expect(find.text(AppStrings.soundtrackBackgroundLabel), findsOneWidget);
      expect(
        find.text(AppStrings.soundtrackBackgroundDescription),
        findsOneWidget,
      );
      expect(
        find.text(AppStrings.soundtrackJevConnectionDescription),
        findsOneWidget,
      );
      expect(find.text(AppStrings.soundtrackBundledSection), findsNothing);
      expect(find.text('Danse Macabre, Op. 40'), findsNothing);

      TextField endpointField() => tester.widget<TextField>(
        find.byKey(const ValueKey('soundtrack-endpoint')),
      );
      TextField modelField() => tester.widget<TextField>(
        find.byKey(const ValueKey('soundtrack-model')),
      );
      expect(endpointField().controller!.text, soundtrackJevEndpoint);
      expect(modelField().controller!.text, soundtrackJevModel);

      // The default Jev test option needs no API key at all.
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('soundtrack-enable')),
          matching: find.byType(Switch),
        ),
      );
      await tester.pumpAndSettle();
      expect(settings.soundtrack.enabled, isTrue);
      expect(settings.soundtrack.provider, SoundtrackDecisionProvider.jev);
      expect(settings.soundtrack.isActive, isTrue);
      expect(find.text(AppStrings.soundtrackNeedsConnection), findsNothing);

      // Continuous background music is opt-in and independent of the master
      // switch, though it only plays while the soundtrack is active.
      expect(settings.soundtrack.backgroundMusic, isFalse);
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('soundtrack-background')),
          matching: find.byType(Switch),
        ),
      );
      await tester.pumpAndSettle();
      expect(settings.soundtrack.backgroundMusic, isTrue);
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('soundtrack-background')),
          matching: find.byType(Switch),
        ),
      );
      await tester.pumpAndSettle();
      expect(settings.soundtrack.backgroundMusic, isFalse);
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('soundtrack-background')),
          matching: find.byType(Switch),
        ),
      );
      await tester.pumpAndSettle();
      expect(settings.soundtrack.backgroundMusic, isTrue);

      // Switching to the OpenAI-compatible provider resets its defaults and
      // asks for a key before it counts as connected.
      await tester.tap(find.text(AppStrings.soundtrackProviderOpenAi));
      await tester.pumpAndSettle();
      expect(
        settings.soundtrack.provider,
        SoundtrackDecisionProvider.openAiCompatible,
      );
      expect(settings.soundtrack.endpoint, soundtrackOpenAiEndpoint);
      expect(settings.soundtrack.model, soundtrackOpenAiModel);
      expect(endpointField().controller!.text, soundtrackOpenAiEndpoint);
      expect(modelField().controller!.text, soundtrackOpenAiModel);
      expect(find.text(AppStrings.soundtrackNeedsConnection), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('soundtrack-endpoint')),
        'http://localhost:11434/v1',
      );
      await tester.enterText(
        find.byKey(const ValueKey('soundtrack-model')),
        'local-model',
      );
      await tester.enterText(
        find.byKey(const ValueKey('soundtrack-api-key')),
        'sk-test',
      );
      await tester.pumpAndSettle();
      expect(settings.soundtrack.endpoint, 'http://localhost:11434/v1');
      expect(settings.soundtrack.model, 'local-model');
      expect(settings.soundtrack.apiKey, 'sk-test');
      expect(settings.soundtrack.isActive, isTrue);
      expect(find.text(AppStrings.soundtrackNeedsConnection), findsNothing);

      TextField apiKeyField() => tester.widget<TextField>(
        find.byKey(const ValueKey('soundtrack-api-key')),
      );
      expect(apiKeyField().obscureText, isTrue);
      await tester.tap(find.byKey(const ValueKey('soundtrack-reveal-key')));
      await tester.pumpAndSettle();
      expect(apiKeyField().obscureText, isFalse);

      expect(audio.played, isEmpty);
    },
  );

  testWidgets('settings screen previews bundled tracks when supplied', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final track = SoundtrackTrack(
      id: 'preview-track',
      title: 'Preview Track',
      composer: 'Test Composer',
      year: '2020',
      performer: 'Test Performer',
      mood: 'Eerie · ominous',
      moodGroup: 'eerie',
      description: 'A bundled preview test track.',
      traits: const ['eerie', 'slow'],
      instrumentation: 'solo piano',
      useFor: 'testing',
      avoidFor: 'nothing',
      energy: 2,
      warmth: 2,
      defaultVolume: 0.5,
      cueReason: 'A preview.',
      sourceName: 'Wikimedia Commons',
      sourceUrl: 'https://commons.wikimedia.org/wiki/File:Test.ogg',
      license: 'CC BY 3.0',
      assetPath: 'audio/preview.mp3',
    );
    final library = SoundtrackLibrary.bundledOnly(bundledTracks: [track]);
    addTearDown(library.dispose);
    final settings = AppSettingsController();
    final audio = _FakePreviewAudio();
    await tester.pumpWidget(
      MaterialApp(
        home: SoundtrackSettingsScreen(
          settings: settings,
          library: library,
          previewAudioFactory: () => audio,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.soundtrackBundledSection), findsOneWidget);
    expect(find.text(track.title), findsOneWidget);

    await tester.tap(
      find.byKey(ValueKey('soundtrack-preview-${track.id}')),
    );
    await tester.pump();
    expect(audio.played, [track.assetPath]);
    expect(audio.volumes.single, closeTo(0.55, 1e-9));

    await tester.tap(
      find.byKey(ValueKey('soundtrack-preview-${track.id}')),
    );
    await tester.pump();
    expect(audio.stops, greaterThanOrEqualTo(1));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(audio.disposed, isTrue);
  });
}
