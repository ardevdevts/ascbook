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

  /// Applies an archive using a separate database connection.
  static Future<Map<String, Object?>> restore({
    required String rootPath,
    required String archivePath,
    required bool replace,
  }) => Isolate.run(() => _restore(rootPath, archivePath, replace));
}

Map<String, Object?> _inspect(String archivePath) {
  try {
    final preview = BackupService.inspectBytes(
      File(archivePath).readAsBytesSync(),
    );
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

Future<Map<String, Object?>> _restore(
  String rootPath,
  String archivePath,
  bool replace,
) async {
  final root = Directory(rootPath);
  final db = AppDatabase.open(root);
  try {
    // The isolate owns its connection; the UI isolate's connection stays free
    // and sees the committed rows on its next query.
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
    db.close();
  }
}
