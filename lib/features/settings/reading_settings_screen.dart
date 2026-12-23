import 'package:material_ui/material_ui.dart';

import '../../core/app_icons.dart';
import '../../core/app_surfaces.dart';
import '../../l10n/strings.dart';
import 'app_settings.dart';
import 'settings_widgets.dart';

/// Reading settings: orientation, keep awake, auto-hide controls, and page dimming.
class ReadingSettingsScreen extends StatefulWidget {
  const ReadingSettingsScreen({super.key, required this.settings});

  final AppSettingsController settings;

  @override
  State<ReadingSettingsScreen> createState() => _ReadingSettingsScreenState();
}

class _ReadingSettingsScreenState extends State<ReadingSettingsScreen> {
  AppSettingsController get settings => widget.settings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final surfaces = AppSurfaces.of(context);
    final prefs = settings.readingPrefs;
    final autoHideOptions = <int>{0, 3, 5, 10, prefs.autoHideSeconds}.toList()
      ..sort();
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: const Text(AppStrings.readingSettingsSection)),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              children: [
                const SettingsSectionHeader(
                  title: AppStrings.readingSettingsSection,
                  description: AppStrings.readingSettingsDescription,
                ),
                SettingsPanel(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            AppStrings.readingOrientationLabel,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 10),
                          SegmentedButton<String>(
                            segments: const [
                              ButtonSegment(
                                value: 'system',
                                label: Text(
                                  AppStrings.readingOrientationSystem,
                                ),
                              ),
                              ButtonSegment(
                                value: 'portrait',
                                label: Text(
                                  AppStrings.readingOrientationPortrait,
                                ),
                              ),
                              ButtonSegment(
                                value: 'landscape',
                                label: Text(
                                  AppStrings.readingOrientationLandscape,
                                ),
                              ),
                            ],
                            selected: {prefs.orientation},
                            showSelectedIcon: false,
                            onSelectionChanged: (selection) {
                              settings.setReadingOrientation(selection.first);
                            },
                          ),
                        ],
                      ),
                    ),
                    Divider(
                      height: 0.6,
                      thickness: 0.6,
                      indent: 16,
                      color: scheme.outlineVariant,
                    ),
                    SwitchListTile(
                      secondary: const Icon(AppIcons.keepAwake, size: 20),
                      title: const Text(AppStrings.readingKeepAwakeLabel),
                      subtitle: const Text(
                        AppStrings.readingKeepAwakeDescription,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      controlAffinity: ListTileControlAffinity.trailing,
                      value: prefs.keepAwake,
                      onChanged: settings.setKeepAwake,
                    ),
                    Divider(
                      height: 0.6,
                      thickness: 0.6,
                      indent: 16,
                      color: scheme.outlineVariant,
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 1),
                            child: Icon(AppIcons.timer, size: 20),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  AppStrings.readingAutoHideLabel,
                                  style: theme.textTheme.bodyLarge?.copyWith(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  AppStrings.readingAutoHideDescription,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    fontSize: 12.5,
                                    height: 1.3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            height: 40,
                            child: DropdownButton<int>(
                              value: prefs.autoHideSeconds,
                              isDense: true,
                              dropdownColor: surfaces.glassPanel,
                              borderRadius: BorderRadius.circular(14),
                              underline: const SizedBox.shrink(),
                              icon: Icon(
                                AppIcons.chevronDown,
                                size: 20,
                                color: scheme.onSurfaceVariant,
                              ),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: scheme.onSurface,
                                fontSize: 15,
                              ),
                              onChanged: (value) {
                                if (value != null) {
                                  settings.setAutoHideSeconds(value);
                                }
                              },
                              items: [
                                for (final seconds in autoHideOptions)
                                  DropdownMenuItem<int>(
                                    value: seconds,
                                    child: Text(
                                      seconds == 0
                                          ? AppStrings.readingAutoHideNever
                                          : AppStrings.readingAutoHideSeconds(
                                              seconds,
                                            ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Divider(
                      height: 0.6,
                      thickness: 0.6,
                      indent: 16,
                      color: scheme.outlineVariant,
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Icon(AppIcons.brightness, size: 20),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  AppStrings.readingDimLabel,
                                  style: theme.textTheme.bodyLarge?.copyWith(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              Text(
                                AppStrings.readingDimPercent(
                                  (prefs.dimLevel * 100).round(),
                                ),
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Slider(
                            value: prefs.dimLevel,
                            min: 0,
                            max: 0.7,
                            divisions: 14,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            onChanged: settings.setReaderDim,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            AppStrings.readingDimDescription,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontSize: 12.5,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
