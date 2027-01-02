import 'dart:async';

import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import '../../core/app_back_button.dart';
import '../../core/app_icons.dart';
import '../../l10n/strings.dart';
import '../library/library_store.dart';
import '../sync/drive_storage_meter.dart';
import '../sync/drive_sync_controller.dart';
import '../sync/google_drive_sync.dart';
import '../sync/sync_transfer_summary.dart';
import 'app_settings.dart';
import 'settings_widgets.dart';
import '../../core/app_switch_tile.dart';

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
    unawaited(_sync.refreshNetwork());
    if (_sync.connected) unawaited(_sync.refreshStorageQuota());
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
    if (!_sync.canSyncNow) return;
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
    } else if (_sync.offline) {
      _showMessage(AppStrings.googleDriveOffline);
    } else if (_sync.waitingForWifi) {
      _showMessage(AppStrings.googleDriveWaitingForWifi);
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
    final statusText = _sync.progress.isEmpty
        ? AppStrings.googleDriveSyncing
        : _sync.progress;
    final divider = Divider(
      height: 0.6,
      thickness: 0.6,
      indent: 16,
      color: scheme.outlineVariant,
    );
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    Widget banner(AppIconData icon, String text) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: AppIcon(icon, size: 20, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: muted)),
        ],
      ),
    );
    final showProgress =
        busy ||
        _sync.overallProgress != null ||
        _sync.activeTransfers.isNotEmpty;
    final rows = <Widget>[
      if (showProgress)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: _sync.connecting
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const ClipRRect(
                      borderRadius: BorderRadius.all(Radius.circular(2)),
                      child: LinearProgressIndicator(),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      AppStrings.googleDriveOpeningBrowser,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: muted,
                    ),
                  ],
                )
              : _sync.overallProgress != null ||
                    _sync.activeTransfers.isNotEmpty
              ? SyncTransferSummary(
                  overall: _sync.overallProgress,
                  transfers: _sync.activeTransfers,
                  titleFor: _sync.bookTitle,
                )
              : Column(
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
                      style: muted,
                    ),
                  ],
                ),
        ),
      if (showProgress) divider,
      if (_sync.connected) ...[
        if (_sync.offline && !_sync.syncing && !busy) ...[
          banner(AppIcons.cloudOff, AppStrings.googleDriveOffline),
          divider,
        ] else if (_sync.paused) ...[
          banner(AppIcons.pause, AppStrings.googleDrivePausedDescription),
          divider,
        ] else if (_sync.waitingForWifi) ...[
          banner(AppIcons.wifi, AppStrings.googleDriveWaitingForWifi),
          divider,
        ],
        ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 12,
          ),
          leading: AppIcon(
            _sync.offline ? AppIcons.cloudOff : AppIcons.cloud,
            size: 20,
          ),
          title: Text(
            _sync.config.account.isEmpty
                ? AppStrings.googleDriveConnected
                : AppStrings.googleDriveConnectedAs(_sync.config.account),
          ),
          subtitle: Text(_lastSyncText()),
        ),
        divider,
        ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 12,
          ),
          leading: const AppIcon(AppIcons.storage, size: 20),
          title: const Text(AppStrings.googleDriveStorageTitle),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DriveStorageMeter(controller: _sync, showRefresh: true),
                const SizedBox(height: 4),
                Text(AppStrings.googleDriveStorageDriveOnly, style: muted),
              ],
            ),
          ),
        ),
        divider,
        if (_sync.syncing)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 12,
            ),
            leading: const AppIcon(AppIcons.pause, size: 20),
            title: const Text(AppStrings.googleDrivePause),
            subtitle: Text(
              statusText,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () => _sync.pauseSync(),
          )
        else if (_sync.paused)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 12,
            ),
            leading: const AppIcon(AppIcons.play, size: 20),
            title: const Text(AppStrings.googleDriveResume),
            onTap: () => unawaited(_sync.resumeSync()),
          )
        else
          ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 12,
            ),
            leading: const AppIcon(AppIcons.sync, size: 20),
            title: const Text(AppStrings.googleDriveSyncNow),
            subtitle: _sync.lastError != null && !_sync.offline
                ? Text(
                    AppStrings.googleDriveSyncFailed(_sync.lastError!),
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: scheme.error),
                  )
                : null,
            enabled: _sync.canSyncNow,
            onTap: _syncNow,
          ),
        divider,
        AppSwitchTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 12,
          ),
          controlAffinity: ListTileControlAffinity.trailing,
          secondary: const AppIcon(AppIcons.cloud, size: 20),
          title: const Text(AppStrings.googleDriveBackgroundSync),
          subtitle: Text(
            _sync.backgroundSupported
                ? AppStrings.googleDriveBackgroundSyncMobile
                : AppStrings.googleDriveBackgroundSyncDesktop,
          ),
          value: _sync.config.backgroundSync,
          onChanged: busy
              ? null
              : (value) => unawaited(_sync.setBackgroundSync(value)),
        ),
        divider,
        AppSwitchTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 12,
          ),
          controlAffinity: ListTileControlAffinity.trailing,
          secondary: const AppIcon(AppIcons.wifi, size: 20),
          title: const Text(AppStrings.googleDriveWifiOnly),
          subtitle: const Text(AppStrings.googleDriveWifiOnlyDescription),
          value: _sync.config.wifiOnly,
          onChanged: (value) => unawaited(_sync.setWifiOnly(value)),
        ),
        divider,
        AppSwitchTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 12,
          ),
          controlAffinity: ListTileControlAffinity.trailing,
          secondary: const AppIcon(AppIcons.download, size: 20),
          title: const Text(AppStrings.googleDriveAutoDownload),
          subtitle: const Text(AppStrings.googleDriveAutoDownloadHint),
          value: _sync.config.autoDownload,
          onChanged: busy ? null : (value) => _sync.setAutoDownload(value),
        ),
        divider,
        _ConcurrencySettingTile(
          icon: AppIcons.upload,
          title: AppStrings.googleDriveMaxUploads,
          description: AppStrings.googleDriveMaxUploadsDescription,
          value: _sync.config.maxUploads,
          onChanged: _sync.setMaxUploads,
        ),
        divider,
        _ConcurrencySettingTile(
          icon: AppIcons.download,
          title: AppStrings.googleDriveMaxDownloads,
          description: AppStrings.googleDriveMaxDownloadsDescription,
          value: _sync.config.maxDownloads,
          onChanged: _sync.setMaxDownloads,
        ),
        divider,
        ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 12,
          ),
          leading: const AppIcon(AppIcons.book, size: 20),
          title: Text(
            AppStrings.googleDriveSyncSelectedCount(
              _sync.selectedHashes.length,
            ),
          ),
          subtitle: const Text(AppStrings.googleDriveSelectBooksHint),
        ),
        divider,
        ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 12,
          ),
          leading: AppIcon(AppIcons.delete, size: 20, color: scheme.error),
          title: Text(
            AppStrings.googleDriveDisconnect,
            style: Theme.of(context).textTheme.bodyLarge
                ?.copyWith(color: scheme.error),
          ),
          enabled: !busy,
          onTap: _disconnect,
        ),
      ] else ...[
        if (_sync.connectError != null) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppIcon(AppIcons.warning, size: 20, color: scheme.error),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    AppStrings.googleDriveConnectFailed(_sync.connectError!),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.error,
                    ),
                  ),
                ),
              ],
            ),
          ),
          divider,
        ],
        if (_sync.offline) ...[
          banner(AppIcons.cloudOff, AppStrings.googleDriveOffline),
          divider,
        ],
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Text(
            _sync.hasClientId
                ? AppStrings.googleDriveSetupHelp
                : AppStrings.googleDriveBuildMissingClientId,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        divider,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text(AppStrings.googleDriveSection),
      ),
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

class _ConcurrencySettingTile extends StatelessWidget {
  const _ConcurrencySettingTile({
    required this.icon,
    required this.title,
    required this.description,
    required this.value,
    required this.onChanged,
  });

  final AppIconData icon;
  final String title;
  final String description;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: AppIcon(icon, size: 20, color: scheme.onSurface),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.bodyLarge),
                    const SizedBox(height: 2),
                    Text(
                      description,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SegmentedButton<int>(
            segments: [
              for (
                var i = DriveSyncConfig.minConcurrency;
                i <= DriveSyncConfig.maxConcurrency;
                i++
              )
                ButtonSegment(value: i, label: Text('$i')),
            ],
            selected: {value},
            showSelectedIcon: false,
            onSelectionChanged: (selection) => onChanged(selection.first),
          ),
        ],
      ),
    );
  }
}
