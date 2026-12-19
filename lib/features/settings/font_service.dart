import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

/// A font file the reader imported into the app.
class ImportedFont {
  const ImportedFont({required this.family, required this.path});

  final String family;

  /// Absolute path to the copied font file.
  final String path;

  Map<String, Object?> toJson() => {'family': family, 'path': path};

  static ImportedFont? fromJson(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    final family = value['family'];
    final path = value['path'];
    if (family is! String || path is! String) return null;
    return ImportedFont(family: family, path: path);
  }
}

/// Reads the font family name from a TrueType/OpenType `name` table.
///
/// Returns `null` when the file is not a valid font.
String? readFontFamilyName(String filePath) {
  try {
    final raf = File(filePath).openSync();
    try {
      final size = raf.lengthSync();
      if (size < 12) return null;
      final header = _read(raf, 0, 12);
      final numTables = _u16(header, 4);
      if (numTables <= 0 || numTables > 4096) return null;
      final tableDir = _read(raf, 12, numTables * 16);
      if (tableDir.length < numTables * 16) return null;
      int? nameOffset;
      int? nameLength;
      for (var i = 0; i < numTables; i++) {
        final base = i * 16;
        final tag = String.fromCharCodes(tableDir.sublist(base, base + 4));
        if (tag == 'name') {
          nameOffset = _u32(tableDir, base + 8);
          nameLength = _u32(tableDir, base + 12);
          break;
        }
      }
      if (nameOffset == null || nameLength == null) return null;
      if (nameOffset + nameLength > size) return null;
      final table = _read(raf, nameOffset, nameLength);
      if (table.length < 6) return null;
      final count = _u16(table, 2);
      final stringOffset = _u16(table, 4);
      String? family;
      var score = -1;
      for (var i = 0; i < count; i++) {
        final rec = 6 + i * 12;
        if (rec + 12 > table.length) break;
        final platformId = _u16(table, rec);
        final nameId = _u16(table, rec + 6);
        if (nameId != 1 && nameId != 16) continue;
        final length = _u16(table, rec + 8);
        final offset = stringOffset + _u16(table, rec + 10);
        if (offset + length > table.length || length == 0) continue;
        final bytes = table.sublist(offset, offset + length);
        String? value;
        if (platformId == 3 || platformId == 0) {
          final units = <int>[];
          for (var j = 0; j + 1 < bytes.length; j += 2) {
            units.add((bytes[j] << 8) | bytes[j + 1]);
          }
          value = String.fromCharCodes(units);
        } else if (platformId == 1) {
          value = String.fromCharCodes(bytes);
        }
        value = value?.replaceAll(RegExp(r'[\u0000-\u001F]'), '').trim();
        if (value == null || value.isEmpty) continue;
        final entryScore = (nameId == 16 ? 4 : 1) + (platformId == 3 ? 2 : 1);
        if (entryScore > score) {
          score = entryScore;
          family = value;
        }
      }
      return family;
    } finally {
      raf.closeSync();
    }
  } on Object {
    return null;
  }
}

Uint8List _read(RandomAccessFile raf, int offset, int length) {
  raf.setPositionSync(offset);
  return raf.readSync(length);
}

int _u16(Uint8List bytes, int offset) =>
    (bytes[offset] << 8) | bytes[offset + 1];

int _u32(Uint8List bytes, int offset) =>
    (bytes[offset] << 24) |
    (bytes[offset + 1] << 16) |
    (bytes[offset + 2] << 8) |
    bytes[offset + 3];

/// Registers a font file with Flutter under [family].
Future<void> registerFontFile(String family, String path) async {
  final bytes = await File(path).readAsBytes();
  final loader = FontLoader(family)
    ..addFont(Future.value(ByteData.sublistView(bytes)));
  await loader.load();
}

List<Directory> _systemFontDirs() {
  final dirs = <Directory>[];
  if (Platform.isWindows) {
    dirs.add(Directory(r'C:\Windows\Fonts'));
    final local = Platform.environment['LOCALAPPDATA'];
    if (local != null) {
      dirs.add(Directory(p.join(local, 'Microsoft', 'Windows', 'Fonts')));
    }
  } else if (Platform.isMacOS) {
    dirs.add(Directory('/System/Library/Fonts'));
    dirs.add(Directory('/Library/Fonts'));
    final home = Platform.environment['HOME'];
    if (home != null) dirs.add(Directory(p.join(home, 'Library', 'Fonts')));
  } else if (Platform.isLinux) {
    dirs.add(Directory('/usr/share/fonts'));
    dirs.add(Directory('/usr/local/share/fonts'));
    final home = Platform.environment['HOME'];
    if (home != null) {
      dirs.add(Directory(p.join(home, '.local', 'share', 'fonts')));
    }
  }
  return dirs;
}

/// Lists font family names installed on this system.
Future<List<String>> loadSystemFontFamilies() async {
  final families = <String>{};
  for (final dir in _systemFontDirs()) {
    if (!await dir.exists()) continue;
    try {
      await for (final entity in dir.list(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is! File) continue;
        final ext = p.extension(entity.path).toLowerCase();
        if (ext != '.ttf' && ext != '.otf') continue;
        final family = readFontFamilyName(entity.path);
        if (family != null) families.add(family);
      }
    } on Object {
      continue;
    }
  }
  final list = families.toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return list;
}

/// Lets the reader pick font files, copies them into the app folder, and
/// registers them with Flutter. Returns the imported fonts.
Future<List<ImportedFont>> pickAndImportFonts() async {
  final files = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['ttf', 'otf'],
  );
  if (files.isEmpty) return const [];
  final documents = await getApplicationDocumentsDirectory();
  final dir = Directory(p.join(documents.path, '.ascbook', 'fonts'));
  await dir.create(recursive: true);
  const uuid = Uuid();
  final imported = <ImportedFont>[];
  for (final file in files) {
    final sourcePath = file.path;
    if (sourcePath == null) continue;
    final extension = p.extension(sourcePath).toLowerCase();
    if (extension != '.ttf' && extension != '.otf') continue;
    final family =
        readFontFamilyName(sourcePath) ??
        p.basenameWithoutExtension(sourcePath);
    final destination = File(p.join(dir.path, '${uuid.v4()}$extension'));
    await File(sourcePath).copy(destination.path);
    try {
      await registerFontFile(family, destination.path);
    } on Object {
      await destination.delete();
      continue;
    }
    imported.add(ImportedFont(family: family, path: destination.path));
  }
  return imported;
}
