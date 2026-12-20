import 'package:material_ui/material_ui.dart';

import '../../core/app_icons.dart';
import '../../l10n/strings.dart';
import '../library/library_store.dart';
import '../sync/drive_sync_controller.dart';
import 'app_theme_settings_screen.dart';
import 'app_settings.dart';
import 'backup_settings_screen.dart';
import 'daily_goal_settings_screen.dart';
import 'delete_all_data_settings_screen.dart';
import '../dictionary/dictionary_settings_screen.dart';
import 'debug_screen.dart';
import 'google_drive_settings_screen.dart';
import 'library_storage_settings_screen.dart';
import 'reading_settings_screen.dart';
import 'reader_themes_settings_screen.dart';
import 'settings_widgets.dart';
import 'speech_settings_screen.dart';

/// Settings hub: one tile per settings category, each opening its own screen.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    required this.store,
    required this.sync,
  });

  final AppSettingsController settings;
  final LibraryStore store;
  final DriveSyncController sync;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  AppSettingsController get settings => widget.settings;
  LibraryStore get store => widget.store;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.settings)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              const SettingsSectionHeader(
                title: AppStrings.settings,
                description: AppStrings.settingsDescription,
              ),
              SettingsPanel(
                children: [
                  SettingsCategoryTile(
                    icon: AppIcons.tune,
                    title: AppStrings.appThemeSection,
                    description: AppStrings.appThemeDescription,
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            AppThemeSettingsScreen(settings: settings),
                      ),
                    ),
                  ),
                  Divider(height: 0.6, thickness: 0.6, indent: 14),
                  SettingsCategoryTile(
                    icon: AppIcons.rotate,
                    title: AppStrings.readingSettingsSection,
                    description: AppStrings.readingSettingsDescription,
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            ReadingSettingsScreen(settings: settings),
                      ),
                    ),
                  ),
                  Divider(height: 0.6, thickness: 0.6, indent: 14),
                  SettingsCategoryTile(
                    icon: AppIcons.headphones,
                    title: AppStrings.speechSection,
                    description: AppStrings.speechSectionDescription,
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            SpeechSettingsScreen(settings: settings),
                      ),
                    ),
                  ),
                  Divider(height: 0.6, thickness: 0.6, indent: 14),
                  SettingsCategoryTile(
                    icon: AppIcons.trending,
                    title: AppStrings.dailyGoalSection,
                    description: AppStrings.dailyGoalDescription,
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            DailyGoalSettingsScreen(settings: settings),
                      ),
                    ),
                  ),
                  Divider(height: 0.6, thickness: 0.6, indent: 14),
                  SettingsCategoryTile(
                    icon: AppIcons.palette,
                    title: AppStrings.readerThemesSection,
                    description: AppStrings.readerThemesDescription,
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            ReaderThemesSettingsScreen(settings: settings),
                      ),
                    ),
                  ),
                  Divider(height: 0.6, thickness: 0.6, indent: 14),
                  SettingsCategoryTile(
                    icon: AppIcons.book,
                    title: AppStrings.dictionarySettingsSection,
                    description: AppStrings.dictionarySettingsDescription,
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => DictionarySettingsScreen(
                          rootDirectory: store.rootDirectory,
                        ),
                      ),
                    ),
                  ),
                  Divider(height: 0.6, thickness: 0.6, indent: 14),
                  SettingsCategoryTile(
                    icon: AppIcons.folder,
                    title: AppStrings.libraryStorageSection,
                    description: AppStrings.libraryStorageDescription,
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => LibraryStorageSettingsScreen(
                          settings: settings,
                          store: store,
                        ),
                      ),
                    ),
                  ),
                  Divider(height: 0.6, thickness: 0.6, indent: 14),
                  SettingsCategoryTile(
                    icon: AppIcons.archive,
                    title: AppStrings.backupSection,
                    description: AppStrings.backupDescription,
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => BackupSettingsScreen(
                          settings: settings,
                          store: store,
                        ),
                      ),
                    ),
                  ),
                  Divider(height: 0.6, thickness: 0.6, indent: 14),
                  SettingsCategoryTile(
                    icon: AppIcons.cloud,
                    title: AppStrings.googleDriveSection,
                    description: AppStrings.googleDriveDescription,
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => GoogleDriveSettingsScreen(
                          settings: settings,
                          store: store,
                          sync: widget.sync,
                        ),
                      ),
                    ),
                  ),
                  Divider(height: 0.6, thickness: 0.6, indent: 14),
                  SettingsCategoryTile(
                    icon: AppIcons.debug,
                    title: AppStrings.debugSection,
                    description: AppStrings.debugSectionDescription,
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => const DebugScreen(),
                      ),
                    ),
                  ),
                  Divider(height: 0.6, thickness: 0.6, indent: 14),
                  SettingsCategoryTile(
                    icon: AppIcons.delete,
                    title: AppStrings.deleteAllDataSection,
                    description: AppStrings.deleteAllDataDescription,
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => DeleteAllDataSettingsScreen(
                          settings: settings,
                          store: store,
                        ),
                      ),
                    ),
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
