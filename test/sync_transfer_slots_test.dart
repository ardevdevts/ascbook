import 'package:ascbook/features/sync/sync_transfer_slots.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('bounds acquisitions and hands slots to waiters', () async {
    final slots = SyncTransferSlots(limit: 1);
    expect(await slots.acquire(), isTrue);
    var secondAcquired = false;
    final second = slots.acquire().then((value) {
      secondAcquired = value;
      return value;
    });
    await Future<void>.delayed(Duration.zero);
    expect(secondAcquired, isFalse);

    slots.release();
    expect(await second, isTrue);
    expect(slots.limit, 1);
    slots.release();
  });

  test(
    'updating the limit wakes waiters and lowering applies afterwards',
    () async {
      final slots = SyncTransferSlots(limit: 1);
      expect(await slots.acquire(), isTrue);
      final second = slots.acquire();
      final third = slots.acquire();
      await Future<void>.delayed(Duration.zero);

      slots.updateLimit(2);
      expect(await second, isTrue);
      var thirdDone = false;
      final thirdPending = third.then((value) {
        thirdDone = true;
        return value;
      });
      await Future<void>.delayed(Duration.zero);
      expect(thirdDone, isFalse);

      slots.updateLimit(1);
      slots.release();
      await Future<void>.delayed(Duration.zero);
      expect(thirdDone, isFalse);

      slots.release();
      expect(await thirdPending, isTrue);
      slots.release();
    },
  );

  test('dispose denies pending and future acquisitions', () async {
    final slots = SyncTransferSlots(limit: 1);
    expect(await slots.acquire(), isTrue);
    final pending = slots.acquire();
    await Future<void>.delayed(Duration.zero);
    slots.dispose();
    expect(await pending, isFalse);
    expect(await slots.acquire(), isFalse);
  });
}
