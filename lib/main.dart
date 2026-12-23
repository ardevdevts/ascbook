import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import 'core/app_status_colors.dart';
import 'core/app_surfaces.dart';
import 'core/performance_monitor.dart';
import 'features/library/library_screen.dart';
import 'features/settings/app_settings.dart';
import 'l10n/strings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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

  static const _readerSeed = Color(0xFF5B4A8A);

  static const _neutralLightScheme = ColorScheme(
    brightness: Brightness.light,
    primary: Color(0xFF111111),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFE8E8E8),
    onPrimaryContainer: Color(0xFF111111),
    secondary: Color(0xFF525252),
    onSecondary: Color(0xFFFFFFFF),
    secondaryContainer: Color(0xFFE8E8E8),
    onSecondaryContainer: Color(0xFF171717),
    tertiary: Color(0xFF404040),
    onTertiary: Color(0xFFFFFFFF),
    tertiaryContainer: Color(0xFFEBEBEB),
    onTertiaryContainer: Color(0xFF171717),
    error: Color(0xFFD93025),
    onError: Color(0xFFFFFFFF),
    errorContainer: Color(0xFFFCE3E0),
    onErrorContainer: Color(0xFF6B120E),
    surface: Color(0xFFFFFFFF),
    onSurface: Color(0xFF111111),
    surfaceContainerLowest: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFFAFAFA),
    surfaceContainer: Color(0xFFF7F7F7),
    surfaceContainerHigh: Color(0xFFFFFFFF),
    surfaceContainerHighest: Color(0xFFECECEC),
    onSurfaceVariant: Color(0xFF6B6B6B),
    outline: Color(0xFFC7C7C7),
    outlineVariant: Color(0xFFDEDEDE),
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
    inverseSurface: Color(0xFF2E2E2E),
    onInverseSurface: Color(0xFFF5F5F5),
    inversePrimary: Color(0xFFFFFFFF),
    surfaceTint: Colors.transparent,
  );

  static const _neutralDarkScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: Color(0xFFFFFFFF),
    onPrimary: Color(0xFF0A0A0A),
    primaryContainer: Color(0xFF2A2A2A),
    onPrimaryContainer: Color(0xFFFFFFFF),
    secondary: Color(0xFFA3A3A3),
    onSecondary: Color(0xFF0A0A0A),
    secondaryContainer: Color(0xFF262626),
    onSecondaryContainer: Color(0xFFF5F5F5),
    tertiary: Color(0xFFE5E5E5),
    onTertiary: Color(0xFF0A0A0A),
    tertiaryContainer: Color(0xFF303030),
    onTertiaryContainer: Color(0xFFF5F5F5),
    error: Color(0xFFFF453A),
    onError: Color(0xFF2B0000),
    errorContainer: Color(0xFF3A1D1B),
    onErrorContainer: Color(0xFFFFDAD6),
    surface: Color(0xFF0D0D0D),
    onSurface: Color(0xFFF5F5F5),
    surfaceContainerLowest: Color(0xFF080808),
    surfaceContainerLow: Color(0xFF0D0D0D),
    surfaceContainer: Color(0xFF151515),
    surfaceContainerHigh: Color(0xFF1F1F1F),
    surfaceContainerHighest: Color(0xFF262626),
    onSurfaceVariant: Color(0xFFA3A3A3),
    outline: Color(0xFF525252),
    outlineVariant: Color(0xFF2E2E2E),
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
    inverseSurface: Color(0xFF2E2E2E),
    onInverseSurface: Color(0xFFF5F5F5),
    inversePrimary: Color(0xFFFFFFFF),
    surfaceTint: Colors.transparent,
  );

  static const _neutralLightSurfaces = AppSurfaces(
    bg: Color(0xFFF5F5F5),
    surface1: Color(0xFFFFFFFF),
    surface2: Color(0xFFFFFFFF),
    surface3: Color(0xFFFFFFFF),
    surface4: Color(0xFFF0F0F0),
    hairline: Color(0x14000000),
    coverOutline: Color(0x1A000000),
    glassFill: Color(0xC7FFFFFF),
    glassPanel: Color(0xDBFFFFFF),
    glassBorder: Color(0x14000000),
    glassPanelBorder: Color(0xFFDEDEDE),
    glassShadow: [
      BoxShadow(
        color: Color(0x2E000000),
        blurRadius: 28,
        offset: Offset(0, 10),
      ),
    ],
    glassPanelShadow: [
      BoxShadow(
        color: Color(0x38000000),
        blurRadius: 36,
        offset: Offset(0, 16),
      ),
    ],
  );

  static const _neutralDarkSurfaces = AppSurfaces(
    bg: Color(0xFF171717),
    surface1: Color(0xFF0D0D0D),
    surface2: Color(0xFF1F1F1F),
    surface3: Color(0xFF262626),
    surface4: Color(0xFF303030),
    hairline: Color(0x14FFFFFF),
    coverOutline: Color(0x17FFFFFF),
    glassFill: Color(0xB81F1F1F),
    glassPanel: Color(0xD11F1F1F),
    glassBorder: Color(0x14FFFFFF),
    glassPanelBorder: Color(0xFF2E2E2E),
    glassShadow: [
      BoxShadow(
        color: Color(0x80000000),
        blurRadius: 28,
        offset: Offset(0, 10),
      ),
    ],
    glassPanelShadow: [
      BoxShadow(
        color: Color(0x8C000000),
        blurRadius: 36,
        offset: Offset(0, 16),
      ),
    ],
  );

  ColorScheme _appScheme(Brightness brightness, ColorScheme? dynamicScheme) {
    final base = settings.usesDynamicColors && dynamicScheme != null
        ? dynamicScheme
        : ColorScheme.fromSeed(seedColor: _readerSeed, brightness: brightness);
    final isDark = base.brightness == Brightness.dark;
    final surfaceTone = isDark ? 0.46 : 0.07;
    final accentTone = isDark ? 0.16 : 0.10;
    final accentContainerTone = isDark ? 0.24 : 0.16;
    final outlineTone = isDark ? 0.12 : 0.05;
    Color shade(Color color, double amount) =>
        Color.lerp(color, Colors.black, amount)!;

    return base.copyWith(
      primary: shade(base.primary, accentTone),
      primaryContainer: shade(base.primaryContainer, accentContainerTone),
      secondary: shade(base.secondary, accentTone),
      secondaryContainer: shade(base.secondaryContainer, accentContainerTone),
      tertiary: shade(base.tertiary, accentTone),
      tertiaryContainer: shade(base.tertiaryContainer, accentContainerTone),
      error: shade(base.error, accentTone),
      errorContainer: shade(base.errorContainer, accentContainerTone),
      surface: shade(base.surface, surfaceTone),
      surfaceDim: shade(base.surfaceDim, surfaceTone),
      surfaceBright: shade(base.surfaceBright, surfaceTone),
      surfaceContainerLowest: shade(base.surfaceContainerLowest, surfaceTone),
      surfaceContainerLow: shade(base.surfaceContainerLow, surfaceTone),
      surfaceContainer: shade(base.surfaceContainer, surfaceTone),
      surfaceContainerHigh: shade(base.surfaceContainerHigh, surfaceTone),
      surfaceContainerHighest: shade(base.surfaceContainerHighest, surfaceTone),
      outline: shade(base.outline, outlineTone),
      outlineVariant: shade(base.outlineVariant, outlineTone),
      inversePrimary: shade(base.inversePrimary, accentTone),
      surfaceTint: Colors.transparent,
    );
  }

  ThemeData _theme(
    Brightness brightness, {
    required ColorScheme dynamicScheme,
  }) {
    final neutral = !settings.usesDynamicColors;
    final isDark = brightness == Brightness.dark;
    final scheme = neutral
        ? (isDark ? _neutralDarkScheme : _neutralLightScheme)
        : _appScheme(brightness, dynamicScheme);
    final dynamicSurface2 = isDark
        ? const Color(0xFF1F1F28)
        : const Color(0xFFF2F2F7);
    final dynamicHairline = isDark
        ? Colors.white.withValues(alpha: 0.07)
        : Colors.black.withValues(alpha: 0.07);
    final surfaces = neutral
        ? (isDark ? _neutralDarkSurfaces : _neutralLightSurfaces)
        : AppSurfaces(
            bg: isDark ? const Color(0xFF0E0E12) : const Color(0xFFF2F2F7),
            surface1: isDark
                ? const Color(0xFF17171D)
                : const Color(0xFFFFFFFF),
            surface2: dynamicSurface2,
            surface3: isDark
                ? const Color(0xFF282832)
                : const Color(0xFFFFFFFF),
            surface4: isDark
                ? const Color(0xFF30303C)
                : const Color(0xFFFFFFFF),
            hairline: dynamicHairline,
            coverOutline: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.10),
            glassFill: dynamicSurface2.withValues(alpha: isDark ? 0.72 : 0.78),
            glassPanel: scheme.surfaceContainerHigh.withValues(
              alpha: isDark ? 0.82 : 0.86,
            ),
            glassBorder: dynamicHairline,
            glassPanelBorder: scheme.outlineVariant,
            glassShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.5 : 0.18),
                blurRadius: 28,
                offset: const Offset(0, 10),
              ),
            ],
            glassPanelShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.55 : 0.22),
                blurRadius: 36,
                offset: const Offset(0, 16),
              ),
            ],
          );
    final base = ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      fontFamily: 'Google Sans',
    );
    final fill = scheme.surfaceContainerHighest;
    final panel = scheme.surfaceContainerHigh;
    final hairline = BorderSide(color: scheme.outlineVariant, width: 0.6);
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
      scaffoldBackgroundColor: surfaces.bg,
      extensions: [
        surfaces,
        isDark ? AppStatusColors.dark : AppStatusColors.light,
      ],
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: surfaces.surface1,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
        toolbarHeight: 56,
        leadingWidth: 56,
        titleSpacing: 16,
        actionsPadding: const EdgeInsets.only(right: 12),
        iconTheme: IconThemeData(size: 20, color: scheme.onSurface),
        actionsIconTheme: IconThemeData(size: 20, color: scheme.onSurface),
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
          minimumSize: const Size(40, 40),
          padding: const EdgeInsets.all(8),
        ),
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
        backgroundColor: surfaces.glassPanel,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: surfaces.glassPanelShadow.first.color,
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
        color: surfaces.glassPanel,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: surfaces.glassPanelShadow.first.color,
        shape: panelShape,
        menuPadding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
        textStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onSurface,
          fontSize: 15,
        ),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(surfaces.glassPanel),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shadowColor: WidgetStatePropertyAll(
            surfaces.glassPanelShadow.first.color,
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
          backgroundColor: WidgetStatePropertyAll(surfaces.glassPanel),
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
          backgroundColor: WidgetStatePropertyAll(surfaces.glassPanel),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shadowColor: WidgetStatePropertyAll(
            surfaces.glassPanelShadow.first.color,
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
                ? scheme.secondaryContainer
                : fill,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? scheme.onSecondaryContainer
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
        checkColor: WidgetStatePropertyAll(scheme.onPrimary),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return scheme.onSurface.withValues(alpha: 0.38);
          }
          return states.contains(WidgetState.selected)
              ? scheme.onPrimary
              : scheme.outline;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return fill.withValues(alpha: 0.6);
          }
          return states.contains(WidgetState.selected) ? scheme.primary : fill;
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
        thumbColor: scheme.primary,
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
        minTileHeight: 48,
        minVerticalPadding: 8,
        horizontalTitleGap: 12,
        minLeadingWidth: 24,
        titleTextStyle: textTheme.bodyLarge?.copyWith(
          color: scheme.onSurface,
          fontSize: 15,
          fontWeight: FontWeight.w500,
        ),
        subtitleTextStyle: textTheme.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
          fontSize: 12.5,
        ),
        leadingAndTrailingTextStyle: textTheme.labelMedium?.copyWith(
          color: scheme.onSurfaceVariant,
          fontSize: 12.5,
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
        backgroundColor: surfaces.glassPanel,
        modalBackgroundColor: surfaces.glassPanel,
        surfaceTintColor: Colors.transparent,
        shadowColor: surfaces.glassPanelShadow.first.color,
        elevation: 8,
        modalElevation: 8,
        showDragHandle: true,
        dragHandleColor: scheme.outline,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
          side: hairline,
        ),
        clipBehavior: Clip.antiAlias,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onInverseSurface,
          fontSize: 14,
        ),
        actionTextColor: scheme.inversePrimary,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: scheme.inverseSurface,
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: TextStyle(
          color: scheme.onInverseSurface,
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
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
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
            builder: (context, child) {
              final isDark = Theme.of(context).brightness == Brightness.dark;
              final background = AppSurfaces.of(context).bg;
              return AnnotatedRegion<SystemUiOverlayStyle>(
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
              );
            },
            theme: _theme(Brightness.light, dynamicScheme: lightScheme),
            darkTheme: _theme(Brightness.dark, dynamicScheme: darkScheme),
            themeMode: switch (settings.appThemeMode) {
              'dark' => ThemeMode.dark,
              'system' => ThemeMode.system,
              _ => ThemeMode.light,
            },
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
