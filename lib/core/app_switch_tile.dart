import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

/// List row with a trailing Material [Switch].
///
/// Standard-material replacement for the M3 Expressive list item + switch,
/// keeping the same call-site API used in settings and reader sheets.
class AppSwitchTile extends StatelessWidget {
  const AppSwitchTile({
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

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: title,
      subtitle: subtitle,
      leading: secondary,
      trailing: Switch(value: value, onChanged: onChanged),
      onTap: onChanged == null ? null : () => onChanged!(!value),
      contentPadding: contentPadding,
      // ListTile always places the trailing switch at the end;
      // controlAffinity is kept for call-site compatibility.
      enabled: onChanged != null,
    );
  }
}
