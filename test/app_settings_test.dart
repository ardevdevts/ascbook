import 'dart:ui';

import 'package:ascbook/core/db/app_database.dart';
import 'package:ascbook/features/library/library_repository.dart';
import 'package:ascbook/features/settings/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'app theme and reader themes persist with light and dark variants',
    () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final repo = LibraryRepository(db);
      final settings = AppSettingsController();
      await settings.load(repo);
      expect(settings.isDark, isFalse);
      expect(settings.activeReaderColors.background, '#FFFFFF');

      settings.setAppThemeMode('dark');
      expect(settings.isDark, isTrue);
      expect(settings.activeReaderColors.background, '#121212');

      const preset = ReaderThemePreset(
        id: 'custom',
        name: 'Mine',
        light: ReaderColors(background: '#EEEEEE', foreground: '#111111'),
        dark: ReaderColors(background: '#222222', foreground: '#DDDDDD'),
      );
      settings.saveReaderTheme(preset, select: true);
      expect(settings.selectedReaderThemeId, 'custom');
      expect(settings.activeReaderColors.background, '#222222');
      settings.setAppThemeMode('light');
      expect(settings.activeReaderColors.background, '#EEEEEE');

      // Reload from the same database.
      final reloaded = AppSettingsController();
      await reloaded.load(repo);
      expect(reloaded.isDark, isFalse);
      expect(reloaded.selectedReaderThemeId, 'custom');
      expect(reloaded.readerThemes.any((t) => t.name == 'Mine'), isTrue);
      expect(
        reloaded.readerThemes
            .firstWhere((t) => t.id == 'custom')
            .dark
            .foreground,
        '#DDDDDD',
      );

      reloaded.deleteReaderTheme('custom');
      expect(reloaded.readerThemes.any((t) => t.id == 'custom'), isFalse);
      expect(reloaded.readerThemes, isNotEmpty);
    },
  );

  test('reader typography settings persist and reset', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final repo = LibraryRepository(db);
    final settings = AppSettingsController();
    await settings.load(repo);
    expect(settings.typography.fontSize, readerFontSizeDefault);

    settings.updateTypography(
      const ReaderTypography(
        fontFamily: 'Georgia',
        preserveHeadingFonts: true,
        fontSize: 21,
        lineHeight: 1.5,
        paragraphSpacing: 0.5,
        textIndent: 1.0,
        textAlign: 'justify',
        hyphenation: true,
        wordSpacing: 0.1,
        letterSpacing: 0.04,
        fontWeight: 700,
      ),
    );

    final reloaded = AppSettingsController();
    await reloaded.load(repo);
    final t = reloaded.typography;
    expect(t.fontFamily, 'Georgia');
    expect(t.preserveHeadingFonts, isTrue);
    expect(t.fontSize, 21);
    expect(t.lineHeight, 1.5);
    expect(t.paragraphSpacing, 0.5);
    expect(t.textIndent, 1.0);
    expect(t.textAlign, 'justify');
    expect(t.hyphenation, isTrue);
    expect(t.wordSpacing, 0.1);
    expect(t.letterSpacing, 0.04);
    expect(t.fontWeight, 700);

    reloaded.resetTypography();
    expect(reloaded.typography.fontFamily, isNull);
    expect(reloaded.typography.fontWeight, isNull);
    expect(reloaded.typography.fontSize, readerFontSizeDefault);
  });

  test('legacy percentage text size migrates to pixels', () {
    final migrated = ReaderTypography.fromJson({'fontScale': 1.4});
    expect(migrated.fontSize, closeTo(readerFontSizeDefault * 1.4, 1e-9));
    expect(migrated.toJson()['fontSize'], closeTo(23.8, 1e-9));
    expect(migrated.toJson().containsKey('fontScale'), isFalse);
  });

  test('dynamic reader theme follows the app light and dark modes', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final repo = LibraryRepository(db);
    final settings = AppSettingsController();
    await settings.load(repo);
    expect(
      settings.readerThemes.any(
        (theme) => theme.id == AppSettingsController.dynamicThemeId,
      ),
      isTrue,
    );

    const lightColors = ReaderColors(
      background: '#EEF2FF',
      foreground: '#101828',
    );
    const darkColors = ReaderColors(
      background: '#1A1B22',
      foreground: '#E4E6F0',
    );
    settings.setDynamicReaderColors(light: lightColors, dark: darkColors);
    settings.selectReaderTheme(AppSettingsController.dynamicThemeId);
    expect(settings.selectedReaderThemeId, 'dynamic');
    expect(settings.activeReaderColors.background, '#EEF2FF');
    settings.setAppThemeMode('dark');
    expect(settings.activeReaderColors.background, '#1A1B22');

    // The dynamic choice persists; the theme itself cannot be deleted.
    final reloaded = AppSettingsController();
    await reloaded.load(repo);
    expect(reloaded.selectedReaderThemeId, 'dynamic');
    reloaded.deleteReaderTheme(AppSettingsController.dynamicThemeId);
    expect(reloaded.selectedReaderThemeId, 'dynamic');
  });

  test('reading preferences and system theme persist', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final repo = LibraryRepository(db);
    final settings = AppSettingsController();
    await settings.load(repo);

    settings.setAppThemeMode('system');
    settings.setKeepAwake(false);
    settings.setReaderDim(0.45);
    settings.setAutoHideSeconds(0);
    settings.setReadingOrientation('landscape');

    final reloaded = AppSettingsController();
    await reloaded.load(repo);
    expect(reloaded.appThemeMode, 'system');
    expect(reloaded.readingPrefs.keepAwake, isFalse);
    expect(reloaded.readingPrefs.dimLevel, closeTo(0.45, 0.001));
    expect(reloaded.readingPrefs.autoHideSeconds, 0);
    expect(reloaded.readingPrefs.orientation, 'landscape');
  });

  test(
    'reading goal persists and keeps the previous goal for past days',
    () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final repo = LibraryRepository(db);
      final settings = AppSettingsController();
      await settings.load(repo);
      expect(settings.dailyGoalMinutes, 20);

      settings.setDailyGoalMinutes(45);
      expect(settings.dailyGoalMinutes, 45);
      final today = DateTime.now();
      expect(settings.goalMinutesForDay(today), 45);
      expect(
        settings.goalMinutesForDay(today.subtract(const Duration(days: 2))),
        20,
      );

      final reloaded = AppSettingsController();
      await reloaded.load(repo);
      expect(reloaded.dailyGoalMinutes, 45);
      expect(reloaded.goalMinutesForDay(today), 45);
      expect(
        reloaded.goalMinutesForDay(today.subtract(const Duration(days: 2))),
        20,
      );
    },
  );

  test(
    'speech settings persist, clamp, reset, and round trip backup',
    () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final repo = LibraryRepository(db);
      final settings = AppSettingsController();
      await settings.load(repo);
      expect(settings.tts.rate, 1);
      expect(settings.tts.skipNotes, isTrue);
      expect(settings.tts.readImageAlt, isFalse);

      settings.setTtsSettings(
        const TtsSettings(
          voiceId: 'voice-1',
          voiceName: 'Voice One',
          voiceLocale: 'en-US',
          rate: 1.5,
          pitch: 0.8,
          volume: 0.6,
          highlightSentence: false,
          followSpeech: false,
          skipNotes: false,
          skipRuby: false,
          readImageAlt: true,
        ),
      );
      expect(settings.tts.voiceId, 'voice-1');

      final reloaded = AppSettingsController();
      await reloaded.load(repo);
      expect(reloaded.tts.voiceId, 'voice-1');
      expect(reloaded.tts.voiceName, 'Voice One');
      expect(reloaded.tts.voiceLocale, 'en-US');
      expect(reloaded.tts.rate, 1.5);
      expect(reloaded.tts.pitch, 0.8);
      expect(reloaded.tts.volume, 0.6);
      expect(reloaded.tts.highlightSentence, isFalse);
      expect(reloaded.tts.followSpeech, isFalse);
      expect(reloaded.tts.skipNotes, isFalse);
      expect(reloaded.tts.skipRuby, isFalse);
      expect(reloaded.tts.readImageAlt, isTrue);

      // Backup round trip carries the speech settings.
      final snapshot = reloaded.backupSnapshot();
      expect(snapshot['tts'], isA<Map<String, Object?>>());
      final restored = AppSettingsController();
      await restored.load(repo);
      restored.resetTts();
      expect(restored.tts.rate, 1);
      restored.applyBackupSnapshot(snapshot);
      expect(restored.tts.voiceId, 'voice-1');
      expect(restored.tts.rate, 1.5);
      expect(restored.tts.skipRuby, isFalse);

      // Out-of-range and unknown fields fall back to defaults or clamp.
      final parsed = TtsSettings.fromJson({
        'voiceId': 42,
        'rate': 99,
        'pitch': -3,
        'volume': 5,
        'skipNotes': 'yes',
      });
      expect(parsed.voiceId, isNull);
      expect(parsed.rate, 2.5);
      expect(parsed.pitch, 0.5);
      expect(parsed.volume, 1.0);
      expect(parsed.skipNotes, isTrue);
      expect(parsed.readImageAlt, isFalse);

      reloaded.resetTts();
      expect(reloaded.tts.rate, 1);
      expect(reloaded.tts.voiceId, isNull);
    },
  );

  test(
    'neutral accent color persists, validates, resets, and round trips backup',
    () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final repo = LibraryRepository(db);
      final settings = AppSettingsController();
      await settings.load(repo);
      expect(settings.appAccentHex, AppSettingsController.defaultAccentHex);
      expect(settings.appAccentColor, AppSettingsController.defaultAccentColor);

      settings.setAppAccentColor('not-a-color');
      expect(settings.appAccentHex, AppSettingsController.defaultAccentHex);

      settings.setAppAccentColor('#2e7d32');
      expect(settings.appAccentHex, '#2E7D32');
      expect(settings.appAccentColor, const Color(0xFF2E7D32));

      final reloaded = AppSettingsController();
      await reloaded.load(repo);
      expect(reloaded.appAccentHex, '#2E7D32');

      final snapshot = reloaded.backupSnapshot();
      expect(snapshot['appAccentColor'], '#2E7D32');
      final restored = AppSettingsController();
      await restored.load(repo);
      restored.resetAppAccentColor();
      expect(restored.appAccentHex, AppSettingsController.defaultAccentHex);
      restored.applyBackupSnapshot(snapshot);
      expect(restored.appAccentHex, '#2E7D32');

      reloaded.resetForNewLibrary(repo);
      expect(reloaded.appAccentHex, AppSettingsController.defaultAccentHex);
    },
  );

  test(
    'dynamic palette tonal variant persists and round trips backup',
    () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final repo = LibraryRepository(db);
      final settings = AppSettingsController();
      await settings.load(repo);
      expect(settings.appDynamicVariant, AppDynamicColorVariant.tonalSpot);

      settings.setAppColorScheme('dynamic');
      settings.setAppDynamicVariant(AppDynamicColorVariant.vibrant);

      final reloaded = AppSettingsController();
      await reloaded.load(repo);
      expect(reloaded.usesDynamicColors, isTrue);
      expect(reloaded.appDynamicVariant, AppDynamicColorVariant.vibrant);

      final snapshot = reloaded.backupSnapshot();
      expect(snapshot['appDynamicVariant'], 'vibrant');
      final restored = AppSettingsController();
      await restored.load(repo);
      restored.resetForNewLibrary(repo);
      expect(restored.appDynamicVariant, AppDynamicColorVariant.tonalSpot);
      restored.applyBackupSnapshot(snapshot);
      expect(restored.appDynamicVariant, AppDynamicColorVariant.vibrant);

      restored.applyBackupSnapshot({'appDynamicVariant': 'unknown'});
      expect(restored.appDynamicVariant, AppDynamicColorVariant.vibrant);
    },
  );

  test('contrast ratio warns on unreadable color pairs', () {
    const good = ReaderColors(background: '#FFFFFF', foreground: '#000000');
    const bad = ReaderColors(background: '#FFFFFF', foreground: '#EEEEEE');
    expect(good.contrastRatio, closeTo(21, 0.1));
    expect(bad.contrastRatio, lessThan(4.5));
  });
}
