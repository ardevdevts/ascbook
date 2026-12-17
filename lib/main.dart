import 'package:dynamic_color/dynamic_color.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import 'features/library/library_screen.dart';
import 'features/settings/app_settings.dart';
import 'l10n/strings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await pdfrxFlutterInitialize();
  runApp(AscBookApp(settings: AppSettingsController()));
}

class AscBookApp extends StatelessWidget {
  const AscBookApp({super.key, required this.settings});

  final AppSettingsController settings;

  static const _seed = Color(0xFF5B4A8A);

  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        final lightScheme = lightDynamic?.harmonized() ??
            ColorScheme.fromSeed(seedColor: _seed);
        final darkScheme = darkDynamic?.harmonized() ??
            ColorScheme.fromSeed(
              seedColor: _seed,
              brightness: Brightness.dark,
            );
        settings.setDynamicReaderColors(
          light: _readerColors(lightScheme),
          dark: _readerColors(darkScheme),
        );
        return ListenableBuilder(
          listenable: settings,
          builder: (context, _) => MaterialApp(
            title: AppStrings.appTitle,
            debugShowCheckedModeBanner: false,
            theme: ThemeData(colorScheme: lightScheme, useMaterial3: true),
            darkTheme: ThemeData(colorScheme: darkScheme, useMaterial3: true),
            themeMode: settings.isDark ? ThemeMode.dark : ThemeMode.light,
            home: LibraryScreen(settings: settings),
          ),
        );
      },
    );
  }

  ReaderColors _readerColors(ColorScheme scheme) => ReaderColors(
    background: colorToHex(scheme.surface),
    foreground: colorToHex(scheme.onSurface),
  );
}
