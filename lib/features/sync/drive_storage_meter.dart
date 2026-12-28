import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart' hide CornerRounding, RoundedPolygon;

import '../../core/app_icons.dart';
import '../../l10n/strings.dart';
import '../library/library_location.dart';
import 'drive_sync_controller.dart';

/// Shows how much Google Drive storage the connected account has used.
///
/// The figures come from Drive's `about.storageQuota`, cached on the last
/// successful read so they still show while offline.
class DriveStorageMeter extends StatelessWidget {
  const DriveStorageMeter({
    super.key,
    required this.controller,
    this.showRefresh = false,
  });

  final DriveSyncController controller;
  final bool showRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      fontSize: 12,
      color: scheme.onSurfaceVariant,
      height: 1.3,
    );
    final quota = controller.quota;
    final refresh = showRefresh
        ? M3EIconButton(
            tooltip: AppStrings.googleDriveStorageRefresh,
            icon: controller.storageRefreshing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: M3EProgressIndicator.circular(strokeWidth: 2),
                  )
                : const Icon(AppIcons.sync, size: 18),
            onPressed: controller.storageRefreshing || !controller.connected
                ? null
                : () => controller.refreshStorageQuota(),
            variant: M3EIconButtonVariant.tonal,
            size: M3EIconButtonSize.xs,
          )
        : null;
    if (quota == null) {
      return Row(
        children: [
          Expanded(
            child: Text(
              controller.storageRefreshing
                  ? AppStrings.googleDriveSyncing
                  : AppStrings.googleDriveStorageUnavailable,
              style: muted,
            ),
          ),
          ?refresh,
        ],
      );
    }
    final used = quota.usedBytes;
    final limit = quota.limitBytes;
    final usageText = used == null
        ? AppStrings.googleDriveStorageUnavailable
        : quota.isUnlimited
        ? AppStrings.googleDriveStorageUnlimited(formatStorageBytes(used))
        : AppStrings.googleDriveStorageUsed(
            formatStorageBytes(used),
            formatStorageBytes(limit!),
          );
    final fraction = quota.fractionUsed;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (fraction != null)
          ClipRRect(
            borderRadius: const BorderRadius.all(Radius.circular(2)),
            child: M3EProgressIndicator.linear(value: fraction, strokeWidth: 4),
          ),
        if (fraction != null) const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: Text(usageText, style: muted)),
            ?refresh,
          ],
        ),
      ],
    );
  }
}
