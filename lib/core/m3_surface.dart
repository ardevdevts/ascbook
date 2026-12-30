import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import 'app_colors.dart';
import 'app_drawer_theme.dart';

/// M3 Expressive filled surface.
///
/// Thin wrapper over [M3ECard] used by screens that need a padded tonal panel.
class M3Surface extends StatelessWidget {
  const M3Surface({
    super.key,
    required this.child,
    this.compact = false,
    this.shape = BoxShape.rectangle,
    this.borderRadius,
    this.padding,
    this.repaintBoundary = true,
  }) : assert(
         shape == BoxShape.circle || borderRadius != null,
         'Rounded surfaces need a borderRadius.',
       );

  final Widget child;
  final bool compact;
  final BoxShape shape;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;
  final bool repaintBoundary;

  @override
  Widget build(BuildContext context) {
    final radius = shape == BoxShape.circle
        ? BorderRadius.circular(999)
        : borderRadius!;
    return M3ECard(
      variant: M3ECardVariant.filled,
      borderRadius: radius,
      padding: padding,
      child: child,
    );
  }
}

/// Material 3 dialog shell.
///
/// Use inside [showDialog] builders for custom dialog content. New code should
/// prefer [M3EDialog.show].
class M3Dialog extends StatelessWidget {
  const M3Dialog({
    super.key,
    required this.child,
    this.padding,
    this.insetPadding = const EdgeInsets.symmetric(
      horizontal: 28,
      vertical: 24,
    ),
    this.maxWidth = 480,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsets insetPadding;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 3,
      insetPadding: insetPadding,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: AppDrawerTheme(
          child: padding == null
              ? child
              : Padding(padding: padding!, child: child),
        ),
      ),
    );
  }
}

/// Shows a modal M3 Expressive bottom sheet.
Future<T?> showM3Sheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useSafeArea = false,
  BoxConstraints? constraints,
  M3EBottomSheetValue initialValue = M3EBottomSheetValue.collapsed,
  M3EBottomSheetTheme? theme,
}) {
  return M3EBottomSheet.show<T>(
    context,
    builder: (sheetContext) =>
        Material(type: MaterialType.transparency, child: builder(sheetContext)),
    expandToFullScreen: isScrollControlled,
    initialValue: initialValue,
    theme: theme,
  );
}
