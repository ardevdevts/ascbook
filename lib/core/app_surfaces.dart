import 'package:material_ui/material_ui.dart';

/// Tonal elevation surface scale.
///
/// Neutral surfaces are static so dynamic color only tints the accent.
/// Steps get lighter as the surface sits higher; that lightness is what
/// creates depth in a dark UI (shadows disappear on near-black).
class AppSurfaces extends ThemeExtension<AppSurfaces> {
  final Color bg; // lowest: app background
  final Color surface1; // sidebar, bottom nav (chrome plane)
  final Color surface2; // cards, inputs
  final Color surface3; // hovered cards, menus, dialogs
  final Color surface4; // FAB container, popovers
  final Color hairline; // 1px separator
  final Color coverOutline; // thin frame around book covers

  const AppSurfaces({
    required this.bg,
    required this.surface1,
    required this.surface2,
    required this.surface3,
    required this.surface4,
    required this.hairline,
    required this.coverOutline,
  });

  static AppSurfaces of(BuildContext context) =>
      Theme.of(context).extension<AppSurfaces>()!;

  @override
  AppSurfaces copyWith({
    Color? bg,
    Color? surface1,
    Color? surface2,
    Color? surface3,
    Color? surface4,
    Color? hairline,
    Color? coverOutline,
  }) {
    return AppSurfaces(
      bg: bg ?? this.bg,
      surface1: surface1 ?? this.surface1,
      surface2: surface2 ?? this.surface2,
      surface3: surface3 ?? this.surface3,
      surface4: surface4 ?? this.surface4,
      hairline: hairline ?? this.hairline,
      coverOutline: coverOutline ?? this.coverOutline,
    );
  }

  @override
  AppSurfaces lerp(ThemeExtension<AppSurfaces>? other, double t) {
    if (other is! AppSurfaces) return this;
    return other;
  }
}
