import 'dart:convert';
import 'dart:io';

import 'package:ascbook/core/db/app_database.dart';
import 'package:ascbook/features/annotations/book_note.dart';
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
import 'package:sqlite3/sqlite3.dart';

class _FakeDrive implements DriveApi {
  final Map<String, List<int>> files = {};
  final List<String> downloadedIds = [];

  @override
  Future<String> ensureFolder(String path) async => path;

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
    downloadedIds.add(id);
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
  @override
  Future<SyncNetworkType> current() async => SyncNetworkType.wifi;

  @override
  Stream<SyncNetworkType> get changes => const Stream.empty();

  @override
  Future<void> close() async {}
}

class _FakeBackgroundScheduler extends SyncBackgroundScheduler {
  @override
  Future<void> apply({required bool enabled, required bool wifiOnly}) async {}
}

class _FakeAuth extends GoogleDriveAuth {
  _FakeAuth() : super(clientId: 'test');

  bool connected = true;

  @override
  Future<GoogleDriveTokens?> loadTokens() async => connected
      ? const GoogleDriveTokens(
          accessToken: 'access',
          refreshToken: 'refresh',
          expiresAt: 4102444800000,
          clientId: 'test',
        )
      : null;

  @override
  Future<String> accessToken({bool forceRefresh = false}) async => 'access';

  @override
  Future<void> disconnect() async {
    connected = false;
  }
}

class _Device {
  _Device({
    required this.root,
    required this.store,
    required this.repository,
    required this.settings,
    required this.auth,
    required this.controller,
  });

  final Directory root;
  final LibraryStore store;
  final LibraryRepository repository;
  final AppSettingsController settings;
  final _FakeAuth auth;
  final DriveSyncController controller;

  Future<void> dispose() async {
    controller.dispose();
    store.close();
    await root.delete(recursive: true);
  }
}

const _epubBytes = 'epub bytes for sync e2e';
const _secondEpubBytes = 'second epub bytes for sync e2e';
const _coverBytes = 'fake cover bytes';

Future<_Device> _openDevice(_FakeDrive drive) async {
  final root = await Directory.systemTemp.createTemp('ascbook_sync_e2e');
  final store = LibraryStore(root);
  await store.load();
  final repository = store.repository!;
  final settings = AppSettingsController();
  await settings.load(repository);
  final auth = _FakeAuth();
  final controller = DriveSyncController(
    store: store,
    settings: settings,
    auth: auth,
    apiFactory: (_) => drive,
    connectivity: _FakeConnectivity(),
    backgroundScheduler: _FakeBackgroundScheduler(),
    changeCheckInterval: const Duration(hours: 1),
    changeDebounce: const Duration(hours: 1),
  );
  return _Device(
    root: root,
    store: store,
    repository: repository,
    settings: settings,
    auth: auth,
    controller: controller,
  );
}

