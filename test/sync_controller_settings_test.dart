import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ascbook/features/library/book_record.dart';
import 'package:ascbook/features/library/library_repository.dart';
import 'package:ascbook/features/library/library_store.dart';
import 'package:ascbook/features/settings/app_settings.dart';
import 'package:ascbook/features/sync/drive_sync_controller.dart';
import 'package:ascbook/features/sync/google_drive_auth.dart';
import 'package:ascbook/features/sync/google_drive_client.dart';
import 'package:ascbook/features/sync/google_drive_sync.dart';
import 'package:ascbook/features/sync/sync_background.dart';
import 'package:ascbook/features/sync/sync_network.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

class _FakeDrive implements DriveApi {
  final Map<String, List<int>> files = {};
  int folderCalls = 0;

  @override
  Future<String> ensureFolder(String path) async {
    folderCalls++;
    return path;
  }

  @override
  Future<Map<String, DriveRemoteFile>> listTree(String rootPath) async {
    final prefix = rootPath.endsWith('/') ? rootPath : '$rootPath/';
    final result = <String, DriveRemoteFile>{};
    for (final entry in files.entries) {
      if (!entry.key.startsWith(prefix)) continue;
      final relative = entry.key.substring(prefix.length);
      result[relative] = DriveRemoteFile(
        id: entry.key,
        name: relative.split('/').last,
        isFolder: false,
        size: entry.value.length,
      );
    }
    return result;
  }

  @override
  Future<String> downloadTextById(String id) async => utf8.decode(files[id]!);

  @override
  Future<void> downloadFileById(
    String id,
    File destination, {
    void Function(int receivedBytes, int? totalBytes)? onProgress,
  }) async {
    await destination.parent.create(recursive: true);
    final bytes = files[id]!;
    onProgress?.call(0, bytes.length);
    await destination.writeAsBytes(bytes);
    onProgress?.call(bytes.length, bytes.length);
  }

  @override
  Future<void> deleteFile(String id) async {
    files.remove(id);
  }

  @override
  Future<DriveRemoteFile> uploadFile({
    required File file,
    required String remotePath,
    String? existingId,
    void Function(int sentBytes, int totalBytes)? onProgress,
  }) async {
    final bytes = await file.readAsBytes();
    onProgress?.call(bytes.length, bytes.length);
    files[remotePath] = bytes;
    return DriveRemoteFile(
      id: remotePath,
      name: remotePath.split('/').last,
      isFolder: false,
      size: bytes.length,
    );
  }

  @override
  Future<DriveStorageQuota> storageQuota() async => const DriveStorageQuota(
    limitBytes: 15 * 1024 * 1024 * 1024,
    usedBytes: 2 * 1024 * 1024 * 1024,
  );

  @override
  void close() {}
}

class _FakeConnectivity implements SyncConnectivity {
  _FakeConnectivity(this._current);

  SyncNetworkType _current;
  final StreamController<SyncNetworkType> _controller =
      StreamController<SyncNetworkType>.broadcast();

  void emit(SyncNetworkType value) {
    _current = value;
    _controller.add(value);
  }

  @override
  Future<SyncNetworkType> current() async => _current;

  @override
  Stream<SyncNetworkType> get changes => _controller.stream;

  @override
  Future<void> close() async {
    await _controller.close();
  }
}

class _FakeBackgroundScheduler extends SyncBackgroundScheduler {
  @override
  Future<void> apply({required bool enabled, required bool wifiOnly}) async {}
}

class _FakeAuth extends GoogleDriveAuth {
  _FakeAuth() : super(clientId: 'test');

  @override
  Future<GoogleDriveTokens?> loadTokens() async => const GoogleDriveTokens(
    accessToken: 'access',
    refreshToken: 'refresh',
    expiresAt: 4102444800000,
    clientId: 'test',
  );

  @override
  Future<String> accessToken({bool forceRefresh = false}) async => 'access';
}

class _Device {
  _Device({
    required this.root,
    required this.store,
    required this.repository,
    required this.settings,
    required this.connectivity,
    required this.controller,
  });

  final Directory root;
  final LibraryStore store;
  final LibraryRepository repository;
  final AppSettingsController settings;
  final _FakeConnectivity connectivity;
  final DriveSyncController controller;

  Future<void> dispose() async {
    controller.dispose();
    store.close();
    await root.delete(recursive: true);
  }
}

Future<_Device> _openDevice(
  _FakeDrive drive,
  _FakeConnectivity connectivity,
) async {
  final root = await Directory.systemTemp.createTemp('ascbook_sync_ctrl');
  final store = LibraryStore(root);
  await store.load();
  final repository = store.repository!;
  final settings = AppSettingsController();
  await settings.load(repository);
  final controller = DriveSyncController(
    store: store,
    settings: settings,
    auth: _FakeAuth(),
    apiFactory: (_) => drive,
    connectivity: connectivity,
    backgroundScheduler: _FakeBackgroundScheduler(),
    changeCheckInterval: const Duration(hours: 1),
    changeDebounce: const Duration(milliseconds: 10),
  );
  return _Device(
    root: root,
    store: store,
    repository: repository,
    settings: settings,
    connectivity: connectivity,
    controller: controller,
  );
}

