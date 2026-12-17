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

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => MaterialApp(
        title: AppStrings.appTitle,
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        themeMode: settings.isDark ? ThemeMode.dark : ThemeMode.light,
        home: LibraryScreen(settings: settings),
      ),
    );
  }

  ThemeData _theme(Brightness brightness) => ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF5B4A8A),
      brightness: brightness,
    ),
    useMaterial3: true,
  );
}
