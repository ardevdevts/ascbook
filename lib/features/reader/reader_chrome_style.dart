import 'dart:math' as math;

import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import '../settings/app_settings.dart';

/// Minimum WCAG contrast ratio for small reader chrome text.
const double kReaderMutedMinContrast = 4.5;

/// Title style for reader sheets and dialogs.
TextStyle readerSheetTitleStyle(ThemeData theme) =>
    theme.textTheme.headlineSmallEmphasized ??
    theme.textTheme.headlineSmall ??
    const TextStyle();

/// A muted variant of [foreground] on [background] that still meets
/// [minContrast] against the background.
Color readerMutedColorFor(
  Color foreground,
  Color background, {
  double minContrast = kReaderMutedMinContrast,
}) {
  if (_contrastRatio(foreground, background) < minContrast) {
    return foreground;
  }
  for (var t = 0.35; t > 0; t -= 0.02) {
    final candidate = Color.lerp(foreground, background, t)!;
    if (_contrastRatio(candidate, background) >= minContrast) {
      return candidate;
    }
  }
  return foreground;
}

/// A muted text color for [colors] that keeps at least [minContrast] contrast
/// against the reader background.
Color readerMutedTextColor(
  ReaderColors colors, {
  double minContrast = kReaderMutedMinContrast,
}) => readerMutedColorFor(
  colors.foregroundColor,
  colors.backgroundColor,
  minContrast: minContrast,
);

double _contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}
