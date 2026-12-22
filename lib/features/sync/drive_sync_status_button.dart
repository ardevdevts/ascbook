import 'package:material_ui/material_ui.dart';

import '../../core/app_icons.dart';
import '../../l10n/strings.dart';
import 'drive_storage_meter.dart';
import 'drive_sync_controller.dart';

/// Topbar cloud button that opens a small sync panel with progress, storage,
/// last sync time, the selected book count, and quick actions.
class DriveSyncStatusButton extends StatefulWidget {
  const DriveSyncStatusButton({
    super.key,
    required this.controller,
    required this.onManage,
  });

  final DriveSyncController controller;
  final VoidCallback onManage;

  @override
  State<DriveSyncStatusButton> createState() => _DriveSyncStatusButtonState();
}

class _DriveSyncStatusButtonState extends State<DriveSyncStatusButton> {
  final MenuController _menu = MenuController();

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return MenuAnchor(
      controller: _menu,
      alignmentOffset: const Offset(-280, 4),
      menuChildren: [
        ListenableBuilder(
          listenable: controller,
          builder: (context, _) => _SyncPanel(
            controller: controller,
            onManage: () {
              _menu.close();
              widget.onManage();
            },
          ),
        ),
      ],
      builder: (context, menu, _) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final scheme = Theme.of(context).colorScheme;
          final Widget icon;
          if (controller.syncing || controller.connecting) {
            icon = const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            );
          } else {
            final hasError =
                controller.lastError != null || controller.connectError != null;
            final offline = controller.connected && controller.offline;
            icon = Icon(
              offline ? AppIcons.cloudOff : AppIcons.cloud,
              color: hasError
                  ? scheme.error
                  : controller.connected && !controller.paused
                  ? scheme.onSurface
                  : scheme.onSurfaceVariant,
            );
          }
          final tooltip = controller.connected && controller.offline
              ? AppStrings.googleDriveOfflineShort
              : controller.connected && controller.paused
              ? AppStrings.googleDrivePaused
              : controller.connected && controller.waitingForWifi
              ? AppStrings.googleDriveWaitingForWifiShort
              : AppStrings.googleDriveSection;
          return IconButton(
            tooltip: tooltip,
            icon: icon,
            onPressed: () => menu.isOpen ? menu.close() : menu.open(),
          );
        },
      ),
    );
  }
}

class _SyncPanel extends StatelessWidget {
  const _SyncPanel({required this.controller, required this.onManage});

  final DriveSyncController controller;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
      height: 1.3,
    );
    final config = controller.config;
    final result = controller.lastResult;
    final lastSync = config.lastSyncAt;
    final lastSyncText = lastSync == null
        ? AppStrings.googleDriveNeverSynced
        : AppStrings.googleDriveLastSync(_formatTime(lastSync));
    final offline = controller.connected && controller.offline;
    final waitingForWifi = controller.connected && controller.waitingForWifi;

    return SizedBox(
      width: 320,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  offline ? AppIcons.cloudOff : AppIcons.cloud,
                  size: 18,
                  color: offline ? scheme.onSurfaceVariant : scheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    AppStrings.googleDriveSection,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              controller.connecting
                  ? AppStrings.googleDriveConnecting
                  : !controller.connected
                  ? AppStrings.googleDriveNotConnected
                  : config.account.isEmpty
                  ? AppStrings.googleDriveConnected
                  : AppStrings.googleDriveConnectedAs(config.account),
              style: theme.textTheme.bodyMedium,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (controller.connecting) ...[
              const SizedBox(height: 10),
              const ClipRRect(
                borderRadius: BorderRadius.all(Radius.circular(2)),
                child: LinearProgressIndicator(),
              ),
              const SizedBox(height: 6),
              Text(
                AppStrings.googleDriveOpeningBrowser,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: muted,
              ),
            ] else if (controller.syncing) ...[
              const SizedBox(height: 10),
              const ClipRRect(
                borderRadius: BorderRadius.all(Radius.circular(2)),
                child: LinearProgressIndicator(),
              ),
              const SizedBox(height: 6),
              Text(
                controller.progress.isEmpty
                    ? AppStrings.googleDriveSyncing
                    : controller.progress,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: muted,
              ),
            ] else if (controller.connectError != null &&
                !controller.connected) ...[
              const SizedBox(height: 8),
              Text(
                AppStrings.googleDriveConnectFailed(controller.connectError!),
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.error,
                  height: 1.3,
                ),
              ),
            ] else if (offline) ...[
              const SizedBox(height: 8),
              Text(
                AppStrings.googleDriveOffline,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: muted,
              ),
            ] else if (controller.paused) ...[
              const SizedBox(height: 8),
              Text(AppStrings.googleDrivePausedDescription, style: muted),
            ] else if (waitingForWifi) ...[
              const SizedBox(height: 8),
              Text(AppStrings.googleDriveWaitingForWifi, style: muted),
            ] else if (controller.lastError != null) ...[
              const SizedBox(height: 8),
              Text(
                AppStrings.googleDriveSyncFailed(controller.lastError!),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.error,
                  height: 1.3,
                ),
              ),
            ] else if (result != null) ...[
              const SizedBox(height: 8),
              Text(
                AppStrings.googleDriveSyncDone(
                  result.pulledBooks,
                  result.uploadedFiles,
                ),
                style: muted,
              ),
              if (result.skippedBookFiles > 0) ...[
                const SizedBox(height: 2),
                Text(
                  AppStrings.googleDriveSkippedFiles(result.skippedBookFiles),
                  style: muted,
                ),
              ],
            ],
            if (controller.connected) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    AppIcons.storage,
                    size: 15,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      AppStrings.googleDriveStorageTitle,
                      style: muted?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              DriveStorageMeter(controller: controller, showRefresh: true),
            ],
            const SizedBox(height: 8),
            Text(lastSyncText, style: muted),
            const SizedBox(height: 2),
            Text(
              AppStrings.googleDriveSyncSelectedCount(
                controller.selectedHashes.length,
              ),
              style: muted,
            ),
            if (controller.connected && !controller.hasSelection) ...[
              const SizedBox(height: 6),
              Text(AppStrings.googleDriveNoBooksSelected, style: muted),
            ],
            const SizedBox(height: 8),
            Divider(height: 1, color: scheme.outlineVariant),
            const SizedBox(height: 4),
            if (controller.syncing)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(AppIcons.pause, size: 18),
                title: const Text(AppStrings.googleDrivePause),
                onTap: () => controller.pauseSync(),
              )
            else if (controller.paused)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(AppIcons.play, size: 18),
                title: const Text(AppStrings.googleDriveResume),
                enabled: controller.connected,
                onTap: controller.connected
                    ? () => controller.resumeSync()
                    : null,
              )
            else
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(AppIcons.sync, size: 18),
                title: const Text(AppStrings.googleDriveSyncNow),
                enabled: controller.canSyncNow,
                onTap: controller.canSyncNow
                    ? () => controller.syncNow()
                    : null,
              ),
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(AppIcons.tune, size: 18),
              title: const Text(AppStrings.googleDriveManage),
              onTap: onManage,
            ),
          ],
        ),
      ),
    );
  }

  String _formatTime(int millis) {
    final local = DateTime.fromMillisecondsSinceEpoch(millis).toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }
}
