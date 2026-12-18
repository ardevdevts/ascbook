import 'package:dynamic_color/dynamic_color.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import 'features/library/library_screen.dart';
import 'features/settings/app_settings.dart';
import 'l10n/strings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LucideIcons.forceCompileTimeTreeShaking();
  await pdfrxFlutterInitialize();
  runApp(AscBookApp(settings: AppSettingsController()));
}

class AscBookApp extends StatelessWidget {
  const AscBookApp({super.key, required this.settings});

  final AppSettingsController settings;

  static const _readerSeed = Color(0xFF5B4A8A);

  // Muted deep blue accent and iOS green switch color.
  static const _iosBlueLight = Color(0xFF27476E);
  static const _iosBlueDark = Color(0xFF6C8CB5);
  static const _iosGreen = Color(0xFF34C759);

  ColorScheme _iosScheme(Brightness brightness, ColorScheme? accent) {
    final isDark = brightness == Brightness.dark;
    final seed = ColorScheme.fromSeed(
      seedColor: isDark ? _iosBlueDark : _iosBlueLight,
      brightness: brightness,
    );
    final primary = accent?.primary ?? (isDark ? _iosBlueDark : _iosBlueLight);
    final onPrimary =
        accent?.onPrimary ??
        (isDark ? const Color(0xFF0E1A2B) : Colors.white);
    return seed.copyWith(
      primary: primary,
      onPrimary: onPrimary,
      primaryContainer:
          accent?.primaryContainer ??
          (isDark ? const Color(0xFF1E2F47) : const Color(0xFFD7E1EE)),
      onPrimaryContainer:
          accent?.onPrimaryContainer ??
          (isDark ? const Color(0xFFDCE7F5) : const Color(0xFF10223A)),
      secondary: isDark ? const Color(0xFF98989F) : const Color(0xFF6D6D72),
      onSecondary: isDark ? const Color(0xFF1C1C1E) : const Color(0xFFFFFFFF),
      secondaryContainer: isDark
          ? const Color(0xFF1F3324)
          : const Color(0xFFD6F1DC),
      onSecondaryContainer: isDark
          ? const Color(0xFFC8E6D0)
          : const Color(0xFF11351D),
      error: isDark ? const Color(0xFFFF453A) : const Color(0xFFFF3B30),
      onError: Colors.white,
      errorContainer: isDark
          ? const Color(0xFF3A1A18)
          : const Color(0xFFFFE0DD),
      onErrorContainer: isDark
          ? const Color(0xFFFFDAD6)
          : const Color(0xFF6B120E),
      surface: isDark ? const Color(0xFF1C1C1E) : const Color(0xFFF2F2F7),
      onSurface: isDark ? const Color(0xFFFFFFFF) : const Color(0xFF000000),
      surfaceContainerLowest: isDark
          ? const Color(0xFF141416)
          : const Color(0xFFFFFFFF),
      surfaceContainerLow: isDark
          ? const Color(0xFF1C1C1E)
          : const Color(0xFFFFFFFF),
      surfaceContainer: isDark
          ? const Color(0xFF242426)
          : const Color(0xFFFFFFFF),
      surfaceContainerHigh: isDark
          ? const Color(0xFF2C2C2E)
          : const Color(0xFFFFFFFF),
      surfaceContainerHighest: isDark
          ? const Color(0xFF3A3A3C)
          : const Color(0xFFE5E5EA),
      onSurfaceVariant: isDark
          ? const Color(0xFF98989F)
          : const Color(0xFF6D6D72),
      outline: isDark ? const Color(0xFF545458) : const Color(0xFFC7C7CC),
      outlineVariant: isDark
          ? const Color(0xFF38383A)
          : const Color(0xFFD1D1D6),
      surfaceTint: Colors.transparent,
      inverseSurface: isDark
          ? const Color(0xFFE5E5EA)
          : const Color(0xFF1C1C1E),
      onInverseSurface: isDark
          ? const Color(0xFF1C1C1E)
          : const Color(0xFFF2F2F7),
    );
  }

