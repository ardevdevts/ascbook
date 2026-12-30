import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import 'app_colors.dart';
import 'app_m3e_theme.dart';

/// Applies the fixed custom drawer palette to [child]: `#1A1A1A` sheet
/// surface, accent-derived content (from the user's accent color via
/// [AppColors.darkAccentScheme]), raised cards on [AppColors.surfaceHigh],
/// and accent selected/primary states.
///
/// Both the Material and M3 Expressive schemes are remapped so drawer
/// widgets built from either system resolve to the same tokens instead of
/// the dynamic (Material You) scheme. Secondary/tertiary hues are left
/// untouched so data colors (e.g. stats charts) keep their distinction.
class AppDrawerTheme extends StatelessWidget {
  const AppDrawerTheme({super.key, required this.child, this.backgroundColor});

  final Widget child;

  /// Surface painted behind [child]; defaults to [AppColors.surface].
  /// Header usages pass a lighter step so they blend with their backdrop.
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = AppColors.darkAccentScheme(theme.colorScheme.primary);
    final m3eTheme = M3ETheme.of(context);
    return AppM3ETheme(
      data: m3eTheme.copyWith(
        colorScheme: m3eTheme.colorScheme.copyWith(
          primary: accent.primary,
          onPrimary: accent.onPrimary,
          primaryContainer: accent.primaryContainer,
          onPrimaryContainer: accent.onPrimaryContainer,
          surface: AppColors.surface,
          onSurface: accent.onSurface,
          onSurfaceVariant: accent.onSurfaceVariant,
          surfaceContainerLowest: AppColors.surface,
          surfaceContainerLow: AppColors.surface,
          surfaceContainer: AppColors.surfaceHigh,
          surfaceContainerHigh: AppColors.surfaceHigh,
          surfaceContainerHighest: AppColors.surfaceHigh,
          secondaryContainer: AppColors.surfaceHigh,
          onSecondaryContainer: accent.onSurface,
          outline: accent.outline,
          outlineVariant: AppColors.surfaceHigh,
        ),
      ),
      child: Theme(
        data: theme.copyWith(
          colorScheme: theme.colorScheme.copyWith(
            primary: accent.primary,
            onPrimary: accent.onPrimary,
            primaryContainer: accent.primaryContainer,
            onPrimaryContainer: accent.onPrimaryContainer,
            surface: AppColors.surface,
            onSurface: accent.onSurface,
            onSurfaceVariant: accent.onSurfaceVariant,
            surfaceContainerLowest: AppColors.surface,
            surfaceContainerLow: AppColors.surface,
            surfaceContainer: AppColors.surfaceHigh,
            surfaceContainerHigh: AppColors.surfaceHigh,
            surfaceContainerHighest: AppColors.surfaceHigh,
            secondaryContainer: AppColors.surfaceHigh,
            onSecondaryContainer: accent.onSurface,
            outline: accent.outline,
            outlineVariant: AppColors.surfaceHigh,
          ),
          scaffoldBackgroundColor: AppColors.surface,
          bottomSheetTheme: const BottomSheetThemeData(
            backgroundColor: AppColors.surface,
            modalBackgroundColor: AppColors.surface,
            surfaceTintColor: Colors.transparent,
          ),
          dividerTheme: const DividerThemeData(color: AppColors.surfaceHigh),
          textTheme: theme.textTheme.apply(
            bodyColor: accent.onSurface,
            displayColor: accent.onSurface,
          ),
        ),
        child: Material(
          color: backgroundColor ?? AppColors.surface,
          child: child,
        ),
      ),
    );
  }
}

/// Bottom-sheet theme for drawers: the sheet container itself (including the
/// drag-handle area above drawer content) uses the drawer surface token, so
/// there is no seam between the sheet chrome and the drawer content. Handle
/// and focus ring derive from the user's accent.
M3EBottomSheetTheme appDrawerBottomSheetTheme(BuildContext context) {
  final accent = AppColors.darkAccentScheme(
    Theme.of(context).colorScheme.primary,
  );
  return M3ETheme.of(context).bottomSheetTheme.copyWith(
    colors: M3EBottomSheetColors(
      containerColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      handleColor: accent.onSurfaceVariant,
      focusRingColor: accent.primary,
    ),
  );
}
