import 'package:material_ui/material_ui.dart';

import '../../core/app_icons.dart';
import '../../l10n/strings.dart';
import '../library/library_store.dart';
import '../sync/drive_sync_controller.dart';
import 'app_settings.dart';
import 'settings_widgets.dart';

/// Connect a Google account and sync the selected books through the user's
/// Drive.
class GoogleDriveSettingsScreen extends StatefulWidget {
  const GoogleDriveSettingsScreen({
    super.key,
    required this.settings,
    required this.store,
    required this.sync,
  });

  final AppSettingsController settings;
  final LibraryStore store;
  final DriveSyncController sync;

  @override
  State<GoogleDriveSettingsScreen> createState() =>
      _GoogleDriveSettingsScreenState();
}

class _GoogleDriveSettingsScreenState extends State<GoogleDriveSettingsScreen> {
  DriveSyncController get _sync => widget.sync;

  @override
  void initState() {
    super.initState();
    _sync.addListener(_onSyncChanged);
  }

  @override
  void dispose() {
    _sync.removeListener(_onSyncChanged);
    super.dispose();
  }

  void _onSyncChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _connect() async {
    if (_sync.connecting || _sync.syncing || !_sync.hasClientId) return;
    try {
      final label = await _sync.connect();
      if (!mounted) return;
      _showMessage(
        AppStrings.googleDriveConnectDone(
          (label ?? '').isEmpty ? 'Google Drive' : label!,
        ),
      );
    } on Object catch (error) {
      if (mounted) {
        _showMessage(AppStrings.googleDriveConnectFailed('$error'));
      }
    }
  }

  Future<void> _disconnect() async {
    if (_sync.connecting || _sync.syncing) return;
    await _sync.disconnect();
    if (!mounted) return;
    _showMessage(AppStrings.googleDriveDisconnected);
  }

  Future<void> _syncNow() async {
    if (_sync.connecting || _sync.syncing || !_sync.connected) return;
    if (!_sync.hasSelection) {
      _showMessage(AppStrings.googleDriveNoBooksSelected);
      return;
    }
    final result = await _sync.syncNow();
    if (!mounted) return;
    if (result != null) {
      _showMessage(
        AppStrings.googleDriveSyncDone(
          result.pulledBooks,
          result.uploadedFiles,
        ),
      );
    } else if (_sync.lastError != null) {
      _showMessage(AppStrings.googleDriveSyncFailed(_sync.lastError!));
    }
  }

  String _lastSyncText() {
    final time = _sync.config.lastSyncAt;
    if (time == null) return AppStrings.googleDriveNeverSynced;
    final local = DateTime.fromMillisecondsSinceEpoch(time).toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return AppStrings.googleDriveLastSync(
      '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final busy = _sync.connecting || _sync.syncing;
    final statusText = _sync.connecting
        ? AppStrings.googleDriveOpeningBrowser
        : _sync.progress.isEmpty
        ? AppStrings.googleDriveSyncing
        : _sync.progress;
    final divider = Divider(
      height: 0.6,
      thickness: 0.6,
      indent: 14,
      color: scheme.outlineVariant,
    );
    final rows = <Widget>[
      if (busy)
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ClipRRect(
                borderRadius: BorderRadius.all(Radius.circular(2)),
                child: LinearProgressIndicator(),
              ),
              const SizedBox(height: 8),
              Text(
                statusText,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      if (busy) divider,
      if (_sync.connected) ...[
        ListTile(
          leading: const Icon(AppIcons.cloud, size: 20),
          title: Text(
            _sync.config.account.isEmpty
                ? AppStrings.googleDriveConnected
                : AppStrings.googleDriveConnectedAs(_sync.config.account),
          ),
          subtitle: Text(_lastSyncText()),
        ),
        divider,
        ListTile(
          leading: const Icon(AppIcons.sync, size: 20),
          title: const Text(AppStrings.googleDriveSyncNow),
          enabled: !busy && _sync.hasSelection,
          onTap: _syncNow,
        ),
        divider,
        SwitchListTile(
          secondary: const Icon(AppIcons.download, size: 20),
          title: const Text(AppStrings.googleDriveAutoDownload),
          subtitle: const Text(AppStrings.googleDriveAutoDownloadHint),
          value: _sync.config.autoDownload,
          onChanged: busy ? null : (value) => _sync.setAutoDownload(value),
        ),
        divider,
        ListTile(
          leading: const Icon(AppIcons.book, size: 20),
          title: Text(
            AppStrings.googleDriveSyncSelectedCount(
              _sync.selectedHashes.length,
            ),
          ),
          subtitle: const Text(AppStrings.googleDriveSelectBooksHint),
        ),
        divider,
        ListTile(
          leading: const Icon(AppIcons.delete, size: 20),
          title: const Text(AppStrings.googleDriveDisconnect),
          enabled: !busy,
          onTap: _disconnect,
        ),
      ] else ...[
        if (_sync.connectError != null) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(AppIcons.warning, size: 20, color: scheme.error),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    AppStrings.googleDriveConnectFailed(_sync.connectError!),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.error,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
          divider,
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Text(
            _sync.hasClientId
                ? AppStrings.googleDriveSetupHelp
                : AppStrings.googleDriveBuildMissingClientId,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.35,
            ),
          ),
        ),
        divider,
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          child: Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed: busy || !_sync.hasClientId ? null : _connect,
              child: const Text(AppStrings.googleDriveConnect),
            ),
          ),
        ),
      ],
    ];
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.googleDriveSection)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              const SettingsSectionHeader(
                title: AppStrings.googleDriveSection,
                description: AppStrings.googleDriveDescription,
              ),
              SettingsPanel(children: rows),
            ],
          ),
        ),
      ),
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}
