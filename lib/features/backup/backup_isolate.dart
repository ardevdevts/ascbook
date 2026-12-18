import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import '../../core/db/app_database.dart';
import '../library/library_repository.dart';
import '../settings/app_settings.dart';
import 'backup_service.dart';

/// Entry points that run archive work on a background isolate.
///
/// All values crossing the isolate boundary are plain maps, strings, booleans,
/// and numbers. Errors are returned as data so callers can recreate the typed
/// exception on the UI isolate.
abstract final class BackupIsolate {
  /// Inspects an archive without decoding it on the calling isolate.
  static Future<Map<String, Object?>> inspect(String archivePath) =>
      Isolate.run(() => _inspect(archivePath));

  /// Creates an archive using a separate database connection.
  static Future<Map<String, Object?>> createBackup({
    required String rootPath,
    required bool includeBooks,
    String? destinationPath,
    void Function(BackupProgress progress)? onProgress,
  }) => _withProgress(
    (sendPort) => Isolate.run(
      () => _createBackup(rootPath, includeBooks, destinationPath, sendPort),
    ),
    onProgress,
  );

  /// Applies an archive using a separate database connection.
  static Future<Map<String, Object?>> restore({
    required String rootPath,
    required String archivePath,
    required bool replace,
    void Function(BackupProgress progress)? onProgress,
  }) => _withProgress(
    (sendPort) =>
        Isolate.run(() => _restore(rootPath, archivePath, replace, sendPort)),
    onProgress,
  );

  static Future<Map<String, Object?>> _withProgress(
    Future<Map<String, Object?>> Function(SendPort sendPort) run,
    void Function(BackupProgress progress)? onProgress,
  ) async {
    final port = ReceivePort();
    final finished = Completer<void>();
    final subscription = port.listen((message) {
      if (message is Map && message['type'] == 'done') {
        if (!finished.isCompleted) finished.complete();
        return;
      }
      final progress = BackupProgress.fromMessage(message);
      if (progress != null) onProgress?.call(progress);
    });
    try {
      final result = await run(port.sendPort);
      await finished.future;
      return result;
    } finally {
      await subscription.cancel();
      port.close();
    }
  }
}

Map<String, Object?> _inspect(String archivePath) {
  try {
    final preview = BackupService.inspectFile(File(archivePath));
    return {
      'books': preview.books,
      'events': preview.events,
      'hasSettings': preview.hasSettings,
      'hasStatistics': preview.hasStatistics,
      'hasBookFiles': preview.hasBookFiles,
      'isReadest': preview.isReadest,
    };
  } on BackupFormatException catch (error) {
    return {'error': error.message, 'format': true};
  } on Object catch (error) {
    return {'error': '$error', 'format': false};
  }
}

Future<Map<String, Object?>> _createBackup(
  String rootPath,
  bool includeBooks,
  String? destinationPath,
  SendPort progressPort,
) async {
  AppDatabase? db;
  try {
    final root = Directory(rootPath);
    db = AppDatabase.open(root);
    final repository = LibraryRepository(db);
    final settings = AppSettingsController();
    await settings.load(repository);
    final summary =
        await BackupService(
          rootDirectory: root,
          repository: repository,
          settings: settings,
        ).createBackupArchive(
          options: BackupOptions(includeBooks: includeBooks),
          destinationPath: destinationPath,
          onProgress: (progress) => progressPort.send(progress.toMessage()),
        );
    return {
      'path': summary.path,
      'books': summary.books,
      'events': summary.events,
      'files': summary.files,
      'includesBooks': summary.includesBooks,
      'bytes': summary.bytes,
    };
  } on BackupFormatException catch (error) {
    return {'error': error.message, 'format': true};
  } on Object catch (error) {
    return {'error': '$error', 'format': false};
  } finally {
    try {
      db?.close();
    } finally {
      progressPort.send({'type': 'done'});
    }
  }
}

Future<Map<String, Object?>> _restore(
  String rootPath,
  String archivePath,
  bool replace,
  SendPort progressPort,
) async {
  AppDatabase? db;
  try {
    final root = Directory(rootPath);
    db = AppDatabase.open(root);
    final service = BackupService(
      rootDirectory: root,
      repository: LibraryRepository(db),
      settings: AppSettingsController(),
    );
    final settings = <String, dynamic>{};
    final result = await service.restoreArchive(
      File(archivePath),
      mode: replace ? RestoreMode.replace : RestoreMode.merge,
      settingsOut: settings,
      onProgress: (progress) => progressPort.send(progress.toMessage()),
    );
    return {
      'added': result.booksAdded,
      'updated': result.booksUpdated,
      'skipped': result.booksSkipped,
      'events': result.eventsImported,
      'settingsRestored': result.settingsRestored,
      'replaced': result.replaced,
      'settings': settings,
      'isolate': Isolate.current.debugName,
    };
  } on BackupFormatException catch (error) {
    return {'error': error.message, 'format': true};
  } on Object catch (error) {
    return {'error': '$error', 'format': false};
  } finally {
    try {
      db?.close();
    } finally {
      progressPort.send({'type': 'done'});
    }
  }
}
