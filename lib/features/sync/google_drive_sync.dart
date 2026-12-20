import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../backup/backup_service.dart';
import '../backup/readest_hash.dart';
import '../library/library_repository.dart';
import '../settings/app_settings.dart';
import 'google_drive_auth.dart';
import 'google_drive_client.dart';

/// Device-local settings for the Google Drive connection.
///
/// The refresh token is not stored here; it lives in the app support folder.
class DriveSyncConfig {
  DriveSyncConfig({
    this.includeBooks = true,
    this.clientId = '',
    this.clientSecret = '',
    this.account = '',
    this.lastSyncAt,
  });

  static const storageKey = 'sync.google_drive';

  bool includeBooks;
  String clientId;
  String clientSecret;
  String account;
  int? lastSyncAt;

  Map<String, Object?> toJson() => {
    'includeBooks': includeBooks,
    'clientId': clientId,
    'clientSecret': clientSecret,
    'account': account,
    'lastSyncAt': lastSyncAt,
  };

  static DriveSyncConfig load(LibraryRepository repository) {
    final raw = repository.getSetting(storageKey);
    if (raw == null) return DriveSyncConfig();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return DriveSyncConfig();
      return DriveSyncConfig(
        includeBooks: decoded['includeBooks'] is bool
            ? decoded['includeBooks'] as bool
            : true,
        clientId: decoded['clientId'] is String
            ? decoded['clientId'] as String
            : '',
        clientSecret: decoded['clientSecret'] is String
            ? decoded['clientSecret'] as String
            : '',
        account: decoded['account'] is String
            ? decoded['account'] as String
            : '',
        lastSyncAt: decoded['lastSyncAt'] is num
            ? (decoded['lastSyncAt'] as num).toInt()
            : null,
      );
    } on Object {
      return DriveSyncConfig();
    }
  }

  void save(LibraryRepository repository) {
    repository.setSetting(storageKey, jsonEncode(toJson()));
  }
}

/// What one sync pass did.
class DriveSyncResult {
  const DriveSyncResult({
    required this.pulledBooks,
    required this.restoredEvents,
    required this.uploadedFiles,
    required this.skippedBookFiles,
  });

  final int pulledBooks;
  final int restoredEvents;
  final int uploadedFiles;
  final int skippedBookFiles;
}

/// Syncs the library through a folder on the user's own Google Drive.
///
/// Remote layout under [rootPath] matches the Readest-compatible backup
/// archive: `library.json`, `statistics.json`, `settings.json`, and one folder
/// per book keyed by its Readest MD5. No AscBook server is involved.
class GoogleDriveSyncService {
  GoogleDriveSyncService({
    required this.rootDirectory,
    required this.repository,
    required this.settings,
    required this.auth,
    this.rootPath = '/Mestiora',
  });

  final Directory rootDirectory;
  final LibraryRepository repository;
  final AppSettingsController settings;
  final GoogleDriveAuth auth;
  final String rootPath;

  Future<DriveSyncResult> sync({
    required DriveSyncConfig config,
    void Function(String message)? onProgress,
  }) async {
    final api = GoogleDriveApi(auth);
    final temp = await Directory.systemTemp.createTemp('ascbook-drive-');
    try {
      onProgress?.call('Listing files on Google Drive…');
      await api.ensureFolder(rootPath);
      final remoteTree = await api.listTree(rootPath);
      final backup = BackupService(
        rootDirectory: rootDirectory,
        repository: repository,
        settings: settings,
      );

      // Pull remote changes first so the push below publishes the merged state.
      final pulled = await _pull(
        api: api,
        backup: backup,
        remoteTree: remoteTree,
        config: config,
        temp: temp,
        onProgress: onProgress,
      );

      onProgress?.call('Preparing local backup…');
      final pushZip = File(p.join(temp.path, 'push.zip'));
      await backup.createBackupArchive(
        options: BackupOptions(includeBooks: config.includeBooks),
        destinationPath: pushZip.path,
      );
      final pushDir = Directory(p.join(temp.path, 'push'));
      await _extractZip(pushZip, pushDir);
      final uploaded = await _push(
        api: api,
        localDir: pushDir,
        remoteTree: remoteTree,
        includeBooks: config.includeBooks,
        onProgress: onProgress,
      );

      config.lastSyncAt = DateTime.now().toUtc().millisecondsSinceEpoch;
      config.save(repository);
      return DriveSyncResult(
        pulledBooks: pulled.books,
        restoredEvents: pulled.events,
        uploadedFiles: uploaded.$1,
        skippedBookFiles: uploaded.$2,
      );
    } finally {
      api.close();
      try {
        if (await temp.exists()) await temp.delete(recursive: true);
      } on Object {
        // A leftover temp folder does not affect the sync result.
      }
    }
  }

