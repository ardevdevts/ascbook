import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import '../../core/app_back_button.dart';
import '../../core/app_colors.dart';
import '../../core/app_drawer_theme.dart';
import '../../core/app_empty_state.dart';
import '../../core/app_icons.dart';
import '../../l10n/strings.dart';
import '../about/about_screen.dart';
import '../library/library_store.dart';
import '../library/management_dialogs.dart';
import '../soundtrack/soundtrack_settings_screen.dart';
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
import 'reader_gestures_settings_screen.dart';
import 'reading_settings_screen.dart';
import 'reader_themes_settings_screen.dart';
import 'settings_widgets.dart';
import 'speech_settings_screen.dart';

/// Settings hub: grouped sections of entries, each opening its own screen or dialog.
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

  List<_SettingsSection> _sections() => [
    _SettingsSection(
      title: AppStrings.settingsAppearanceSection,
      entries: [
        _SettingsCategory(
          icon: AppIcons.palette,
          title: AppStrings.appThemeSection,
          description: AppStrings.appThemeDescription,
          onTap: () => _open(AppThemeSettingsScreen(settings: settings)),
        ),
        _SettingsCategory(
          icon: AppIcons.palette,
          title: AppStrings.readerThemesSection,
          description: AppStrings.readerThemesDescription,
          onTap: () => _open(ReaderThemesSettingsScreen(settings: settings)),
        ),
      ],
    ),
    _SettingsSection(
      title: AppStrings.settingsReadingSection,
      entries: [
        _SettingsCategory(
          icon: AppIcons.rotate,
          title: AppStrings.readingSettingsSection,
          description: AppStrings.readingSettingsDescription,
          onTap: () => _open(ReadingSettingsScreen(settings: settings)),
        ),
        _SettingsCategory(
          icon: AppIcons.gestures,
          title: AppStrings.readerGesturesSection,
          description: AppStrings.readerGesturesDescription,
          onTap: () => _open(ReaderGesturesSettingsScreen(settings: settings)),
        ),
        _SettingsCategory(
          icon: AppIcons.headphones,
          title: AppStrings.speechSection,
          description: AppStrings.speechSectionDescription,
          onTap: () => _open(SpeechSettingsScreen(settings: settings)),
        ),
        _SettingsCategory(
          icon: AppIcons.music,
          title: AppStrings.soundtrackSection,
          description: AppStrings.soundtrackDescription,
          onTap: () => _open(
            SoundtrackSettingsScreen(
              settings: settings,
              rootDirectory: store.rootDirectory,
              trackStore: store.repository,
            ),
          ),
        ),
        _SettingsCategory(
          icon: AppIcons.trending,
          title: AppStrings.dailyGoalSection,
          description: AppStrings.dailyGoalDescription,
          onTap: () => _open(DailyGoalSettingsScreen(settings: settings)),
        ),
      ],
    ),
    _SettingsSection(
      title: AppStrings.settingsLibrarySection,
      entries: [
        _SettingsCategory(
          icon: AppIcons.book,
          title: AppStrings.dictionarySettingsSection,
          description: AppStrings.dictionarySettingsDescription,
          onTap: () => _open(
            DictionarySettingsScreen(rootDirectory: store.rootDirectory),
          ),
        ),
        _SettingsCategory(
          icon: AppIcons.authors,
          title: AppStrings.manageAuthors,
          description: AppStrings.manageAuthorsDescription,
          onTap: _manageAuthors,
        ),
        _SettingsCategory(
          icon: AppIcons.tags,
          title: AppStrings.manageTags,
          description: AppStrings.manageTagsDescription,
          onTap: _manageTags,
        ),
        _SettingsCategory(
          icon: AppIcons.collections,
          title: AppStrings.manageCollections,
          description: AppStrings.manageCollectionsDescription,
          onTap: _manageCollections,
        ),
        _SettingsCategory(
          icon: AppIcons.folder,
          title: AppStrings.libraryStorageSection,
          description: AppStrings.libraryStorageDescription,
          onTap: () => _open(
            LibraryStorageSettingsScreen(settings: settings, store: store),
          ),
        ),
      ],
    ),
    _SettingsSection(
      title: AppStrings.settingsBackupSyncSection,
      entries: [
        _SettingsCategory(
          icon: AppIcons.archive,
          title: AppStrings.backupSection,
          description: AppStrings.backupDescription,
          onTap: () =>
              _open(BackupSettingsScreen(settings: settings, store: store)),
        ),
        _SettingsCategory(
          icon: AppIcons.cloud,
          title: AppStrings.googleDriveSection,
          description: AppStrings.googleDriveDescription,
          onTap: () => _open(
            GoogleDriveSettingsScreen(
              settings: settings,
              store: store,
              sync: widget.sync,
            ),
          ),
        ),
      ],
    ),
    _SettingsSection(
      title: AppStrings.settingsSystemSection,
      entries: [
        _SettingsCategory(
          icon: AppIcons.info,
          title: AppStrings.about,
          description: AppStrings.aboutDescription,
          onTap: () => _open(const AboutScreen()),
        ),
        _SettingsCategory(
          icon: AppIcons.debug,
          title: AppStrings.debugSection,
          description: AppStrings.debugSectionDescription,
          onTap: () => _open(const DebugScreen()),
        ),
        _SettingsCategory(
          icon: AppIcons.delete,
          title: AppStrings.deleteAllDataSection,
          description: AppStrings.deleteAllDataDescription,
          onTap: () => _open(
            DeleteAllDataSettingsScreen(settings: settings, store: store),
          ),
        ),
      ],
    ),
  ];

  List<_SettingsSection> _visibleSections(
    List<_SettingsSection> sections,
    String query,
  ) {
    if (query.isEmpty) return sections;
    final visible = <_SettingsSection>[];
    for (final section in sections) {
      final entries = section.title.toLowerCase().contains(query)
          ? section.entries
          : section.entries.where((entry) => entry.matches(query)).toList();
      if (entries.isNotEmpty) {
        visible.add(_SettingsSection(title: section.title, entries: entries));
      }
    }
    return visible;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = AppColors.accentFor(scheme);
    final query = _query.trim().toLowerCase();
    final visibleSections = _visibleSections(_sections(), query);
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
                    fillColor: AppColors.raisedColor(scheme),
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
                if (visibleSections.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: AppEmptyState(
                      icon: AppIcons.searchOff,
                      title: AppStrings.settingsNoResults,
                    ),
                  )
                else
                  for (var s = 0; s < visibleSections.length; s++) ...[
                    if (s > 0) const SizedBox(height: 20),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                      child: Text(
                        visibleSections[s].title,
                        style: theme.textTheme.labelMediumEmphasized?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    SettingsPanel(
                      padding: EdgeInsets.zero,
                      children: [
                        for (
                          var i = 0;
                          i < visibleSections[s].entries.length;
                          i++
                        ) ...[
                          if (i > 0)
                            Divider(
                              height: 0.6,
                              thickness: 0.6,
                              color: scheme.outlineVariant,
                              indent: 56,
                              endIndent: 16,
                            ),
                          SettingsCategoryTile(
                            icon: visibleSections[s].entries[i].icon,
                            title: visibleSections[s].entries[i].title,
                            description:
                                visibleSections[s].entries[i].description,
                            onTap: visibleSections[s].entries[i].onTap,
                          ),
                        ],
                      ],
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

class _SettingsSection {
  const _SettingsSection({required this.title, required this.entries});

  final String title;
  final List<_SettingsCategory> entries;
}

class _SettingsCategory {
  const _SettingsCategory({
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
  });

  final AppIconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;

  bool matches(String query) =>
      title.toLowerCase().contains(query) ||
      description.toLowerCase().contains(query);
}
