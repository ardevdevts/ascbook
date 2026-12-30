import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import 'app_icons.dart';

/// Circular tonal back button for pushed screens' app bars.
class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key, this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return M3EIconButton(
      tooltip: MaterialLocalizations.of(context).backButtonTooltip,
      onPressed: onPressed ?? () => Navigator.of(context).maybePop(),
      variant: M3EIconButtonVariant.tonal,
      size: M3EIconButtonSize.sm,
      icon: const AppIcon(AppIcons.back, size: 20),
    );
  }
}
