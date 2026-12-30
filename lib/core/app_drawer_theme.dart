import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import 'app_colors.dart';
import 'app_m3e_theme.dart';

/// Applies the custom drawer palette to [child], following the ambient
/// brightness: dark sheets (`#0F0F0F` surface on `surfaceHigh` cards) in
/// dark mode, light sheets (low container surface on high container cards)
/// in light mode. Accent roles always use the fixed monochrome accent;
/// neutral roles come from the matching accent scheme.
///
/// Both the Material and M3 Expressive schemes are remapped so drawer
/// widgets built from either system resolve to the same tokens instead of
/// the dynamic (Material You) scheme. Secondary/tertiary hues are left
/// untouched so data colors (e.g. stats charts) keep their distinction.
class AppDrawerTheme extends StatelessWidget {
  const AppDrawerTheme({super.key, required this.child, this.backgroundColor});

  final Widget child;

  /// Surface painted behind [child]; defaults to the brightness-aware
  /// sheet color. Header usages pass the raised step explicitly.
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = AppColors.accentFor(scheme);
    final sheet = AppColors.sheetColor(scheme);
    final raised = AppColors.raisedColor(scheme);
    final active = AppColors.activeColor(scheme);
    final m3eTheme = M3ETheme.of(context);
    return AppM3ETheme(
      data: m3eTheme.copyWith(
        colorScheme: m3eTheme.colorScheme.copyWith(
          primary: accent.primary,
          onPrimary: accent.onPrimary,
          primaryContainer: accent.primaryContainer,
          onPrimaryContainer: accent.onPrimaryContainer,
          surface: sheet,
          onSurface: accent.onSurface,
          onSurfaceVariant: accent.onSurfaceVariant,
          surfaceContainerLowest: sheet,
          surfaceContainerLow: sheet,
          surfaceContainer: raised,
          surfaceContainerHigh: raised,
          surfaceContainerHighest: raised,
          secondaryContainer: active,
          onSecondaryContainer: accent.onSurface,
          outline: accent.outline,
          outlineVariant: raised,
        ),
      ),
      child: Theme(
        data: theme.copyWith(
          colorScheme: scheme.copyWith(
            primary: accent.primary,
            onPrimary: accent.onPrimary,
            primaryContainer: accent.primaryContainer,
            onPrimaryContainer: accent.onPrimaryContainer,
            surface: sheet,
            onSurface: accent.onSurface,
            onSurfaceVariant: accent.onSurfaceVariant,
            surfaceContainerLowest: sheet,
            surfaceContainerLow: sheet,
            surfaceContainer: raised,
            surfaceContainerHigh: raised,
            surfaceContainerHighest: raised,
            secondaryContainer: active,
            onSecondaryContainer: accent.onSurface,
            outline: accent.outline,
            outlineVariant: raised,
          ),
          scaffoldBackgroundColor: sheet,
          bottomSheetTheme: BottomSheetThemeData(
            backgroundColor: sheet,
            modalBackgroundColor: sheet,
            surfaceTintColor: Colors.transparent,
          ),
          dividerTheme: DividerThemeData(color: raised),
          textTheme: theme.textTheme.apply(
            bodyColor: accent.onSurface,
            displayColor: accent.onSurface,
          ),
        ),
        child: Material(color: backgroundColor ?? sheet, child: child),
      ),
    );
  }
}

/// Bottom-sheet theme for drawers: the sheet container itself (including the
/// drag-handle area above drawer content) uses the drawer sheet color, so
/// there is no seam between the sheet chrome and the drawer content. Handle
/// and focus ring derive from the fixed app accent.
M3EBottomSheetTheme appDrawerBottomSheetTheme(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  final accent = AppColors.accentFor(scheme);
  return M3ETheme.of(context).bottomSheetTheme.copyWith(
    colors: M3EBottomSheetColors(
      containerColor: AppColors.sheetColor(scheme),
      surfaceTintColor: Colors.transparent,
      handleColor: accent.onSurfaceVariant,
      focusRingColor: accent.primary,
    ),
  );
}
