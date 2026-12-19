import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/strings.dart';
import '../backup/backup_service.dart';
import '../dictionary/dictionary_settings_screen.dart';
import '../library/library_location.dart';
import '../reader/reader_tts_bar.dart';
import '../library/library_store.dart';
import 'app_settings.dart';
import 'debug_screen.dart';
import 'reader_theme_editor_screen.dart';
import '../../core/app_icons.dart';

/// Theme and backup settings: app theme, reader themes, and archive actions.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    required this.store,
  });

  final AppSettingsController settings;
  final LibraryStore store;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;
  bool _isRestoring = false;
  BackupProgress? _progress;
  int? _usedBytes;

  AppSettingsController get settings => widget.settings;

  @override
  void initState() {
    super.initState();
    _refreshStorage();
  }

  Future<void> _refreshStorage() async {
    try {
      final bytes = await widget.store.usedSpaceBytes();
      if (mounted) setState(() => _usedBytes = bytes);
    } on Object {
      if (mounted) setState(() => _usedBytes = 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: const Text(AppStrings.settings)),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                _appThemeSection(context),
                const SizedBox(height: 24),
                _readingSection(context),
                const SizedBox(height: 24),
                _speechSection(context),
                const SizedBox(height: 24),
                _dailyGoalSection(context),
                const SizedBox(height: 24),
                _readerThemesSection(context),
                const SizedBox(height: 24),
                _dictionarySection(context),
                const SizedBox(height: 24),
                _storageSection(context),
                const SizedBox(height: 24),
                _backupSection(context),
                const SizedBox(height: 24),
                _debugSection(context),
                const SizedBox(height: 24),
                _deleteAllSection(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _appThemeSection(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionHeader(
          title: AppStrings.appThemeSection,
          description: AppStrings.appThemeDescription,
        ),
        _Panel(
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
              color: theme.colorScheme.outlineVariant,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppStrings.appPaletteSection,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    AppStrings.appPaletteDescription,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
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
    );
  }

  Widget _readingSection(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final prefs = settings.readingPrefs;
    final autoHideOptions = <int>{0, 3, 5, 10, prefs.autoHideSeconds}.toList()
      ..sort();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionHeader(
          title: AppStrings.readingSettingsSection,
          description: AppStrings.readingSettingsDescription,
        ),
        _Panel(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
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
                  const SizedBox(height: 8),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(
                        value: 'system',
                        label: Text(AppStrings.readingOrientationSystem),
                      ),
                      ButtonSegment(
                        value: 'portrait',
                        label: Text(AppStrings.readingOrientationPortrait),
                      ),
                      ButtonSegment(
                        value: 'landscape',
                        label: Text(AppStrings.readingOrientationLandscape),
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
            Divider(height: 0.6, thickness: 0.6, color: scheme.outlineVariant),
            SwitchListTile(
              secondary: const Icon(AppIcons.keepAwake, size: 20),
              title: const Text(AppStrings.readingKeepAwakeLabel),
              subtitle: const Text(AppStrings.readingKeepAwakeDescription),
              value: prefs.keepAwake,
              onChanged: settings.setKeepAwake,
            ),
            Divider(height: 0.6, thickness: 0.6, color: scheme.outlineVariant),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Icon(AppIcons.timer, size: 20),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppStrings.readingAutoHideLabel,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          AppStrings.readingAutoHideDescription,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  DropdownButton<int>(
                    value: prefs.autoHideSeconds,
                    underline: const SizedBox.shrink(),
                    onChanged: (value) {
                      if (value != null) settings.setAutoHideSeconds(value);
                    },
                    items: [
                      for (final seconds in autoHideOptions)
                        DropdownMenuItem<int>(
                          value: seconds,
                          child: Text(
                            seconds == 0
                                ? AppStrings.readingAutoHideNever
                                : AppStrings.readingAutoHideSeconds(seconds),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            Divider(height: 0.6, thickness: 0.6, color: scheme.outlineVariant),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(AppIcons.brightness, size: 20),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Text(
                          AppStrings.readingDimLabel,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontSize: 15,
                          ),
                        ),
                      ),
                      Text(
                        AppStrings.readingDimPercent(
                          (prefs.dimLevel * 100).round(),
                        ),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: prefs.dimLevel,
                    min: 0,
                    max: 0.7,
                    divisions: 14,
                    onChanged: settings.setReaderDim,
                  ),
                  Text(
                    AppStrings.readingDimDescription,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _speechSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionHeader(
          title: AppStrings.speechSection,
          description: AppStrings.speechSectionDescription,
        ),
        _Panel(
          children: [
            ListTile(
              leading: const Icon(AppIcons.headphones, size: 20),
              title: const Text(AppStrings.speechSettingsAction),
              trailing: const Icon(AppIcons.chevronRight, size: 18),
              onTap: () => unawaited(showTtsSheet(context, settings: settings)),
            ),
          ],
        ),
      ],
    );
  }

  Widget _dailyGoalSection(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final goal = settings.dailyGoalMinutes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionHeader(
          title: AppStrings.dailyGoalSection,
          description: AppStrings.dailyGoalDescription,
        ),
        _Panel(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: [
                  const Icon(AppIcons.trending, size: 20),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      AppStrings.dailyGoalLabel,
                      style: theme.textTheme.bodyLarge?.copyWith(fontSize: 15),
                    ),
                  ),
                  Text(
                    AppStrings.dailyGoalValue(goal),
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: scheme.primary,
                    ),
                  ),
                ],
              ),
            ),
            Slider(
              value: goal.toDouble(),
              min: 5,
              max: 120,
              divisions: 23,
              label: AppStrings.dailyGoalValue(goal),
              onChanged: (value) {
                settings.setDailyGoalMinutes(value.round());
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _readerThemesSection(BuildContext context) {
    final theme = Theme.of(context);
    final themes = settings.readerThemes;
    final rows = <Widget>[];
    for (final preset in themes) {
      if (rows.isNotEmpty) {
        rows.add(
          Divider(
            height: 0.6,
            thickness: 0.6,
            indent: 14,
            color: theme.colorScheme.outlineVariant,
          ),
        );
      }
      final selected = settings.selectedReaderThemeId == preset.id;
      rows.add(
        ListTile(
          selected: selected,
          leading: _ThemeSwatch(preset: preset),
          title: Text(preset.name),
          subtitle: preset.id == AppSettingsController.dynamicThemeId
              ? const Text(AppStrings.dynamicThemeNote)
              : selected
              ? const Text(AppStrings.themeSelected)
              : null,
          onTap: () => settings.selectReaderTheme(preset.id),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Icon(
                    AppIcons.check,
                    size: 20,
                    color: theme.colorScheme.primary,
                  ),
                ),
              if (preset.id != AppSettingsController.dynamicThemeId)
                IconButton(
                  tooltip: AppStrings.editReaderTheme,
                  icon: const Icon(AppIcons.edit, size: 18),
                  onPressed: () => _openEditor(context, preset),
                ),
            ],
          ),
        ),
      );
    }
    rows.add(
      Divider(
        height: 0.6,
        thickness: 0.6,
        indent: 14,
        color: theme.colorScheme.outlineVariant,
      ),
    );
    rows.add(
      ListTile(
        leading: Icon(AppIcons.add, size: 20, color: theme.colorScheme.primary),
        title: Text(
          AppStrings.newReaderTheme,
          style: TextStyle(
            color: theme.colorScheme.primary,
            fontWeight: FontWeight.w500,
          ),
        ),
        onTap: () => _openEditor(context, null),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionHeader(
          title: AppStrings.readerThemesSection,
          description: AppStrings.readerThemesDescription,
        ),
        _Panel(children: rows),
      ],
    );
  }

  void _openEditor(BuildContext context, ReaderThemePreset? preset) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            ReaderThemeEditorScreen(settings: settings, theme: preset),
      ),
    );
  }

  Widget _dictionarySection(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionHeader(
          title: AppStrings.dictionarySettingsSection,
          description: AppStrings.dictionarySettingsDescription,
        ),
        _Panel(
          children: [
            ListTile(
              leading: const Icon(AppIcons.book, size: 20),
              title: const Text(AppStrings.dictionaryManage),
              trailing: Icon(
                AppIcons.chevronRight,
                size: 18,
                color: theme.colorScheme.outline,
              ),
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => DictionarySettingsScreen(
                    rootDirectory: widget.store.rootDirectory,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _debugSection(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionHeader(
          title: AppStrings.debugSection,
          description: AppStrings.debugSectionDescription,
        ),
        _Panel(
          children: [
            ListTile(
              leading: const Icon(AppIcons.debug, size: 20),
              title: const Text(AppStrings.debugScreenTitle),
              subtitle: const Text(AppStrings.debugDescription),
              trailing: Icon(
                AppIcons.chevronRight,
                size: 18,
                color: theme.colorScheme.outline,
              ),
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(builder: (_) => const DebugScreen()),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _storageSection(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final path = widget.store.rootDirectory.path;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionHeader(
          title: AppStrings.libraryStorageSection,
          description: AppStrings.libraryStorageDescription,
        ),
        _Panel(
          children: [
            ListTile(
              leading: const Icon(AppIcons.folder, size: 20),
              title: const Text(AppStrings.libraryLocationLabel),
              subtitle: Text(
                isDesktopPlatform ? path : AppStrings.libraryMobileStorageNote,
              ),
            ),
            Divider(height: 0.6, thickness: 0.6, color: scheme.outlineVariant),
            ListTile(
              leading: const Icon(AppIcons.archive, size: 20),
              title: const Text(AppStrings.libraryUsedSpaceLabel),
              trailing: Text(
                _usedBytes == null ? '…' : formatStorageBytes(_usedBytes!),
                style: theme.textTheme.labelLarge,
              ),
            ),
            if (isDesktopPlatform) ...[
              Divider(
                height: 0.6,
                thickness: 0.6,
                color: scheme.outlineVariant,
              ),
              ListTile(
                leading: const Icon(AppIcons.folder, size: 20),
                title: const Text(AppStrings.changeLocation),
                trailing: Icon(
                  AppIcons.chevronRight,
                  size: 18,
                  color: scheme.outline,
                ),
                onTap: _busy ? null : _changeLocation,
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _deleteAllSection(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionHeader(
          title: AppStrings.deleteAllDataSection,
          description: AppStrings.deleteAllDataDescription,
        ),
        _Panel(
          children: [
            ListTile(
              leading: Icon(AppIcons.delete, size: 20, color: scheme.error),
              title: Text(
                AppStrings.deleteAllData,
                style: TextStyle(
                  color: scheme.error,
                  fontWeight: FontWeight.w500,
                ),
              ),
              enabled: !_busy,
              onTap: _deleteAllData,
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _deleteAllData() async {
    if (_busy) return;
    final counts = widget.store.repository?.dataCounts();
    if (counts == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        Widget line(String text) => Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('•  '),
              Expanded(child: Text(text)),
            ],
          ),
        );
        return AlertDialog(
          title: const Text(AppStrings.deleteAllDataTitle),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(AppStrings.deleteAllDataIntro),
                  line(AppStrings.deleteAllBooksLine(counts.books)),
                  line(AppStrings.deleteAllSessionsLine(counts.sessions)),
                  line(AppStrings.deleteAllNotesLine(counts.notes)),
                  line(AppStrings.deleteAllOtherLine),
                  const SizedBox(height: 12),
                  Text(
                    AppStrings.deleteAllCannotUndo,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text(AppStrings.cancel),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.error,
                foregroundColor: theme.colorScheme.onError,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text(AppStrings.deleteAllData),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.store.deleteAllData();
      final repository = widget.store.repository;
      if (repository != null) settings.resetForNewLibrary(repository);
      await _refreshStorage();
      if (mounted) _showMessage(AppStrings.deleteAllDone);
    } on Object {
      if (mounted) _showMessage(AppStrings.deleteAllFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changeLocation() async {
    final folderUri = await FilePicker.pickDirectory();
    if (folderUri == null || !mounted) return;
    final String path;
    try {
      path = folderUri.toFilePath();
    } on UnsupportedError {
      return;
    }
    if (path == widget.store.rootDirectory.path) return;
    final choice = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(AppStrings.moveLibraryTitle),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(AppStrings.moveLibraryBody),
              const SizedBox(height: 8),
              Text(path, style: Theme.of(dialogContext).textTheme.bodySmall),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text(AppStrings.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop('empty'),
            child: const Text(AppStrings.useEmptyLibrary),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop('move'),
            child: const Text(AppStrings.move),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final directory = Directory(path);
      if (choice == 'move') {
        await widget.store.moveTo(directory);
      } else {
        await widget.store.switchTo(directory);
      }
      await settings.load(widget.store.repository!);
      await _refreshStorage();
      if (mounted) _showMessage(AppStrings.libraryLocationChanged);
    } on Object {
      if (mounted) _showMessage(AppStrings.libraryLocationFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _backupSection(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final rows = <Widget>[
      if (_busy) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(value: _progress?.fraction),
              ),
              const SizedBox(height: 8),
              Text(
                _progress == null
                    ? (_isRestoring
                          ? AppStrings.restorePreparing
                          : AppStrings.backupPreparing)
                    : (_isRestoring
                          ? AppStrings.restoreProgress(
                              _progress!.completed,
                              _progress!.total,
                            )
                          : AppStrings.backupProgress(
                              _progress!.completed,
                              _progress!.total,
                            )),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              if (_progress?.currentItem case final item?) ...[
                const SizedBox(height: 2),
                Text(
                  AppStrings.progressCurrentItem(item),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        Divider(
          height: 0.6,
          thickness: 0.6,
          indent: 14,
          color: scheme.outlineVariant,
        ),
      ],
      ListTile(
        leading: const Icon(AppIcons.archive, size: 20),
        title: const Text(AppStrings.createBackup),
        enabled: !_busy,
        onTap: _createBackup,
      ),
      Divider(
        height: 0.6,
        thickness: 0.6,
        indent: 14,
        color: scheme.outlineVariant,
      ),
      ListTile(
        leading: const Icon(AppIcons.restore, size: 20),
        title: const Text(AppStrings.restoreBackup),
        enabled: !_busy,
        onTap: _restoreBackup,
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionHeader(
          title: AppStrings.backupSection,
          description: AppStrings.backupDescription,
        ),
        _Panel(children: rows),
      ],
    );
  }

  Future<void> _createBackup() async {
    final repository = widget.store.repository;
    if (repository == null || _busy) return;
    var includeBooks = true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text(AppStrings.createBackup),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(AppStrings.backupOptionsBody),
                const SizedBox(height: 8),
                CheckboxListTile(
                  value: includeBooks,
                  onChanged: (value) =>
                      setDialogState(() => includeBooks = value ?? false),
                  title: const Text(AppStrings.includeBookFiles),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text(AppStrings.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text(AppStrings.createBackup),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _busy = true;
      _isRestoring = false;
      _progress = null;
    });
    try {
      final service = BackupService(
        rootDirectory: widget.store.rootDirectory,
        repository: repository,
        settings: settings,
      );
      final summary = await service.createBackup(
        options: BackupOptions(includeBooks: includeBooks),
        onProgress: (progress) {
          if (mounted) setState(() => _progress = progress);
        },
      );
      if (mounted) {
        _showMessage(AppStrings.backupCreated(summary.books, summary.path));
      }
    } on Object catch (error) {
      if (mounted) _showMessage(AppStrings.backupFailed('$error'));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = null;
        });
      }
    }
  }

  Future<void> _restoreBackup() async {
    final repository = widget.store.repository;
    if (repository == null || _busy) return;
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['zip'],
    );
    final path = picked.isEmpty ? null : picked.first.path;
    if (path == null || !mounted) return;
    var mode = RestoreMode.merge;
    try {
      final file = File(path);
      final preview = await BackupService.inspect(file);
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) {
            final theme = Theme.of(context);
            final includes = [
              if (preview.hasSettings) AppStrings.restoreIncludesSettings,
              if (preview.hasBookFiles) AppStrings.restoreIncludesFiles,
            ].join(' · ');
            return AlertDialog(
              title: const Text(AppStrings.restoreBackup),
              content: SizedBox(
                width: 440,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      preview.isReadest
                          ? AppStrings.readestBackupNote
                          : AppStrings.ascbookBackupNote,
                      style: theme.textTheme.labelLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      AppStrings.restorePreview(preview.books, preview.events),
                    ),
                    if (includes.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(includes),
                    ],
                    const SizedBox(height: 16),
                    Text(
                      AppStrings.restoreModeLabel,
                      style: theme.textTheme.labelLarge,
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<RestoreMode>(
                      segments: const [
                        ButtonSegment(
                          value: RestoreMode.merge,
                          label: Text(AppStrings.restoreModeMerge),
                        ),
                        ButtonSegment(
                          value: RestoreMode.replace,
                          label: Text(AppStrings.restoreModeReplace),
                        ),
                      ],
                      selected: {mode},
                      onSelectionChanged: (selection) =>
                          setDialogState(() => mode = selection.first),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      mode == RestoreMode.merge
                          ? AppStrings.restoreMergeHint
                          : AppStrings.restoreReplaceHint,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text(AppStrings.cancel),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: const Text(AppStrings.restoreBackup),
                ),
              ],
            );
          },
        ),
      );
      if (confirmed != true || !mounted) return;
      setState(() {
        _busy = true;
        _isRestoring = true;
        _progress = null;
      });
      try {
        final service = BackupService(
          rootDirectory: widget.store.rootDirectory,
          repository: repository,
          settings: settings,
        );
        final result = await service.restoreBackup(
          file,
          mode: mode,
          onProgress: (progress) {
            if (mounted) setState(() => _progress = progress);
          },
        );
        widget.store.reload();
        if (mounted) {
          setState(() {});
          _showMessage(
            AppStrings.restoreDone(
              result.booksAdded,
              result.booksUpdated,
              result.eventsImported,
            ),
          );
        }
      } finally {
        if (mounted) {
          setState(() {
            _busy = false;
            _progress = null;
          });
        }
      }
    } on BackupFormatException catch (error) {
      if (mounted) _showMessage(AppStrings.restoreError(error.message));
    } on Object catch (error) {
      if (mounted) _showMessage(AppStrings.restoreError('$error'));
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.description});

  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(left: 4, right: 4, bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.labelMedium?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            description,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}

/// Grouped panel: 14px radius, hairline border, no tint.
class _Panel extends StatelessWidget {
  const _Panel({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: scheme.outlineVariant.withValues(alpha: 0.6),
          width: 0.6,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
  }
}

class _ThemeSwatch extends StatelessWidget {
  const _ThemeSwatch({required this.preset});

  final ReaderThemePreset preset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final light = preset.id == AppSettingsController.dynamicThemeId
        ? ReaderColors(
            background: colorToHex(scheme.surface),
            foreground: colorToHex(scheme.onSurface),
          )
        : preset.light;
    final dark = preset.id == AppSettingsController.dynamicThemeId
        ? ReaderColors(
            background: colorToHex(scheme.inverseSurface),
            foreground: colorToHex(scheme.onInverseSurface),
          )
        : preset.dark;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          Expanded(child: _Half(colors: light)),
          Expanded(child: _Half(colors: dark)),
        ],
      ),
    );
  }
}

class _Half extends StatelessWidget {
  const _Half({required this.colors});

  final ReaderColors colors;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: colors.backgroundColor,
      child: Center(
        child: Text(
          'A',
          style: TextStyle(
            color: colors.foregroundColor,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
