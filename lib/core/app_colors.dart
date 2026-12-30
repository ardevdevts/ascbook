import 'package:material_ui/material_ui.dart';

/// Fixed custom color tokens (Linear-inspired), independent of the platform
/// color scheme and dynamic color.
///
/// This is the seed palette for the custom theme: elements migrate onto
/// these tokens one at a time, starting with the compact navigation bar.
/// Surface neutrals are fixed; accent roles (primary, active, focus) are
/// derived from the user's selected accent color via [darkAccentScheme]
/// instead of hardcoding white.
abstract final class AppColors {
  /// Primary surface: near-black charcoal.
  static const Color surface = Color(0xFF0F0F0F);

  /// Secondary content on [surface] (white at 64%).
  static const Color onSurfaceMuted = Color(0xA3FFFFFF);

  /// Raised surface one step above [surface]: drawer cards and panels
  /// sitting on the dark sheet background, and the library header.
  static const Color surfaceHigh = Color(0xFF1C1C1C);

  /// Scheme generated from the user's accent color.
  ///
  /// Achromatic seeds (white, black, grays) use the neutral variant:
  /// tonalSpot would otherwise assign them a saturated hue (a white seed
  /// generates celeste primaries), which is never what was picked.
  static ColorScheme accentScheme(Color seed, Brightness brightness) {
    // Derived primaries of achromatic accents carry a slight tint
    // (saturation up to ~0.15), so the threshold sits above pure gray.
    final achromatic = HSLColor.fromColor(seed).saturation < 0.18;
    final generated = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
      dynamicSchemeVariant: achromatic
          ? DynamicSchemeVariant.neutral
          : DynamicSchemeVariant.tonalSpot,
    );
    // Primary roles use the exact picked color, never a tonal approximation
    // of it (a white seed otherwise generates celeste primaries).
    final onAccent = AppColors.onAccent(seed);
    return generated.copyWith(
      primary: seed,
      onPrimary: onAccent,
      primaryContainer: seed,
      onPrimaryContainer: onAccent,
    );
  }

  /// Readable content color on top of [accent] itself.
  static Color onAccent(Color accent) =>
      ThemeData.estimateBrightnessForColor(accent) == Brightness.dark
      ? const Color(0xFFFFFFFF)
      : surface;

  /// Dark scheme generated from the user's accent color.
  ///
  /// Dark surfaces (navigation pill, sheets, dialogs) render in both app
  /// modes, so their accent and neutral roles come from this dark variant
  /// rather than the possibly-light ambient scheme.
  static ColorScheme darkAccentScheme(Color seed) =>
      accentScheme(seed, Brightness.dark);

  /// Sheet/app surface for [scheme]'s brightness: the fixed dark surface in
  /// dark mode, the scheme's low container in light mode.
  static Color sheetColor(ColorScheme scheme) =>
      scheme.brightness == Brightness.dark
      ? surface
      : scheme.surfaceContainerLow;

  /// Raised surface one step above [sheetColor] (drawer cards, header,
  /// floating pill): the fixed high surface in dark mode, the scheme's
  /// high container in light mode.
  static Color raisedColor(ColorScheme scheme) =>
      scheme.brightness == Brightness.dark
      ? surfaceHigh
      : scheme.surfaceContainerHighest;

  /// Header surface: [raisedColor] in both modes (the library header sits
  /// one step above the content panel in dark mode and reads as the app-bar
  /// container in light mode).
  static Color headerColor(ColorScheme scheme) => raisedColor(scheme);

  /// Accent scheme matching [scheme]'s brightness: the dark variant drives
  /// dark islands in dark mode; in light mode the ambient scheme already
  /// carries the exact accent primaries.
  static ColorScheme accentFor(ColorScheme scheme) =>
      scheme.brightness == Brightness.dark
      ? darkAccentScheme(scheme.primary)
      : scheme;
}
