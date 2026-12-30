import 'dart:async';

import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import '../../core/app_back_button.dart';
import '../../core/app_icons.dart';
import '../../l10n/strings.dart';
import '../reader/reader_tts_bar.dart';
import 'app_settings.dart';
import 'settings_widgets.dart';

/// Speech settings: opens the read-aloud configuration sheet.
class SpeechSettingsScreen extends StatelessWidget {
  const SpeechSettingsScreen({super.key, required this.settings});

  final AppSettingsController settings;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: M3EAppBar.top(
        leading: const AppBackButton(),
        title: const Text(AppStrings.speechSection),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              const SettingsSectionHeader(
                title: AppStrings.speechSection,
                description: AppStrings.speechSectionDescription,
              ),
              SettingsPanel(
                children: [
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    leading: const AppIcon(AppIcons.headphones, size: 20),
                    title: const Text(AppStrings.speechSettingsAction),
                    trailing: AppIcon(
                      AppIcons.chevronRight,
                      size: 18,
                      color: scheme.outline,
                    ),
                    onTap: () =>
                        unawaited(showTtsSheet(context, settings: settings)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
