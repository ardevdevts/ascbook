import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../annotations/book_note.dart';
import '../library/book_record.dart';
import '../library/library_repository.dart';
import '../settings/app_settings.dart';
import 'backup_isolate.dart';
import 'readest_hash.dart';

/// Root entry names in a backup zip.
///
/// The layout mirrors Readest's backup: `library.json`, `settings.json`,
/// `statistics.json`, and one `<hash>/` directory per book holding its file,
/// cover, and `config.json`.
abstract final class BackupFiles {
  static const library = 'library.json';
  static const settings = 'settings.json';
  static const statistics = 'statistics.json';
  static const config = 'config.json';
}

/// Options controlling what a backup archive includes.
class BackupOptions {
  const BackupOptions({this.includeBooks = true, this.bookHashes});

  final bool includeBooks;

  /// Readest MD5 hashes of the only books to include. Null includes every
  /// book in the library.
  final Set<String>? bookHashes;
}

/// Summary of a newly written backup archive.
class BackupSummary {
  const BackupSummary({
    required this.path,
    required this.books,
    required this.events,
    required this.files,
    required this.includesBooks,
    required this.bytes,
  });

  final String path;
  final int books;
  final int events;

  /// Book and cover files written into the archive.
  final int files;
  final bool includesBooks;
  final int bytes;
}

class BackupProgress {
  const BackupProgress({
    required this.completed,
    required this.total,
    this.currentItem,
  });

  final int completed;
  final int total;
  final String? currentItem;

  double get fraction =>
      total == 0 ? 1 : (completed / total).clamp(0.0, 1.0).toDouble();

  Map<String, Object?> toMessage() => {
    'type': 'progress',
    'completed': completed,
    'total': total,
    'currentItem': currentItem,
  };

  static BackupProgress? fromMessage(Object? message) {
    if (message is! Map || message['type'] != 'progress') return null;
    final completed = message['completed'];
    final total = message['total'];
    if (completed is! int || total is! int) return null;
    return BackupProgress(
      completed: completed,
      total: total,
      currentItem: message['currentItem'] as String?,
    );
  }
}

/// What an archive contains, shown before a restore starts.
class BackupPreview {
  const BackupPreview({
    required this.books,
    required this.events,
    required this.hasSettings,
    required this.hasStatistics,
    required this.hasBookFiles,
    required this.isReadest,
  });

  final int books;
  final int events;
  final bool hasSettings;
  final bool hasStatistics;
  final bool hasBookFiles;

  /// True when the archive was produced by Readest rather than AscBook.
  final bool isReadest;
}

enum RestoreMode { merge, replace }

class RestoreResult {
  const RestoreResult({
    required this.booksAdded,
    required this.booksUpdated,
    required this.booksSkipped,
    required this.eventsImported,
    required this.settingsRestored,
    required this.replaced,
  });

  final int booksAdded;
  final int booksUpdated;
  final int booksSkipped;
  final int eventsImported;
  final bool settingsRestored;
  final bool replaced;
}

/// Thrown when an archive is corrupt, incomplete, or holds no backup data.
class BackupFormatException implements Exception {
  const BackupFormatException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Creates and restores Readest-compatible backup archives for AscBook.
class BackupService {
  BackupService({
    required this.rootDirectory,
    required this.repository,
    required this.settings,
  });

  final Directory rootDirectory;
  final LibraryRepository repository;
  final AppSettingsController settings;

  static const _uuid = Uuid();
  static const _json = JsonEncoder();
  static const _bookExtensions = {'epub', 'pdf', ...textFileExtensions};

  Directory get backupDirectory =>
      Directory(p.join(rootDirectory.path, 'backups'));

  /// Builds one archive and writes it under `backups/` unless
  /// [destinationPath] is given.
  Future<BackupSummary> createBackup({
    BackupOptions options = const BackupOptions(),
    String? destinationPath,
    void Function(BackupProgress progress)? onProgress,
  }) async {
    if (onProgress == null) {
      return createBackupArchive(
        options: options,
        destinationPath: destinationPath,
      );
    }
    final data = await BackupIsolate.createBackup(
      rootPath: rootDirectory.path,
      includeBooks: options.includeBooks,
      destinationPath: destinationPath,
      onProgress: onProgress,
    );
    _throwRemoteError(data);
    return BackupSummary(
      path: data['path'] as String,
      books: data['books'] as int,
      events: data['events'] as int,
      files: data['files'] as int,
      includesBooks: data['includesBooks'] as bool,
      bytes: data['bytes'] as int,
    );
  }

