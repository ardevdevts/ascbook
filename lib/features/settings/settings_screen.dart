import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import '../../core/app_back_button.dart';
import '../../core/app_colors.dart';
import '../../core/app_drawer_theme.dart';
import '../../core/app_icons.dart';
import '../../l10n/strings.dart';
import '../about/about_screen.dart';
import '../library/library_store.dart';
import '../library/management_dialogs.dart';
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

/// Settings hub: one card per settings category, each opening its own screen.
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
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  AppSettingsController get settings => widget.settings;
  LibraryStore get store => widget.store;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _query = '');
  }

  void _open(Widget screen) {
    Navigator.of(context)
        .push<void>(MaterialPageRoute<void>(builder: (_) => screen));
  }

  Future<void> _manageAuthors() async {
    await showDialog<void>(
      context: context,
      builder: (_) => AuthorsDialog(store: store),
    );
  }

  Future<void> _manageTags() async {
    await showDialog<void>(
      context: context,
      builder: (_) => TagsDialog(store: store),
    );
  }

  Future<void> _manageCollections() async {
    await showDialog<void>(
      context: context,
      builder: (_) => CollectionsDialog(store: store),
    );
  }

  List<_SettingsCategory> _categories() => [
    _SettingsCategory(
      icon: AppIcons.palette,
      title: AppStrings.appThemeSection,
      description: AppStrings.appThemeDescription,
      tone: SettingsCategoryTone.primary,
      onTap: () => _open(AppThemeSettingsScreen(settings: settings)),
    ),
    _SettingsCategory(
      icon: AppIcons.rotate,
      title: AppStrings.readingSettingsSection,
      description: AppStrings.readingSettingsDescription,
      tone: SettingsCategoryTone.secondary,
      onTap: () => _open(ReadingSettingsScreen(settings: settings)),
    ),
    _SettingsCategory(
      icon: AppIcons.headphones,
      title: AppStrings.speechSection,
      description: AppStrings.speechSectionDescription,
      tone: SettingsCategoryTone.tertiary,
      onTap: () => _open(SpeechSettingsScreen(settings: settings)),
    ),
    _SettingsCategory(
      icon: AppIcons.trending,
      title: AppStrings.dailyGoalSection,
      description: AppStrings.dailyGoalDescription,
      tone: SettingsCategoryTone.primary,
      onTap: () => _open(DailyGoalSettingsScreen(settings: settings)),
    ),
    _SettingsCategory(
      icon: AppIcons.palette,
      title: AppStrings.readerThemesSection,
      description: AppStrings.readerThemesDescription,
      tone: SettingsCategoryTone.secondary,
      onTap: () => _open(ReaderThemesSettingsScreen(settings: settings)),
    ),
    _SettingsCategory(
      icon: AppIcons.book,
      title: AppStrings.dictionarySettingsSection,
      description: AppStrings.dictionarySettingsDescription,
      tone: SettingsCategoryTone.tertiary,
      onTap: () =>
          _open(DictionarySettingsScreen(rootDirectory: store.rootDirectory)),
    ),
    _SettingsCategory(
      icon: AppIcons.authors,
      title: AppStrings.manageAuthors,
      description: AppStrings.manageAuthorsDescription,
      tone: SettingsCategoryTone.primary,
      onTap: _manageAuthors,
    ),
    _SettingsCategory(
      icon: AppIcons.tags,
      title: AppStrings.manageTags,
      description: AppStrings.manageTagsDescription,
      tone: SettingsCategoryTone.secondary,
      onTap: _manageTags,
    ),
    _SettingsCategory(
      icon: AppIcons.collections,
      title: AppStrings.manageCollections,
      description: AppStrings.manageCollectionsDescription,
      tone: SettingsCategoryTone.tertiary,
      onTap: _manageCollections,
    ),
    _SettingsCategory(
      icon: AppIcons.folder,
      title: AppStrings.libraryStorageSection,
      description: AppStrings.libraryStorageDescription,
      tone: SettingsCategoryTone.neutral,
      onTap: () =>
          _open(LibraryStorageSettingsScreen(settings: settings, store: store)),
    ),
    _SettingsCategory(
      icon: AppIcons.archive,
      title: AppStrings.backupSection,
      description: AppStrings.backupDescription,
      tone: SettingsCategoryTone.primary,
      onTap: () =>
          _open(BackupSettingsScreen(settings: settings, store: store)),
    ),
    _SettingsCategory(
      icon: AppIcons.cloud,
      title: AppStrings.googleDriveSection,
      description: AppStrings.googleDriveDescription,
      tone: SettingsCategoryTone.secondary,
      onTap: () => _open(
        GoogleDriveSettingsScreen(
          settings: settings,
          store: store,
          sync: widget.sync,
        ),
      ),
    ),
    _SettingsCategory(
      icon: AppIcons.info,
      title: AppStrings.about,
      description: AppStrings.aboutDescription,
      tone: SettingsCategoryTone.neutral,
      onTap: () => _open(const AboutScreen()),
    ),
    _SettingsCategory(
      icon: AppIcons.debug,
      title: AppStrings.debugSection,
      description: AppStrings.debugSectionDescription,
      tone: SettingsCategoryTone.neutral,
      onTap: () => _open(const DebugScreen()),
    ),
    _SettingsCategory(
      icon: AppIcons.delete,
      title: AppStrings.deleteAllDataSection,
      description: AppStrings.deleteAllDataDescription,
      tone: SettingsCategoryTone.error,
      onTap: () =>
          _open(DeleteAllDataSettingsScreen(settings: settings, store: store)),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = AppColors.darkAccentScheme(scheme.primary);
    final query = _query.trim().toLowerCase();
    final categories = _categories();
    final visible = query.isEmpty
        ? categories
        : categories
              .where(
                (category) =>
                    category.title.toLowerCase().contains(query) ||
                    category.description.toLowerCase().contains(query),
              )
              .toList();
    return AppDrawerTheme(
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
          leading: const AppBackButton(),
          titleSpacing: 4,
          title: Text(
            AppStrings.settings,
            style: theme.textTheme.headlineSmallEmphasized?.copyWith(
              color: accent.onSurface,
            ),
          ),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                TextField(
                  controller: _searchController,
                  textInputAction: TextInputAction.search,
                  onTapOutside: (_) => FocusScope.of(context).unfocus(),
                  onChanged: (value) => setState(() => _query = value),
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: accent.onSurface,
                  ),
                  cursorColor: accent.primary,
                  decoration: InputDecoration(
                    hintText: AppStrings.searchSettingsHint,
                    hintStyle: theme.textTheme.bodyLarge?.copyWith(
                      color: accent.onSurfaceVariant,
                    ),
                    filled: true,
                    fillColor: AppColors.surfaceHigh,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: BorderSide(
                        color: accent.primary.withValues(alpha: 0.6),
                      ),
                    ),
                    prefixIcon: SizedBox.square(
                      dimension: 48,
                      child: Center(
                        child: AppIcon(
                          AppIcons.search,
                          size: 20,
                          color: accent.onSurfaceVariant,
                        ),
                      ),
                    ),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            icon: AppIcon(
                              AppIcons.clear,
                              size: 18,
                              color: accent.onSurfaceVariant,
                            ),
                            tooltip: AppStrings.clearSearch,
                            onPressed: _clearSearch,
                          ),
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
                const SizedBox(height: 12),
                if (visible.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 48),
                    child: Column(
                      children: [
                        AppIcon(
                          AppIcons.searchOff,
                          size: 40,
                          color: accent.onSurfaceVariant,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          AppStrings.settingsNoResults,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: accent.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  for (var i = 0; i < visible.length; i++) ...[
                    if (i > 0)
                      const Divider(
                        height: 1,
                        thickness: 1,
                        color: AppColors.surfaceHigh,
                        indent: 48,
                        endIndent: 8,
                      ),
                    SettingsCategoryTile(
                      icon: visible[i].icon,
                      title: visible[i].title,
                      description: visible[i].description,
                      tone: visible[i].tone,
                      onTap: visible[i].onTap,
                    ),
                  ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsCategory {
  const _SettingsCategory({
    required this.icon,
    required this.title,
    required this.description,
    required this.tone,
    required this.onTap,
  });

  final AppIconData icon;
  final String title;
  final String description;
  final SettingsCategoryTone tone;
  final VoidCallback onTap;
}
