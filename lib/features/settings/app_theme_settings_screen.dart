import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import '../../core/app_back_button.dart';
import '../../core/app_icons.dart';
import '../../l10n/strings.dart';
import 'app_settings.dart';
import 'settings_widgets.dart';

/// App shell theme settings: light, dark, or system. The accent is fixed.
class AppThemeSettingsScreen extends StatelessWidget {
  const AppThemeSettingsScreen({super.key, required this.settings});

  final AppSettingsController settings;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          leading: const AppBackButton(),
          title: const Text(AppStrings.appThemeSection),
        ),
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
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(
                            value: 'light',
                            icon: AppIcon(AppIcons.lightMode, size: 18),
                            label: Text(AppStrings.themeLight),
                          ),
                          ButtonSegment(
                            value: 'dark',
                            icon: AppIcon(AppIcons.darkMode, size: 18),
                            label: Text(AppStrings.themeDark),
                          ),
                          ButtonSegment(
                            value: 'system',
                            icon: AppIcon(AppIcons.systemMode, size: 18),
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
