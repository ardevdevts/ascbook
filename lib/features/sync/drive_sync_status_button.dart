import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart' hide CornerRounding, RoundedPolygon;

import '../../core/app_icons.dart';
import '../../core/m3_surface.dart';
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
  Future<void> _openPanel(BuildContext context) {
    final controller = widget.controller;
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => M3Dialog(
        padding: EdgeInsets.zero,
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => _SyncPanel(
            controller: controller,
            onManage: () {
              Navigator.of(dialogContext).pop();
              widget.onManage();
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final Widget icon;
        if (controller.syncing || controller.connecting) {
          icon = const SizedBox(
            width: 18,
            height: 18,
            child: M3EProgressIndicator.circular(strokeWidth: 2),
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
        return M3EIconButton(
          tooltip: tooltip,
          icon: icon,
          onPressed: () => _openPanel(context),
          variant: M3EIconButtonVariant.tonal,
          size: M3EIconButtonSize.sm,
        );
      },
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
      fontSize: 12.5,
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

    final Widget primaryAction;
    if (controller.syncing) {
      primaryAction = M3EButton.icon(style: M3EButtonStyle.filled, 
        onPressed: () => controller.pauseSync(),
        icon: const Icon(AppIcons.pause, size: 18),
        label: const Text(AppStrings.googleDrivePause),
      );
    } else if (controller.paused) {
      primaryAction = M3EButton.icon(style: M3EButtonStyle.filled, 
        onPressed: controller.connected ? () => controller.resumeSync() : null,
        icon: const Icon(AppIcons.play, size: 18),
        label: const Text(AppStrings.googleDriveResume),
      );
    } else {
      primaryAction = M3EButton.icon(style: M3EButtonStyle.filled, 
        onPressed: controller.canSyncNow ? () => controller.syncNow() : null,
        icon: const Icon(AppIcons.sync, size: 18),
        label: const Text(AppStrings.googleDriveSyncNow),
      );
    }

    return SizedBox(
      width: 320,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  offline ? AppIcons.cloudOff : AppIcons.cloud,
                  size: 20,
                  color: offline ? scheme.onSurfaceVariant : scheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    AppStrings.googleDriveSection,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 16,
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
                child: M3EProgressIndicator.linear(strokeWidth: 4),
              ),
              const SizedBox(height: 8),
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
                child: M3EProgressIndicator.linear(strokeWidth: 4),
              ),
              const SizedBox(height: 8),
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
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(
                    AppIcons.storage,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      AppStrings.googleDriveStorageTitle,
                      style: muted?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              DriveStorageMeter(controller: controller, showRefresh: true),
            ],
            const SizedBox(height: 12),
            const Divider(height: 0.6, thickness: 0.6),
            _SyncInfoRow(icon: AppIcons.clock, title: lastSyncText),
            const Divider(height: 0.6, thickness: 0.6),
            _SyncInfoRow(
              icon: AppIcons.book,
              title: AppStrings.googleDriveSyncSelectedCount(
                controller.selectedHashes.length,
              ),
              subtitle: controller.connected && !controller.hasSelection
                  ? AppStrings.googleDriveNoBooksSelected
                  : null,
            ),
            const SizedBox(height: 12),
            primaryAction,
            const SizedBox(height: 8),
            M3EButton.icon(style: M3EButtonStyle.outlined, 
              onPressed: onManage,
              icon: const Icon(AppIcons.tune, size: 18),
              label: const Text(AppStrings.googleDriveManage),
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

class _SyncInfoRow extends StatelessWidget {
  const _SyncInfoRow({required this.icon, required this.title, this.subtitle});

  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      fontSize: 12.5,
      color: scheme.onSurfaceVariant,
      height: 1.3,
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Icon(icon, size: 18, color: scheme.onSurfaceVariant),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(title, style: muted),
                  if (subtitle != null) Text(subtitle!, style: muted),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
