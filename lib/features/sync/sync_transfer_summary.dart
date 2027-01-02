import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import '../../l10n/strings.dart';
import 'sync_transfer_progress.dart';

String transferActionLabel(SyncTransferDirection direction) =>
    direction == SyncTransferDirection.upload
    ? AppStrings.googleDriveUploadAction
    : AppStrings.googleDriveDownloadAction;

String transferStatsText(SyncTransferProgress transfer) =>
    AppStrings.googleDriveTransferProgress(
      transfer.percent,
      formatTransferSpeed(transfer.bytesPerSecond),
    );

String transferBookProgressText(SyncTransferProgress transfer) =>
    AppStrings.googleDriveTransferBookProgress(
      transferActionLabel(transfer.direction),
      transfer.percent,
      formatTransferSpeed(transfer.bytesPerSecond),
    );

String overallProgressText(SyncOverallProgress overall) {
  final title = overall.direction == SyncTransferDirection.upload
      ? AppStrings.googleDriveUploadProgress(
          overall.completedCount,
          overall.totalCount,
        )
      : AppStrings.googleDriveDownloadProgress(
          overall.completedCount,
          overall.totalCount,
        );
  final stats = AppStrings.googleDriveTransferProgress(
    overall.percent,
    formatTransferSpeed(overall.bytesPerSecond),
  );
  return '$title · $stats';
}

/// Overall progress bar with a compact list of active per-book transfers.
class SyncTransferSummary extends StatelessWidget {
  const SyncTransferSummary({
    super.key,
    required this.overall,
    required this.transfers,
    required this.titleFor,
    this.maxTransfers = 4,
  });

  final SyncOverallProgress? overall;
  final List<SyncTransferProgress> transfers;
  final String? Function(String bookId) titleFor;
  final int maxTransfers;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final active = [
      for (final transfer in transfers)
        if (!transfer.complete) transfer,
    ];
    final shown = active.take(maxTransfers).toList();
    final extra = active.length - shown.length;
    final progress = overall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (progress != null) ...[
          Text(overallProgressText(progress), style: muted),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: const BorderRadius.all(Radius.circular(2)),
            child: LinearProgressIndicator(
              minHeight: 4,
              value: progress.totalBytes > 0 || progress.complete
                  ? progress.fraction
                  : null,
            ),
          ),
        ],
        if (shown.isNotEmpty) ...[
          if (progress != null) const SizedBox(height: 10),
          for (var i = 0; i < shown.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            _TransferRow(
              title: titleFor(shown[i].bookId) ?? shown[i].bookId,
              transfer: shown[i],
              muted: muted,
            ),
          ],
          if (extra > 0) ...[
            const SizedBox(height: 6),
            Text(AppStrings.googleDriveMoreTransfers(extra), style: muted),
          ],
        ],
      ],
    );
  }
}

class _TransferRow extends StatelessWidget {
  const _TransferRow({
    required this.title,
    required this.transfer,
    required this.muted,
  });

  final String title;
  final SyncTransferProgress transfer;
  final TextStyle? muted;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: muted,
              ),
            ),
            const SizedBox(width: 8),
            Text(transferStatsText(transfer), style: muted),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: const BorderRadius.all(Radius.circular(2)),
          child: LinearProgressIndicator(
            minHeight: 2,
            value: transfer.totalBytes > 0 || transfer.complete
                ? transfer.fraction
                : null,
          ),
        ),
      ],
    );
  }
}