  /// Builds the archive in the isolate that owns the repository connection.
  Future<BackupSummary> createBackupArchive({
    BackupOptions options = const BackupOptions(),
    String? destinationPath,
    void Function(BackupProgress progress)? onProgress,
  }) async {
    final md5ByBook = await _ensureReadestMd5s();
    final snapshots = repository.backupBookSnapshots();
    final libraryEntries = <Map<String, Object?>>[];
    final statBooks = <Map<String, Object?>>[];
    final archive = Archive();
    final sourceStreams = <InputFileStream>[];
    var filesAdded = 0;

    final selectedHashes = options.bookHashes;
    for (final snapshot in snapshots) {
      final bookId = snapshot['id'] as String;
      final md5 =
          md5ByBook[bookId] ??
          readestFallbackMd5('${snapshot['fingerprint'] ?? ''}');
      if (selectedHashes != null && !selectedHashes.contains(md5)) continue;
      final enriched = {...snapshot, 'readestMd5': md5};
      final authors = _authorNames(enriched);
      final metaHash = _metaHash(enriched, authors);
      final progress = _readestProgress(enriched);
      libraryEntries.add(
        _readestEntry(
          enriched,
          md5: md5,
          metaHash: metaHash,
          authors: authors,
          progress: progress,
        ),
      );
      statBooks.add({
        'bookMd5': md5,
        'title': enriched['title'],
        'authors': authors.join(', '),
      });

      // config.json carries reading position and bookmarks, so it belongs in
      // every backup even when the book files themselves are excluded.
      if (options.includeBooks) {
        final bookFile = File(
          p.join(rootDirectory.path, enriched['filePath'] as String? ?? ''),
        );
        if (await bookFile.exists()) {
          final bookStream = InputFileStream(bookFile.path);
          sourceStreams.add(bookStream);
          archive.add(
            ArchiveFile.stream('$md5/${_archiveBookName(enriched)}', bookStream)
              ..compression = CompressionType.none,
          );
          filesAdded++;
          final cover = enriched['coverPath'] as String?;
          if (cover != null) {
            final coverFile = File(p.join(rootDirectory.path, cover));
            if (await coverFile.exists()) {
              final ext = p
                  .extension(cover)
                  .replaceFirst('.', '')
                  .toLowerCase();
              final coverStream = InputFileStream(coverFile.path);
              sourceStreams.add(coverStream);
              archive.add(
                ArchiveFile.stream(
                  '$md5/cover.${ext.isEmpty ? 'jpg' : ext}',
                  coverStream,
                ),
              );
              filesAdded++;
            }
          }
        }
      }
      archive.add(
        ArchiveFile.string(
          '$md5/${BackupFiles.config}',
          _json.convert(
            _readestConfig(
              enriched,
              md5: md5,
              metaHash: metaHash,
              progress: progress,
            ),
          ),
        ),
      );
    }

    archive.add(
      ArchiveFile.string(BackupFiles.library, _json.convert(libraryEntries)),
    );
    archive.add(
      ArchiveFile.string(
        BackupFiles.settings,
        _json.convert(settings.backupSnapshot()),
      ),
    );

    final target = File(
      destinationPath ??
          p.join(
            backupDirectory.path,
            'mestiora-backup-${_timestamp(DateTime.now().toUtc())}.zip',
          ),
    );
    await target.parent.create(recursive: true);
    final temporary = File('${target.path}.tmp');
    final statisticsTemporary = File('${target.path}.statistics.tmp');
    final output = OutputFileStream(temporary.path);
    var exportedEvents = 0;
    var completedEntries = 0;
    try {
      var statisticsCompleted = false;
      final statisticsFile = await statisticsTemporary.open(
        mode: FileMode.write,
      );
      try {
        final buffer = StringBuffer()
          ..write('{"books":')
          ..write(_json.convert(statBooks))
          ..write(',"events":[');
        repository.forEachEventForExport((event) {
          final md5 = md5ByBook[event['bookId']];
          if (md5 == null) return;
          if (selectedHashes != null && !selectedHashes.contains(md5)) return;
          if (exportedEvents > 0) buffer.write(',');
          buffer
            ..write('{"bookMd5":')
            ..write(jsonEncode(md5))
            ..write(',"page":')
            ..write(event['page'])
            ..write(',"startTime":')
            ..write(event['startTime'])
            ..write(',"duration":')
            ..write(event['duration'])
            ..write(',"totalPages":')
            ..write(event['totalPages'])
            ..write('}');
          exportedEvents++;
          if (buffer.length >= 64 * 1024) {
            statisticsFile.writeStringSync(buffer.toString());
            buffer.clear();
          }
        });
        buffer.write(']}');
        statisticsFile.writeStringSync(buffer.toString());
        statisticsCompleted = true;
      } finally {
        await statisticsFile.close();
        if (!statisticsCompleted && await statisticsTemporary.exists()) {
          await statisticsTemporary.delete();
        }
      }
      final statisticsStream = InputFileStream(statisticsTemporary.path);
      sourceStreams.add(statisticsStream);
      archive.add(ArchiveFile.stream(BackupFiles.statistics, statisticsStream));
      final totalEntries = archive.files.length;
      ZipEncoder(streamed: true).encodeStream(
        archive,
        output,
        autoClose: true,
        callback: (entry) {
          onProgress?.call(
            BackupProgress(
              completed: completedEntries,
              total: totalEntries,
              currentItem: p.basename(entry.name),
            ),
          );
          completedEntries++;
        },
      );
      onProgress?.call(
        BackupProgress(completed: totalEntries, total: totalEntries),
      );
      output.closeSync();
      if (await target.exists()) await target.delete();
      await temporary.rename(target.path);
    } finally {
      output.closeSync();
      for (final stream in sourceStreams) {
        stream.closeSync();
      }
      if (await temporary.exists()) await temporary.delete();
      if (await statisticsTemporary.exists()) {
        await statisticsTemporary.delete();
      }
    }
    return BackupSummary(
      path: target.path,
      books: libraryEntries.length,
      events: exportedEvents,
      files: filesAdded,
      includesBooks: options.includeBooks,
      bytes: await target.length(),
    );
  }

  Future<Map<String, String>> _ensureReadestMd5s() async {
    final result = <String, String>{};
    for (final book in repository.loadBooks()) {
      var md5 = repository.readestMd5ForBook(book.id);
      if (md5 == null || md5.isEmpty) {
        final file = File(p.join(rootDirectory.path, book.fileRelativePath));
        if (await file.exists()) {
          md5 = await readestPartialMd5(file);
        } else {
          md5 = readestFallbackMd5(book.sha256);
        }
        repository.setReadestMd5(book.id, md5);
      }
      result[book.id] = md5;
    }
    return result;
  }

  List<String> _authorNames(Map<String, Object?> snapshot) {
    final all = <String>[];
    final primaries = <String>[];
    final raw = snapshot['authors'];
    if (raw is List) {
      for (final entry in raw) {
        final map = _asMap(entry);
        final name = map?['name']?.toString().trim() ?? '';
        if (name.isEmpty) continue;
        all.add(name);
        final role = map?['role']?.toString() ?? 'author';
        if (role == 'author') primaries.add(name);
      }
    }
    return primaries.isNotEmpty ? primaries : all;
  }

