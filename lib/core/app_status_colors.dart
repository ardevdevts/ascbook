import 'package:material_ui/material_ui.dart';

/// Fixed semantic colors for reading status pills.
///
/// Dynamic color tints the app accent, but a status keeps its meaning: green is
/// finished, red is abandoned. These values therefore never derive from the
/// color scheme.
class AppStatusColors extends ThemeExtension<AppStatusColors> {
  final Color unreadBackground;
  final Color unreadForeground;
  final Color readingBackground;
  final Color readingForeground;
  final Color finishedBackground;
  final Color finishedForeground;
  final Color abandonedBackground;
  final Color abandonedForeground;

  const AppStatusColors({
    required this.unreadBackground,
    required this.unreadForeground,
    required this.readingBackground,
    required this.readingForeground,
    required this.finishedBackground,
    required this.finishedForeground,
    required this.abandonedBackground,
    required this.abandonedForeground,
  });

  static const light = AppStatusColors(
    unreadBackground: Color(0xFFE8E8ED),
    unreadForeground: Color(0xFF5C5C66),
    readingBackground: Color(0xFFDCE7F5),
    readingForeground: Color(0xFF27476E),
    finishedBackground: Color(0xFFDCF3E2),
    finishedForeground: Color(0xFF1E6B38),
    abandonedBackground: Color(0xFFFCE3E0),
    abandonedForeground: Color(0xFFA02A22),
  );

  static const dark = AppStatusColors(
    unreadBackground: Color(0xFF282832),
    unreadForeground: Color(0xFFA6A6B2),
    readingBackground: Color(0xFF1E2F47),
    readingForeground: Color(0xFFA9C4E4),
    finishedBackground: Color(0xFF14311F),
    finishedForeground: Color(0xFF7DDC9E),
    abandonedBackground: Color(0xFF3A1D1B),
    abandonedForeground: Color(0xFFF09A92),
  );

  static AppStatusColors of(BuildContext context) =>
      Theme.of(context).extension<AppStatusColors>()!;

  @override
  AppStatusColors copyWith({
    Color? unreadBackground,
    Color? unreadForeground,
    Color? readingBackground,
    Color? readingForeground,
    Color? finishedBackground,
    Color? finishedForeground,
    Color? abandonedBackground,
    Color? abandonedForeground,
  }) {
    return AppStatusColors(
      unreadBackground: unreadBackground ?? this.unreadBackground,
      unreadForeground: unreadForeground ?? this.unreadForeground,
      readingBackground: readingBackground ?? this.readingBackground,
      readingForeground: readingForeground ?? this.readingForeground,
      finishedBackground: finishedBackground ?? this.finishedBackground,
      finishedForeground: finishedForeground ?? this.finishedForeground,
      abandonedBackground: abandonedBackground ?? this.abandonedBackground,
      abandonedForeground: abandonedForeground ?? this.abandonedForeground,
    );
  }

  @override
  AppStatusColors lerp(ThemeExtension<AppStatusColors>? other, double t) {
    if (other is! AppStatusColors) return this;
    return other;
  }
}
