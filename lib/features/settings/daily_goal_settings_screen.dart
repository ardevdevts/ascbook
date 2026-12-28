import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart' hide CornerRounding, RoundedPolygon;

import '../../core/app_back_button.dart';
import '../../core/app_icons.dart';
import '../../l10n/strings.dart';
import 'app_settings.dart';
import 'settings_widgets.dart';

/// Daily reading goal settings.
class DailyGoalSettingsScreen extends StatefulWidget {
  const DailyGoalSettingsScreen({super.key, required this.settings});

  final AppSettingsController settings;

  @override
  State<DailyGoalSettingsScreen> createState() =>
      _DailyGoalSettingsScreenState();
}

class _DailyGoalSettingsScreenState extends State<DailyGoalSettingsScreen> {
  AppSettingsController get settings => widget.settings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final goal = settings.dailyGoalMinutes;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => Scaffold(
        appBar: M3EAppBar.top(
          leading: const AppBackButton(),
          title: const Text(AppStrings.dailyGoalSection),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                const SettingsSectionHeader(
                  title: AppStrings.dailyGoalSection,
                  description: AppStrings.dailyGoalDescription,
                ),
                SettingsPanel(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: Row(
                        children: [
                          const Icon(AppIcons.trending, size: 20),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              AppStrings.dailyGoalLabel,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          Text(
                            AppStrings.dailyGoalValue(goal),
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: scheme.primary,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
                      child: M3ESlider(
                        value: goal.toDouble(),
                        min: 5,
                        max: 120,
                        divisions: 23,
                        label: AppStrings.dailyGoalValue(goal),
                        size: M3ESliderSize.s,
                        onChanged: (value) {
                          settings.setDailyGoalMinutes(value.round());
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
