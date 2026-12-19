import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// True on desktop platforms where the reader can choose the storage folder.
bool get isDesktopPlatform =>
    Platform.isWindows || Platform.isLinux || Platform.isMacOS;

/// Resolves and persists the library root folder (FR-DAT-01).
class LibraryLocation {
  static Future<File> _configFile() async {
    final documents = await getApplicationDocumentsDirectory();
    return File(p.join(documents.path, '.ascbook', 'location.json'));
  }

  static Future<String?> readSavedPath() async {
    try {
      final file = await _configFile();
      if (!await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, dynamic>) {
        final path = decoded['path'];
        if (path is String && path.trim().isNotEmpty) return path;
      }
    } on Object {
      // Treat a missing or corrupt pointer as not configured.
    }
    return null;
  }

  static Future<void> savePath(String path) async {
    final file = await _configFile();
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode({'path': path}), flush: true);
  }

  static Future<Directory> defaultRoot() => getApplicationDocumentsDirectory();

  static Future<Directory> resolveRoot() async {
    final fallback = await defaultRoot();
    final saved = await readSavedPath();
    if (saved == null) return fallback;
    final directory = Directory(saved);
    try {
      await directory.create(recursive: true);
      return directory;
    } on Object {
      // The saved folder is unavailable; keep working in the default folder.
      return fallback;
    }
  }

  static Future<bool> hasSavedPath() async => (await readSavedPath()) != null;
}

String formatStorageBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
  final mb = kb / 1024;
  if (mb < 1024) return '${mb.toStringAsFixed(1)} MB';
  final gb = mb / 1024;
  return '${gb.toStringAsFixed(2)} GB';
}
