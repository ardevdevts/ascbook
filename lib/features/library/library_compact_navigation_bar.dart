import 'dart:math' as math;
import 'dart:ui' show SemanticsRole;

import 'package:inspire_blur/inspire_blur.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import '../../core/app_icons.dart';
import '../../core/m3_motion.dart';
import '../../l10n/strings.dart';

/// Floating compact navigation pill with an optional FAB beside it.
class LibraryCompactNavigationBar extends StatelessWidget {
  const LibraryCompactNavigationBar({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    this.fab,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final Widget? fab;

  static const Key pillKey = ValueKey('library-compact-navigation-pill');

  static final InspireBlurConfig _blurConfig = InspireBlurConfig.solid(
    sigma: 10,
  );
  static const double _pillTintOpacity = 0.72;
  static const double _rimStrokeWidth = 1;

  static List<BoxShadow> _pillShadows(ColorScheme scheme, bool isDark) {
    final shadowTint = Color.alphaBlend(
      scheme.primary.withValues(alpha: isDark ? 0.16 : 0.20),
      scheme.shadow,
    );
    return [
      BoxShadow(
        color: shadowTint.withValues(alpha: isDark ? 0.32 : 0.10),
        blurRadius: 2,
        offset: const Offset(0, 1),
      ),
      BoxShadow(
        color: shadowTint.withValues(alpha: isDark ? 0.42 : 0.16),
        blurRadius: 8,
        spreadRadius: -1,
        offset: const Offset(0, 3),
      ),
      BoxShadow(
        color: shadowTint.withValues(alpha: isDark ? 0.50 : 0.22),
        blurRadius: 24,
        spreadRadius: -2,
        offset: const Offset(0, 10),
      ),
    ];
  }

  static const List<({IconData icon, String label})> _destinations = [
    (icon: AppIcons.library, label: AppStrings.libraryTitle),
    (icon: AppIcons.search, label: AppStrings.searchTab),
    (icon: AppIcons.graph, label: AppStrings.statistics),
  ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      left: false,
      right: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: LayoutBuilder(
          builder: (context, constraints) {
            const double fabSize = 56;
            const double fabGap = 8;
            const double barHeight = 64;
            const double barPadding = 8;
            const double minTouchTarget = 48;
            final double barWidth = math.max(
              0,
              math.min(264.0, constraints.maxWidth - fabSize - fabGap),
            );
            final double innerWidth = math.max(0, barWidth - barPadding * 2);
            final double maxActiveWidth = math.max(
              minTouchTarget,
              innerWidth - minTouchTarget * (_destinations.length - 1),
            );
            final m3eTheme = M3ETheme.of(context);
            final navTheme = m3eTheme.navigationBarTheme;
            final scheme = Theme.of(context).colorScheme;
            final isDark = scheme.brightness == Brightness.dark;
            final shape = navTheme.containerShape(M3ENavBarShapeFamily.round);
            final textTheme = Theme.of(context).textTheme;
            final labelStyle =
                textTheme.labelMediumEmphasized ?? textTheme.labelMedium;
            double maxLabelWidth = 0;
            for (final destination in _destinations) {
              final painter = TextPainter(
                text: TextSpan(text: destination.label, style: labelStyle),
                textDirection: Directionality.of(context),
                textScaler: MediaQuery.textScalerOf(context),
                maxLines: 1,
              )..layout();
              maxLabelWidth = math.max(maxLabelWidth, painter.width);
              painter.dispose();
            }
            final double preferredInset = navTheme.horizontalIndicatorInset;
            final double requiredInset =
                (maxActiveWidth -
                    navTheme.iconSize -
                    navTheme.horizontalIconLabelGap -
                    maxLabelWidth) /
                2;
            final double activeInset = math.max(
              0,
              math.min(preferredInset, requiredInset),
            );
            return Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  width: barWidth,
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      shape: shape,
                      shadows: _pillShadows(scheme, isDark),
                    ),
                    child: Material(
                      key: pillKey,
                      color: Colors.transparent,
                      elevation: 0,
                      shape: shape,
                      clipBehavior: Clip.antiAlias,
                      child: SizedBox(
                        height: barHeight,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Positioned.fill(
                              child: Inspire.backdropBlur(
                                config: _blurConfig,
                                clipBehavior: Clip.antiAlias,
                                useRepaintBoundary: true,
                              ),
                            ),
                            Positioned.fill(
                              child: ColoredBox(
                                color: navTheme
                                    .containerColor(m3eTheme.colorScheme)
                                    .withValues(alpha: _pillTintOpacity),
                              ),
                            ),
                            Positioned.fill(
                              child: IgnorePointer(
                                child: CustomPaint(
                                  painter: _PillRimPainter(
                                    shape: shape,
                                    highlight: Colors.white.withValues(
                                      alpha: isDark ? 0.20 : 0.72,
                                    ),
                                    shade: scheme.outlineVariant.withValues(
                                      alpha: isDark ? 0.24 : 0.45,
                                    ),
                                    strokeWidth: _rimStrokeWidth,
                                  ),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: barPadding,
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceEvenly,
                                children: [
                                  for (var i = 0; i < _destinations.length; i++)
                                    ConstrainedBox(
                                      constraints: BoxConstraints(
                                        minWidth: minTouchTarget,
                                        maxWidth: i == selectedIndex
                                            ? maxActiveWidth
                                            : minTouchTarget,
                                      ),
                                      child: _CompactNavigationDestination(
                                        icon: _destinations[i].icon,
                                        label: _destinations[i].label,
                                        selected: i == selectedIndex,
                                        activeInset: activeInset,
                                        onTap: () => onDestinationSelected(i),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: fabGap),
                if (fab != null) fab! else const SizedBox(width: fabSize),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CompactNavigationDestination extends StatelessWidget {
  const _CompactNavigationDestination({
    required this.icon,
    required this.label,
    required this.selected,
    required this.activeInset,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final double activeInset;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final navTheme = M3ETheme.of(context).navigationBarTheme;
    final bool animate = !MediaQuery.disableAnimationsOf(context);
    final double inactiveInset = math.max(0, (48 - navTheme.iconSize) / 2);
    return Semantics(
      role: SemanticsRole.tab,
      selected: selected,
      label: label,
      onTap: onTap,
      child: M3ETappable(
        onTap: onTap,
        focusOverlay: false,
        semanticButton: false,
        excludeSemantics: true,
        builder: (context, state) {
          final double layerOpacity = state.pressed
              ? navTheme.pressedOpacity
              : state.focused
              ? navTheme.focusOpacity
              : state.hovered
              ? navTheme.hoverOpacity
              : 0;
          return SpringAnimated(
            value: selected ? 1 : 0,
            spring: M3Motion.spatialFast,
            animate: animate,
            builder: (context, progress, _) {
              final double expansion = selected
                  ? progress.clamp(0.0, 1.0)
                  : 0.0;
              final Color contentColor = selected
                  ? scheme.onSecondaryContainer
                  : scheme.onSurfaceVariant;
              final Color background = selected
                  ? Color.alphaBlend(
                      scheme.onSecondaryContainer.withValues(
                        alpha: layerOpacity,
                      ),
                      scheme.secondaryContainer,
                    )
                  : scheme.onSecondaryContainer.withValues(alpha: layerOpacity);
              final Widget content = Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: navTheme.iconSize, color: contentColor),
                  if (selected)
                    Flexible(
                      child: ClipRect(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          widthFactor: expansion,
                          child: Padding(
                            padding: EdgeInsets.only(
                              left: navTheme.horizontalIconLabelGap,
                            ),
                            child: Text(
                              label,
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  (textTheme.labelMediumEmphasized ??
                                          textTheme.labelMedium)
                                      ?.copyWith(color: contentColor),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
              final bool isDark = scheme.brightness == Brightness.dark;
              Widget pill = Container(
                height: navTheme.horizontalIndicatorHeight,
                padding: EdgeInsets.symmetric(
                  horizontal: selected ? activeInset : inactiveInset,
                ),
                decoration: ShapeDecoration(
                  color: background,
                  shape: const StadiumBorder(),
                  shadows: selected
                      ? [
                          BoxShadow(
                            color: scheme.shadow.withValues(
                              alpha: isDark ? 0.28 : 0.12,
                            ),
                            blurRadius: 6,
                            spreadRadius: -1,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: content,
              );
              if (state.focused) {
                pill = DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: ShapeDecoration(
                    shape: StadiumBorder(
                      side: BorderSide(
                        color: scheme.secondary,
                        width: navTheme.focusRingThickness,
                      ),
                    ),
                  ),
                  child: pill,
                );
              }
              return SizedBox(
                height: 48,
                child: Center(widthFactor: 1, child: pill),
              );
            },
          );
        },
      ),
    );
  }
}

class _PillRimPainter extends CustomPainter {
  const _PillRimPainter({
    required this.shape,
    required this.highlight,
    required this.shade,
    required this.strokeWidth,
  });

  final ShapeBorder shape;
  final Color highlight;
  final Color shade;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(strokeWidth / 2);
    final path = shape.getOuterPath(rect, textDirection: TextDirection.ltr);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        stops: const [0.0, 0.45, 1.0],
        colors: [
          highlight,
          highlight.withValues(alpha: highlight.a * 0.35),
          shade,
        ],
      ).createShader(rect);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_PillRimPainter oldDelegate) =>
      oldDelegate.shape != shape ||
      oldDelegate.highlight != highlight ||
      oldDelegate.shade != shade ||
      oldDelegate.strokeWidth != strokeWidth;
}