  Future<({int books, int events})> _pull({
    required GoogleDriveApi api,
    required BackupService backup,
    required Map<String, DriveRemoteFile> remoteTree,
    required DriveSyncConfig config,
    required Directory temp,
    void Function(String message)? onProgress,
  }) async {
    final remoteLibrary = remoteTree['library.json'];
    if (remoteLibrary == null) return (books: 0, events: 0);
    final decoded = jsonDecode(await api.downloadTextById(remoteLibrary.id));
    if (decoded is! List) return (books: 0, events: 0);
    final entries = <String, Map<String, dynamic>>{};
    for (final raw in decoded) {
      if (raw is! Map) continue;
      final entry = raw.cast<String, dynamic>();
      final hash = (entry['hash'] as String? ?? '').trim();
      if (hash.isEmpty) continue;
      entries[hash] = entry;
    }
    if (entries.isEmpty) return (books: 0, events: 0);

    final localByMd5 = await _localSnapshotsByMd5();
    final toPull = <String>[];
    for (final entry in entries.entries) {
      final hash = entry.key;
      final local = localByMd5[hash];
      if (local == null) {
        if (_remoteHasBookFile(remoteTree, hash)) toPull.add(hash);
        continue;
      }
      final remoteUpdated = _intOr(entry.value['updatedAt'], 0);
      final localUpdated = _maxInt(
        local['metadataUpdatedAt'],
        local['lastReadAt'],
      );
      if (remoteUpdated > localUpdated) toPull.add(hash);
    }
    if (toPull.isEmpty) return (books: 0, events: 0);

    onProgress?.call('Downloading ${toPull.length} book(s) from Google Drive…');
    final pullDir = Directory(p.join(temp.path, 'pull'));
    await pullDir.create(recursive: true);
    final archive = Archive();
    final openStreams = <InputFileStream>[];
    final pullSet = toPull.toSet();
    var pulledBookFiles = 0;
    try {
      final files = remoteTree.entries.toList()
        ..sort((a, b) => a.key.compareTo(b.key));
      for (final file in files) {
        final relative = file.key;
        final slash = relative.indexOf('/');
        if (slash <= 0) continue;
        final hash = relative.substring(0, slash);
        if (!pullSet.contains(hash)) continue;
        if (relative.contains('..')) continue;
        final destination = File(p.join(pullDir.path, relative));
        await api.downloadFileById(file.value.id, destination);
        final input = InputFileStream(destination.path);
        openStreams.add(input);
        archive.add(
          ArchiveFile.stream(relative, input)
            ..compression = CompressionType.none,
        );
        if (_isBookFile(relative)) pulledBookFiles++;
      }
      if (pulledBookFiles == 0) {
        // No remote book bytes were found for any candidate.
        return (books: 0, events: 0);
      }
      final libraryEntries = [for (final hash in toPull) entries[hash]!];
      archive.add(
        ArchiveFile.string('library.json', jsonEncode(libraryEntries)),
      );
      final statistics = remoteTree['statistics.json'];
      if (statistics != null) {
        final destination = File(p.join(pullDir.path, 'statistics.json'));
        await api.downloadFileById(statistics.id, destination);
        final input = InputFileStream(destination.path);
        openStreams.add(input);
        archive.add(ArchiveFile.stream('statistics.json', input));
      }
      final settingsFile = remoteTree['settings.json'];
      if (config.lastSyncAt == null && settingsFile != null) {
        final destination = File(p.join(pullDir.path, 'settings.json'));
        await api.downloadFileById(settingsFile.id, destination);
        final input = InputFileStream(destination.path);
        openStreams.add(input);
        archive.add(ArchiveFile.stream('settings.json', input));
      }
      final zipFile = File(p.join(temp.path, 'pull.zip'));
      final output = OutputFileStream(zipFile.path);
      try {
        ZipEncoder(streamed: true)
            .encodeStream(archive, output, autoClose: true);
      } finally {
        output.closeSync();
      }
      onProgress?.call('Restoring remote changes…');
      final result = await backup.restoreBackup(
        zipFile,
        mode: RestoreMode.merge,
      );
      return (
        books: result.booksAdded + result.booksUpdated,
        events: result.eventsImported,
      );
    } finally {
      for (final stream in openStreams) {
        stream.closeSync();
      }
    }
  }

