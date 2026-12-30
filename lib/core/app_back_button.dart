import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import 'app_icons.dart';
import '../core/app_icon_button.dart';

/// Circular tonal back button for pushed screens' app bars.
class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key, this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return AppIconButton(
      tooltip: MaterialLocalizations.of(context).backButtonTooltip,
      onPressed: onPressed ?? () => Navigator.of(context).maybePop(),
      variant: AppIconButtonVariant.tonal,
      size: AppIconButtonSize.sm,
      icon: const AppIcon(AppIcons.back, size: 20),
    );
  }
}