Future<void> _addBook(
  _Device device, {
  required String id,
  required String title,
  required String bytes,
  bool withCover = false,
}) async {
  final libraryDir = Directory(p.join(device.root.path, 'library'))
    ..createSync(recursive: true);
  await File(p.join(libraryDir.path, '$id.epub')).writeAsString(bytes);
  String? coverRelative;
  if (withCover) {
    await File(p.join(libraryDir.path, '$id.epub-cover.jpg'))
        .writeAsString(_coverBytes);
    coverRelative = 'library/$id.epub-cover.jpg';
  }
  device.store.add(
    BookRecord(
      id: id,
      title: title,
      authors: const ['Jane Doe'],
      format: BookFormat.epub,
      fileRelativePath: 'library/$id.epub',
      coverRelativePath: coverRelative,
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

BookNote _note(String id, String text) => BookNote(
  id: id,
  bookHash: null,
  cfi: '/$id',
  note: text,
  createdAt: 100,
  updatedAt: 100,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<_Device> devices;
  late _FakeDrive drive;

  setUp(() {
    devices = [];
    drive = _FakeDrive();
  });

  tearDown(() async {
    for (final device in devices) {
      await device.dispose();
    }
  });

  Future<_Device> device() async {
    final created = await _openDevice(drive);
    devices.add(created);
    return created;
  }

  test('cloud-only library flow works end to end across devices', () async {
    final a = await device();
    await _addBook(
      a,
      id: 'book-1',
      title: 'Synced Book',
      bytes: _epubBytes,
      withCover: true,
    );
    a.repository.updateProgress(
      a.repository.loadBooks().first.copyWith(progress: 0.4),
    );
    a.repository.saveBookNotes('book-1', [_note('n1', 'remote note')]);
    a.repository.recordPageEvent(
      bookId: 'book-1',
      page: 2,
      startTime: 1700000000,
      duration: 45,
      totalPages: 100,
    );

    await a.controller.init();
    await _waitForIdle(a.controller);
    await a.controller.toggleBook('book-1');
    await _waitForIdle(a.controller);
    expect(a.controller.selectedHashes, {'md5-book-1'});
    expect(a.controller.lastError, isNull);

    final b = await device();
    await b.controller.init();
    await _waitForIdle(b.controller);

    expect(b.controller.config.autoDownload, isFalse);
    expect(b.controller.selectedHashes, {'md5-book-1'});
    expect(b.controller.lastResult?.skippedBookFiles, 1);
    expect(b.store.books, hasLength(1));
    final cloudBook = b.store.books.first;
    expect(cloudBook.title, 'Synced Book');
    expect(cloudBook.progress, closeTo(0.4, 0.001));
    expect(cloudBook.cloudOnly, isTrue);
    expect(cloudBook.coverRelativePath, 'library/book-1.epub-cover.jpg');
    expect(b.repository.loadBookDetails('book-1')?.cloudOnly, isTrue);
    expect(b.repository.searchBookIds('synced'), contains('book-1'));
    expect(
      b.repository
          .bookNotes('book-1')
          .any((note) => note.note == 'remote note'),
      isTrue,
    );
    final events = b.repository.database.raw.select(
      'SELECT duration FROM reading_events WHERE book_id = ?',
      ['book-1'],
    );
    expect(events, hasLength(1));
    expect((events.first['duration'] as num).toInt(), 45);

    final bookFile = File(p.join(b.root.path, 'library', 'book-1.epub'));
    final coverFile = File(
      p.join(b.root.path, 'library', 'book-1.epub-cover.jpg'),
    );
    expect(await bookFile.exists(), isFalse);
    expect(await coverFile.exists(), isTrue);
    expect(await coverFile.readAsString(), _coverBytes);
    expect(
      drive.downloadedIds.where((id) => id.endsWith('/blobs/$_epubSha')),
      isEmpty,
    );

    final downloaded = await b.controller.downloadBook('book-1');
    expect(downloaded, isTrue);
    expect(b.controller.lastError, isNull);
    expect(b.controller.isDownloadingBook('book-1'), isFalse);
    expect(await bookFile.exists(), isTrue);
    expect(await bookFile.readAsString(), _epubBytes);
    expect(b.store.books.first.cloudOnly, isFalse);
    expect(b.repository.loadBookDetails('book-1')?.cloudOnly, isFalse);

    final c = await device();
    await c.controller.init();
    await _waitForIdle(c.controller);
    expect(c.store.books.first.cloudOnly, isTrue);
    final cBookFile = File(p.join(c.root.path, 'library', 'book-1.epub'));
    expect(await cBookFile.exists(), isFalse);

    c.repository.updateProgress(
      c.repository.loadBooks().first.copyWith(progress: 0.75),
    );
    c.repository.setBookTags('book-1', ['Cloud']);
    await c.controller.syncNow();
    await _waitForIdle(c.controller);
    expect(c.store.books.first.cloudOnly, isTrue);
    expect(await cBookFile.exists(), isFalse);

    await a.controller.syncNow();
    await _waitForIdle(a.controller);
    final updatedA = a.repository.loadBooks().firstWhere(
      (book) => book.id == 'book-1',
    );
    expect(updatedA.progress, closeTo(0.75, 0.001));
    expect(updatedA.tags, contains('Cloud'));

    c.controller.setAutoDownload(true);
    await _waitForIdle(c.controller);
    expect(c.controller.config.autoDownload, isTrue);
    expect(DriveSyncConfig.load(c.repository).autoDownload, isTrue);
    expect(c.controller.lastResult?.downloadedBooks, 1);
    expect(await cBookFile.exists(), isTrue);
    expect(await cBookFile.readAsString(), _epubBytes);
    expect(c.store.books.first.cloudOnly, isFalse);

    await _addBook(
      a,
      id: 'book-2',
      title: 'Second Book',
      bytes: _secondEpubBytes,
    );
    await a.controller.toggleBook('book-2');
    await _waitForIdle(a.controller);

    await b.controller.syncNow();
    await _waitForIdle(b.controller);
    expect(b.store.books, hasLength(2));
    final secondOnB = b.store.books.firstWhere((book) => book.id == 'book-2');
    expect(secondOnB.cloudOnly, isTrue);
    expect(
      await File(p.join(b.root.path, 'library', 'book-2.epub')).exists(),
      isFalse,
    );

    await b.store.deleteBook('book-2', keepStats: false, deleteFile: true);
    await b.controller.syncNow();
    await _waitForIdle(b.controller);
    await a.controller.syncNow();
    await _waitForIdle(a.controller);
    expect(a.store.books.map((book) => book.id), ['book-1']);
    expect(b.store.books.map((book) => book.id), ['book-1']);
  });

  test('v5 library database migrates the cloud-only table', () async {
    final root = await Directory.systemTemp.createTemp('ascbook_sync_migrate');
    addTearDown(() => root.delete(recursive: true));
    final dbDir = Directory(p.join(root.path, '.ascbook'))
      ..createSync(recursive: true);
    final dbFile = File(p.join(dbDir.path, 'library.db'));
    final raw = sqlite3.open(dbFile.path);
    raw.execute('CREATE TABLE books (id TEXT PRIMARY KEY)');
    raw.execute('PRAGMA user_version = 5');
    raw.close();

    final db = AppDatabase.open(root);
    addTearDown(db.close);
    final tables = db.raw.select(
      "SELECT name FROM sqlite_master WHERE type = 'table' "
      "AND name = 'sync_cloud_books'",
    );
    expect(tables, hasLength(1));
    expect(
      db.raw.select('PRAGMA user_version').first.values.first,
      AppDatabase.schemaVersion,
    );
  });
}

final _epubSha = sha256.convert(utf8.encode(_epubBytes)).toString();
