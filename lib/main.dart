import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/services.dart';
import 'package:inspire_blur/inspire_blur.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;
import 'package:pdfrx/pdfrx.dart';

import 'core/app_m3e_theme.dart';
import 'core/app_status_colors.dart';
import 'core/performance_monitor.dart';
import 'features/library/library_screen.dart';
import 'features/settings/app_settings.dart';
import 'l10n/strings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Inspire.warmUp();
  PaintingBinding.instance.imageCache
    ..maximumSize = 200
    ..maximumSizeBytes = 48 << 20;
  PerformanceMonitor.instance.markAppStart();
  await pdfrxFlutterInitialize();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(AscBookApp(settings: AppSettingsController()));
}

class AscBookApp extends StatelessWidget {
  const AscBookApp({super.key, required this.settings});

  final AppSettingsController settings;

  static const _fontFallback = ['Roboto', 'Noto Sans'];

  DynamicSchemeVariant _dynamicVariant(AppDynamicColorVariant variant) =>
      switch (variant) {
        AppDynamicColorVariant.tonalSpot => DynamicSchemeVariant.tonalSpot,
        AppDynamicColorVariant.fidelity => DynamicSchemeVariant.fidelity,
        AppDynamicColorVariant.monochrome => DynamicSchemeVariant.monochrome,
        AppDynamicColorVariant.neutral => DynamicSchemeVariant.neutral,
        AppDynamicColorVariant.vibrant => DynamicSchemeVariant.vibrant,
        AppDynamicColorVariant.expressive => DynamicSchemeVariant.expressive,
        AppDynamicColorVariant.content => DynamicSchemeVariant.content,
        AppDynamicColorVariant.rainbow => DynamicSchemeVariant.rainbow,
        AppDynamicColorVariant.fruitSalad => DynamicSchemeVariant.fruitSalad,
      };

  ColorScheme _scheme(Brightness brightness, ColorScheme? dynamicScheme) {
    if (settings.usesDynamicColors && dynamicScheme != null) {
      final variant = settings.appDynamicVariant;
      if (variant == AppDynamicColorVariant.tonalSpot) {
        return dynamicScheme.harmonized();
      }
      return ColorScheme.fromSeed(
        seedColor: dynamicScheme.primary,
        brightness: brightness,
        dynamicSchemeVariant: _dynamicVariant(variant),
      ).harmonized();
    }
    final scheme = ColorScheme.fromSeed(
      seedColor: settings.appAccentColor,
      brightness: brightness,
      dynamicSchemeVariant: settings.usesDynamicColors
          ? _dynamicVariant(settings.appDynamicVariant)
          : DynamicSchemeVariant.tonalSpot,
    );
    if (brightness != Brightness.dark) return scheme;
    return scheme.copyWith(
      surface: const Color(0xFF121213),
      surfaceDim: const Color(0xFF0F0F10),
      surfaceBright: const Color(0xFF262628),
      surfaceContainerLowest: const Color(0xFF0E0E0F),
      surfaceContainerLow: const Color(0xFF151516),
      surfaceContainer: const Color(0xFF181819),
      surfaceContainerHigh: const Color(0xFF1A1A1B),
      surfaceContainerHighest: const Color(0xFF1F1F21),
      onSurface: const Color(0xFFEAEAEC),
      onSurfaceVariant: const Color(0xFFB5B5B9),
      outline: const Color(0xFF86868B),
      outlineVariant: const Color(0xFF2F2F32),
      inverseSurface: const Color(0xFFEAEAEC),
      onInverseSurface: const Color(0xFF2E2E31),
      secondaryContainer: const Color(0xFF2C303B),
      onSecondaryContainer: const Color(0xFFDCE2F0),
      surfaceTint: Colors.transparent,
    );
  }

  M3EThemeData _m3eTheme(ColorScheme scheme) {
    return M3EThemeData(
      colorScheme: M3EColorScheme.fromColorScheme(scheme),
      typography: M3ETypography.material3().apply(
        fontFamily: 'Google Sans',
        fontFamilyFallback: _fontFallback,
      ),
    );
  }

