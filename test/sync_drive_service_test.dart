import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ascbook/features/annotations/book_note.dart';
import 'package:ascbook/features/library/book_record.dart';
import 'package:ascbook/features/library/library_repository.dart';
import 'package:ascbook/features/library/library_store.dart';
import 'package:ascbook/features/settings/app_settings.dart';
import 'package:ascbook/features/sync/google_drive_auth.dart';
import 'package:ascbook/features/sync/google_drive_client.dart';
import 'package:ascbook/features/sync/google_drive_sync.dart';
import 'package:ascbook/features/sync/sync_local_store.dart';
import 'package:ascbook/features/sync/sync_transfer_progress.dart';
import 'package:ascbook/features/sync/sync_transfer_slots.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

class _FakeDrive implements DriveApi {
  final Map<String, List<int>> files = {};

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

class _GatedDrive extends _FakeDrive {
  int activeUploads = 0;
  int maxActiveUploads = 0;
  int activeDownloads = 0;
  int maxActiveDownloads = 0;
  int startedUploads = 0;
  int startedDownloads = 0;
  bool gateUploads = false;
  bool gateDownloads = false;
  final List<Completer<void>> _uploadGates = [];
  final List<Completer<void>> _downloadGates = [];

  @override
  Future<DriveRemoteFile> uploadFile({
    required File file,
    required String remotePath,
    String? existingId,
    void Function(int sentBytes, int totalBytes)? onProgress,
  }) async {
    if (!remotePath.contains('/blobs/')) {
      return super.uploadFile(
        file: file,
        remotePath: remotePath,
        existingId: existingId,
        onProgress: onProgress,
      );
    }
    startedUploads++;
    activeUploads++;
    if (activeUploads > maxActiveUploads) maxActiveUploads = activeUploads;
    if (gateUploads) {
      final gate = Completer<void>();
      _uploadGates.add(gate);
      await gate.future;
    }
    try {
      return await super.uploadFile(
        file: file,
        remotePath: remotePath,
        existingId: existingId,
        onProgress: onProgress,
      );
    } finally {
      activeUploads--;
    }
  }

  void releaseUploads([int count = 100]) {
    var released = 0;
    while (_uploadGates.isNotEmpty && released < count) {
      _uploadGates.removeAt(0).complete();
      released++;
    }
  }

  @override
  Future<void> downloadFileById(
    String id,
    File destination, {
    void Function(int receivedBytes, int? totalBytes)? onProgress,
  }) async {
    if (!id.contains('/blobs/')) {
      return super.downloadFileById(id, destination, onProgress: onProgress);
    }
    startedDownloads++;
    activeDownloads++;
    if (activeDownloads > maxActiveDownloads) {
      maxActiveDownloads = activeDownloads;
    }
    if (gateDownloads) {
      final gate = Completer<void>();
      _downloadGates.add(gate);
      await gate.future;
    }
    try {
      await super.downloadFileById(id, destination, onProgress: onProgress);
    } finally {
      activeDownloads--;
    }
  }

