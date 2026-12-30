import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

/// Visual variant of [AppIconButton], mirroring the Material icon-button
/// family.
enum AppIconButtonVariant { standard, tonal, filled, outlined }

/// Container size of [AppIconButton] (visual sizes match the previous
/// M3 Expressive metrics: xs 32, sm 40, md 56, lg 96, xl 136).
enum AppIconButtonSize { xs, sm, md, lg, xl }

/// Background/foreground overrides for [AppIconButton].
@immutable
class AppIconButtonDecoration {
  const AppIconButtonDecoration({this.backgroundColor, this.foregroundColor});

  final WidgetStateProperty<Color?>? backgroundColor;
  final WidgetStateProperty<Color?>? foregroundColor;
}

/// Standard Material [IconButton] with variant/size conveniences.
///
/// Replaces the M3 Expressive icon button so colors come from the app
/// color scheme (fixed monochrome accent) instead of package tonal defaults.
/// Motion comes from Material's own ink/press feedback.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    this.onPressed,
    this.tooltip,
    this.variant = AppIconButtonVariant.standard,
    this.size = AppIconButtonSize.md,
    this.decoration,
    this.focusNode,
    this.autofocus = false,
    this.inflateHitTarget = true,
  });

  final Widget icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final AppIconButtonVariant variant;
  final AppIconButtonSize size;
  final AppIconButtonDecoration? decoration;
  final FocusNode? focusNode;
  final bool autofocus;

  /// Whether the tap target inflates to the platform minimum (48dp)
  /// beyond the visual container size.
  final bool inflateHitTarget;

  double get _container => switch (size) {
    AppIconButtonSize.xs => 32,
    AppIconButtonSize.sm => 40,
    AppIconButtonSize.md => 56,
    AppIconButtonSize.lg => 96,
    AppIconButtonSize.xl => 136,
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final visual = Size.square(_container);
    final style = ButtonStyle(
      minimumSize: WidgetStateProperty.all(visual),
      maximumSize: WidgetStateProperty.all(visual),
      fixedSize: WidgetStateProperty.all(visual),
      tapTargetSize: inflateHitTarget
          ? MaterialTapTargetSize.padded
          : MaterialTapTargetSize.shrinkWrap,
      shape: WidgetStateProperty.all(const CircleBorder()),
      foregroundColor: decoration?.foregroundColor,
      backgroundColor:
          decoration?.backgroundColor ??
          switch (variant) {
            AppIconButtonVariant.tonal => WidgetStatePropertyAll(
              scheme.secondaryContainer,
            ),
            AppIconButtonVariant.filled => WidgetStatePropertyAll(
              scheme.primary,
            ),
            _ => null,
          },
      side: variant == AppIconButtonVariant.outlined
          ? WidgetStatePropertyAll(BorderSide(color: scheme.outlineVariant))
          : null,
    );
    return switch (variant) {
      AppIconButtonVariant.filled => IconButton.filled(
        icon: icon,
        onPressed: onPressed,
        tooltip: tooltip,
        style: style,
        focusNode: focusNode,
        autofocus: autofocus,
      ),
      AppIconButtonVariant.tonal => IconButton.filledTonal(
        icon: icon,
        onPressed: onPressed,
        tooltip: tooltip,
        style: style,
        focusNode: focusNode,
        autofocus: autofocus,
      ),
      AppIconButtonVariant.outlined => IconButton.outlined(
        icon: icon,
        onPressed: onPressed,
        tooltip: tooltip,
        style: style,
        focusNode: focusNode,
        autofocus: autofocus,
      ),
      AppIconButtonVariant.standard => IconButton(
        icon: icon,
        onPressed: onPressed,
        tooltip: tooltip,
        style: style,
        focusNode: focusNode,
        autofocus: autofocus,
      ),
    };
  }
}
