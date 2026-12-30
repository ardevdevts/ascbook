import 'dart:async';

import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import '../../core/app_drawer_theme.dart';
import '../../core/app_icon_button.dart';
import '../../core/app_icons.dart';
import '../../core/m3_surface.dart';
import '../../l10n/strings.dart';
import '../settings/app_settings.dart';
import 'reader_chrome_style.dart';
import 'reader_gesture_layer.dart';

/// Opens the reader quick actions sheet: brightness, volume, and common actions.
Future<void> showReaderQuickActionsSheet(
  BuildContext context, {
  required AppSettingsController settings,
  required ReaderGestureController gestures,
  VoidCallback? onBookmark,
  VoidCallback? onContents,
  VoidCallback? onSearch,
  VoidCallback? onReadAloud,
}) {
  return showM3Sheet<void>(
    context: context,
    isScrollControlled: true,
    theme: appDrawerBottomSheetTheme(context),
    builder: (_) => AppDrawerTheme(
      child: _ReaderQuickActionsSheet(
        settings: settings,
        gestures: gestures,
        onBookmark: onBookmark,
        onContents: onContents,
        onSearch: onSearch,
        onReadAloud: onReadAloud,
      ),
    ),
  );
}

class _ReaderQuickActionsSheet extends StatefulWidget {
  const _ReaderQuickActionsSheet({
    required this.settings,
    required this.gestures,
    this.onBookmark,
    this.onContents,
    this.onSearch,
    this.onReadAloud,
  });

  final AppSettingsController settings;
  final ReaderGestureController gestures;
  final VoidCallback? onBookmark;
  final VoidCallback? onContents;
  final VoidCallback? onSearch;
  final VoidCallback? onReadAloud;

  @override
  State<_ReaderQuickActionsSheet> createState() =>
      _ReaderQuickActionsSheetState();
}

class _ReaderQuickActionsSheetState extends State<_ReaderQuickActionsSheet> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.gestures.refreshDeviceLevels());
  }

  @override
  Widget build(BuildContext context) {
    final actions = <({AppIconData icon, String label, VoidCallback onTap})>[
      if (widget.onBookmark != null)
        (
          icon: AppIcons.bookmarkAdd,
          label: AppStrings.gestureActionBookmark,
          onTap: widget.onBookmark!,
        ),
      if (widget.onContents != null)
        (
          icon: AppIcons.contents,
          label: AppStrings.gestureActionContents,
          onTap: widget.onContents!,
        ),
      if (widget.onSearch != null)
        (
          icon: AppIcons.search,
          label: AppStrings.gestureActionSearch,
          onTap: widget.onSearch!,
        ),
      if (widget.onReadAloud != null)
        (
          icon: AppIcons.headphones,
          label: AppStrings.gestureActionReadAloud,
          onTap: widget.onReadAloud!,
        ),
    ];
    final maxHeight = MediaQuery.of(context).size.height * 0.86;
    return ListenableBuilder(
      listenable: Listenable.merge([widget.settings, widget.gestures]),
      builder: (context, _) {
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          AppStrings.readerQuickActionsTitle,
                          style: readerSheetTitleStyle(theme),
                        ),
                      ),
                      AppIconButton(
                        tooltip: AppStrings.close,
                        onPressed: () => Navigator.of(context).pop(),
                        variant: AppIconButtonVariant.standard,
                        size: AppIconButtonSize.sm,
                        icon: const AppIcon(AppIcons.close, size: 20),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    AppStrings.readerQuickActionsDescription,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _QuickSlider(
                    key: const ValueKey('quick-actions-brightness'),
                    icon: AppIcons.brightness,
                    label: AppStrings.readerBrightnessLabel,
                    value: widget.gestures.brightness,
                    onChanged: widget.gestures.setBrightness,
                  ),
                  const SizedBox(height: 10),
                  _QuickSlider(
                    key: const ValueKey('quick-actions-volume'),
                    icon: AppIcons.volume,
                    label: AppStrings.readerVolumeLabel,
                    value: widget.gestures.volume,
                    onChanged: widget.gestures.setVolume,
                  ),
                  if (actions.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Text(
                      AppStrings.readerQuickActionsActions,
                      style: theme.textTheme.labelMediumEmphasized?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    AppCard(
                      color: scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(16),
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < actions.length; i++) ...[
                            if (i > 0)
                              Divider(
                                height: 0.6,
                                thickness: 0.6,
                                indent: 16,
                                color: scheme.outlineVariant,
                              ),
                            ListTile(
                              leading: AppIcon(actions[i].icon, size: 20),
                              title: Text(actions[i].label),
                              trailing: AppIcon(
                                AppIcons.chevronRight,
                                size: 18,
                                color: scheme.onSurfaceVariant,
                              ),
                              onTap: () {
                                Navigator.of(context).pop();
                                actions[i].onTap();
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _QuickSlider extends StatelessWidget {
  const _QuickSlider({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final AppIconData icon;
  final String label;
  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final level = value.clamp(0.0, 1.0).toDouble();
    return AppCard(
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              AppIcon(icon, size: 20, color: scheme.onSurfaceVariant),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.titleMediumEmphasized,
                ),
              ),
              Text(
                AppStrings.readingDimPercent((level * 100).round()),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          Slider(value: level, onChanged: onChanged),
        ],
      ),
    );
  }
}