  String _metaHash(Map<String, Object?> snapshot, List<String> authors) {
    final identifiers = <String>[];
    final raw = snapshot['identifiers'];
    if (raw is List) {
      for (final entry in raw) {
        final map = _asMap(entry);
        final value =
            map?['normalized']?.toString() ?? map?['value']?.toString() ?? '';
        if (value.isNotEmpty) identifiers.add(value);
      }
    }
    return readestMetaHash(
      title: '${snapshot['title'] ?? ''}',
      authors: authors,
      identifiers: identifiers,
    );
  }

  List<int>? _readestProgress(Map<String, Object?> snapshot) {
    final position = snapshot['positionJson'];
    final pageCount = snapshot['pageCount'];
    final progress = (snapshot['progress'] as num?)?.toDouble() ?? 0;
    if (position is Map && position['page'] is num) {
      final page = (position['page'] as num).toInt();
      final total =
          (position['pageCount'] as num?)?.toInt() ??
          (pageCount is num ? pageCount.toInt() : 0);
      if (total > 0) {
        return [page.clamp(1, total), total];
      }
    }
    if (pageCount is num && pageCount > 0 && progress > 0) {
      final total = pageCount.toInt();
      return [(progress * total).round().clamp(1, total), total];
    }
    if (progress > 0) {
      return [(progress * 1000).round().clamp(1, 1000), 1000];
    }
    return null;
  }

  String _archiveBookName(Map<String, Object?> snapshot) {
    final format = _normalizeFormat(snapshot['format']?.toString());
    var name = _safeName(snapshot['fileName']?.toString() ?? '');
    if (name.isEmpty) {
      name = _safeName(snapshot['title']?.toString() ?? 'book');
    }
    if (name.isEmpty) name = 'book';
    final ext = normalizeFileExtension(p.extension(name));
    final expected = _extensionForFormat(
      format,
      snapshot['fileName']?.toString(),
    ).substring(1);
    if (ext != expected) name = '$name.$expected';
    return name;
  }

  String _safeName(String value) {
    return p.basename(value).replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
  }

  String _timestamp(DateTime time) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${time.year}${two(time.month)}${two(time.day)}-'
        '${two(time.hour)}${two(time.minute)}${two(time.second)}';
  }

  Map<String, Object?> _readestEntry(
    Map<String, Object?> snapshot, {
    required String md5,
    required String metaHash,
    required List<String> authors,
    required List<int>? progress,
  }) {
    final updated = _maxInt(
      snapshot['metadataUpdatedAt'],
      snapshot['lastReadAt'],
    );
    final identifiers = snapshot['identifiers'];
    final subjects = snapshot['subjects'];
    return {
      'hash': md5,
      'metaHash': metaHash,
      'format': switch (_normalizeFormat(snapshot['format']?.toString())) {
        'pdf' => 'PDF',
        'text' => 'TXT',
        _ => 'EPUB',
      },
      'title': snapshot['title'],
      'sourceTitle': snapshot['fileName'],
      'author': authors.join(', '),
      'tags': snapshot['tags'] ?? const <Object?>[],
      'progress': ?progress,
      'readingStatus': snapshot['status'] ?? 'unread',
      'primaryLanguage': snapshot['language'],
      'createdAt': snapshot['addedAt'],
      'updatedAt': updated,
      'deletedAt': null,
      'metadata': {
        'title': snapshot['title'],
        if (snapshot['subtitle'] != null) 'subtitle': snapshot['subtitle'],
        'author': authors.join(', '),
        if (snapshot['publisher'] != null) 'publisher': snapshot['publisher'],
        if (snapshot['language'] != null) 'language': snapshot['language'],
        if (snapshot['description'] != null)
          'description': snapshot['description'],
        if (snapshot['seriesName'] != null) 'series': snapshot['seriesName'],
        if (snapshot['seriesIndex'] != null)
          'seriesIndex': snapshot['seriesIndex'],
        if (subjects is List && subjects.isNotEmpty) 'subjects': subjects,
        if (identifiers is List && identifiers.isNotEmpty)
          'identifiers': identifiers,
      },
      'ascbook': snapshot,
    };
  }

  Map<String, Object?> _readestConfig(
    Map<String, Object?> snapshot, {
    required String md5,
    required String metaHash,
    required List<int>? progress,
  }) {
    final position = snapshot['positionJson'];
    final location = position is Map ? position['cfi']?.toString() : null;
    final notes = <Map<String, Object?>>[];
    final portableNotes = snapshot['bookNotes'];
    if (portableNotes is List) {
      for (final entry in portableNotes) {
        final note = BookNote.fromJson(entry)
            .copyWith(bookHash: md5, metaHash: metaHash);
        if (note.isDeleted) continue;
        notes.add(note.toReadestJson());
      }
    } else {
      // Older AscBook backups only stored bookmarks.
      final bookmarks = snapshot['bookmarks'];
      if (bookmarks is List) {
        for (final entry in bookmarks) {
          final map = _asMap(entry);
          if (map == null) continue;
          final bookmarkPosition = map['positionJson'];
          final cfi = bookmarkPosition is Map
              ? (bookmarkPosition['cfi']?.toString() ?? '')
              : '';
          final time = _intOr(map['createdAt'], 0);
          notes.add({
            'id': map['id'],
            'type': 'bookmark',
            'cfi': cfi,
            'note': map['label'] ?? '',
            'createdAt': time,
            'updatedAt': time,
          });
        }
      }
    }
    return {
      'schemaVersion': 1,
      'bookHash': md5,
      'metaHash': metaHash,
      'progress': ?progress,
      if (location != null && location.isNotEmpty) 'location': location,
      if (notes.isNotEmpty) 'booknotes': notes,
      'updatedAt': snapshot['metadataUpdatedAt'] ?? snapshot['addedAt'],
      'ascbook': {
        'positionJson': snapshot['positionJson'],
        'progress': snapshot['progress'],
        'status': snapshot['status'],
        'startedAt': snapshot['startedAt'],
        'finishedAt': snapshot['finishedAt'],
        'abandonedAt': snapshot['abandonedAt'],
        'lastReadAt': snapshot['lastReadAt'],
      },
    };
  }

