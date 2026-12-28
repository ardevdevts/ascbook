import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart' hide CornerRounding, RoundedPolygon;

/// M3 Expressive list row with a trailing [M3ESwitch].
///
/// Drop-in replacement for [SwitchListTile] in settings and reader sheets.
class M3SwitchTile extends StatelessWidget {
  const M3SwitchTile({
    super.key,
    required this.title,
    this.subtitle,
    this.secondary,
    required this.value,
    required this.onChanged,
    this.contentPadding,
    this.controlAffinity,
  });

  final Widget title;
  final Widget? subtitle;
  final Widget? secondary;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final EdgeInsetsGeometry? contentPadding;
  final ListTileControlAffinity? controlAffinity;

  String _text(Widget? widget) {
    if (widget is Text) return widget.data ?? '';
    return '';
  }

  @override
  Widget build(BuildContext context) {
    return M3EListItem(
      headline: _text(title),
      supportingText: subtitle == null ? null : _text(subtitle),
      leading: secondary,
      trailing: M3ESwitch(value: value, onChanged: onChanged),
      onTap: onChanged == null ? null : () => onChanged!(!value),
    );
  }
}
