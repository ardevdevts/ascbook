import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../../l10n/strings.dart';
import '../library/library_repository.dart';
import '../settings/app_settings.dart';
import 'google_drive_auth.dart';
import 'google_drive_client.dart';
import 'sync_local_store.dart';
import 'sync_transfer_progress.dart';
import 'sync_transfer_slots.dart';

/// Device-local settings for the Google Drive connection.
///
/// The refresh token is not stored here; it lives in the app support folder.
/// [selectedHashes] is replicated as a clocked selection operation so every
/// device selects the same books.
class DriveSyncConfig {
  DriveSyncConfig({
    this.account = '',
    this.lastSyncAt,
    this.lastSyncFingerprint,
    this.autoDownload = false,
    this.backgroundSync = true,
    this.wifiOnly = true,
    this.paused = false,
    this.maxUploads = defaultConcurrency,
    this.maxDownloads = defaultConcurrency,
    this.quota,
    this.quotaCheckedAt,
    Set<String>? selectedHashes,
    Map<String, int>? bookSyncedAt,
  }) : selectedHashes = selectedHashes ?? <String>{},
       bookSyncedAt = bookSyncedAt ?? <String, int>{};

  static const storageKey = 'sync.google_drive';
  static const int minConcurrency = 1;
  static const int maxConcurrency = 4;
  static const int defaultConcurrency = 2;

  static int clampConcurrency(Object? value) {
    if (value is num) {
      return value.toInt().clamp(minConcurrency, maxConcurrency);
    }
    return defaultConcurrency;
  }

  String account;
  int? lastSyncAt;

  /// Kept for storage-format compatibility; sync no longer fingerprints data.
  String? lastSyncFingerprint;

  /// Whether sync downloads book files automatically. Off by default so remote
  /// books appear in the library without using local storage until opened.
  bool autoDownload;

  /// How many book files upload to Drive at the same time.
  int maxUploads;

  /// How many book files download from Drive at the same time.
  int maxDownloads;

  /// Run sync passes from the OS scheduler when the app is closed.
  bool backgroundSync;

  /// Only sync on Wi-Fi and other unmetered links.
  bool wifiOnly;

  /// The reader paused syncing; both manual and automatic passes stay off
  /// until [DriveSyncController.resumeSync].
  bool paused;

  /// Last storage figures read from Drive, kept for offline display.
  DriveStorageQuota? quota;
  int? quotaCheckedAt;

  /// Readest MD5 hashes of the books the user chose to sync.
  final Set<String> selectedHashes;

  /// Last successful sync time of each book, keyed by its Readest MD5.
  final Map<String, int> bookSyncedAt;

  Map<String, Object?> toJson() => {
    'account': account,
    'lastSyncAt': lastSyncAt,
    'lastSyncFingerprint': lastSyncFingerprint,
    'autoDownload': autoDownload,
    'backgroundSync': backgroundSync,
    'wifiOnly': wifiOnly,
    'paused': paused,
    'maxUploads': maxUploads,
    'maxDownloads': maxDownloads,
    'quota': quota?.toJson(),
    'quotaCheckedAt': quotaCheckedAt,
    'selectedHashes': selectedHashes.toList()..sort(),
    'bookSyncedAt': bookSyncedAt,
  };

