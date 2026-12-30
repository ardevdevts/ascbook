import 'package:material_ui/material_ui.dart';

import '../../core/app_colors.dart';

/// Flat backdrop behind the Library app bar and browse tabs.
///
/// A single solid [AppColors.surfaceHigh] block in both app modes — no
/// gradient, glow, or blur — one step lighter than the content panel below
/// it. The painted area extends 24px below the tab row so the library
/// content panel's rounded top corners reveal it.
class LibraryHeaderBackdrop extends StatelessWidget {
  const LibraryHeaderBackdrop({super.key});

  static const double _appBarHeight = 64;
  static const double _tabStripHeight = 52;
  static const double _cornerBleed = 24;

  /// Height the backdrop needs to cover the status bar inset, app bar, tab
  /// strip, and the corner bleed behind the library content panel.
  static double heightFor(BuildContext context) =>
      MediaQuery.paddingOf(context).top +
      _appBarHeight +
      _tabStripHeight +
      _cornerBleed;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ColoredBox(
        color: AppColors.headerColor(Theme.of(context).colorScheme),
      ),
    );
  }
}