  ThemeData _theme(Brightness brightness, {required ColorScheme scheme}) {
    final base = ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      fontFamily: 'Google Sans',
      fontFamilyFallback: _fontFallback,
      typography: Typography.material2025(colorScheme: scheme),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.fuchsia: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
        },
      ),
    );
    final textTheme = base.typography.englishLike
        .merge(base.textTheme)
        .apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface);

    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      extensions: [
        brightness == Brightness.dark
            ? AppStatusColors.dark
            : AppStatusColors.light,
      ],
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
        toolbarHeight: 64,
        leadingWidth: 64,
        titleSpacing: 16,
        actionsPadding: const EdgeInsets.only(right: 12),
        iconTheme: IconThemeData(size: 24, color: scheme.onSurface),
        actionsIconTheme: IconThemeData(size: 24, color: scheme.onSurface),
        titleTextStyle: textTheme.titleLarge?.copyWith(color: scheme.onSurface),
      ),
      filledButtonTheme: FilledButtonThemeData(
        variant: StyleVariant.material3Expressive,
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: const StadiumBorder(),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        variant: StyleVariant.material3Expressive,
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: const StadiumBorder(),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        variant: StyleVariant.material3Expressive,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: const StadiumBorder(),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        variant: StyleVariant.material3Expressive,
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          shape: const StadiumBorder(),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        variant: StyleVariant.material3Expressive,
        style: IconButton.styleFrom(
          foregroundColor: scheme.onSurface,
          shape: const CircleBorder(),
          minimumSize: const Size(40, 40),
          padding: const EdgeInsets.all(8),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        variant: StyleVariant.material3Expressive,
        backgroundColor: scheme.primaryContainer,
        foregroundColor: scheme.onPrimaryContainer,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest,
        hintStyle: textTheme.bodyLarge?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
        labelStyle: textTheme.bodyLarge?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
        floatingLabelStyle: textTheme.bodySmall?.copyWith(
          color: scheme.primary,
        ),
        prefixIconColor: scheme.onSurfaceVariant,
        suffixIconColor: scheme.onSurfaceVariant,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: BorderSide(color: scheme.error, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: BorderSide(color: scheme.error, width: 2),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        titleTextStyle: textTheme.headlineSmallEmphasized?.copyWith(
          color: scheme.onSurface,
        ),
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: scheme.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: textTheme.labelLarge?.copyWith(color: scheme.onSurface),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainer),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(3),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
        ),
      ),
      menuBarTheme: MenuBarThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainer),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(0),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        textStyle: textTheme.labelLarge?.copyWith(color: scheme.onSurface),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: scheme.surfaceContainerHighest,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 14,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(4),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(4),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(4),
            borderSide: BorderSide(color: scheme.primary, width: 2),
          ),
        ),
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainer),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(3),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          ),
          minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 16),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        brightness: brightness,
        backgroundColor: scheme.surfaceContainerLow,
        selectedColor: scheme.secondaryContainer,
        disabledColor: scheme.surfaceContainerLow.withValues(alpha: 0.5),
        shadowColor: Colors.transparent,
        selectedShadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        pressElevation: 0,
        showCheckmark: false,
        checkmarkColor: scheme.onSecondaryContainer,
        side: BorderSide(color: scheme.outlineVariant),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        labelStyle: textTheme.labelLarge?.copyWith(color: scheme.onSurface),
        secondaryLabelStyle: textTheme.labelLarge?.copyWith(
          color: scheme.onSecondaryContainer,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(2)),
        ),
        side: BorderSide(color: scheme.outline, width: 2),
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : Colors.transparent,
        ),
        checkColor: WidgetStatePropertyAll(scheme.onPrimary),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.onPrimary
              : scheme.outline,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.surfaceContainerHighest,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.transparent
              : scheme.outline,
        ),
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 16,
        activeTrackColor: scheme.primary,
        inactiveTrackColor: scheme.secondaryContainer,
        thumbColor: scheme.primary,
        overlayColor: scheme.primary.withValues(alpha: 0.14),
        showValueIndicator: ShowValueIndicator.never,
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        tileColor: Colors.transparent,
        selectedTileColor: scheme.secondaryContainer,
        textColor: scheme.onSurface,
        iconColor: scheme.onSurfaceVariant,
        selectedColor: scheme.onSecondaryContainer,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        minTileHeight: 56,
        titleTextStyle: textTheme.bodyLarge?.copyWith(color: scheme.onSurface),
        subtitleTextStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
        space: 16,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: scheme.primary,
        unselectedLabelColor: scheme.onSurfaceVariant,
        indicatorColor: scheme.primary,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: Colors.transparent,
        labelStyle: textTheme.titleSmallEmphasized,
        unselectedLabelStyle: textTheme.titleSmall,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        modalBackgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        elevation: 1,
        modalElevation: 1,
        showDragHandle: true,
        dragHandleColor: scheme.onSurfaceVariant,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        clipBehavior: Clip.antiAlias,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onInverseSurface,
        ),
        actionTextColor: scheme.inversePrimary,
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: scheme.inverseSurface,
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: textTheme.bodySmall?.copyWith(
          color: scheme.onInverseSurface,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        waitDuration: const Duration(milliseconds: 400),
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: scheme.primary,
        selectionColor: scheme.primary.withValues(alpha: 0.25),
        selectionHandleColor: scheme.primary,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.secondaryContainer,
        circularTrackColor: scheme.secondaryContainer,
        linearMinHeight: 4,
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: const WidgetStatePropertyAll(8),
        radius: const Radius.circular(4),
        thumbColor: WidgetStatePropertyAll(
          scheme.outline.withValues(alpha: 0.7),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        final systemLight = lightDynamic?.harmonized();
        final systemDark = darkDynamic?.harmonized();
        return ListenableBuilder(
          listenable: settings,
          builder: (context, _) {
            final lightScheme = _scheme(Brightness.light, systemLight);
            final darkScheme = _scheme(Brightness.dark, systemDark);
            settings.setDynamicReaderColors(
              light: _readerColors(
                settings.usesDynamicColors
                    ? lightScheme
                    : systemLight ??
                          ColorScheme.fromSeed(
                            seedColor: settings.appAccentColor,
                          ),
              ),
              dark: _readerColors(
                settings.usesDynamicColors
                    ? darkScheme
                    : systemDark ??
                          ColorScheme.fromSeed(
                            seedColor: settings.appAccentColor,
                            brightness: Brightness.dark,
                          ),
              ),
            );
            return MaterialApp(
              title: AppStrings.appTitle,
              debugShowCheckedModeBanner: false,
              builder: (context, child) {
                final theme = Theme.of(context);
                final isDark = theme.brightness == Brightness.dark;
                final background = theme.colorScheme.surface;
                return AppM3ETheme(
                  data: _m3eTheme(theme.colorScheme),
                  child: AnnotatedRegion<SystemUiOverlayStyle>(
                    value: SystemUiOverlayStyle(
                      statusBarColor: Colors.transparent,
                      statusBarIconBrightness: isDark
                          ? Brightness.light
                          : Brightness.dark,
                      statusBarBrightness: isDark
                          ? Brightness.dark
                          : Brightness.light,
                      systemNavigationBarColor: Colors.transparent,
                      systemNavigationBarDividerColor: Colors.transparent,
                      systemNavigationBarIconBrightness: isDark
                          ? Brightness.light
                          : Brightness.dark,
                      systemStatusBarContrastEnforced: false,
                      systemNavigationBarContrastEnforced: false,
                    ),
                    child: ColoredBox(
                      color: background,
                      child: child ?? const SizedBox.shrink(),
                    ),
                  ),
                );
              },
              theme: _theme(Brightness.light, scheme: lightScheme),
              darkTheme: _theme(Brightness.dark, scheme: darkScheme),
              themeMode: switch (settings.appThemeMode) {
                'dark' => ThemeMode.dark,
                'system' => ThemeMode.system,
                _ => ThemeMode.light,
              },
              home: LibraryScreen(settings: settings),
            );
          },
        );
      },
    );
  }

  ReaderColors _readerColors(ColorScheme scheme) => ReaderColors(
    background: colorToHex(scheme.surface),
    foreground: colorToHex(scheme.onSurface),
  );
}
