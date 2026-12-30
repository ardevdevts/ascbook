import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import 'app_colors.dart';
import 'app_drawer_theme.dart';

/// M3 Expressive filled surface.
///
/// Thin wrapper over [AppCard] used by screens that need a padded tonal panel.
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
    return AppCard(borderRadius: radius, padding: padding, child: child);
  }
}

/// Standard Material card with the app's flat taste: no elevation, optional
/// ink tap target, and the M3 card's default 16px content padding.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    this.color,
    this.borderRadius,
    this.padding,
    this.onPressed,
    this.width,
    this.height,
    this.border,
    required this.child,
  });

  final Color? color;
  final BorderRadiusGeometry? borderRadius;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onPressed;
  final double? width;
  final double? height;
  final BorderSide? border;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shape = RoundedRectangleBorder(
      borderRadius: borderRadius ?? BorderRadius.circular(12),
      side: border ?? BorderSide.none,
    );
    Widget content = Padding(
      padding: padding ?? const EdgeInsets.all(16),
      child: child,
    );
    if (onPressed != null) {
      content = InkWell(onTap: onPressed, customBorder: shape, child: content);
    }
    return Card(
      color: color ?? scheme.surfaceContainerLow,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: SizedBox(width: width, height: height, child: content),
    );
  }
}

/// Material 3 dialog shell.
///
/// Use inside [showDialog] builders for custom dialog content.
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
      backgroundColor: AppColors.sheetColor(Theme.of(context).colorScheme),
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

/// Pill-shaped search field decoration on the theme's highest surface
/// (remapped to `surfaceHigh` inside drawer themes), with a hairline accent
/// focus border.
InputDecoration appSearchDecoration(
  BuildContext context, {
  required String hintText,
  Widget? prefixIcon,
  Widget? suffixIcon,
}) {
  final theme = Theme.of(context);
  final scheme = theme.colorScheme;
  final pill = OutlineInputBorder(
    borderRadius: BorderRadius.circular(999),
    borderSide: BorderSide.none,
  );
  return InputDecoration(
    hintText: hintText,
    hintStyle: theme.textTheme.bodyLarge?.copyWith(
      color: scheme.onSurfaceVariant,
    ),
    filled: true,
    fillColor: scheme.surfaceContainerHighest,
    border: pill,
    enabledBorder: pill,
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(999),
      borderSide: BorderSide(color: scheme.primary.withValues(alpha: 0.6)),
    ),
    prefixIcon: prefixIcon == null
        ? null
        : SizedBox.square(dimension: 48, child: Center(child: prefixIcon)),
    suffixIcon: suffixIcon,
    contentPadding: const EdgeInsets.symmetric(vertical: 14),
  );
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