  int _maxInt(Object? a, Object? b) {
    final first = a is num ? a.toInt() : 0;
    final second = b is num ? b.toInt() : 0;
    return first > second ? first : second;
  }

  /// Reads an archive's structure on a background isolate so decoding a large
  /// zip cannot freeze the UI while the restore dialog is prepared.
  static Future<BackupPreview> inspect(File archiveFile) async {
    final data = await BackupIsolate.inspect(archiveFile.path);
    _throwRemoteError(data);
    return BackupPreview(
      books: data['books'] as int,
      events: data['events'] as int,
      hasSettings: data['hasSettings'] as bool,
      hasStatistics: data['hasStatistics'] as bool,
      hasBookFiles: data['hasBookFiles'] as bool,
      isReadest: data['isReadest'] as bool,
    );
  }

  /// Synchronous inspection, called inside `BackupIsolate`.
  static BackupPreview inspectBytes(Uint8List bytes) =>
      _inspectArchive(_decodeArchive(bytes));

  /// Inspects an archive file without loading the complete ZIP into memory.
  static BackupPreview inspectFile(File archiveFile) {
    final input = InputFileStream(archiveFile.path);
    try {
      return _inspectArchive(_decodeArchiveStream(input));
    } finally {
      input.closeSync();
    }
  }

  static BackupPreview _inspectArchive(Archive archive) {
    final files = _fileMap(archive);
    final hasLibrary = files.containsKey(BackupFiles.library);
    final hasSettings = files.containsKey(BackupFiles.settings);
    final hasStatistics = files.containsKey(BackupFiles.statistics);
    if (!hasLibrary && !hasSettings && !hasStatistics) {
      throw const BackupFormatException(
        'Not a Mestiora or Readest backup archive.',
      );
    }
    var books = 0;
    var isReadest = false;
    if (hasLibrary) {
      final decoded = _decodeArchiveJson(
        files[BackupFiles.library]!,
        BackupFiles.library,
      );
      if (decoded is! List) {
        throw const BackupFormatException('library.json is not a list.');
      }
      final entries = [
        for (final entry in decoded)
          if (entry is Map) entry,
      ];
      books = entries.length;
      isReadest =
          entries.isNotEmpty &&
          entries.every((entry) => entry['ascbook'] is! Map);
    }
    var events = 0;
    if (hasStatistics) {
      final decoded = _decodeArchiveJson(
        files[BackupFiles.statistics]!,
        BackupFiles.statistics,
      );
      if (decoded is Map) {
        final rawEvents = decoded['events'];
        if (rawEvents is List) events = rawEvents.length;
      } else {
        throw const BackupFormatException(
          'statistics.json is not a valid JSON object.',
        );
      }
    }
    final hasBookFiles = files.keys.any((name) {
      final slash = name.indexOf('/');
      if (slash <= 0) return false;
      return _isBookCandidate(name);
    });
    return BackupPreview(
      books: books,
      events: events,
      hasSettings: hasSettings,
      hasStatistics: hasStatistics,
      hasBookFiles: hasBookFiles,
      isReadest: isReadest,
    );
  }

  static void _throwRemoteError(Map<String, Object?> data) {
    final message = data['error'] as String?;
    if (message == null) return;
    if (data['format'] == true) throw BackupFormatException(message);
    throw Exception(message);
  }

  /// Restores an archive on a background isolate.
  ///
  /// The zip decoding, database writes, and file extraction all happen off the
  /// UI isolate. Only the small result is sent back, then portable settings
  /// are applied to the live [settings] controller so the UI updates.
  Future<RestoreResult> restoreBackup(
    File archiveFile, {
    RestoreMode mode = RestoreMode.merge,
    void Function(BackupProgress progress)? onProgress,
  }) async {
    final data = await BackupIsolate.restore(
      rootPath: rootDirectory.path,
      archivePath: archiveFile.path,
      replace: mode == RestoreMode.replace,
      onProgress: onProgress,
    );
    _throwRemoteError(data);
    final restoredSettings = data['settings'];
    if (restoredSettings is Map) {
      settings.applyBackupSnapshot(Map<String, dynamic>.from(restoredSettings));
    }
    return RestoreResult(
      booksAdded: data['added'] as int,
      booksUpdated: data['updated'] as int,
      booksSkipped: data['skipped'] as int,
      eventsImported: data['events'] as int,
      settingsRestored: data['settingsRestored'] as bool,
      replaced: data['replaced'] as bool,
    );
  }

  /// Applies an archive using this service's repository and settings.
  ///
  /// Called by [BackupIsolate] on its own connection. [settingsOut] receives
  /// the portable settings instead of applying them, because the isolate's
  /// controller is not the one bound to the UI.
  Future<RestoreResult> restoreArchive(
    File archiveFile, {
    RestoreMode mode = RestoreMode.merge,
    Map<String, dynamic>? settingsOut,
    void Function(BackupProgress progress)? onProgress,
  }) async {
    final input = InputFileStream(archiveFile.path);
    final stagedFiles = <String>{};
    try {
      return await _restoreArchive(
        mode: mode,
        settingsOut: settingsOut,
        input: input,
        stagedFiles: stagedFiles,
        onProgress: onProgress,
      );
    } finally {
      input.closeSync();
      for (final path in stagedFiles) {
        final file = File(path);
        if (await file.exists()) await file.delete();
      }
    }
  }

