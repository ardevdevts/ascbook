import 'package:ascbook/core/app_colors.dart';
import 'package:ascbook/features/settings/app_settings.dart';
import 'package:ascbook/features/settings/app_theme_settings_screen.dart';
import 'package:ascbook/features/settings/reader_themes_settings_screen.dart';
import 'package:ascbook/l10n/strings.dart';
import 'package:ascbook/main.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart'
    show Brightness, MaterialApp, SegmentedButton, Text, ThemeData, Widget;

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  testWidgets('dark theme uses near-black surfaces', (tester) async {
    final settings = AppSettingsController()..setAppThemeMode('dark');
    await tester.pumpWidget(AscBookApp(settings: settings));
    await tester.pump();

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    final scheme = app.darkTheme!.colorScheme;
    expect(scheme.surface, const Color(0xFF0F0F0F));
    expect(scheme.surfaceContainerLow, const Color(0xFF0D0D0E));
    expect(scheme.surfaceContainer, const Color(0xFF101011));
    expect(scheme.surfaceContainerHigh, const Color(0xFF131315));
    expect(scheme.surfaceContainerHighest, const Color(0xFF17181A));
    expect(scheme.outlineVariant, const Color(0xFF2F2F32));
  });

  testWidgets('fixed monochrome accent and neutral active fills', (
    tester,
  ) async {
    final settings = AppSettingsController();
    await tester.pumpWidget(AscBookApp(settings: settings));
    await tester.pump();

    expect(AppColors.accent, const Color(0xFFFFFFFF));
    expect(AppColors.lightAccent, const Color(0xFF0F0F0F));
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    final light = app.theme!.colorScheme;
    final dark = app.darkTheme!.colorScheme;

    expect(dark.primary, const Color(0xFFFFFFFF));
    expect(dark.onPrimary, AppColors.surface);
    expect(light.primary, const Color(0xFF0F0F0F));
    expect(light.onPrimary, const Color(0xFFFFFFFF));
    expect(_contrast(dark.primary, dark.onPrimary), greaterThanOrEqualTo(4.5));
    expect(
      _contrast(light.primary, light.onPrimary),
      greaterThanOrEqualTo(4.5),
    );

    // Active/selected fills are neutral surfaces instead of the accent, and
    // sit lighter than the surfaces behind them.
    expect(dark.primaryContainer, AppColors.activeDark);
    expect(dark.secondaryContainer, AppColors.activeDark);
    expect(dark.primaryContainer, isNot(dark.primary));
    expect(dark.onPrimaryContainer, dark.onSurface);
    expect(dark.onSecondaryContainer, dark.onSurface);
    expect(
      dark.primaryContainer.computeLuminance(),
      greaterThan(AppColors.surfaceHigh.computeLuminance()),
    );

    expect(light.primaryContainer, AppColors.activeLight);
    expect(light.secondaryContainer, AppColors.activeLight);
    expect(light.primaryContainer, isNot(light.primary));
    expect(light.onPrimaryContainer, light.onSurface);
    expect(light.onSecondaryContainer, light.onSurface);
    expect(
      light.primaryContainer.computeLuminance(),
      greaterThan(light.surfaceContainerHighest.computeLuminance()),
    );
  });

  testWidgets('theme settings only offer light, dark, and system', (
    tester,
  ) async {
    final settings = AppSettingsController();
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(colorScheme: AppColors.accentScheme(Brightness.light)),
        home: AppThemeSettingsScreen(settings: settings),
      ),
    );
    await tester.pump();

    expect(find.byType(SegmentedButton<String>), findsOneWidget);
    expect(find.text(AppStrings.themeLight), findsOneWidget);
    expect(find.text(AppStrings.themeDark), findsOneWidget);
    expect(find.text(AppStrings.themeSystem), findsOneWidget);
    expect(find.text('Accent color'), findsNothing);
    expect(find.textContaining('#'), findsNothing);

    await tester.tap(find.text(AppStrings.themeDark));
    await tester.pump();
    expect(settings.appThemeMode, 'dark');
    expect(settings.readerThemeMode, 'light');
  });

  testWidgets('reader theme settings have an independent light and dark mode', (
    tester,
  ) async {
    final settings = AppSettingsController();
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(colorScheme: AppColors.accentScheme(Brightness.light)),
        home: ReaderThemesSettingsScreen(settings: settings),
      ),
    );
    await tester.pump();

    expect(find.byType(SegmentedButton<String>), findsOneWidget);
    expect(find.text(AppStrings.readerModeLabel), findsOneWidget);
    expect(find.text(AppStrings.themeLight), findsOneWidget);
    expect(find.text(AppStrings.themeDark), findsOneWidget);
    expect(find.text(AppStrings.themeSystem), findsOneWidget);

    await tester.tap(find.text(AppStrings.themeDark));
    await tester.pump();
    expect(settings.readerThemeMode, 'dark');
    expect(settings.isReaderDark, isTrue);
    expect(settings.appThemeMode, 'light');
    expect(settings.isDark, isFalse);
  });

  testWidgets('appearance mode selector fits labels at 384dp', (tester) async {
    tester.view.physicalSize = const Size(384, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final settings = AppSettingsController();
    final screens = <Widget>[
      AppThemeSettingsScreen(settings: settings),
      ReaderThemesSettingsScreen(settings: settings),
    ];
    for (final screen in screens) {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            colorScheme: AppColors.accentScheme(Brightness.light),
          ),
          home: screen,
        ),
      );
      await tester.pump();

      final button = tester.widget<SegmentedButton<String>>(
        find.byType(SegmentedButton<String>),
      );
      expect(button.segments.every((segment) => segment.icon == null), isTrue);
      for (final label in const [
        AppStrings.themeLight,
        AppStrings.themeDark,
        AppStrings.themeSystem,
      ]) {
        final text = tester.widget<Text>(find.text(label));
        expect(text.maxLines, 1);
        expect(tester.getSize(find.text(label)).height, lessThan(30));
      }
    }
  });

  testWidgets('system modes react live to platform brightness changes', (
    tester,
  ) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final settings = AppSettingsController()
      ..setAppThemeMode('light')
      ..setReaderThemeMode('system');
    var notifications = 0;
    settings.addListener(() => notifications++);
    await tester.pumpWidget(AscBookApp(settings: settings));
    await tester.pump();
    expect(settings.isDark, isFalse);
    expect(settings.isReaderDark, isFalse);
    expect(settings.activeReaderColors.background, '#FFFFFF');

    final beforeDark = notifications;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pump();
    expect(notifications, greaterThan(beforeDark));
    expect(settings.isDark, isFalse);
    expect(settings.isReaderDark, isTrue);
    expect(settings.activeReaderColors.background, '#121212');

    settings.setAppThemeMode('system');
    expect(settings.isDark, isTrue);
    expect(settings.isReaderDark, isTrue);

    final beforeLight = notifications;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pump();
    expect(notifications, greaterThan(beforeLight));
    expect(settings.isDark, isFalse);
    expect(settings.isReaderDark, isFalse);
    expect(settings.activeReaderColors.background, '#FFFFFF');
  });
}