Future<void> _addBook(_Device device, String id) async {
  final libraryDir = Directory(p.join(device.root.path, 'library'))
    ..createSync(recursive: true);
  final bytes = 'epub bytes for $id';
  await File(p.join(libraryDir.path, '$id.epub')).writeAsString(bytes);
  device.store.add(
    BookRecord(
      id: id,
      title: 'Book $id',
      authors: const ['Jane Doe'],
      format: BookFormat.epub,
      fileRelativePath: 'library/$id.epub',
      originalFileName: '$id.epub',
      fileSizeBytes: bytes.length,
      sha256: sha256.convert(utf8.encode(bytes)).toString(),
      addedAt: DateTime.utc(2026, 12, 1),
    ),
  );
  device.repository.setReadestMd5(id, 'md5-$id');
}

Future<void> _waitForIdle(DriveSyncController controller) async {
  for (var i = 0; i < 500; i++) {
    final idle =
        !controller.syncing &&
        !controller.connecting &&
        !controller.storageRefreshing;
    if (idle) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
      if (!controller.syncing &&
          !controller.connecting &&
          !controller.storageRefreshing) {
        return;
      }
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  fail('DriveSyncController did not become idle');
}

Future<void> _waitForFolderCalls(_FakeDrive drive, int previous) async {
  for (var i = 0; i < 300; i++) {
    if (drive.folderCalls > previous) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  fail('Drive sync did not start');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<_Device> devices;
  late _FakeDrive drive;
  late _FakeConnectivity connectivity;

  setUp(() {
    devices = [];
    drive = _FakeDrive();
    connectivity = _FakeConnectivity(SyncNetworkType.wifi);
  });

  tearDown(() async {
    for (final device in devices) {
      await device.dispose();
    }
  });

  Future<_Device> device() async {
    final created = await _openDevice(drive, connectivity);
    devices.add(created);
    return created;
  }

  Future<_Device> readyDevice() async {
    final created = await device();
    await _addBook(created, 'book-1');
    await created.controller.init();
    await _waitForIdle(created.controller);
    await created.controller.toggleBook('book-1');
    await _waitForIdle(created.controller);
    return created;
  }

  test('Wi-Fi-only holds sync on mobile data and resumes on Wi-Fi', () async {
    final a = await readyDevice();
    final before = drive.folderCalls;

    connectivity.emit(SyncNetworkType.mobile);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(a.controller.waitingForWifi, isTrue);
    expect(a.controller.canSyncNow, isFalse);
    expect(await a.controller.syncNow(), isNull);
    expect(drive.folderCalls, before);

    await _addBook(a, 'book-2');
    await a.controller.toggleBook('book-2');
    expect(drive.folderCalls, before);

    connectivity.emit(SyncNetworkType.wifi);
    await _waitForFolderCalls(drive, before);
    await _waitForIdle(a.controller);
    expect(a.controller.waitingForWifi, isFalse);
    expect(a.controller.canSyncNow, isTrue);
  });

  test('pausing stops sync and resuming starts it again', () async {
    final a = await readyDevice();
    final before = drive.folderCalls;

    await a.controller.pauseSync();
    expect(a.controller.paused, isTrue);
    expect(a.controller.canSyncNow, isFalse);
    expect(await a.controller.syncNow(), isNull);
    expect(drive.folderCalls, before);

    await a.controller.resumeSync();
    await _waitForFolderCalls(drive, before);
    await _waitForIdle(a.controller);
    expect(a.controller.paused, isFalse);
  });

  test(
    'offline state follows connectivity and clears when back online',
    () async {
      final a = await readyDevice();
      final before = drive.folderCalls;

      connectivity.emit(SyncNetworkType.none);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(a.controller.offline, isTrue);
      expect(a.controller.canSyncNow, isFalse);
      expect(await a.controller.syncNow(), isNull);
      expect(drive.folderCalls, before);

      await _addBook(a, 'book-2');
      await a.controller.toggleBook('book-2');
      expect(drive.folderCalls, before);

      connectivity.emit(SyncNetworkType.wifi);
      await _waitForFolderCalls(drive, before);
      await _waitForIdle(a.controller);
      expect(a.controller.offline, isFalse);
    },
  );

  test('storage quota refresh caches and persists the quota', () async {
    final a = await readyDevice();
    await a.controller.refreshStorageQuota();
    expect(a.controller.storageRefreshing, isFalse);
    expect(a.controller.quota?.limitBytes, 15 * 1024 * 1024 * 1024);
    expect(a.controller.quota?.usedBytes, 2 * 1024 * 1024 * 1024);
    expect(a.controller.config.quotaCheckedAt, isNotNull);
    final saved = DriveSyncConfig.load(a.repository);
    expect(saved.quota?.limitBytes, 15 * 1024 * 1024 * 1024);
    expect(saved.quotaCheckedAt, a.controller.config.quotaCheckedAt);
  });

  test('concurrency settings persist and clamp', () async {
    final a = await device();
    await a.controller.init();
    await _waitForIdle(a.controller);
    expect(a.controller.config.maxUploads, 2);
    expect(a.controller.config.maxDownloads, 2);

    a.controller.setMaxUploads(4);
    a.controller.setMaxDownloads(1);
    expect(DriveSyncConfig.load(a.repository).maxUploads, 4);
    expect(DriveSyncConfig.load(a.repository).maxDownloads, 1);

    a.controller.setMaxUploads(99);
    a.controller.setMaxDownloads(0);
    expect(a.controller.config.maxUploads, 4);
    expect(a.controller.config.maxDownloads, 1);
  });
}