  static DriveSyncConfig load(LibraryRepository repository) {
    final raw = repository.getSetting(storageKey);
    if (raw == null) return DriveSyncConfig();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return DriveSyncConfig();
      final hashes = <String>{};
      final rawHashes = decoded['selectedHashes'];
      if (rawHashes is List) {
        for (final value in rawHashes) {
          if (value is String && value.isNotEmpty) hashes.add(value);
        }
      }
      final syncedAt = <String, int>{};
      final rawSyncedAt = decoded['bookSyncedAt'];
      if (rawSyncedAt is Map) {
        for (final entry in rawSyncedAt.entries) {
          final key = entry.key;
          final value = entry.value;
          if (key is String && key.isNotEmpty && value is num) {
            syncedAt[key] = value.toInt();
          }
        }
      }
      return DriveSyncConfig(
        account: decoded['account'] is String
            ? decoded['account'] as String
            : '',
        lastSyncAt: decoded['lastSyncAt'] is num
            ? (decoded['lastSyncAt'] as num).toInt()
            : null,
        lastSyncFingerprint: decoded['lastSyncFingerprint'] is String
            ? decoded['lastSyncFingerprint'] as String
            : null,
        autoDownload: decoded['autoDownload'] == true,
        backgroundSync: decoded['backgroundSync'] is bool
            ? decoded['backgroundSync'] as bool
            : true,
        wifiOnly: decoded['wifiOnly'] is bool
            ? decoded['wifiOnly'] as bool
            : true,
        paused: decoded['paused'] is bool ? decoded['paused'] as bool : false,
        maxUploads: clampConcurrency(decoded['maxUploads']),
        maxDownloads: clampConcurrency(decoded['maxDownloads']),
        quota: DriveStorageQuota.fromJson(decoded['quota']),
        quotaCheckedAt: decoded['quotaCheckedAt'] is num
            ? (decoded['quotaCheckedAt'] as num).toInt()
            : null,
        selectedHashes: hashes,
        bookSyncedAt: syncedAt,
      );
    } on Object {
      return DriveSyncConfig();
    }
  }

  void save(LibraryRepository repository) {
    repository.setSetting(storageKey, jsonEncode(toJson()));
  }
}

/// Progress message for a sync pass.
class DriveSyncProgress {
  const DriveSyncProgress(
    this.message, {
    this.bookHash,
    this.transfer,
    this.overall,
  });

  final String message;
  final String? bookHash;
  final SyncTransferProgress? transfer;
  final SyncOverallProgress? overall;
}

/// What one sync pass did.
class DriveSyncResult {
  const DriveSyncResult({
    required this.pulledBooks,
    required this.restoredEvents,
    required this.uploadedFiles,
    required this.skippedBookFiles,
    required this.syncedHashes,
    this.downloadedBooks = 0,
  });

  final int pulledBooks;
  final int restoredEvents;
  final int uploadedFiles;
  final int skippedBookFiles;

  /// Cloud-only books whose files were downloaded during this pass.
  final int downloadedBooks;

  /// Readest MD5 hashes of the books that finished this sync pass.
  final Set<String> syncedHashes;
}

/// A sync pass stopped because the reader paused it.
class SyncCancelledException implements Exception {
  const SyncCancelledException();

  @override
  String toString() => 'Sync paused.';
}

/// Syncs selected books through a folder on the user's own Google Drive.
///
/// Layout under `[rootPath]/sync`:
/// - `devices/<deviceId>/ops/<seq>.json`: immutable operation batches.
/// - `devices/<deviceId>/snapshot-<seq>.json`: compacted state.
/// - `blobs/<sha256>`: content-addressed book and cover files.
///
/// Every device writes only its own folder, operations carry hybrid logical
/// clocks for last-writer-wins merges, and statistics events are immutable and
/// union-merged.
class GoogleDriveSyncService {
  GoogleDriveSyncService({
    required this.rootDirectory,
    required this.repository,
    required this.settings,
    required this.auth,
    this.rootPath = '/Mestiora',
    DriveApi Function(GoogleDriveAuth auth)? apiFactory,
    DateTime Function()? clock,
    this.transferReportInterval = const Duration(milliseconds: 100),
    this.uploadSlots,
    this.downloadSlots,
  }) : _apiFactory = apiFactory ?? GoogleDriveApi.new,
       _clock = clock ?? DateTime.now;

  final Directory rootDirectory;
  final LibraryRepository repository;
  final AppSettingsController settings;
  final GoogleDriveAuth auth;
  final String rootPath;
  final DriveApi Function(GoogleDriveAuth auth) _apiFactory;
  final DateTime Function() _clock;
  final Duration transferReportInterval;

  /// Shared pools supplied by the controller so sync passes and on-demand
  /// downloads obey the same live concurrency settings.
  final SyncTransferSlots? uploadSlots;
  final SyncTransferSlots? downloadSlots;

  bool selectionChanged = false;
  Set<String>? remoteSelection;

  DriveApi? _api;
  bool _cancelled = false;
  bool Function()? _isCancelled;

  String get _syncRoot => '$rootPath/sync';

  bool get _stopRequested => _cancelled || (_isCancelled?.call() ?? false);

  /// Stops the running pass at the next safe point and drops the connection.
  void abort() {
    _cancelled = true;
    _api?.close();
  }

  void _checkCancelled() {
    if (_stopRequested) throw const SyncCancelledException();
  }

