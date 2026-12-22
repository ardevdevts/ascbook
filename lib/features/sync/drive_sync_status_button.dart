import 'package:material_ui/material_ui.dart';

import '../../core/app_icons.dart';
import '../../l10n/strings.dart';
import 'drive_sync_controller.dart';

/// Topbar cloud button that opens a small sync panel with progress, last
/// sync time, the selected book count, and quick actions.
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
            icon = Icon(
              AppIcons.cloud,
              color:
                  controller.lastError != null ||
                      controller.connectError != null
                  ? scheme.error
                  : controller.connected
                  ? scheme.onSurface
                  : scheme.onSurfaceVariant,
            );
          }
          return IconButton(
            tooltip: AppStrings.googleDriveSection,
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
    final canSync =
        controller.connected && controller.hasSelection && !controller.syncing;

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
                Icon(AppIcons.cloud, size: 18, color: scheme.primary),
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
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(AppIcons.sync, size: 18),
              title: const Text(AppStrings.googleDriveSyncNow),
              enabled: canSync,
              onTap: canSync ? () => controller.syncNow() : null,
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
