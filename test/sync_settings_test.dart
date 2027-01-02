import 'dart:io';

import 'package:ascbook/features/library/library_store.dart';
import 'package:ascbook/features/sync/google_drive_auth.dart';
import 'package:ascbook/features/sync/google_drive_client.dart';
import 'package:ascbook/features/sync/google_drive_sync.dart';
import 'package:ascbook/features/sync/sync_network.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('config round-trips sync preferences and cached storage', () async {
    final root = await Directory.systemTemp.createTemp('ascbook_sync_cfg');
    addTearDown(() => root.delete(recursive: true));
    final store = LibraryStore(root);
    await store.load();
    addTearDown(store.close);
    final repository = store.repository!;

    final saved = DriveSyncConfig(
      account: 'reader@example.com',
      backgroundSync: false,
      wifiOnly: false,
      paused: true,
      maxUploads: 4,
      maxDownloads: 1,
      quota: const DriveStorageQuota(
        limitBytes: 16106127360,
        usedBytes: 2147483648,
        driveUsedBytes: 1073741824,
        trashUsedBytes: 1024,
      ),
      quotaCheckedAt: 1700000000000,
    )..save(repository);

    final loaded = DriveSyncConfig.load(repository);
    expect(loaded.account, saved.account);
    expect(loaded.backgroundSync, isFalse);
    expect(loaded.wifiOnly, isFalse);
    expect(loaded.paused, isTrue);
    expect(loaded.maxUploads, 4);
    expect(loaded.maxDownloads, 1);
    expect(loaded.quotaCheckedAt, 1700000000000);
    expect(loaded.quota?.limitBytes, 16106127360);
    expect(loaded.quota?.usedBytes, 2147483648);
    expect(loaded.quota?.driveUsedBytes, 1073741824);
    expect(loaded.quota?.trashUsedBytes, 1024);
  });

  test('older config JSON gets safe defaults for the new fields', () async {
    final root = await Directory.systemTemp.createTemp('ascbook_sync_cfg');
    addTearDown(() => root.delete(recursive: true));
    final store = LibraryStore(root);
    await store.load();
    addTearDown(store.close);
    final repository = store.repository!;
    repository.setSetting(DriveSyncConfig.storageKey, '{"account":"a"}');

    final loaded = DriveSyncConfig.load(repository);
    expect(loaded.backgroundSync, isTrue);
    expect(loaded.wifiOnly, isTrue);
    expect(loaded.paused, isFalse);
    expect(loaded.maxUploads, 2);
    expect(loaded.maxDownloads, 2);
    expect(loaded.quota, isNull);
  });

  test('concurrency settings clamp to the supported range', () async {
    final root = await Directory.systemTemp.createTemp('ascbook_sync_cfg');
    addTearDown(() => root.delete(recursive: true));
    final store = LibraryStore(root);
    await store.load();
    addTearDown(store.close);
    final repository = store.repository!;
    repository.setSetting(
      DriveSyncConfig.storageKey,
      '{"account":"a","maxUploads":99,"maxDownloads":0}',
    );

    final loaded = DriveSyncConfig.load(repository);
    expect(loaded.maxUploads, 4);
    expect(loaded.maxDownloads, 1);
    expect(DriveSyncConfig.clampConcurrency(null), 2);
    expect(DriveSyncConfig.clampConcurrency(-1), 1);
  });

  test('Wi-Fi-only blocks mobile data but allows Wi-Fi', () {
    expect(networkAllowsSync(SyncNetworkType.none, wifiOnly: false), isFalse);
    expect(networkAllowsSync(SyncNetworkType.wifi, wifiOnly: true), isTrue);
    expect(networkAllowsSync(SyncNetworkType.mobile, wifiOnly: true), isFalse);
    expect(networkAllowsSync(SyncNetworkType.mobile, wifiOnly: false), isTrue);
    expect(networkAllowsSync(SyncNetworkType.other, wifiOnly: true), isTrue);
  });

  test('Drive storage quota parses Drive API strings and ratios', () {
    const raw = {
      'limit': '16106127360',
      'usage': '2147483648',
      'usageInDrive': '1073741824',
      'usageInDriveTrash': '1024',
    };
    final quota = DriveStorageQuota.fromJson(raw)!;
    expect(quota.isUnlimited, isFalse);
    expect(quota.limitBytes, 16106127360);
    expect(quota.usedBytes, 2147483648);
    expect(quota.driveUsedBytes, 1073741824);
    expect(quota.fractionUsed, closeTo(2147483648 / 16106127360, 1e-9));

    const unlimited = {'usage': '1024'};
    final noLimit = DriveStorageQuota.fromJson(unlimited)!;
    expect(noLimit.isUnlimited, isTrue);
    expect(noLimit.fractionUsed, isNull);
    expect(DriveStorageQuota.fromJson(null), isNull);
  });

  test('offline errors are told apart from Drive API failures', () {
    expect(isOfflineError(const DriveOfflineException()), isTrue);
    expect(isOfflineError(const GoogleDriveOfflineException()), isTrue);
    expect(isOfflineError(const SocketException('down')), isTrue);
    expect(isOfflineError(const DriveApiException('failed', 500)), isFalse);
    expect(isOfflineError(const GoogleDriveAuthException('denied')), isFalse);
  });
}