  /// Reads the connected account's Drive storage figures.
  Future<DriveStorageQuota> storageQuota() async {
    final api = _apiFactory(auth);
    try {
      return await api.storageQuota();
    } finally {
      api.close();
    }
  }

  Future<DriveSyncResult> sync({
    required DriveSyncConfig config,
    void Function(DriveSyncProgress progress)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final store = SyncLocalStore(repository);
    if (store.clockFor('selection', 'selected') == null &&
        config.selectedHashes.isNotEmpty &&
        store.localSelection() == null) {
      store.enqueueSelection(config.selectedHashes);
    }
    for (final book in repository.loadBooks()) {
      if (store.clockFor('book', book.id) != null) continue;
      final md5 = repository.readestMd5ForBook(book.id);
      if (md5 != null && config.selectedHashes.contains(md5)) {
        repository.markSyncPendingForBook(book.id);
      }
    }
    store.materialize(selectedHashes: config.selectedHashes);
    final api = _apiFactory(auth);
    _api = api;
    _cancelled = false;
    _isCancelled = isCancelled;
    selectionChanged = false;
    remoteSelection = null;
    void report(
      String message, {
      String? bookHash,
      SyncTransferProgress? transfer,
      SyncOverallProgress? overall,
    }) {
      onProgress?.call(
        DriveSyncProgress(
          message,
          bookHash: bookHash,
          transfer: transfer,
          overall: overall,
        ),
      );
    }

    SyncTransferTracker newTracker() => SyncTransferTracker(
      clock: _clock,
      reportInterval: transferReportInterval,
      onUpdate: (transfer, overall) {
        final direction = transfer?.direction ?? overall?.direction;
        report(
          direction == SyncTransferDirection.upload
              ? AppStrings.googleDriveUploading
              : AppStrings.googleDriveDownloading,
          bookHash: transfer?.bookId,
          transfer: transfer,
          overall: overall,
        );
      },
    );

    try {
      _checkCancelled();
      report(AppStrings.googleDriveSyncing);
      await api.ensureFolder('$_syncRoot/devices');
      await api.ensureFolder('$_syncRoot/blobs');
      final blobsTree = await api.listTree('$_syncRoot/blobs');
      final remoteBlobs = <String, String>{
        for (final entry in blobsTree.entries) entry.key: entry.value.id,
      };
      final remoteBlobSizes = <String, int>{
        for (final entry in blobsTree.entries) entry.key: entry.value.size ?? 0,
      };
      final devicesTree = await api.listTree('$_syncRoot/devices');
      final pending = store.pendingOutbox();
      var uploadedFiles = 0;
      final uploadTasks = <_UploadTask>[];
      final plannedUploads = <String>{};
      final pendingCoverRows = <String, List<SyncOutboxRow>>{};

      // Upload content-addressed blobs before the operations that point to them.
      for (final row in pending) {
        _checkCancelled();
        if (row.kind != 'book' || row.payload['deleted'] == true) continue;
        final book = row.payload['book'];
        if (book is! Map) continue;
        final sha = book['fingerprint'];
        if (sha is String &&
            sha.isNotEmpty &&
            !remoteBlobs.containsKey(sha) &&
            !plannedUploads.contains(sha)) {
          final relative = book['filePath'];
          if (relative is String && relative.isNotEmpty) {
            final file = File(p.join(rootDirectory.path, relative));
            if (await file.exists()) {
              plannedUploads.add(sha);
              uploadTasks.add(
                _UploadTask(
                  taskId: 'upload-${uploadTasks.length}',
                  bookId: row.entityId,
                  file: file,
                  sha256: sha,
                  size: await file.length(),
                ),
              );
            }
          }
        }
        final coverRelative = book['coverPath'];
        if (coverRelative is String &&
            coverRelative.isNotEmpty &&
            row.payload['coverBlob'] == null) {
          final cover = File(p.join(rootDirectory.path, coverRelative));
          if (await cover.exists()) {
            final digest = await _sha256File(cover);
            pendingCoverRows.putIfAbsent(digest, () => []).add(row);
            if (!remoteBlobs.containsKey(digest) &&
                !plannedUploads.contains(digest)) {
              plannedUploads.add(digest);
              uploadTasks.add(
                _UploadTask(
                  taskId: 'upload-${uploadTasks.length}',
                  bookId: row.entityId,
                  file: cover,
                  sha256: digest,
                  size: await cover.length(),
                ),
              );
            }
          }
        }
      }

      if (uploadTasks.isNotEmpty) {
        final transferTracker = newTracker();
        transferTracker.beginPhase(SyncTransferDirection.upload, [
          for (final task in uploadTasks)
            SyncTransferPlan(
              taskId: task.taskId,
              bookId: task.bookId,
              totalBytes: task.size,
            ),
        ]);
        await _runBounded(uploadTasks, config.maxUploads, (task) async {
          _checkCancelled();
          transferTracker.startTask(task.taskId);
          final uploaded = await _uploadBlob(
            api,
            task.file,
            task.sha256,
            onProgress: (sent, total) => transferTracker.updateTask(
              task.taskId,
              sent,
              totalBytes: total,
            ),
          );
          transferTracker.completeTask(task.taskId);
          remoteBlobs[task.sha256] = uploaded.id;
          remoteBlobSizes[task.sha256] = task.size;
          uploadedFiles++;
        }, slots: uploadSlots);
        _checkCancelled();
      }

      for (final entry in pendingCoverRows.entries) {
        if (!remoteBlobs.containsKey(entry.key)) continue;
        for (final row in entry.value) {
          final updated = {...row.payload, 'coverBlob': entry.key};
          store.updateOutboxPayload(row.seq, updated);
          row.payload['coverBlob'] = entry.key;
        }
      }

      if (pending.isNotEmpty) {
        _checkCancelled();
        report(AppStrings.googleDriveSyncing);
        final batchSeq = store.ownBatchSeq + 1;
        final payload = jsonEncode({
          'version': 1,
          'deviceId': store.deviceId,
          'seq': batchSeq,
          'ops': [for (final row in pending) row.toJson()],
        });
        await _uploadText(
          api,
          '$_syncRoot/devices/${store.deviceId}/ops/$batchSeq.json',
          payload,
        );
        store.markBatchUploaded([for (final row in pending) row.seq], batchSeq);
        uploadedFiles++;
        if (batchSeq % 25 == 0) {
          await _compact(api, store, batchSeq);
        }
      }

      report(AppStrings.googleDriveSyncing);
      var pulledBooks = 0;
      var restoredEvents = 0;
      var skippedBookFiles = 0;
      var downloadedBooks = 0;
      final downloads = _DownloadQueue();
      final peerIds = <String>{};
      for (final key in devicesTree.keys) {
        final slash = key.indexOf('/');
        if (slash > 0) peerIds.add(key.substring(0, slash));
      }
      peerIds.remove(store.deviceId);
      for (final peerId in peerIds.toList()..sort()) {
        _checkCancelled();
        final peer = store.peer(peerId);
        var snapshotSeq = peer.snapshotSeq;
        var appliedSeq = peer.appliedSeq;
        final snapshots = <int, String>{};
        final ops = <int, String>{};
        for (final entry in devicesTree.entries) {
          final key = entry.key;
          if (!key.startsWith('$peerId/')) continue;
          final rest = key.substring(peerId.length + 1);
          final snapMatch = RegExp(r'^snapshot-(\d+)\.json$').firstMatch(rest);
          if (snapMatch != null) {
            snapshots[int.parse(snapMatch.group(1)!)] = entry.value.id;
            continue;
          }
          final opMatch = RegExp(r'^ops/(\d+)\.json$').firstMatch(rest);
          if (opMatch != null) {
            ops[int.parse(opMatch.group(1)!)] = entry.value.id;
          }
        }
        final highestSnapshot = snapshots.keys.isEmpty
            ? null
            : snapshots.keys.reduce((a, b) => a > b ? a : b);
        if (highestSnapshot != null && highestSnapshot > snapshotSeq) {
          final decoded = jsonDecode(
            await api.downloadTextById(snapshots[highestSnapshot]!),
          );
          if (decoded is Map) {
            final rawOps = decoded['ops'];
            final applied = await _applyOps(
              store: store,
              api: api,
              ops: [
                for (final op in rawOps is List ? rawOps : const [])
                  if (op is Map) op.cast<String, dynamic>(),
              ],
              config: config,
              remoteBlobs: remoteBlobs,
              remoteBlobSizes: remoteBlobSizes,
              downloads: downloads,
              report: report,
            );
            pulledBooks += applied.books;
            restoredEvents += applied.events;
            skippedBookFiles += applied.skipped;
            if (applied.incomplete) continue;
            snapshotSeq = highestSnapshot;
            final watermark = decoded['watermark'];
            if (watermark is num && watermark.toInt() > appliedSeq) {
              appliedSeq = watermark.toInt();
            }
            store.savePeer(
              SyncPeer(
                peerId: peerId,
                snapshotSeq: snapshotSeq,
                appliedSeq: appliedSeq,
              ),
            );
          }
        }
        for (final seq in ops.keys.toList()..sort()) {
          if (seq <= appliedSeq) continue;
          _checkCancelled();
          final decoded = jsonDecode(await api.downloadTextById(ops[seq]!));
          if (decoded is Map) {
            final rawOps = decoded['ops'];
            final applied = await _applyOps(
              store: store,
              api: api,
              ops: [
                for (final op in rawOps is List ? rawOps : const [])
                  if (op is Map) op.cast<String, dynamic>(),
              ],
              config: config,
              remoteBlobs: remoteBlobs,
              remoteBlobSizes: remoteBlobSizes,
              downloads: downloads,
              report: report,
            );
            pulledBooks += applied.books;
            restoredEvents += applied.events;
            skippedBookFiles += applied.skipped;
            if (applied.incomplete) break;
          }
          appliedSeq = seq;
          store.savePeer(
            SyncPeer(
              peerId: peerId,
              snapshotSeq: snapshotSeq,
              appliedSeq: appliedSeq,
            ),
          );
        }
      }

      if (config.autoDownload) {
        for (final book in repository.loadBooks()) {
          _checkCancelled();
          if (!book.cloudOnly) continue;
          final sha = book.sha256;
          if (sha.isEmpty) continue;
          final blobId = remoteBlobs[sha];
          if (blobId == null) continue;
          final localFile = File(
            p.join(rootDirectory.path, book.fileRelativePath),
          );
          if (await localFile.exists()) {
            repository.setBookCloudOnly(book.id, false);
            continue;
          }
          downloads.addBook(
            bookId: book.id,
            blobId: blobId,
            sha256: sha,
            destination: localFile,
            totalBytes: remoteBlobSizes[sha] ?? 0,
          );
        }
      }

      if (downloads.tasks.isNotEmpty) {
        final transferTracker = newTracker();
        transferTracker.beginPhase(SyncTransferDirection.download, [
          for (final task in downloads.tasks)
            SyncTransferPlan(
              taskId: task.taskId,
              bookId: task.bookId,
              totalBytes: task.totalBytes,
            ),
        ]);
        await _runBounded(downloads.tasks, config.maxDownloads, (task) async {
          _checkCancelled();
          transferTracker.startTask(task.taskId);
          await _downloadBlob(
            api,
            task.blobId,
            task.sha256,
            task.destination,
            onProgress: (received, total) => transferTracker.updateTask(
              task.taskId,
              received,
              totalBytes: total,
            ),
          );
          transferTracker.completeTask(task.taskId);
          if (task.markCloudBook) {
            repository.setBookCloudOnly(task.bookId, false);
            downloadedBooks++;
          }
        }, slots: downloadSlots);
        _checkCancelled();
      }

      if (selectionChanged && remoteSelection != null) {
        config.selectedHashes
          ..clear()
          ..addAll(remoteSelection!);
      }
      config.lastSyncAt = DateTime.now().toUtc().millisecondsSinceEpoch;
      config.save(repository);

      final syncedHashes = <String>{};
      for (final book in repository.loadBooks()) {
        final md5 = repository.readestMd5ForBook(book.id);
        if (md5 != null && config.selectedHashes.contains(md5)) {
          syncedHashes.add(md5);
        }
      }
      syncedHashes.addAll(config.selectedHashes);
      return DriveSyncResult(
        pulledBooks: pulledBooks,
        restoredEvents: restoredEvents,
        uploadedFiles: uploadedFiles,
        skippedBookFiles: skippedBookFiles,
        syncedHashes: syncedHashes,
        downloadedBooks: downloadedBooks,
      );
    } on Object {
      if (_stopRequested) {
        throw const SyncCancelledException();
      }
      rethrow;
    } finally {
      _api = null;
      _isCancelled = null;
      api.close();
    }
  }

  /// Downloads one book file from Google Drive on demand and clears its
  /// cloud-only mark.
  Future<void> downloadBook({
    required String bookId,
    void Function(DriveSyncProgress progress)? onProgress,
  }) async {
    final books = repository.loadBooks();
    final index = books.indexWhere((book) => book.id == bookId);
    if (index < 0) {
      throw const DriveApiException('Book not found.');
    }
    final book = books[index];
    final destination = File(p.join(rootDirectory.path, book.fileRelativePath));
    if (await destination.exists()) {
      repository.setBookCloudOnly(bookId, false);
      return;
    }
    final sha = book.sha256;
    if (sha.isEmpty) {
      throw const DriveApiException(AppStrings.googleDriveNotInDrive);
    }
    final api = _apiFactory(auth);
    try {
      final blobs = await api.listTree('$_syncRoot/blobs');
      final blob = blobs[sha];
      if (blob == null) {
        throw const DriveApiException(AppStrings.googleDriveNotInDrive);
      }
      final tracker = SyncTransferTracker(
        clock: _clock,
        reportInterval: transferReportInterval,
        onUpdate: (transfer, overall) {
          onProgress?.call(
            DriveSyncProgress(
              AppStrings.googleDriveDownloading,
              bookHash: transfer?.bookId ?? bookId,
              transfer: transfer,
              overall: overall,
            ),
          );
        },
      );
      tracker.beginPhase(SyncTransferDirection.download, [
        SyncTransferPlan(
          taskId: 'download',
          bookId: bookId,
          totalBytes: blob.size ?? 0,
        ),
      ]);
      tracker.startTask('download');
      await _downloadBlob(
        api,
        blob.id,
        sha,
        destination,
        onProgress: (received, total) =>
            tracker.updateTask('download', received, totalBytes: total),
      );
      tracker.completeTask('download');
      repository.setBookCloudOnly(bookId, false);
    } finally {
      api.close();
    }
  }

  Future<({int books, int events, int skipped, bool incomplete})> _applyOps({
    required SyncLocalStore store,
    required DriveApi api,
    required List<Map<String, dynamic>> ops,
    required DriveSyncConfig config,
    required Map<String, String> remoteBlobs,
    required Map<String, int> remoteBlobSizes,
    required _DownloadQueue downloads,
    required void Function(String message, {String? bookHash}) report,
  }) async {
    var books = 0;
    var events = 0;
    var skipped = 0;
    var incomplete = false;
    // Books must exist before their statistics events are applied.
    final ordered = [...ops]
      ..sort((a, b) {
        int rank(Map<String, dynamic> op) => switch (op['kind']) {
          'book' => 0,
          'stat_event' => 1,
          _ => 2,
        };
        return rank(a).compareTo(rank(b));
      });
    for (final op in ordered) {
      _checkCancelled();
      final kind = op['kind'];
      final entityId = op['id'];
      final clock = SyncClock.fromJson(op['clock']);
      final payload = op['payload'];
      if (kind is! String ||
          entityId is! String ||
          clock == null ||
          payload is! Map) {
        continue;
      }
      final data = payload.cast<String, Object?>();
      if (kind == 'book') {
        final local = store.clockFor('book', entityId);
        if (local != null && clock.compareTo(local) <= 0) {
          if (data['deleted'] != true) {
            final staleBook = data['book'];
            if (staleBook is Map) {
              repository.mergeSyncBookNotes(
                entityId,
                staleBook.cast<String, Object?>(),
              );
            }
          }
          continue;
        }
        report(AppStrings.googleDriveSyncing, bookHash: entityId);
        if (data['deleted'] == true) {
          store.observeClock(clock);
          repository.applySyncBookDeleted(entityId, clock.ms);
          store.setClock('book', entityId, clock);
          store.clearPendingForBook(entityId);
          books++;
          continue;
        }
        final rawBook = data['book'];
        if (rawBook is! Map) continue;
        final book = rawBook.cast<String, Object?>();
        final format = book['format']?.toString() ?? 'epub';
        final extension = switch (format) {
          'pdf' => 'pdf',
          'text' => 'txt',
          _ => 'epub',
        };
        var filePath = book['filePath']?.toString() ?? '';
        if (filePath.isEmpty) filePath = 'library/$entityId.$extension';
        final localFile = File(p.join(rootDirectory.path, filePath));
        final sha = book['fingerprint']?.toString() ?? '';
        final hasLocalFile = await localFile.exists();
        if (!hasLocalFile) {
          final blobId = remoteBlobs[sha];
          if (config.autoDownload) {
            if (sha.isEmpty || blobId == null) {
              // The op arrived before its blob; retry this batch next pass.
              incomplete = true;
              continue;
            }
            downloads.addBook(
              bookId: entityId,
              blobId: blobId,
              sha256: sha,
              destination: localFile,
              totalBytes: remoteBlobSizes[sha] ?? 0,
            );
          } else {
            skipped++;
          }
        }
        store.observeClock(clock);
        final coverRelative = book['coverPath']?.toString();
        final coverBlob = data['coverBlob']?.toString();
        if (coverRelative != null &&
            coverRelative.isNotEmpty &&
            coverBlob != null &&
            coverBlob.isNotEmpty &&
            remoteBlobs.containsKey(coverBlob)) {
          final coverFile = File(p.join(rootDirectory.path, coverRelative));
          if (!await coverFile.exists()) {
            downloads.addCover(
              bookId: entityId,
              blobId: remoteBlobs[coverBlob]!,
              sha256: coverBlob,
              destination: coverFile,
              totalBytes: remoteBlobSizes[coverBlob] ?? 0,
            );
          }
        }
        repository.applySyncBookSnapshot(
          snapshot: book,
          filePath: filePath,
          coverPath: coverRelative,
          cloudOnly: !hasLocalFile,
        );
        store.setClock('book', entityId, clock);
        store.clearPendingForBook(entityId);
        books++;
        continue;
      }
      if (kind == 'stat_event') {
        final bookId = data['bookId'];
        final page = data['page'];
        final startTime = data['startTime'];
        final duration = data['duration'];
        if (bookId is! String ||
            page is! num ||
            startTime is! num ||
            duration is! num) {
          continue;
        }
        final applied = repository.mergeSyncStatEvent(
          bookId: bookId,
          page: page.toInt(),
          startTime: startTime.toInt(),
          duration: duration.toInt(),
          totalPages: (data['totalPages'] as num?)?.toInt() ?? 0,
          sessionId: data['sessionId'] as String?,
          speedJson: data['speedJson'] as String?,
        );
        store.markEventEmitted(entityId);
        store.clearPendingForBook(bookId);
        store.observeClock(clock);
        if (applied) events++;
        continue;
      }
      if (kind == 'selection') {
        final local = store.clockFor('selection', entityId);
        if (local != null && clock.compareTo(local) <= 0) continue;
        store.observeClock(clock);
        final hashes = store.applyRemoteSelection(data);
        if (hashes != null) {
          remoteSelection = hashes;
          selectionChanged = true;
        }
        store.setClock('selection', entityId, clock);
      }
    }
    return (
      books: books,
      events: events,
      skipped: skipped,
      incomplete: incomplete,
    );
  }

  Future<void> _compact(
    DriveApi api,
    SyncLocalStore store,
    int batchSeq,
  ) async {
    final latest = store.latestAuthoredOps();
    final snapshot = jsonEncode({
      'version': 1,
      'deviceId': store.deviceId,
      'watermark': batchSeq,
      'ops': [for (final row in latest) row.toJson()],
    });
    await _uploadText(
      api,
      '$_syncRoot/devices/${store.deviceId}/snapshot-$batchSeq.json',
      snapshot,
    );
    try {
      final own = await api.listTree('$_syncRoot/devices/${store.deviceId}');
      for (final entry in own.entries) {
        final key = entry.key;
        final opMatch = RegExp(r'^ops/(\d+)\.json$').firstMatch(key);
        if (opMatch != null && int.parse(opMatch.group(1)!) <= batchSeq) {
          await api.deleteFile(entry.value.id);
          continue;
        }
        final snapMatch = RegExp(r'^snapshot-(\d+)\.json$').firstMatch(key);
        if (snapMatch != null && int.parse(snapMatch.group(1)!) < batchSeq) {
          await api.deleteFile(entry.value.id);
        }
      }
    } on Object {
      // Compaction cleanup is best effort; readers ignore duplicates.
    }
  }

  Future<void> _runBounded<T>(
    List<T> items,
    int concurrency,
    Future<void> Function(T item) run, {
    SyncTransferSlots? slots,
  }) async {
    final limit = concurrency < 1 ? 1 : concurrency;
    // A shared pool controls the live limit, so keep at most the supported
    // maximum number of workers around and let them wait for slots.
    final workers = slots == null ? limit : DriveSyncConfig.maxConcurrency;
    var next = 0;
    Object? firstError;
    StackTrace? firstStack;
    Future<void> worker() async {
      while (true) {
        if (firstError != null || _stopRequested) return;
        if (next >= items.length) return;
        final item = items[next++];
        var acquired = false;
        try {
          if (slots != null) {
            acquired = await slots.acquire();
            if (!acquired) throw const SyncCancelledException();
          }
          if (firstError != null || _stopRequested) return;
          await run(item);
        } on Object catch (error, stack) {
          if (firstError == null) {
            firstError = error;
            firstStack = stack;
          }
          return;
        } finally {
          if (acquired) slots?.release();
        }
      }
    }

    await Future.wait([
      for (var i = 0; i < workers && i < items.length; i++) worker(),
    ]);
    _checkCancelled();
    if (firstError != null) {
      Error.throwWithStackTrace(firstError!, firstStack!);
    }
  }

  Future<DriveRemoteFile> _uploadBlob(
    DriveApi api,
    File file,
    String sha256, {
    void Function(int sent, int total)? onProgress,
  }) async {
    return api.uploadFile(
      file: file,
      remotePath: '$_syncRoot/blobs/$sha256',
      onProgress: onProgress,
    );
  }

  Future<void> _downloadBlob(
    DriveApi api,
    String fileId,
    String sha256,
    File destination, {
    void Function(int received, int? total)? onProgress,
  }) async {
    await destination.parent.create(recursive: true);
    final temp = File(
      '${destination.path}.sync-${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    try {
      await api.downloadFileById(fileId, temp, onProgress: onProgress);
      final digest = await _sha256File(temp);
      if (digest != sha256) {
        throw DriveApiException('Downloaded blob checksum mismatch.');
      }
      if (await destination.exists()) await destination.delete();
      await temp.rename(destination.path);
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  }

  Future<void> _uploadText(DriveApi api, String remotePath, String text) async {
    final temp = File(
      p.join(
        Directory.systemTemp.path,
        'mestiora-sync-${DateTime.now().microsecondsSinceEpoch}.json',
      ),
    );
    try {
      await temp.writeAsString(text, flush: true);
      await api.uploadFile(file: temp, remotePath: remotePath);
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  }

  Future<String> _sha256File(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }
}

class _UploadTask {
  _UploadTask({
    required this.taskId,
    required this.bookId,
    required this.file,
    required this.sha256,
    required this.size,
  });

  final String taskId;
  final String bookId;
  final File file;
  final String sha256;
  final int size;
}

class _DownloadTask {
  _DownloadTask({
    required this.taskId,
    required this.bookId,
    required this.blobId,
    required this.sha256,
    required this.destination,
    required this.totalBytes,
    required this.markCloudBook,
  });

  final String taskId;
  final String bookId;
  final String blobId;
  final String sha256;
  final File destination;
  final int totalBytes;
  final bool markCloudBook;
}

class _DownloadQueue {
  final List<_DownloadTask> tasks = [];
  final Set<String> _destinations = {};

  void addBook({
    required String bookId,
    required String blobId,
    required String sha256,
    required File destination,
    required int totalBytes,
  }) {
    _add(
      bookId: bookId,
      blobId: blobId,
      sha256: sha256,
      destination: destination,
      totalBytes: totalBytes,
      markCloudBook: true,
    );
  }

  void addCover({
    required String bookId,
    required String blobId,
    required String sha256,
    required File destination,
    required int totalBytes,
  }) {
    _add(
      bookId: bookId,
      blobId: blobId,
      sha256: sha256,
      destination: destination,
      totalBytes: totalBytes,
      markCloudBook: false,
    );
  }

  void _add({
    required String bookId,
    required String blobId,
    required String sha256,
    required File destination,
    required int totalBytes,
    required bool markCloudBook,
  }) {
    if (!_destinations.add(destination.path)) return;
    tasks.add(
      _DownloadTask(
        taskId: 'download-${tasks.length}',
        bookId: bookId,
        blobId: blobId,
        sha256: sha256,
        destination: destination,
        totalBytes: totalBytes,
        markCloudBook: markCloudBook,
      ),
    );
  }
}
