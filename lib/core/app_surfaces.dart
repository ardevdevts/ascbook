import 'package:material_ui/material_ui.dart';

/// Tonal elevation surface scale and floating surface tokens.
///
/// Neutral surfaces are static so dynamic color only tints the accent.
/// Steps get lighter as the surface sits higher; that lightness is what
/// creates depth in a dark UI (shadows disappear on near-black).
class AppSurfaces extends ThemeExtension<AppSurfaces> {
  final Color bg; // lowest: app background
  final Color surface1; // sidebar, app bar (chrome plane)
  final Color surface2; // cards, inputs, compact floating base
  final Color surface3; // hovered cards, menus, dialogs
  final Color surface4; // popover containers
  final Color hairline; // 1px separator

  /// Solid fill for compact floating chrome (navigation pill, FAB).
  final Color glassFill;

  /// Solid fill for floating panels (extra-options panel, menus, dialogs).
  final Color glassPanel;

  /// Hairline border for compact floating chrome.
  final Color glassBorder;

  /// Hairline border for floating panels.
  final Color glassPanelBorder;

  /// Shadow for compact floating chrome.
  final List<BoxShadow> glassShadow;

  /// Shadow for floating panels.
  final List<BoxShadow> glassPanelShadow;

  const AppSurfaces({
    required this.bg,
    required this.surface1,
    required this.surface2,
    required this.surface3,
    required this.surface4,
    required this.hairline,
    required this.glassFill,
    required this.glassPanel,
    required this.glassBorder,
    required this.glassPanelBorder,
    required this.glassShadow,
    required this.glassPanelShadow,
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
    Color? glassFill,
    Color? glassPanel,
    Color? glassBorder,
    Color? glassPanelBorder,
    List<BoxShadow>? glassShadow,
    List<BoxShadow>? glassPanelShadow,
  }) {
    return AppSurfaces(
      bg: bg ?? this.bg,
      surface1: surface1 ?? this.surface1,
      surface2: surface2 ?? this.surface2,
      surface3: surface3 ?? this.surface3,
      surface4: surface4 ?? this.surface4,
      hairline: hairline ?? this.hairline,
      glassFill: glassFill ?? this.glassFill,
      glassPanel: glassPanel ?? this.glassPanel,
      glassBorder: glassBorder ?? this.glassBorder,
      glassPanelBorder: glassPanelBorder ?? this.glassPanelBorder,
      glassShadow: glassShadow ?? this.glassShadow,
      glassPanelShadow: glassPanelShadow ?? this.glassPanelShadow,
    );
  }

  @override
  AppSurfaces lerp(ThemeExtension<AppSurfaces>? other, double t) {
    if (other is! AppSurfaces) return this;
    return other;
  }
}