  void releaseDownloads([int count = 100]) {
    var released = 0;
    while (_downloadGates.isNotEmpty && released < count) {
      _downloadGates.removeAt(0).complete();
      released++;
    }
  }
}

Future<void> _waitFor(bool Function() condition, String message) async {
  for (var i = 0; i < 500; i++) {
    if (condition()) return;
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  fail(message);
}

class _Device {
  _Device(this.root, this.store, this.repository, this.settings);

  final Directory root;
  final LibraryStore store;
  final LibraryRepository repository;
  final AppSettingsController settings;

  Future<void> dispose() async {
    store.close();
    await root.delete(recursive: true);
  }
}

const _epubBytes = 'epub bytes for sync test';

Future<_Device> _openDevice() async {
  final root = await Directory.systemTemp.createTemp('ascbook_sync');
  final store = LibraryStore(root);
  await store.load();
  final repository = store.repository!;
  final settings = AppSettingsController();
  await settings.load(repository);
  return _Device(root, store, repository, settings);
}

Future<void> _addBook(
  _Device device, {
  String id = 'book-1',
  String title = 'Synced Book',
  String? content,
}) async {
  final bytes = content ?? _epubBytes;
  final sha = sha256.convert(utf8.encode(bytes)).toString();
  final libraryDir = Directory(p.join(device.root.path, 'library'))
    ..createSync(recursive: true);
  await File(p.join(libraryDir.path, '$id.epub')).writeAsString(bytes);
  device.repository.insertBook(
    BookRecord(
      id: id,
      title: title,
      authors: const ['Jane Doe'],
      format: BookFormat.epub,
      fileRelativePath: 'library/$id.epub',
      originalFileName: '$id.epub',
      fileSizeBytes: bytes.length,
      sha256: sha,
      addedAt: DateTime.utc(2026, 12, 1),
    ),
  );
  device.repository.setReadestMd5(id, 'md5-$id');
}

GoogleDriveSyncService _service(_Device device, _FakeDrive drive) =>
    GoogleDriveSyncService(
      rootDirectory: device.root,
      repository: device.repository,
      settings: device.settings,
      auth: GoogleDriveAuth(clientId: 'test'),
      apiFactory: (_) => drive,
    );

Future<DriveSyncResult> _sync(
  _Device device,
  _FakeDrive drive,
  DriveSyncConfig config,
) async {
  return _service(device, drive).sync(config: config);
}

DriveSyncConfig _config(Set<String> hashes, {bool autoDownload = false}) =>
    DriveSyncConfig(selectedHashes: {...hashes}, autoDownload: autoDownload);

BookNote _note(String id, String text) => BookNote(
  id: id,
  bookHash: null,
  cfi: '/$id',
  note: text,
  createdAt: 100,
  updatedAt: 100,
);

void main() {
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
    final created = await _openDevice();
    devices.add(created);
    return created;
  }

  test(
    'remote device receives selection, book, file, notes and stats',
    () async {
      final a = await device();
      final b = await device();
      await _addBook(a);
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
      final configA = _config({'md5-book-1'});
      await _sync(a, drive, configA);

      final configB = _config({}, autoDownload: true);
      await _sync(b, drive, configB);

      expect(configB.selectedHashes, {'md5-book-1'});
      final books = b.repository.loadBooks();
      expect(books, hasLength(1));
      expect(books.first.title, 'Synced Book');
      expect(books.first.progress, closeTo(0.4, 0.001));
      final downloaded = File(p.join(b.root.path, 'library', 'book-1.epub'));
      expect(await downloaded.exists(), isTrue);
      expect(await downloaded.readAsString(), _epubBytes);
      final notes = b.repository.bookNotes('book-1');
      expect(notes.any((note) => note.note == 'remote note'), isTrue);
      final events = b.repository.database.raw.select(
        'SELECT duration FROM reading_events WHERE book_id = ?',
        ['book-1'],
      );
      expect(events, hasLength(1));
      expect((events.first['duration'] as num).toInt(), 45);
    },
  );

  test(
    'remote books appear in the library without downloading by default',
    () async {
      final a = await device();
      final b = await device();
      await _addBook(a);
      a.repository.updateProgress(
        a.repository.loadBooks().first.copyWith(progress: 0.4),
      );
      a.repository.saveBookNotes('book-1', [_note('n1', 'remote note')]);
      await _sync(a, drive, _config({'md5-book-1'}));

      final configB = _config({});
      final result = await _sync(b, drive, configB);

      expect(result.skippedBookFiles, 1);
      final books = b.repository.loadBooks();
      expect(books, hasLength(1));
      expect(books.first.title, 'Synced Book');
      expect(books.first.progress, closeTo(0.4, 0.001));
      expect(books.first.cloudOnly, isTrue);
      expect(b.repository.loadBookDetails('book-1')?.cloudOnly, isTrue);
      final downloaded = File(p.join(b.root.path, 'library', 'book-1.epub'));
      expect(await downloaded.exists(), isFalse);
      expect(
        b.repository
            .bookNotes('book-1')
            .any((note) => note.note == 'remote note'),
        isTrue,
      );

      await _service(b, drive).downloadBook(bookId: 'book-1');
      expect(await downloaded.exists(), isTrue);
      expect(await downloaded.readAsString(), _epubBytes);
      expect(b.repository.loadBooks().first.cloudOnly, isFalse);
      expect(b.repository.loadBookDetails('book-1')?.cloudOnly, isFalse);
    },
  );

  test(
    'enabling auto download downloads cloud-only books on next sync',
    () async {
      final a = await device();
      final b = await device();
      await _addBook(a);
      await _sync(a, drive, _config({'md5-book-1'}));

      final configB = _config({});
      await _sync(b, drive, configB);
      final downloaded = File(p.join(b.root.path, 'library', 'book-1.epub'));
      expect(b.repository.loadBooks().first.cloudOnly, isTrue);
      expect(await downloaded.exists(), isFalse);

      configB.autoDownload = true;
      final result = await _sync(b, drive, configB);
      expect(result.downloadedBooks, 1);
      expect(await downloaded.exists(), isTrue);
      expect(await downloaded.readAsString(), _epubBytes);
      expect(b.repository.loadBooks().first.cloudOnly, isFalse);
    },
  );

  test('concurrent notes merge and newer progress wins', () async {
    final a = await device();
    final b = await device();
    await _addBook(a);
    final configA = _config({'md5-book-1'});
    await _sync(a, drive, configA);
    final configB = _config({});
    await _sync(b, drive, configB);

    a.repository.saveBookNotes('book-1', [_note('note-a', 'from A')]);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    b.repository.saveBookNotes('book-1', [_note('note-b', 'from B')]);
    b.repository.updateProgress(
      b.repository
          .loadBooks()
          .firstWhere((book) => book.id == 'book-1')
          .copyWith(progress: 0.7),
    );
    await _sync(a, drive, configA);
    await _sync(b, drive, configB);
    await _sync(a, drive, configA);

    for (final device in [a, b]) {
      final book = device.repository.loadBooks().firstWhere(
        (book) => book.id == 'book-1',
      );
      expect(book.progress, closeTo(0.7, 0.001));
      final notes = device.repository.bookNotes('book-1');
      expect(notes.any((note) => note.note == 'from A'), isTrue);
      expect(notes.any((note) => note.note == 'from B'), isTrue);
    }
  });

  test('unselected books stay off Drive', () async {
    final a = await device();
    await _addBook(a);
    await _addBook(a, id: 'book-2', title: 'Private');
    final config = _config({'md5-book-1'});
    await _sync(a, drive, config);
    final bookOps = drive.files.entries
        .where((entry) => entry.key.contains('/ops/'))
        .map((entry) => utf8.decode(entry.value))
        .join();
    expect(bookOps.contains('book-1'), isTrue);
    expect(bookOps.contains('book-2'), isFalse);
    expect(drive.files.keys.where((key) => key.endsWith('snapshot-')), isEmpty);
  });

  test('deleting a book propagates a tombstone', () async {
    final a = await device();
    final b = await device();
    await _addBook(a);
    final configA = _config({'md5-book-1'});
    await _sync(a, drive, configA);
    final configB = _config({});
    await _sync(b, drive, configB);
    expect(b.repository.loadBooks(), hasLength(1));

    await Future<void>.delayed(const Duration(milliseconds: 5));
    a.repository.hardDeleteBook('book-1');
    await _sync(a, drive, configA);
    await _sync(b, drive, configB);
    expect(b.repository.loadBooks(), isEmpty);
  });

  test('selection changes propagate between devices', () async {
    final a = await device();
    final b = await device();
    await _addBook(a);
    final configA = _config({'md5-book-1'});
    await _sync(a, drive, configA);
    final configB = _config({});
    await _sync(b, drive, configB);
    expect(configB.selectedHashes, {'md5-book-1'});

    await Future<void>.delayed(const Duration(milliseconds: 5));
    final storeA = SyncLocalStore(a.repository);
    configA.selectedHashes.clear();
    storeA.enqueueSelection(configA.selectedHashes);
    await _sync(a, drive, configA);
    await _sync(b, drive, configB);
    expect(configB.selectedHashes, isEmpty);
  });

  test('compaction replaces old batches with a snapshot', () async {
    final a = await device();
    for (var i = 1; i <= 25; i++) {
      if (i == 1) {
        await _addBook(a);
      }
      final book = a.repository.loadBooks().first;
      a.repository.updateProgress(book.copyWith(progress: i / 25));
      await _sync(a, drive, _config({'md5-book-1'}));
    }
    final ownKeys = drive.files.keys
        .where((key) => key.contains('/devices/'))
        .toList();
    expect(ownKeys.any((key) => key.endsWith('/snapshot-25.json')), isTrue);
    expect(ownKeys.any((key) => key.endsWith('/ops/25.json')), isFalse);
    expect(ownKeys.any((key) => key.endsWith('/ops/1.json')), isFalse);

    final c = await device();
    final configC = _config({});
    await _sync(c, drive, configC);
    expect(configC.selectedHashes, {'md5-book-1'});
    expect(c.repository.loadBooks().first.progress, closeTo(1.0, 0.001));
  });

  test('a cancelled pass stops early and resumes on the next pass', () async {
    final a = await device();
    await _addBook(a);
    final config = _config({'md5-book-1'});
    final service = GoogleDriveSyncService(
      rootDirectory: a.root,
      repository: a.repository,
      settings: a.settings,
      auth: GoogleDriveAuth(clientId: 'test'),
      apiFactory: (_) => drive,
    );
    var checks = 0;
    await expectLater(
      service.sync(config: config, isCancelled: () => ++checks > 1),
      throwsA(isA<SyncCancelledException>()),
    );
    expect(drive.files.keys.where((key) => key.contains('/ops/')), isEmpty);

    await _sync(a, drive, config);
    expect(drive.files.keys.any((key) => key.contains('/ops/')), isTrue);
  });

  test('upload concurrency limit bounds simultaneous uploads', () async {
    final a = await device();
    final gated = _GatedDrive()..gateUploads = true;
    for (var i = 1; i <= 4; i++) {
      await _addBook(
        a,
        id: 'book-$i',
        title: 'Book $i',
        content: 'book bytes $i',
      );
    }
    final config = _config({
      'md5-book-1',
      'md5-book-2',
      'md5-book-3',
      'md5-book-4',
    })..maxUploads = 2;
    final service = GoogleDriveSyncService(
      rootDirectory: a.root,
      repository: a.repository,
      settings: a.settings,
      auth: GoogleDriveAuth(clientId: 'test'),
      apiFactory: (_) => gated,
      transferReportInterval: Duration.zero,
    );
    final future = service.sync(config: config);
    await _waitFor(
      () => gated.startedUploads == 2,
      'two uploads did not start',
    );
    expect(gated.activeUploads, 2);
    expect(gated.maxActiveUploads, 2);

    gated.releaseUploads(1);
    await _waitFor(
      () => gated.startedUploads == 3,
      'third upload did not start',
    );
    expect(gated.activeUploads, 2);

    gated.gateUploads = false;
    gated.releaseUploads();
    final result = await future;
    expect(gated.startedUploads, 4);
    expect(gated.maxActiveUploads, 2);
    expect(result.uploadedFiles, 5);
  });

  test('download concurrency limit bounds simultaneous downloads', () async {
    final a = await device();
    final gated = _GatedDrive();
    for (var i = 1; i <= 4; i++) {
      await _addBook(
        a,
        id: 'book-$i',
        title: 'Book $i',
        content: 'book bytes $i',
      );
    }
    await _sync(
      a,
      gated,
      _config({'md5-book-1', 'md5-book-2', 'md5-book-3', 'md5-book-4'}),
    );

    final b = await device();
    final configB = _config({
      'md5-book-1',
      'md5-book-2',
      'md5-book-3',
      'md5-book-4',
    }, autoDownload: true)..maxDownloads = 2;
    gated.gateDownloads = true;
    final service = GoogleDriveSyncService(
      rootDirectory: b.root,
      repository: b.repository,
      settings: b.settings,
      auth: GoogleDriveAuth(clientId: 'test'),
      apiFactory: (_) => gated,
      transferReportInterval: Duration.zero,
    );
    final future = service.sync(config: configB);
    await _waitFor(
      () => gated.startedDownloads == 2,
      'two downloads did not start',
    );
    expect(gated.activeDownloads, 2);
    expect(gated.maxActiveDownloads, 2);

    gated.gateDownloads = false;
    gated.releaseDownloads();
    final result = await future;
    expect(gated.startedDownloads, 4);
    expect(gated.maxActiveDownloads, 2);
    expect(result.downloadedBooks, 4);
    for (var i = 1; i <= 4; i++) {
      final file = File(p.join(b.root.path, 'library', 'book-$i.epub'));
      expect(await file.readAsString(), 'book bytes $i');
    }
    expect(b.repository.loadBooks().every((book) => !book.cloudOnly), isTrue);
  });

  test('shared download slots include work outside the sync pass', () async {
    final a = await device();
    final drive = _GatedDrive();
    for (var i = 1; i <= 2; i++) {
      await _addBook(
        a,
        id: 'book-$i',
        title: 'Book $i',
        content: 'book bytes $i',
      );
    }
    await _sync(a, drive, _config({'md5-book-1', 'md5-book-2'}));

    final b = await device();
    final slots = SyncTransferSlots(limit: 1);
    // Simulates an in-flight on-demand download sharing the same pool.
    expect(await slots.acquire(), isTrue);
    drive.gateDownloads = true;
    final service = GoogleDriveSyncService(
      rootDirectory: b.root,
      repository: b.repository,
      settings: b.settings,
      auth: GoogleDriveAuth(clientId: 'test'),
      apiFactory: (_) => drive,
      downloadSlots: slots,
      transferReportInterval: Duration.zero,
    );
    final future = service.sync(
      config: _config({'md5-book-1', 'md5-book-2'}, autoDownload: true)
        ..maxDownloads = 4,
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(drive.startedDownloads, 0);

    slots.updateLimit(2);
    await _waitFor(
      () => drive.startedDownloads == 1,
      'first sync download did not start',
    );
    expect(drive.activeDownloads, 1);

    slots.release();
    await _waitFor(
      () => drive.startedDownloads == 2,
      'second sync download did not start',
    );
    expect(drive.activeDownloads, 2);
    expect(drive.maxActiveDownloads, 2);

    drive.gateDownloads = false;
    drive.releaseDownloads();
    final result = await future;
    expect(result.downloadedBooks, 2);
    expect(drive.startedDownloads, 2);
    expect(drive.maxActiveDownloads, lessThanOrEqualTo(2));
  });

  test('sync reports per-book and overall transfer progress', () async {
    final a = await device();
    await _addBook(a);
    final uploadUpdates = <DriveSyncProgress>[];
    final uploadService = GoogleDriveSyncService(
      rootDirectory: a.root,
      repository: a.repository,
      settings: a.settings,
      auth: GoogleDriveAuth(clientId: 'test'),
      apiFactory: (_) => drive,
      transferReportInterval: Duration.zero,
    );
    await uploadService.sync(
      config: _config({'md5-book-1'}),
      onProgress: uploadUpdates.add,
    );
    expect(
      uploadUpdates.any(
        (update) =>
            update.overall?.direction == SyncTransferDirection.upload &&
            update.overall?.complete == true &&
            update.overall?.percent == 100,
      ),
      isTrue,
    );
    expect(
      uploadUpdates.any(
        (update) =>
            update.transfer?.bookId == 'book-1' &&
            update.transfer?.direction == SyncTransferDirection.upload &&
            update.transfer?.percent == 0,
      ),
      isTrue,
    );
    expect(
      uploadUpdates.any(
        (update) =>
            update.transfer?.bookId == 'book-1' &&
            update.transfer?.complete == true &&
            update.transfer?.percent == 100,
      ),
      isTrue,
    );

    final b = await device();
    final downloadUpdates = <DriveSyncProgress>[];
    final downloadService = GoogleDriveSyncService(
      rootDirectory: b.root,
      repository: b.repository,
      settings: b.settings,
      auth: GoogleDriveAuth(clientId: 'test'),
      apiFactory: (_) => drive,
      transferReportInterval: Duration.zero,
    );
    await downloadService.sync(
      config: _config({}, autoDownload: true),
      onProgress: downloadUpdates.add,
    );
    expect(
      downloadUpdates.any(
        (update) =>
            update.overall?.direction == SyncTransferDirection.download &&
            update.overall?.complete == true &&
            update.overall?.percent == 100,
      ),
      isTrue,
    );
    expect(
      downloadUpdates.any(
        (update) =>
            update.transfer?.bookId == 'book-1' &&
            update.transfer?.direction == SyncTransferDirection.download &&
            update.transfer?.complete == true &&
            update.transfer?.percent == 100,
      ),
      isTrue,
    );
  });
}