  Future<(int uploaded, int skipped)> _push({
    required GoogleDriveApi api,
    required Directory localDir,
    required Map<String, DriveRemoteFile> remoteTree,
    required bool includeBooks,
    void Function(String message)? onProgress,
  }) async {
    final files = <String>[];
    await for (final entity in localDir.list(recursive: true)) {
      if (entity is! File) continue;
      final relative = p
          .relative(entity.path, from: localDir.path)
          .replaceAll('\\', '/');
      files.add(relative);
    }
    files.sort();
    // Keep library.json last so other devices never see a half-written shelf.
    final libraryPath = files.where((f) => f == 'library.json').toList();
    final ordered = [
      ...files.where((f) => f != 'library.json'),
      ...libraryPath,
    ];
    var uploaded = 0;
    var skipped = 0;
    for (final relative in ordered) {
      final isBook = _isBookFile(relative);
      final hash = relative.contains('/')
          ? relative.substring(0, relative.indexOf('/'))
          : '';
      final remote = remoteTree[relative];
      if (isBook) {
        if (!includeBooks) {
          skipped++;
          continue;
        }
        if (hash.isNotEmpty && _remoteHasBookFile(remoteTree, hash)) {
          skipped++;
          continue;
        }
      }
      final file = File(p.join(localDir.path, relative));
      if (!isBook && remote != null) {
        final localMd5 = await md5.bind(file.openRead()).first;
        if (remote.md5Checksum == localMd5.toString()) continue;
      }
      onProgress?.call('Uploading $relative…');
      await api.uploadFile(
        file: file,
        remotePath: '$rootPath/$relative',
        existingId: remote?.id,
      );
      uploaded++;
    }
    return (uploaded, skipped);
  }

  Future<Map<String, Map<String, Object?>>> _localSnapshotsByMd5() async {
    final byId = <String, Map<String, Object?>>{};
    for (final snapshot in repository.backupBookSnapshots()) {
      byId[snapshot['id'] as String] = snapshot;
    }
    final result = <String, Map<String, Object?>>{};
    for (final book in repository.loadBooks()) {
      var md5Value = repository.readestMd5ForBook(book.id);
      if (md5Value == null || md5Value.isEmpty) {
        final file = File(p.join(rootDirectory.path, book.fileRelativePath));
        if (await file.exists()) {
          md5Value = await readestPartialMd5(file);
        } else {
          md5Value = readestFallbackMd5(book.sha256);
        }
        repository.setReadestMd5(book.id, md5Value);
      }
      final snapshot = byId[book.id];
      if (snapshot == null) continue;
      result[md5Value] = {...snapshot, 'readestMd5': md5Value};
    }
    return result;
  }

  bool _remoteHasBookFile(Map<String, DriveRemoteFile> tree, String hash) =>
      tree.keys.any(
        (relative) => relative.startsWith('$hash/') && _isBookFile(relative),
      );

  bool _isBookFile(String relative) {
    final slash = relative.indexOf('/');
    if (slash <= 0) return false;
    final base = p.basename(relative).toLowerCase();
    if (base == 'config.json' || base.startsWith('cover.')) return false;
    return true;
  }

  Future<void> _extractZip(File zipFile, Directory destination) async {
    await destination.create(recursive: true);
    final input = InputFileStream(zipFile.path);
    try {
      final archive = ZipDecoder().decodeStream(input, verify: true);
      for (final entry in archive) {
        if (!entry.isFile) continue;
        final name = entry.name.replaceAll('\\', '/');
        if (name.isEmpty || name.startsWith('/') || name.contains('..')) {
          continue;
        }
        final file = File(p.join(destination.path, name));
        await file.parent.create(recursive: true);
        final output = OutputFileStream(file.path);
        try {
          entry.writeContent(output);
        } finally {
          output.closeSync();
        }
      }
    } finally {
      input.closeSync();
    }
  }

  int _intOr(Object? value, int fallback) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? fallback;
    return fallback;
  }

  int _maxInt(Object? a, Object? b) {
    final first = _intOr(a, 0);
    final second = _intOr(b, 0);
    return first > second ? first : second;
  }
}
