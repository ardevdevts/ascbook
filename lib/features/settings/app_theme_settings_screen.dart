import 'package:material_ui/material_ui.dart';

import '../../core/app_icons.dart';
import '../../l10n/strings.dart';
import 'app_settings.dart';
import 'settings_widgets.dart';

/// App theme settings: app theme mode and app palette.
class AppThemeSettingsScreen extends StatefulWidget {
  const AppThemeSettingsScreen({super.key, required this.settings});

  final AppSettingsController settings;

  @override
  State<AppThemeSettingsScreen> createState() => _AppThemeSettingsScreenState();
}

class _AppThemeSettingsScreenState extends State<AppThemeSettingsScreen> {
  AppSettingsController get settings => widget.settings;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: const Text(AppStrings.appThemeSection)),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                const SettingsSectionHeader(
                  title: AppStrings.appThemeSection,
                  description: AppStrings.appThemeDescription,
                ),
                SettingsPanel(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                      child: SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(
                            value: 'light',
                            icon: Icon(AppIcons.lightMode, size: 18),
                            label: Text(AppStrings.themeLight),
                          ),
                          ButtonSegment(
                            value: 'dark',
                            icon: Icon(AppIcons.darkMode, size: 18),
                            label: Text(AppStrings.themeDark),
                          ),
                          ButtonSegment(
                            value: 'system',
                            icon: Icon(AppIcons.systemMode, size: 18),
                            label: Text(AppStrings.themeSystem),
                          ),
                        ],
                        selected: {settings.appThemeMode},
                        showSelectedIcon: false,
                        onSelectionChanged: (selection) {
                          settings.setAppThemeMode(selection.first);
                        },
                      ),
                    ),
                    Divider(
                      height: 0.6,
                      thickness: 0.6,
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppStrings.appPaletteSection,
                            style: Theme.of(context).textTheme.bodyLarge
                                ?.copyWith(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w500,
                                ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            AppStrings.appPaletteDescription,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                      child: SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment(
                            value: false,
                            icon: Icon(AppIcons.tune, size: 18),
                            label: Text(AppStrings.paletteNeutral),
                          ),
                          ButtonSegment(
                            value: true,
                            icon: Icon(AppIcons.palette, size: 18),
                            label: Text(AppStrings.paletteDynamic),
                          ),
                        ],
                        selected: {settings.usesDynamicColors},
                        showSelectedIcon: false,
                        onSelectionChanged: (selection) {
                          settings.setAppColorScheme(
                            selection.first ? 'dynamic' : 'neutral',
                          );
                        },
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
