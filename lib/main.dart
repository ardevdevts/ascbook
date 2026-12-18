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

  static const _neutralSeed = Color(0xFF2563EB);
  static const _readerSeed = Color(0xFF5B4A8A);
  static const _darkSurface = Color(0xFF09090B);

  ThemeData _theme(
    Brightness brightness, {
    required ColorScheme dynamicScheme,
  }) {
    final isDark = brightness == Brightness.dark;
    final scheme = settings.usesDynamicColors
        ? dynamicScheme
        : ColorScheme.fromSeed(
            seedColor: _neutralSeed,
            brightness: brightness,
          ).copyWith(
            primary: isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB),
            onPrimary: isDark
                ? const Color(0xFF172554)
                : const Color(0xFFFFFFFF),
            primaryContainer: isDark
                ? const Color(0xFF1E3A8A)
                : const Color(0xFFDBEAFE),
            onPrimaryContainer: isDark
                ? const Color(0xFFFAFAFA)
                : const Color(0xFF18181B),
            secondary: isDark
                ? const Color(0xFFA1A1AA)
                : const Color(0xFF52525B),
            onSecondary: isDark
                ? const Color(0xFF18181B)
                : const Color(0xFFFAFAFA),
            surface: isDark ? _darkSurface : const Color(0xFFFFFFFF),
            onSurface: isDark
                ? const Color(0xFFFAFAFA)
                : const Color(0xFF171717),
            surfaceContainerLowest: isDark
                ? _darkSurface
                : const Color(0xFFFFFFFF),
            surfaceContainerLow: isDark
                ? const Color(0xFF0C0C0E)
                : const Color(0xFFFAFAFA),
            surfaceContainer: isDark
                ? const Color(0xFF111113)
                : const Color(0xFFF5F5F5),
            surfaceContainerHigh: isDark
                ? const Color(0xFF18181B)
                : const Color(0xFFF0F0F0),
            surfaceContainerHighest: isDark
                ? const Color(0xFF202023)
                : const Color(0xFFE4E4E7),
            onSurfaceVariant: isDark
                ? const Color(0xFFA1A1AA)
                : const Color(0xFF52525B),
            outline: isDark ? const Color(0xFF52525B) : const Color(0xFFA1A1AA),
            outlineVariant: isDark
                ? const Color(0xFF27272A)
                : const Color(0xFFE4E4E7),
          );
    final base = ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      fontFamily: 'Google Sans',
    );
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(6),
    );
    final buttonStyle = ButtonStyle(
      shape: WidgetStatePropertyAll(buttonShape),
      minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 14),
      ),
    );

    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: base.textTheme.titleLarge?.copyWith(
          color: scheme.onSurface,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.3,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(style: buttonStyle),
      elevatedButtonTheme: ElevatedButtonThemeData(style: buttonStyle),
      outlinedButtonTheme: OutlinedButtonThemeData(style: buttonStyle),
      textButtonTheme: TextButtonThemeData(style: buttonStyle),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(shape: WidgetStatePropertyAll(buttonShape)),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        elevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerLow,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: scheme.outline, width: 1.2),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        final lightScheme =
            lightDynamic?.harmonized() ??
            ColorScheme.fromSeed(seedColor: _readerSeed);
        final darkScheme =
            darkDynamic?.harmonized() ??
            ColorScheme.fromSeed(
              seedColor: _readerSeed,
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
            theme: _theme(Brightness.light, dynamicScheme: lightScheme),
            darkTheme: _theme(Brightness.dark, dynamicScheme: darkScheme),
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