  ThemeData _theme(
    Brightness brightness, {
    required ColorScheme dynamicScheme,
  }) {
    final isDark = brightness == Brightness.dark;
    final scheme = _iosScheme(
      brightness,
      settings.usesDynamicColors ? dynamicScheme : null,
    );
    final base = ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      fontFamily: 'Google Sans',
    );
    final fill = isDark ? const Color(0xFF3A3A3C) : const Color(0xFFE5E5EA);
    final panel = scheme.surfaceContainerHigh;
    final hairline = BorderSide(
      color: isDark ? scheme.outlineVariant : const Color(0xFFE0E0E5),
      width: 0.6,
    );
    final panelShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: hairline,
    );
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    final controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
    );
    final textTheme = base.textTheme.apply(
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
    );

    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          color: scheme.onSurface,
          fontSize: 18,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          elevation: 0,
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          shape: buttonShape,
          textStyle: textTheme.labelLarge?.copyWith(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: panel,
          foregroundColor: scheme.primary,
          elevation: 0,
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          shape: buttonShape,
          textStyle: textTheme.labelLarge?.copyWith(
            fontSize: 15,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: scheme.primary,
          backgroundColor: panel,
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          shape: buttonShape,
          side: hairline,
          textStyle: textTheme.labelLarge?.copyWith(
            fontSize: 15,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: scheme.primary,
          minimumSize: const Size(0, 36),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          shape: controlShape,
          textStyle: textTheme.labelLarge?.copyWith(
            fontSize: 15,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: scheme.onSurface,
          shape: const CircleBorder(),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 2,
        focusElevation: 2,
        hoverElevation: 2,
        highlightElevation: 2,
        shape: const StadiumBorder(),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: fill,
        hintStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
        labelStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
        floatingLabelStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
        prefixIconColor: scheme.onSurfaceVariant,
        suffixIconColor: scheme.onSurfaceVariant,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: scheme.outline, width: 1),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: scheme.error, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: scheme.error, width: 1.2),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: panel,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shadowColor: Colors.black.withValues(alpha: 0.25),
        shape: panelShape,
        clipBehavior: Clip.antiAlias,
        insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        titleTextStyle: textTheme.titleLarge?.copyWith(
          color: scheme.onSurface,
          fontSize: 18,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant,
          fontSize: 14,
          height: 1.35,
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: panel,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: Colors.black.withValues(alpha: 0.25),
        shape: panelShape,
        menuPadding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
        textStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onSurface,
          fontSize: 15,
        ),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(panel),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shadowColor: WidgetStatePropertyAll(
            Colors.black.withValues(alpha: 0.25),
          ),
          elevation: const WidgetStatePropertyAll(8),
          shape: WidgetStatePropertyAll(panelShape),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(vertical: 6, horizontal: 6),
          ),
        ),
      ),
      menuBarTheme: MenuBarThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(panel),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(0),
          shape: WidgetStatePropertyAll(panelShape),
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        textStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onSurface,
          fontSize: 15,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: fill,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: scheme.outline, width: 1),
          ),
        ),
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(panel),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shadowColor: WidgetStatePropertyAll(
            Colors.black.withValues(alpha: 0.25),
          ),
          elevation: const WidgetStatePropertyAll(8),
          shape: WidgetStatePropertyAll(panelShape),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(vertical: 6, horizontal: 6),
          ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
          ),
          side: const WidgetStatePropertyAll(BorderSide.none),
          elevation: const WidgetStatePropertyAll(0),
          minimumSize: const WidgetStatePropertyAll(Size(0, 36)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 12),
          ),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? (isDark ? const Color(0xFF636366) : Colors.white)
                : fill,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? scheme.onSurface
                : scheme.onSurfaceVariant,
          ),
          textStyle: WidgetStateProperty.resolveWith(
            (states) => textTheme.labelLarge?.copyWith(
              fontSize: 14,
              fontWeight: states.contains(WidgetState.selected)
                  ? FontWeight.w600
                  : FontWeight.w500,
            ),
          ),
          overlayColor: WidgetStatePropertyAll(
            scheme.onSurface.withValues(alpha: 0.06),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        brightness: brightness,
        backgroundColor: fill,
        selectedColor: scheme.primary,
        disabledColor: fill.withValues(alpha: 0.5),
        shadowColor: Colors.transparent,
        selectedShadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        pressElevation: 0,
        showCheckmark: false,
        checkmarkColor: scheme.onPrimary,
        side: BorderSide.none,
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        labelPadding: const EdgeInsets.symmetric(horizontal: 2),
        labelStyle: textTheme.labelLarge?.copyWith(
          color: scheme.onSurface,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        secondaryLabelStyle: textTheme.labelLarge?.copyWith(
          color: scheme.onPrimary,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(5)),
        ),
        side: BorderSide(color: scheme.outline, width: 1.5),
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : Colors.transparent,
        ),
        checkColor: const WidgetStatePropertyAll(Colors.white),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? Colors.white.withValues(alpha: 0.6)
              : Colors.white,
        ),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return fill.withValues(alpha: 0.6);
          }
          return states.contains(WidgetState.selected) ? _iosGreen : fill;
        }),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        overlayColor: WidgetStatePropertyAll(
          scheme.primary.withValues(alpha: 0.08),
        ),
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 4,
        activeTrackColor: scheme.primary,
        inactiveTrackColor: fill,
        thumbColor: Colors.white,
        overlayColor: scheme.primary.withValues(alpha: 0.14),
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10),
        showValueIndicator: ShowValueIndicator.never,
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        tileColor: Colors.transparent,
        selectedTileColor: fill,
        textColor: scheme.onSurface,
        iconColor: scheme.onSurfaceVariant,
        selectedColor: scheme.onSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
        titleTextStyle: textTheme.bodyLarge?.copyWith(
          color: scheme.onSurface,
          fontSize: 15,
        ),
        subtitleTextStyle: textTheme.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 0.6,
        space: 16,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: scheme.primary,
        unselectedLabelColor: scheme.onSurfaceVariant,
        indicatorColor: scheme.primary,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: Colors.transparent,
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        labelStyle: textTheme.titleSmall?.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelStyle: textTheme.titleSmall?.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w400,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: panel,
        modalBackgroundColor: panel,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        modalElevation: 0,
        showDragHandle: true,
        dragHandleColor: scheme.outline,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
        ),
        clipBehavior: Clip.antiAlias,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark
            ? const Color(0xFF3A3A3C)
            : const Color(0xFF2C2C2E),
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: Colors.white,
          fontSize: 14,
        ),
        actionTextColor: const Color(0xFF64D2FF),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF3A3A3C) : const Color(0xFF2C2C2E),
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        waitDuration: const Duration(milliseconds: 400),
      ),
      cardTheme: CardThemeData(
        color: panel,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: panelShape,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: scheme.primary,
        selectionColor: scheme.primary.withValues(alpha: 0.25),
        selectionHandleColor: scheme.primary,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: fill,
        circularTrackColor: Colors.transparent,
        linearMinHeight: 4,
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: const WidgetStatePropertyAll(6),
        radius: const Radius.circular(4),
        thumbColor: WidgetStatePropertyAll(
          scheme.outline.withValues(alpha: 0.5),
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
