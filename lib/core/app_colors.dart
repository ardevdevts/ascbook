import 'package:material_ui/material_ui.dart';

/// Fixed custom color tokens (Linear-inspired), independent of the platform
/// color scheme and dynamic color.
///
/// This is the seed palette for the custom theme: elements migrate onto
/// these tokens one at a time, starting with the compact navigation bar.
/// Values never derive from `ColorScheme`, seed colors, or Material You.
abstract final class AppColors {
  /// Primary surface: near-black charcoal.
  static const Color surface = Color(0xFF1A1A1A);

  /// Primary content on [surface].
  static const Color onSurface = Color(0xFFFFFFFF);

  /// Secondary content on [surface] (white at 64%).
  static const Color onSurfaceMuted = Color(0xA3FFFFFF);

  /// Background of the active/selected element: inverted surface.
  static const Color activeBackground = onSurface;

  /// Content on [activeBackground].
  static const Color activeForeground = surface;

  /// Focus indicator on [surface].
  static const Color focusRing = onSurface;
}