  Future<RestoreResult> _restoreArchive({
    required RestoreMode mode,
    required Map<String, dynamic>? settingsOut,
    required InputFileStream input,
    required Set<String> stagedFiles,
    required void Function(BackupProgress progress)? onProgress,
  }) async {
    final archive = _decodeArchiveStream(input);
    final files = _fileMap(archive);
    final hasLibrary = files.containsKey(BackupFiles.library);
    final hasSettings = files.containsKey(BackupFiles.settings);
    final hasStatistics = files.containsKey(BackupFiles.statistics);
    if (!hasLibrary && !hasSettings && !hasStatistics) {
      throw const BackupFormatException(
        'Not a Mestiora or Readest backup archive.',
      );
    }

    Map<String, dynamic> decodeMap(String name) {
      final decoded = _decodeArchiveJson(files[name]!, name);
      if (decoded is Map) return decoded.cast<String, dynamic>();
      throw BackupFormatException('$name is not a valid JSON object.');
    }

    var libraryEntries = <Map<String, dynamic>>[];
    if (hasLibrary) {
      final decoded = _decodeArchiveJson(
        files[BackupFiles.library]!,
        BackupFiles.library,
      );
      if (decoded is! List) {
        throw const BackupFormatException('library.json is not a list.');
      }
      libraryEntries = [
        for (final entry in decoded)
          if (entry is Map) entry.cast<String, dynamic>(),
      ];
    }
    final settingsJson = hasSettings ? decodeMap(BackupFiles.settings) : null;
    var statBooks = <Map<String, dynamic>>[];
    var statEvents = <Map<String, dynamic>>[];
    if (hasStatistics) {
      final stats = decodeMap(BackupFiles.statistics);
      statBooks = [
        for (final book in stats['books'] as List? ?? const [])
          if (book is Map) book.cast<String, dynamic>(),
      ];
      statEvents = [
        for (final event in stats['events'] as List? ?? const [])
          if (event is Map) event.cast<String, dynamic>(),
      ];
    }

    final byDir = <String, List<String>>{};
    for (final name in files.keys) {
      final slash = name.indexOf('/');
      if (slash <= 0) continue;
      byDir.putIfAbsent(name.substring(0, slash), () => []).add(name);
    }

    final plans = <_RestorePlan>[];
    final usedIds = <String>{};
    final md5ToBookId = <String, String>{};
    final totalBooks = libraryEntries.length;
    var completedBooks = 0;
    var skipped = 0;
    void reportProgress({String? currentItem}) {
      onProgress?.call(
        BackupProgress(
          completed: completedBooks,
          total: totalBooks,
          currentItem: currentItem,
        ),
      );
    }

    void completeBook() {
      completedBooks++;
      reportProgress();
    }

    for (final entry in libraryEntries) {
      reportProgress(
        currentItem: (entry['title'] ?? entry['sourceTitle'])?.toString(),
      );
      final asc = entry['ascbook'];
      Map<String, Object?> snapshot;
      var hash = (entry['hash'] as String? ?? '').trim();
      if (asc is Map) {
        snapshot = {for (final e in asc.entries) '${e.key}': e.value};
        if (hash.isEmpty) {
          hash = (snapshot['readestMd5'] as String? ?? '').trim();
        }
        if (hash.isEmpty) {
          hash = readestFallbackMd5('${snapshot['fingerprint'] ?? ''}');
        }
      } else {
        if (hash.isEmpty) {
          skipped++;
          completeBook();
          continue;
        }
        snapshot = const {};
      }

      final dirEntries = byDir[hash] ?? const <String>[];
      Map<String, Object?>? config;
      final configPaths = dirEntries.where(
        (name) => name == '$hash/${BackupFiles.config}',
      );
      if (configPaths.isNotEmpty) config = decodeMap(configPaths.first);
      if (asc is! Map) snapshot = _snapshotFromReadest(entry, config);

      final bookName = _findBookEntry(
        dirEntries,
        snapshot['format']?.toString(),
      );
      final coverName = _findCoverEntry(dirEntries);
      final bookEntry = bookName == null ? null : files[bookName];
      final stagedBookPath = bookEntry == null
          ? null
          : _stageArchiveEntry(bookEntry, stagedFiles);
      var fingerprint = '${snapshot['fingerprint'] ?? ''}';
      if (fingerprint.isEmpty && stagedBookPath != null) {
        fingerprint = await _hashFile(File(stagedBookPath));
      }
      final snapshotId = snapshot['id']?.toString();
      final existingId = mode == RestoreMode.merge
          ? repository.findRestorableBookId(
              fingerprint: fingerprint,
              readestMd5: hash,
              id: snapshotId,
            )
          : null;
      final existing = existingId == null
          ? null
          : repository.loadBookDetails(existingId);
      final String targetId;
      if (existingId != null) {
        targetId = existingId;
      } else if (snapshotId != null &&
          snapshotId.isNotEmpty &&
          !usedIds.contains(snapshotId)) {
        targetId = snapshotId;
      } else {
        targetId = _uuid.v4();
      }
      usedIds.add(targetId);

      final format = _normalizeFormat(snapshot['format']?.toString());
      final ext = _extensionForFormat(format, snapshot['fileName']?.toString());
      String? stagedCoverPath;
      String? targetFile;
      String? targetCover;
      var originalName = '';
      if (stagedBookPath != null && bookName != null) {
        targetFile = p.join('library', '$targetId$ext').replaceAll('\\', '/');
        originalName = _stringOr(snapshot['fileName'], p.basename(bookName));
        if (p.extension(originalName).isEmpty) {
          originalName = '$originalName$ext';
        }
        if (coverName != null) {
          var coverExt = p.extension(coverName).toLowerCase();
          if (coverExt.isEmpty) coverExt = '.jpg';
          targetCover = p
              .join('library', '$targetId$ext-cover$coverExt')
              .replaceAll('\\', '/');
          stagedCoverPath = _stageArchiveEntry(files[coverName]!, stagedFiles);
        }
      } else if (existing != null) {
        targetFile = existing.fileRelativePath;
        targetCover = existing.coverRelativePath;
        originalName = _stringOr(
          snapshot['fileName'],
          existing.originalFileName,
        );
      } else {
        skipped++;
        if (stagedBookPath != null) {
          await _deleteStagedFile(stagedBookPath, stagedFiles);
        }
        completeBook();
        continue;
      }

      snapshot['id'] = targetId;
      snapshot['format'] = format;
      snapshot['fingerprint'] = fingerprint;
      snapshot['readestMd5'] = hash;
      snapshot['filePath'] = targetFile;
      snapshot['coverPath'] = targetCover;
      snapshot['fileName'] = originalName;
      snapshot['fileSize'] =
          bookEntry?.size ??
          existing?.fileSizeBytes ??
          snapshot['fileSize'] ??
          0;
      if ((snapshot['title']?.toString() ?? '').trim().isEmpty) {
        snapshot['title'] = p.basenameWithoutExtension(originalName);
      }
      plans.add(
        _RestorePlan(
          bookId: targetId,
          snapshot: snapshot,
          fileRelativePath: targetFile,
          coverRelativePath: targetCover,
          stagedBookPath: stagedBookPath,
          stagedCoverPath: stagedCoverPath,
        ),
      );
      md5ToBookId[hash] = targetId;
      completeBook();
    }
    if (totalBooks == 0) reportProgress();

    final oldFiles = <String>[];
    if (mode == RestoreMode.replace) {
      for (final book in repository.loadBooks()) {
        oldFiles.add(book.fileRelativePath);
        final cover = book.coverRelativePath;
        if (cover != null) oldFiles.add(cover);
      }
    }

    var added = 0;
    var updated = 0;
    var eventsImported = 0;
    repository.transaction(() {
      if (mode == RestoreMode.replace) repository.deleteAllBooks();
      for (final plan in plans) {
        final created = repository.restoreBackupSnapshot(
          bookId: plan.bookId,
          snapshot: plan.snapshot,
          filePath: plan.fileRelativePath!,
          coverPath: plan.coverRelativePath,
          replaceMetadata: mode == RestoreMode.replace,
          cloudOnly: plan.stagedBookPath != null ? false : null,
        );
        if (created) {
          added++;
        } else {
          updated++;
        }
      }
      if (hasStatistics) {
        final byMd5 = <String, String>{
          for (final entry in repository.readestMd5Map().entries)
            entry.value: entry.key,
          ...md5ToBookId,
        };
        eventsImported = repository.applyReadestStats(
          books: statBooks,
          events: statEvents,
          md5ToBookId: byMd5,
        );
      }
    });

    // Move staged files only after the database commit succeeded.
    final newFiles = <String>{};
    for (final plan in plans) {
      final bookPath = plan.stagedBookPath;
      final relativePath = plan.fileRelativePath;
      if (bookPath != null && relativePath != null) {
        await _moveStagedFile(bookPath, relativePath, stagedFiles);
        newFiles.add(relativePath);
      }
      final coverPath = plan.stagedCoverPath;
      final coverRelativePath = plan.coverRelativePath;
      if (coverPath != null && coverRelativePath != null) {
        await _moveStagedFile(coverPath, coverRelativePath, stagedFiles);
        newFiles.add(coverRelativePath);
      }
    }
    if (mode == RestoreMode.replace) {
      for (final path in oldFiles) {
        if (newFiles.contains(path)) continue;
        final file = File(p.join(rootDirectory.path, path));
        try {
          if (await file.exists()) await file.delete();
        } on Object {
          // A leftover file does not invalidate the restore.
        }
      }
    }

    var settingsRestored = false;
    if (settingsJson != null) {
      if (settingsOut != null) {
        settingsOut.addAll(settingsJson);
      } else {
        settings.applyBackupSnapshot(settingsJson);
      }
      settingsRestored = true;
    }
    return RestoreResult(
      booksAdded: added,
      booksUpdated: updated,
      booksSkipped: skipped,
      eventsImported: eventsImported,
      settingsRestored: settingsRestored,
      replaced: mode == RestoreMode.replace,
    );
  }

