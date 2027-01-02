import 'package:ascbook/features/sync/sync_transfer_progress.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('tracks per-book and overall bytes, percent, and speed', () {
    final start = DateTime.utc(2027, 1, 1);
    var now = start;
    SyncTransferProgress? lastTransfer;
    SyncOverallProgress? lastOverall;
    final tracker = SyncTransferTracker(
      clock: () => now,
      reportInterval: Duration.zero,
      onUpdate: (transfer, overall) {
        if (transfer != null) lastTransfer = transfer;
        if (overall != null) lastOverall = overall;
      },
    );
    tracker.beginPhase(SyncTransferDirection.upload, const [
      SyncTransferPlan(taskId: 't1', bookId: 'book-1', totalBytes: 1000),
      SyncTransferPlan(taskId: 't2', bookId: 'book-1', totalBytes: 200),
      SyncTransferPlan(taskId: 't3', bookId: 'book-2', totalBytes: 2000),
    ]);
    expect(lastOverall!.totalCount, 3);
    expect(lastOverall!.totalBytes, 3200);
    expect(lastOverall!.percent, 0);
    expect(lastOverall!.direction, SyncTransferDirection.upload);

    tracker.startTask('t1');
    now = start.add(const Duration(seconds: 1));
    tracker.updateTask('t1', 500);
    expect(lastTransfer!.bookId, 'book-1');
    expect(lastTransfer!.percent, 41);
    expect(lastTransfer!.bytesPerSecond, closeTo(500, 0.01));
    expect(lastOverall!.percent, 15);
    expect(lastOverall!.bytesPerSecond, closeTo(500, 0.01));
    expect(lastOverall!.activeCount, 1);

    now = start.add(const Duration(seconds: 2));
    tracker.updateTask('t1', 1000);
    expect(lastTransfer!.percent, 83);
    expect(lastTransfer!.bytesPerSecond, closeTo(500, 0.01));
    expect(lastOverall!.percent, 31);
    expect(lastOverall!.bytesPerSecond, closeTo(500, 0.01));

    tracker.startTask('t2');
    now = start.add(const Duration(seconds: 3));
    tracker.updateTask('t2', 200);
    tracker.completeTask('t2');
    tracker.completeTask('t1');
    expect(lastTransfer!.complete, isTrue);
    expect(lastTransfer!.percent, 100);
    expect(lastTransfer!.fraction, 1.0);
    expect(lastOverall!.completedCount, 2);
    expect(lastOverall!.activeCount, 0);
    expect(lastOverall!.percent, 37);

    tracker.startTask('t3');
    now = start.add(const Duration(seconds: 4));
    tracker.updateTask('t3', 2000);
    tracker.completeTask('t3');
    expect(lastOverall!.complete, isTrue);
    expect(lastOverall!.percent, 100);
    expect(lastOverall!.completedCount, 3);
    expect(lastOverall!.activeCount, 0);
  });

  test('updates totals when a transfer reports its size', () {
    final start = DateTime.utc(2027, 1, 1);
    var now = start;
    SyncTransferProgress? lastTransfer;
    SyncOverallProgress? lastOverall;
    final tracker = SyncTransferTracker(
      clock: () => now,
      reportInterval: Duration.zero,
      onUpdate: (transfer, overall) {
        if (transfer != null) lastTransfer = transfer;
        if (overall != null) lastOverall = overall;
      },
    );
    tracker.beginPhase(SyncTransferDirection.download, const [
      SyncTransferPlan(taskId: 't1', bookId: 'book-1', totalBytes: 0),
    ]);
    tracker.startTask('t1');
    now = start.add(const Duration(seconds: 1));
    tracker.updateTask('t1', 50, totalBytes: 100);
    expect(lastTransfer!.totalBytes, 100);
    expect(lastTransfer!.percent, 50);
    expect(lastOverall!.totalBytes, 100);
    expect(lastOverall!.percent, 50);
  });

  test('formats transfer bytes and speeds', () {
    expect(formatTransferBytes(512), '512 B');
    expect(formatTransferBytes(1536), '1.5 KB');
    expect(formatTransferBytes(5 * 1024 * 1024), '5.0 MB');
    expect(formatTransferSpeed(1536), '1.5 KB/s');
    expect(formatTransferSpeed(0), '');
    expect(formatTransferSpeed(double.nan), '');
  });
}
