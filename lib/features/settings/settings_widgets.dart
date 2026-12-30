import 'package:material_3_expressive/material_3_expressive.dart';

import '../../core/app_icons.dart';

import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

/// Shared section header used by every settings category screen.
class SettingsSectionHeader extends StatelessWidget {
  const SettingsSectionHeader({
    super.key,
    required this.title,
    required this.description,
  });

  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.labelMediumEmphasized?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            description,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// Grouped panel: filled M3 Expressive card, 16px radius, no shadow.
class SettingsPanel extends StatelessWidget {
  const SettingsPanel({super.key, required this.children, this.padding});

  final List<Widget> children;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return M3ECard(
      variant: M3ECardVariant.filled,
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
  }
}

/// Tonal role used by the circular icon badge on a settings category card.
enum SettingsCategoryTone { primary, secondary, tertiary, neutral, error }

/// Category card used by the settings hub.
class SettingsCategoryTile extends StatelessWidget {
  const SettingsCategoryTile({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
    this.tone = SettingsCategoryTone.primary,
  });

  final AppIconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;
  final SettingsCategoryTone tone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (badgeColor, iconColor) = switch (tone) {
      SettingsCategoryTone.primary => (
        scheme.primaryContainer,
        scheme.onPrimaryContainer,
      ),
      SettingsCategoryTone.secondary => (
        scheme.secondaryContainer,
        scheme.onSecondaryContainer,
      ),
      SettingsCategoryTone.tertiary => (
        scheme.tertiaryContainer,
        scheme.onTertiaryContainer,
      ),
      SettingsCategoryTone.neutral => (
        scheme.surfaceContainerHighest,
        scheme.onSurfaceVariant,
      ),
      SettingsCategoryTone.error => (
        scheme.errorContainer,
        scheme.onErrorContainer,
      ),
    };
    return M3ECard(
      variant: M3ECardVariant.filled,
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      padding: const EdgeInsets.all(16),
      onPressed: onTap,
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: badgeColor,
              shape: BoxShape.circle,
            ),
            child: AppIcon(icon, size: 24, color: iconColor),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: theme.textTheme.titleMediumEmphasized),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