  String _stageArchiveEntry(ArchiveFile entry, Set<String> stagedFiles) {
    final directory = Directory(p.join(rootDirectory.path, 'library'));
    directory.createSync(recursive: true);
    final file = File(p.join(directory.path, '.restore-${_uuid.v4()}.tmp'));
    stagedFiles.add(file.path);
    final output = OutputFileStream(file.path);
    try {
      entry.writeContent(output);
    } finally {
      output.closeSync();
    }
    return file.path;
  }

  Future<void> _deleteStagedFile(
    String stagedPath,
    Set<String> stagedFiles,
  ) async {
    final file = File(stagedPath);
    if (await file.exists()) await file.delete();
    stagedFiles.remove(stagedPath);
  }

  Future<void> _moveStagedFile(
    String stagedPath,
    String relativePath,
    Set<String> stagedFiles,
  ) async {
    final destination = File(p.join(rootDirectory.path, relativePath));
    await destination.parent.create(recursive: true);
    if (await destination.exists()) await destination.delete();
    await File(stagedPath).rename(destination.path);
    stagedFiles.remove(stagedPath);
  }

  Future<String> _hashFile(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }

  Map<String, Object?> _snapshotFromReadest(
    Map<String, dynamic> entry,
    Map<String, Object?>? config,
  ) {
    final metadata = _asMap(entry['metadata']) ?? const <String, Object?>{};
    final authors = <Map<String, Object?>>[];
    void addAuthor(Object? raw) {
      final name = raw?.toString().trim() ?? '';
      if (name.isEmpty) return;
      authors.add({'name': name, 'role': 'author', 'position': authors.length});
    }

    final authorRaw = entry['author'];
    if (authorRaw is String && authorRaw.trim().isNotEmpty) {
      for (final part in authorRaw.split(',')) {
        addAuthor(part);
      }
    } else if (authorRaw is List) {
      for (final part in authorRaw) {
        addAuthor(part);
      }
    } else {
      final metaAuthors = metadata['authors'] ?? metadata['author'];
      if (metaAuthors is List) {
        for (final part in metaAuthors) {
          final map = _asMap(part);
          addAuthor(map != null ? (map['name'] ?? map['author']) : part);
        }
      } else if (metaAuthors is String) {
        for (final part in metaAuthors.split(',')) {
          addAuthor(part);
        }
      }
    }

    final tags = <String>[];
    final rawTags = entry['tags'] ?? metadata['tags'];
    if (rawTags is List) {
      for (final tag in rawTags) {
        final name = tag?.toString().trim() ?? '';
        if (name.isNotEmpty) tags.add(name);
      }
    }

    final asc = _asMap(config?['ascbook']) ?? const <String, Object?>{};
    final progressRaw =
        asc['progress'] ?? config?['progress'] ?? entry['progress'];
    final progress = asc['progress'] is num
        ? (asc['progress'] as num).toDouble()
        : _fractionFromReadestProgress(progressRaw);
    final updatedAt = _intOr(entry['updatedAt'], _nowMs());
    final createdAt = _intOr(entry['createdAt'], updatedAt);
    final title = (entry['title'] ?? metadata['title'] ?? '').toString().trim();

    final bookNotes = <Map<String, Object?>>[];
    final bookmarks = <Map<String, Object?>>[];
    final rawNotes = config?['booknotes'];
    if (rawNotes is List) {
      for (final entry in rawNotes) {
        final map = _asMap(entry);
        if (map == null) continue;
        final note = BookNote.fromJson(map, fallbackTime: updatedAt);
        bookNotes.add(note.toJson());
        if (note.isBookmark && !note.isDeleted) {
          bookmarks.add({
            'id': note.id,
            'positionJson': note.positionJson ?? {'cfi': note.cfi},
            'rawPositionJson': note.cfi.isEmpty
                ? null
                : jsonEncode({'cfi': note.cfi}),
            'label': note.note.isEmpty ? note.text : note.note,
            'createdAt': note.createdAt,
          });
        }
      }
    }

    final seriesIndex = metadata['seriesIndex'];
    // Readest keeps the current page in config.json's progress pair, not in a
    // position object. Carry it over so the PDF reader opens on that page.
    Object? positionJson = asc['positionJson'];
    if (positionJson == null &&
        _normalizeFormat(entry['format']?.toString()) == 'pdf') {
      final pageProgress = config?['progress'];
      if (pageProgress is List && pageProgress.isNotEmpty) {
        final page = pageProgress.first;
        if (page is num && page >= 1) {
          positionJson = {'page': page.toInt()};
        }
      }
    }
    return {
      'id': null,
      'fingerprint': '',
      'readestMd5': entry['hash']?.toString(),
      'format': _normalizeFormat(entry['format']?.toString()),
      'title': title,
      'subtitle': _stringOrNull(metadata['subtitle']),
      'publisher': _stringOrNull(metadata['publisher']),
      'language': _stringOr(
        entry['primaryLanguage'],
        _stringOrNull(metadata['language']) ?? 'und',
      ),
      'publishDate': _stringOrNull(metadata['publishDate'] ?? metadata['date']),
      'publishDatePrecision': _stringOrNull(metadata['publishDatePrecision']),
      'description': _stringOrNull(metadata['description']),
      'seriesName': _stringOrNull(metadata['series'] ?? metadata['seriesName']),
      'seriesIndex': seriesIndex is num ? seriesIndex.toDouble() : null,
      'seriesIndexDisplay': seriesIndex == null ? null : '$seriesIndex',
      'authors': authors,
      'tags': tags,
      'identifiers': const <Object?>[],
      'subjects': metadata['subjects'] is List
          ? metadata['subjects'] as List
          : const <Object?>[],
      'collections': const <Object?>[],
      'fileName': entry['sourceTitle']?.toString() ?? '',
      'filePath': '',
      'fileSize': 0,
      'coverPath': null,
      'wordCount': null,
      'pageCount': null,
      'addedAt': createdAt,
      'metadataUpdatedAt': updatedAt,
      'lastReadAt': updatedAt,
      'progress': progress.clamp(0.0, 1.0).toDouble(),
      'status': _stringOr(
        asc['status'],
        _stringOr(entry['readingStatus'], 'unread'),
      ),
      'positionJson': positionJson,
      'startedAt': asc['startedAt'],
      'finishedAt': asc['finishedAt'],
      'abandonedAt': asc['abandonedAt'],
      'bookNotes': bookNotes,
      'bookmarks': bookmarks,
      'provenance': const <String, Object?>{},
      'locks': const <Object?>[],
    };
  }

