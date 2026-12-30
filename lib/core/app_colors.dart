import 'package:material_ui/material_ui.dart';

/// Fixed custom color tokens (Linear-inspired), independent of the platform
/// color scheme and dynamic color.
///
/// Accent roles use a fixed monochrome accent: white in dark mode and
/// near-black in light mode. Selected/active states use a neutral
/// [activeColor] surface instead of the accent fill.
abstract final class AppColors {
  /// Fixed dark-mode accent: white.
  static const Color accent = Color(0xFFFFFFFF);

  /// Fixed light-mode accent: near-black, the readable monochrome counterpart
  /// to the white accent on light surfaces.
  static const Color lightAccent = Color(0xFF0F0F0F);

  /// Primary surface: near-black charcoal.
  static const Color surface = Color(0xFF0F0F0F);

  /// Raised surface one step above [surface]: drawer cards and panels
  /// sitting on the dark sheet background, and the library header.
  static const Color surfaceHigh = Color(0xFF1C1C1C);

  /// Selected/active state fill in dark mode: lighter than the surrounding
  /// dark surfaces so active items stand out without an accent-colored fill.
  static const Color activeDark = Color(0xFF2E2E30);

  /// Selected/active state fill in light mode: lighter than the light
  /// containers it sits on.
  static const Color activeLight = Color(0xFFFFFFFF);

  /// Scheme generated from the fixed monochrome accent for [brightness].
  static ColorScheme accentScheme(Brightness brightness) {
    final accentColor = accentForBrightness(brightness);
    final generated = ColorScheme.fromSeed(
      seedColor: accentColor,
      brightness: brightness,
      // Both accent seeds are achromatic, so keep every tonal role neutral
      // instead of letting tonalSpot introduce a tinted hue.
      dynamicSchemeVariant: DynamicSchemeVariant.neutral,
    );
    // Primary roles use the exact accent, never a tonal approximation.
    final content = onAccent(accentColor);
    final active = activeColor(generated);
    final onActive = generated.onSurface;
    return generated.copyWith(
      primary: accentColor,
      onPrimary: content,
      primaryContainer: active,
      onPrimaryContainer: onActive,
      secondaryContainer: active,
      onSecondaryContainer: onActive,
    );
  }

  /// Monochrome accent for [brightness]: white on dark, near-black on light.
  static Color accentForBrightness(Brightness brightness) =>
      brightness == Brightness.dark ? accent : lightAccent;

  /// Readable content color on top of [background]: whichever of white and
  /// [surface] has the higher contrast ratio.
  static Color onAccent(Color background) {
    final luminance = background.computeLuminance();
    final whiteContrast = 1.05 / (luminance + 0.05);
    final darkContrast =
        (luminance + 0.05) / (surface.computeLuminance() + 0.05);
    return whiteContrast >= darkContrast ? const Color(0xFFFFFFFF) : surface;
  }

  /// Selected/active state fill for [scheme]'s brightness: a lighter neutral
  /// surface than the background instead of the accent color.
  static Color activeColor(ColorScheme scheme) =>
      scheme.brightness == Brightness.dark ? activeDark : activeLight;

  /// Dark scheme generated from the fixed white accent.
  static ColorScheme darkAccentScheme() => accentScheme(Brightness.dark);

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
  /// dark surfaces in dark mode; in light mode the ambient scheme already
  /// carries the exact accent primaries.
  static ColorScheme accentFor(ColorScheme scheme) =>
      scheme.brightness == Brightness.dark ? darkAccentScheme() : scheme;
}
