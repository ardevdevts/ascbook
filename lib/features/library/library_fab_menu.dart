import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import '../../core/app_colors.dart';
import '../../core/app_icons.dart';

/// A single action shown when [LibraryFabMenu] is open.
typedef LibraryFabMenuItem = ({
  AppIconData icon,
  String label,
  VoidCallback? onPressed,
});

/// Custom FAB menu styled with the fixed [AppColors] tokens, matching the
/// compact navigation pill beside it: raised surface, on-surface content, and
/// Material elevation instead of custom shadows.
class LibraryFabMenu extends StatefulWidget {
  const LibraryFabMenu({super.key, required this.items});

  /// Menu actions, nearest the FAB first.
  final List<LibraryFabMenuItem> items;

  @override
  State<LibraryFabMenu> createState() => _LibraryFabMenuState();
}

class _LibraryFabMenuState extends State<LibraryFabMenu> {
  static const double _fabSize = 64;
  final GlobalKey _fabKey = GlobalKey();
  final OverlayPortalController _portal = OverlayPortalController();
  bool _open = false;

  void _toggle() => _open ? _close() : _openMenu();

  void _openMenu() {
    setState(() => _open = true);
    _portal.show();
  }

  void _close() {
    if (!_open) return;
    setState(() => _open = false);
    _portal.hide();
  }

  void _onItemTap(LibraryFabMenuItem item) {
    final onPressed = item.onPressed;
    if (onPressed == null) return;
    _close();
    onPressed();
  }

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.accentFor(Theme.of(context).colorScheme);
    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: _buildOverlay,
      child: KeyedSubtree(
        key: _fabKey,
        child: Semantics(
          button: true,
          expanded: _open,
          label: 'Toggle menu',
          child: Material(
            color: AppColors.raisedColor(Theme.of(context).colorScheme),
            elevation: 3,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _toggle,
              splashColor: accent.onSurface.withValues(alpha: 0.12),
              highlightColor: accent.onSurface.withValues(alpha: 0.08),
              hoverColor: accent.onSurface.withValues(alpha: 0.08),
              focusColor: accent.onSurface.withValues(alpha: 0.12),
              child: SizedBox.square(
                dimension: _fabSize,
                child: Center(
                  child: AppIcon(
                    _open ? AppIcons.close : AppIcons.add,
                    color: accent.onSurface,
                    size: 24,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOverlay(BuildContext context) {
    final animate = !MediaQuery.disableAnimationsOf(context);
    final labelStyle = Theme.of(context).textTheme.titleMedium;
    final items = widget.items.reversed.toList();
    final fabBox = _fabKey.currentContext?.findRenderObject() as RenderBox?;
    final fabTopLeft = fabBox?.localToGlobal(Offset.zero) ?? Offset.zero;
    final fabSize = fabBox?.size ?? const Size.square(_fabSize);
    final screen = MediaQuery.sizeOf(context);
    final right = screen.width - (fabTopLeft.dx + fabSize.width);
    final bottom = screen.height - fabTopLeft.dy + 8;
    return Focus(
      autofocus: true,
      child: CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
        child: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _close,
              child: const SizedBox.expand(),
            ),
            Positioned(
              right: right,
              bottom: bottom,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    if (i > 0) const SizedBox(height: 4),
                    _menuItem(items[i], labelStyle, animate),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _menuItem(
    LibraryFabMenuItem item,
    TextStyle? labelStyle,
    bool animate,
  ) {
    final accent = AppColors.accentFor(Theme.of(context).colorScheme);
    final enabled = item.onPressed != null;
    final contentColor = enabled ? accent.onSurface : accent.onSurfaceVariant;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: animate ? 0 : 1, end: 1),
      duration: Duration(milliseconds: animate ? 180 : 0),
      curve: Curves.easeOut,
      builder: (context, t, child) {
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1 - t) * 8),
            child: child,
          ),
        );
      },
      child: Material(
        color: AppColors.raisedColor(Theme.of(context).colorScheme),
        elevation: 3,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? () => _onItemTap(item) : null,
          splashColor: accent.onSurface.withValues(alpha: 0.12),
          highlightColor: accent.onSurface.withValues(alpha: 0.08),
          hoverColor: accent.onSurface.withValues(alpha: 0.08),
          focusColor: accent.onSurface.withValues(alpha: 0.12),
          child: SizedBox(
            height: 56,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppIcon(item.icon, color: contentColor, size: 24),
                  const SizedBox(width: 8),
                  Text(
                    item.label,
                    style: labelStyle?.copyWith(color: contentColor),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