  String? _findBookEntry(List<String> dirEntries, String? format) {
    final normalized = _normalizeFormat(format);
    for (final name in dirEntries) {
      if (!_isBookCandidate(name)) continue;
      final ext = normalizeFileExtension(p.extension(name));
      if (normalized == 'text'
          ? textFileExtensions.contains(ext)
          : ext == normalized) {
        return name;
      }
    }
    for (final name in dirEntries) {
      if (_isBookCandidate(name)) return name;
    }
    return null;
  }

  static bool _isBookCandidate(String name) {
    final base = p.basename(name).toLowerCase();
    if (base == 'config.json' || base.startsWith('cover.')) return false;
    final ext = normalizeFileExtension(p.extension(name));
    return _bookExtensions.contains(ext);
  }

  String? _findCoverEntry(List<String> dirEntries) {
    for (final name in dirEntries) {
      final base = p.basename(name).toLowerCase();
      if (base == 'cover.png' || base.startsWith('cover.')) return name;
    }
    return null;
  }

  String _normalizeFormat(String? value) {
    return switch (value?.trim().toLowerCase()) {
      'pdf' => 'pdf',
      'text' || 'txt' || 'md' || 'markdown' => 'text',
      _ => 'epub',
    };
  }

  String _extensionForFormat(String format, String? originalName) {
    if (format == 'pdf') return '.pdf';
    if (format == 'epub') return '.epub';
    final ext = originalName == null
        ? ''
        : normalizeFileExtension(p.extension(originalName));
    return textFileExtensions.contains(ext) ? '.$ext' : '.txt';
  }

