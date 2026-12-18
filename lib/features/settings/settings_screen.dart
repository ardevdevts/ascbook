import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/strings.dart';
import '../backup/backup_service.dart';
import '../dictionary/dictionary_settings_screen.dart';
import '../library/library_store.dart';
import 'app_settings.dart';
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

  AppSettingsController get settings => widget.settings;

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
              padding: const EdgeInsets.all(16),
              children: [
                _appThemeSection(context),
                const Divider(height: 32),
                _readerThemesSection(context),
                const Divider(height: 32),
                _dictionarySection(context),
                const Divider(height: 32),
                _backupSection(context),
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
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppStrings.appThemeSection,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          AppStrings.appThemeDescription,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(
              value: false,
              icon: Icon(AppIcons.lightMode),
              label: Text(AppStrings.themeLight),
            ),
            ButtonSegment(
              value: true,
              icon: Icon(AppIcons.darkMode),
              label: Text(AppStrings.themeDark),
            ),
          ],
          selected: {settings.isDark},
          onSelectionChanged: (selection) {
            settings.setAppThemeMode(selection.first ? 'dark' : 'light');
          },
        ),
        const SizedBox(height: 16),
        Text(
          AppStrings.appPaletteSection,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          AppStrings.appPaletteDescription,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(
              value: false,
              icon: Icon(AppIcons.tune),
              label: Text(AppStrings.paletteNeutral),
            ),
            ButtonSegment(
              value: true,
              icon: Icon(AppIcons.palette),
              label: Text(AppStrings.paletteDynamic),
            ),
          ],
          selected: {settings.usesDynamicColors},
          onSelectionChanged: (selection) {
            settings.setAppColorScheme(selection.first ? 'dynamic' : 'neutral');
          },
        ),
      ],
    );
  }

  Widget _readerThemesSection(BuildContext context) {
    final theme = Theme.of(context);
    final themes = settings.readerThemes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppStrings.readerThemesSection,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          AppStrings.readerThemesDescription,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        for (final preset in themes)
          ListTile(
            contentPadding: EdgeInsets.zero,
            selected: settings.selectedReaderThemeId == preset.id,
            leading: _ThemeSwatch(preset: preset),
            title: Text(preset.name),
            subtitle: preset.id == AppSettingsController.dynamicThemeId
                ? const Text(AppStrings.dynamicThemeNote)
                : settings.selectedReaderThemeId == preset.id
                ? const Text(AppStrings.themeSelected)
                : null,
            onTap: () => settings.selectReaderTheme(preset.id),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (settings.selectedReaderThemeId == preset.id)
                  const Padding(
                    padding: EdgeInsets.only(right: 4),
                    child: Icon(AppIcons.checkCircle, size: 20),
                  ),
                if (preset.id != AppSettingsController.dynamicThemeId)
                  IconButton(
                    tooltip: AppStrings.editReaderTheme,
                    icon: const Icon(AppIcons.edit),
                    onPressed: () => _openEditor(context, preset),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => _openEditor(context, null),
          icon: const Icon(AppIcons.add),
          label: const Text(AppStrings.newReaderTheme),
        ),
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
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppStrings.dictionarySettingsSection,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          AppStrings.dictionarySettingsDescription,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(AppIcons.book),
          title: const Text(AppStrings.dictionaryManage),
          trailing: const Icon(AppIcons.chevronRight),
          onTap: () => Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (_) => DictionarySettingsScreen(
                rootDirectory: widget.store.rootDirectory,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _backupSection(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppStrings.backupSection,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          AppStrings.backupDescription,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        if (_busy) ...[
          LinearProgressIndicator(value: _progress?.fraction),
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
          ),
          if (_progress?.currentItem case final item?)
            Text(AppStrings.progressCurrentItem(item)),
        ],
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(AppIcons.archive),
          title: const Text(AppStrings.createBackup),
          enabled: !_busy,
          onTap: _createBackup,
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(AppIcons.restore),
          title: const Text(AppStrings.restoreBackup),
          enabled: !_busy,
          onTap: _restoreBackup,
        ),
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
      width: 44,
      height: 44,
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
