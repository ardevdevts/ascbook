import 'dart:math' as math;
import 'dart:ui' show SemanticsRole;

import 'package:inspire_blur/inspire_blur.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import '../../core/app_colors.dart';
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
  static const double _pillTintOpacity = 0.88;
  static const double _iconSize = 24;
  static const double _horizontalIndicatorInset = 16;
  static const double _horizontalIconLabelGap = 4;
  static const ShapeBorder _pillShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(44)),
  );

  static const List<({AppIconData icon, String label})> _destinations = [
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
            const double barPadding = 4;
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
            const shape = _pillShape;
            final tintColor = AppColors.raisedColor(
              Theme.of(context).colorScheme,
            ).withValues(alpha: _pillTintOpacity);
            final textTheme = Theme.of(context).textTheme;
            final labelStyle =
                textTheme.labelMediumEmphasized ?? textTheme.labelMedium;
            final labelWidths = <double>[];
            double maxLabelWidth = 0;
            for (final destination in _destinations) {
              final painter = TextPainter(
                text: TextSpan(text: destination.label, style: labelStyle),
                textDirection: Directionality.of(context),
                textScaler: MediaQuery.textScalerOf(context),
                maxLines: 1,
              )..layout();
              labelWidths.add(painter.width);
              maxLabelWidth = math.max(maxLabelWidth, painter.width);
              painter.dispose();
            }
            const double preferredInset = _horizontalIndicatorInset;
            final double requiredInset =
                (maxActiveWidth -
                    _iconSize -
                    _horizontalIconLabelGap -
                    maxLabelWidth) /
                2;
            final double activeInset = math.max(
              0,
              math.min(preferredInset, requiredInset),
            );
            final double selectedLabelWidth = labelWidths[selectedIndex];
            final double naturalActiveWidth =
                activeInset * 2 +
                _iconSize +
                _horizontalIconLabelGap +
                selectedLabelWidth;
            // Keep the destination spacing from the original 8px-inset
            // space-evenly layout, and let the active pill absorb the outer
            // padding instead.
            const double originalOuterPadding = 8;
            final double itemGap = math.max(
              0,
              (barWidth -
                      originalOuterPadding * 2 -
                      minTouchTarget * (_destinations.length - 1) -
                      naturalActiveWidth) /
                  (_destinations.length + 1),
            );
            final double activeWidth = math.max(
              minTouchTarget,
              innerWidth -
                  minTouchTarget * (_destinations.length - 1) -
                  itemGap * (_destinations.length - 1),
            );
            return Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  width: barWidth,
                  child: Material(
                    key: pillKey,
                    color: Colors.transparent,
                    elevation: 3,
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
                          Positioned.fill(child: ColoredBox(color: tintColor)),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: barPadding,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                for (var i = 0; i < _destinations.length; i++)
                                  SizedBox(
                                    width: i == selectedIndex
                                        ? activeWidth
                                        : minTouchTarget,
                                    height: barHeight - barPadding * 2,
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

  final AppIconData icon;
  final String label;
  final bool selected;
  final double activeInset;
  final VoidCallback onTap;

  static const double _iconSize = 24;
  static const double _indicatorHeight = 56;
  static const double _iconLabelGap = 4;
  static const double _focusRingThickness = 3;
  static const double _hoverOpacity = 0.08;
  static const double _focusOpacity = 0.1;
  static const double _pressedOpacity = 0.1;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = AppColors.accentFor(theme.colorScheme);
    final textTheme = theme.textTheme;
    final bool animate = !MediaQuery.disableAnimationsOf(context);
    final double inactiveInset = math.max(0, (48 - _iconSize) / 2);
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
              ? _pressedOpacity
              : state.focused
              ? _focusOpacity
              : state.hovered
              ? _hoverOpacity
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
                  ? accent.onSurface
                  : accent.onSurfaceVariant;
              final Color background = selected
                  ? Color.alphaBlend(
                      accent.onSurface.withValues(alpha: layerOpacity),
                      AppColors.activeColor(theme.colorScheme),
                    )
                  : accent.onSurface.withValues(alpha: layerOpacity);
              final Widget content = Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AppIcon(icon, size: _iconSize, color: contentColor),
                  if (selected)
                    Flexible(
                      child: ClipRect(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          widthFactor: expansion,
                          child: Padding(
                            padding: const EdgeInsets.only(left: _iconLabelGap),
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
              Widget pill = Container(
                width: double.infinity,
                height: _indicatorHeight,
                padding: EdgeInsets.symmetric(
                  horizontal: selected ? activeInset : inactiveInset,
                ),
                decoration: ShapeDecoration(
                  color: background,
                  shape: const StadiumBorder(),
                ),
                child: content,
              );
              if (state.focused) {
                pill = DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: ShapeDecoration(
                    shape: StadiumBorder(
                      side: BorderSide(
                        color: accent.primary,
                        width: _focusRingThickness,
                      ),
                    ),
                  ),
                  child: pill,
                );
              }
              return pill;
            },
          );
        },
      ),
    );
  }
}