  double _fractionFromReadestProgress(Object? raw) {
    if (raw is! List || raw.length < 2) return 0;
    final current = raw[0] is num ? (raw[0] as num).toDouble() : 0;
    final total = raw[1] is num ? (raw[1] as num).toDouble() : 0;
    if (total <= 1) return 0;
    return ((current - 1) / (total - 1)).clamp(0.0, 1.0).toDouble();
  }

  int _nowMs() => DateTime.now().toUtc().millisecondsSinceEpoch;

  static Archive _decodeArchive(Uint8List bytes) =>
      _decodeArchiveStream(InputMemoryStream(bytes));

  static Archive _decodeArchiveStream(InputStream input) {
    try {
      return ZipDecoder().decodeStream(input, verify: true);
    } on Object {
      throw const BackupFormatException(
        'The backup file is not a valid zip archive.',
      );
    }
  }

  static Map<String, ArchiveFile> _fileMap(Archive archive) {
    final files = <String, ArchiveFile>{};
    for (final entry in archive) {
      if (!entry.isFile) continue;
      final name = entry.name.replaceAll('\\', '/');
      if (name.isEmpty || name.startsWith('/') || name.contains('..')) {
        throw const BackupFormatException(
          'The backup contains an unsafe file path.',
        );
      }
      files[name] = entry;
    }
    return files;
  }

  static Object? _decodeArchiveJson(ArchiveFile entry, String name) {
    if (entry.rawContent == null) {
      throw const BackupFormatException('The backup archive is incomplete.');
    }
    final output = _JsonDecodeOutputStream();
    try {
      entry.writeContent(output);
    } on BackupFormatException {
      rethrow;
    } on _InvalidJsonText {
      throw BackupFormatException('$name is not valid JSON.');
    } on Object {
      throw const BackupFormatException(
        'The backup archive failed its integrity check.',
      );
    }
    try {
      return jsonDecode(output.finish());
    } on Object {
      throw BackupFormatException('$name is not valid JSON.');
    }
  }

  Map<String, Object?>? _asMap(Object? value) {
    if (value is Map<String, Object?>) return value;
    if (value is Map) {
      return {for (final entry in value.entries) '${entry.key}': entry.value};
    }
    return null;
  }

  String _stringOr(Object? value, String fallback) {
    if (value is String && value.isNotEmpty) return value;
    return fallback;
  }

  String? _stringOrNull(Object? value) {
    if (value is String && value.isNotEmpty) return value;
    return null;
  }

  int _intOr(Object? value, int fallback) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? fallback;
    return fallback;
  }
}

class _RestorePlan {
  const _RestorePlan({
    required this.bookId,
    required this.snapshot,
    required this.fileRelativePath,
    required this.coverRelativePath,
    required this.stagedBookPath,
    required this.stagedCoverPath,
  });

  final String bookId;
  final Map<String, Object?> snapshot;
  final String? fileRelativePath;
  final String? coverRelativePath;
  final String? stagedBookPath;
  final String? stagedCoverPath;
}

class _JsonDecodeOutputStream extends OutputStream {
  final StringBuffer _buffer = StringBuffer();
  late final ByteConversionSink _decoder = utf8.decoder.startChunkedConversion(
    StringConversionSink.fromStringSink(_buffer),
  );
  final Uint8List _single = Uint8List(1);
  final Uint8List _chunk = Uint8List(32 * 1024);
  int _length = 0;
  bool _finished = false;

  _JsonDecodeOutputStream() : super(byteOrder: ByteOrder.littleEndian);

  @override
  int get length => _length;

  @override
  void writeByte(int value) {
    _single[0] = value & 0xff;
    writeBytes(_single);
  }

  @override
  void writeBytes(List<int> bytes, {int? length}) {
    final count = length ?? bytes.length;
    if (count <= 0) return;
    final view = count == bytes.length
        ? bytes
        : bytes is Uint8List
        ? Uint8List.sublistView(bytes, 0, count)
        : bytes.sublist(0, count);
    try {
      _decoder.add(view);
    } on FormatException {
      throw const _InvalidJsonText();
    }
    _length += count;
  }

  @override
  void writeStream(InputStream stream) {
    final start = stream.position;
    try {
      while (!stream.isEOS) {
        final got = stream.readInto(_chunk, 0, _chunk.length);
        if (got <= 0) break;
        writeBytes(Uint8List.sublistView(_chunk, 0, got));
      }
    } finally {
      stream.setPosition(start);
    }
  }

  String finish() {
    if (!_finished) {
      _finished = true;
      _decoder.close();
    }
    return _buffer.toString();
  }

  @override
  void clear() {
    throw UnsupportedError('A streaming JSON decoder cannot be cleared.');
  }

  @override
  void flush() {}

  @override
  Uint8List subset(int start, [int? end]) {
    throw UnsupportedError('A streaming JSON decoder cannot be read back.');
  }
}

class _InvalidJsonText implements Exception {
  const _InvalidJsonText();
}
