import 'package:ascbook/features/settings/app_settings.dart';
import 'package:ascbook/main.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart'
    show Brightness, ColorScheme, MaterialApp;

void main() {
  testWidgets('neutral dark theme uses near-black surfaces', (tester) async {
    final settings = AppSettingsController()..setAppThemeMode('dark');
    await tester.pumpWidget(AscBookApp(settings: settings));
    await tester.pump();

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    final scheme = app.darkTheme!.colorScheme;
    expect(scheme.surface, const Color(0xFF121213));
    expect(scheme.surfaceContainerLow, const Color(0xFF151516));
    expect(scheme.surfaceContainer, const Color(0xFF181819));
    expect(scheme.surfaceContainerHigh, const Color(0xFF1A1A1B));
    expect(scheme.surfaceContainerHighest, const Color(0xFF1F1F21));
    expect(scheme.outlineVariant, const Color(0xFF2F2F32));
  });

  testWidgets('neutral dark tonal roles follow the accent color', (
    tester,
  ) async {
    final settings = AppSettingsController()
      ..setAppThemeMode('dark')
      ..setAppAccentColor('#2E7D32');
    await tester.pumpWidget(AscBookApp(settings: settings));
    await tester.pump();

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    final scheme = app.darkTheme!.colorScheme;
    final seeded = ColorScheme.fromSeed(
      seedColor: const Color(0xFF2E7D32),
      brightness: Brightness.dark,
    );
    expect(scheme.secondaryContainer, seeded.secondaryContainer);
    expect(scheme.onSecondaryContainer, seeded.onSecondaryContainer);

    settings.setAppAccentColor('#B3261E');
    await tester.pump();
    final red = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(
      red.darkTheme!.colorScheme.secondaryContainer,
      isNot(scheme.secondaryContainer),
    );
  });
}
