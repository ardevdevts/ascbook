import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart' hide CornerRounding, RoundedPolygon;

import '../../core/app_back_button.dart';
import '../../core/app_icons.dart';
import '../../l10n/strings.dart';
import '../backup/backup_service.dart';
import '../library/library_store.dart';
import 'app_settings.dart';
import 'settings_widgets.dart';

/// Backup and restore settings: back up the library or restore from an archive.
class BackupSettingsScreen extends StatefulWidget {
  const BackupSettingsScreen({
    super.key,
    required this.settings,
    required this.store,
  });

  final AppSettingsController settings;
  final LibraryStore store;

  @override
  State<BackupSettingsScreen> createState() => _BackupSettingsScreenState();
}

class _BackupSettingsScreenState extends State<BackupSettingsScreen> {
  AppSettingsController get settings => widget.settings;
  LibraryStore get store => widget.store;

  bool _busy = false;
  bool _isRestoring = false;
  BackupProgress? _progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final rows = <Widget>[
      if (_busy) ...[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: M3EProgressIndicator.linear(value: _progress?.fraction),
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
                  fontSize: 12.5,
                  height: 1.3,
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
                    fontSize: 12.5,
                    height: 1.3,
                  ),
                ),
              ],
            ],
          ),
        ),
        Divider(
          height: 0.6,
          thickness: 0.6,
          indent: 16,
          color: scheme.outlineVariant,
        ),
      ],
      ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 12,
        ),
        leading: const Icon(AppIcons.archive, size: 20),
        title: const Text(AppStrings.createBackup),
        enabled: !_busy,
        onTap: _createBackup,
      ),
      Divider(
        height: 0.6,
        thickness: 0.6,
        indent: 16,
        color: scheme.outlineVariant,
      ),
      ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 12,
        ),
        leading: const Icon(AppIcons.restore, size: 20),
        title: const Text(AppStrings.restoreBackup),
        enabled: !_busy,
        onTap: _restoreBackup,
      ),
    ];
    return Scaffold(
      appBar: M3EAppBar.top(
        leading: const AppBackButton(),
        title: const Text(AppStrings.backupSection),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              const SettingsSectionHeader(
                title: AppStrings.backupSection,
                description: AppStrings.backupDescription,
              ),
              SettingsPanel(children: rows),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _createBackup() async {
    final repository = store.repository;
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
                  controlAffinity: ListTileControlAffinity.trailing,
                ),
              ],
            ),
          ),
          actions: [
            M3EButton.text(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text(AppStrings.cancel),
            ),
            M3EButton.filled(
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
        rootDirectory: store.rootDirectory,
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
    final repository = store.repository;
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
                          : AppStrings.mestioraBackupNote,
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
                    M3ESegmentedButton<RestoreMode>(
                      segments: const [
                        M3ESegment(
                          value: RestoreMode.merge,
                          label: AppStrings.restoreModeMerge,
                        ),
                        M3ESegment(
                          value: RestoreMode.replace,
                          label: AppStrings.restoreModeReplace,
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
                M3EButton.text(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text(AppStrings.cancel),
                ),
                M3EButton.filled(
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
          rootDirectory: store.rootDirectory,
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
        store.reload();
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
