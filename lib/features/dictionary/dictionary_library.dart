import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../l10n/strings.dart';
import 'stardict_reader.dart';

class InstalledDictionary {
  const InstalledDictionary({
    required this.id,
    required this.name,
    required this.relativeBasePath,
    required this.wordCount,
    this.language,
    this.sourceCatalogId,
    this.sourceProvider,
    this.sourceVersion,
    this.sourceUrl,
  });

  final String id;
  final String name;
  final String relativeBasePath;
  final int wordCount;
  final String? language;
  final String? sourceCatalogId;
  final String? sourceProvider;
  final String? sourceVersion;
  final String? sourceUrl;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'relativeBasePath': relativeBasePath,
    'wordCount': wordCount,
    'language': language,
    'sourceCatalogId': sourceCatalogId,
    'sourceProvider': sourceProvider,
    'sourceVersion': sourceVersion,
    'sourceUrl': sourceUrl,
  };

  static InstalledDictionary? fromJson(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    final id = value['id'];
    final name = value['name'];
    final relativeBasePath = value['relativeBasePath'];
    final wordCount = value['wordCount'];
    final language = value['language'];
    final sourceCatalogId = value['sourceCatalogId'];
    final sourceProvider = value['sourceProvider'];
    final sourceVersion = value['sourceVersion'];
    final sourceUrl = value['sourceUrl'];
    if (id is! String ||
        !_isDictionaryId(id) ||
        name is! String ||
        name.trim().isEmpty ||
        relativeBasePath is! String ||
        !_isSafeRelativePath(relativeBasePath) ||
        wordCount is! int ||
        wordCount < 0 ||
        (language != null && language is! String) ||
        (sourceCatalogId != null &&
            (sourceCatalogId is! String ||
                !_isSafeCatalogId(sourceCatalogId))) ||
        (sourceProvider != null &&
            (sourceProvider is! String || sourceProvider.length > 64)) ||
        (sourceVersion != null && sourceVersion is! String) ||
        (sourceUrl != null && sourceUrl is! String)) {
      return null;
    }
    return InstalledDictionary(
      id: id,
      name: name,
      relativeBasePath: relativeBasePath,
      wordCount: wordCount,
      language: language as String?,
      sourceCatalogId: sourceCatalogId as String?,
      sourceProvider: sourceProvider as String?,
      sourceVersion: sourceVersion as String?,
      sourceUrl: sourceUrl as String?,
    );
  }
}

class DictionaryDefinition {
  const DictionaryDefinition({required this.type, required this.text});

  final String type;
  final String text;
}

class DictionaryEntry {
  const DictionaryEntry({required this.headword, required this.definitions});

  final String headword;
  final List<DictionaryDefinition> definitions;
}

class DictionaryImportException implements Exception {
  const DictionaryImportException(this.message);

  final String message;

  @override
  String toString() => message;
}

class DictionaryLibrary {
  DictionaryLibrary({required this.rootDirectory});

  static const _catalogVersion = 1;
  static const _maxExpandedBytes = 1 << 30;
  static const _maxPackageEntries = 10000;
  static const _maxCachedReaders = 2;
  static const _uuid = Uuid();

  final Directory rootDirectory;
  final List<InstalledDictionary> _dictionaries = [];
  final Map<String, Future<LazyStarDictReader>> _readers = {};
  String? _activeDictionaryId;
  bool _loaded = false;

  Directory get _storageDirectory =>
      Directory(p.join(rootDirectory.path, '.ascbook', 'dictionaries'));

  File get _catalogFile => File(p.join(_storageDirectory.path, 'catalog.json'));

  List<InstalledDictionary> get dictionaries =>
      List.unmodifiable(_dictionaries);

  InstalledDictionary? get activeDictionary {
    for (final dictionary in _dictionaries) {
      if (dictionary.id == _activeDictionaryId) return dictionary;
    }
    return null;
  }

  Future<void> load() async {
    if (_loaded) return;
    final catalog = _catalogFile;
    if (!await catalog.exists()) {
      _loaded = true;
      return;
    }
    try {
      final decoded = jsonDecode(await catalog.readAsString());
      if (decoded is! Map<String, dynamic> ||
          decoded['version'] != _catalogVersion ||
          decoded['dictionaries'] is! List) {
        throw const FormatException();
      }
      final dictionaries = <InstalledDictionary>[];
      for (final entry in decoded['dictionaries'] as List) {
        final dictionary = InstalledDictionary.fromJson(entry);
        if (dictionary == null) throw const FormatException();
        dictionaries.add(dictionary);
      }
      final ids = dictionaries.map((dictionary) => dictionary.id).toSet();
      if (ids.length != dictionaries.length) throw const FormatException();
      final active = decoded['activeDictionaryId'];
      if (active != null && (active is! String || !ids.contains(active))) {
        throw const FormatException();
      }
      _dictionaries.addAll(dictionaries);
      _activeDictionaryId = active as String? ?? dictionaries.firstOrNull?.id;
      _loaded = true;
    } on Object {
      throw DictionaryImportException(AppStrings.dictionaryCatalogInvalid);
    }
  }

  Future<void> prewarm() async {
    try {
      await load();
      final dictionary = activeDictionary;
      if (dictionary == null) return;
      final reader = await _readerFor(dictionary);
      await reader.prewarm();
    } on Object {
      // Warming is best-effort; lookups surface preparation errors.
    }
  }

  Future<InstalledDictionary> importPackage(
    File package, {
    String? sourceCatalogId,
    String? sourceProvider,
    String? sourceVersion,
    String? sourceUrl,
  }) async {
    await load();
    final packagePath = package.path.toLowerCase();
    final isZip = p.extension(packagePath) == '.zip';
    final isTarXz = packagePath.endsWith('.tar.xz');
    if ((!isZip && !isTarXz) || !await package.exists()) {
      throw const DictionaryImportException(
        AppStrings.dictionaryPackageInvalid,
      );
    }
    if (await package.length() > _maxExpandedBytes) {
      throw const DictionaryImportException(
        AppStrings.dictionaryPackageTooLarge,
      );
    }

    if ((sourceCatalogId != null && !_isSafeCatalogId(sourceCatalogId)) ||
        (sourceProvider != null &&
            (sourceProvider.isEmpty || sourceProvider.length > 64)) ||
        (sourceVersion != null &&
            (sourceVersion.isEmpty || sourceVersion.length > 32)) ||
        (sourceUrl != null &&
            !const {
              'http',
              'https',
            }.contains(Uri.tryParse(sourceUrl)?.scheme))) {
      throw const DictionaryImportException(
        AppStrings.dictionaryPackageInvalid,
      );
    }

    final id = _uuid.v4();
    final stage = Directory(p.join(_storageDirectory.path, '.import-$id'));
    final destination = Directory(p.join(_storageDirectory.path, id));
    await stage.create(recursive: true);
    try {
      final relativeBasePath = await Isolate.run<String>(() async {
        if (isZip) return _extractStarDictPackage(package.path, stage.path);
        return _extractStarDictTarXzPackage(package.path, stage.path);
      });
      final reader = LazyStarDictReader(
        _resolveBasePath(stage, relativeBasePath),
      );
      late final InstalledDictionary dictionary;
      try {
        await reader.initMetadata();
        final language = reader.ifo['lang']?.trim();
        dictionary = InstalledDictionary(
          id: id,
          name: reader.bookName.trim(),
          relativeBasePath: relativeBasePath,
          wordCount: reader.wordCount,
          language: language == null || language.isEmpty ? null : language,
          sourceCatalogId: sourceCatalogId,
          sourceProvider: sourceProvider,
          sourceVersion: sourceVersion,
          sourceUrl: sourceUrl,
        );
        await reader.prewarm();
      } finally {
        await reader.close();
      }
      await stage.rename(destination.path);
      _dictionaries.add(dictionary);
      _activeDictionaryId ??= dictionary.id;
      await _saveCatalog();
      return dictionary;
    } on DictionaryImportException {
      _dictionaries.removeWhere((dictionary) => dictionary.id == id);
      if (_activeDictionaryId == id) {
        _activeDictionaryId = _dictionaries.firstOrNull?.id;
      }
      await _deleteDirectory(stage);
      await _deleteDirectory(destination);
      rethrow;
    } on Object {
      _dictionaries.removeWhere((dictionary) => dictionary.id == id);
      if (_activeDictionaryId == id) {
        _activeDictionaryId = _dictionaries.firstOrNull?.id;
      }
      await _deleteDirectory(stage);
      await _deleteDirectory(destination);
      throw const DictionaryImportException(
        AppStrings.dictionaryPackageInvalid,
      );
    }
  }

  Future<void> selectDictionary(String id) async {
    await load();
    if (!_dictionaries.any((dictionary) => dictionary.id == id)) return;
    if (_activeDictionaryId == id) return;
    _activeDictionaryId = id;
    await _saveCatalog();
  }

  Future<void> removeDictionary(String id) async {
    await load();
    final index = _dictionaries.indexWhere((dictionary) => dictionary.id == id);
    if (index < 0) return;
    final reader = _readers.remove(id);
    if (reader != null) await (await reader).close();
    _dictionaries.removeAt(index);
    if (_activeDictionaryId == id) {
      _activeDictionaryId = _dictionaries.firstOrNull?.id;
    }
    await _saveCatalog();
    await _deleteDirectory(Directory(p.join(_storageDirectory.path, id)));
  }

  Future<List<DictionaryEntry>> lookup(
    String query, {
    String? dictionaryId,
  }) async {
    await load();
    final term = query.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (term.isEmpty) return const [];
    final id = dictionaryId ?? _activeDictionaryId;
    InstalledDictionary? dictionary;
    for (final candidate in _dictionaries) {
      if (candidate.id == id) dictionary = candidate;
    }
    if (dictionary == null) return const [];
    final reader = await _readerFor(dictionary);
    final entries = await reader.lookup(term);
    return [
      for (final entry in entries)
        DictionaryEntry(
          headword: entry.headword,
          definitions: [
            for (final field in entry.fields)
              if (field.text != null && field.text!.trim().isNotEmpty)
                DictionaryDefinition(
                  type: field.type,
                  text: field.text!.trim(),
                ),
          ],
        ),
    ];
  }

  Future<LazyStarDictReader> _readerFor(InstalledDictionary dictionary) {
    final cached = _readers.remove(dictionary.id);
    if (cached != null) {
      _readers[dictionary.id] = cached;
      return cached;
    }
    late final Future<LazyStarDictReader> future;
    future = () async {
      try {
        return await _openReader(dictionary);
      } on Object {
        if (identical(_readers[dictionary.id], future)) {
          _readers.remove(dictionary.id);
        }
        rethrow;
      }
    }();
    _readers[dictionary.id] = future;
    while (_readers.length > _maxCachedReaders) {
      final evicted = _readers.remove(_readers.keys.first)!;
      unawaited(evicted.then((reader) => reader.close(), onError: (_) {}));
    }
    return future;
  }

  Future<LazyStarDictReader> _openReader(InstalledDictionary dictionary) async {
    final reader = LazyStarDictReader(
      _resolveBasePath(
        Directory(p.join(_storageDirectory.path, dictionary.id)),
        dictionary.relativeBasePath,
      ),
    );
    try {
      await reader.init();
      return reader;
    } on Object {
      await reader.close();
      rethrow;
    }
  }

  Future<InstalledDictionary?> pickAndImport() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['zip'],
    );
    final path = picked.isEmpty ? null : picked.first.path;
    if (path == null) return null;
    return importPackage(File(path));
  }

  Future<void> _saveCatalog() async {
    await _storageDirectory.create(recursive: true);
    final temporary = File('${_catalogFile.path}.tmp');
    await temporary.writeAsString(
      jsonEncode({
        'version': _catalogVersion,
        'activeDictionaryId': _activeDictionaryId,
        'dictionaries': [
          for (final dictionary in _dictionaries) dictionary.toJson(),
        ],
      }),
      flush: true,
    );
    if (await _catalogFile.exists()) await _catalogFile.delete();
    await temporary.rename(_catalogFile.path);
  }

  Future<void> close() async {
    final readers = _readers.values.toList();
    _readers.clear();
    await Future.wait([
      for (final reader in readers) reader.then((value) => value.close()),
    ]);
  }

  Future<void> _deleteDirectory(Directory directory) async {
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  }
}

String _resolveBasePath(Directory directory, String relativeBasePath) =>
    p.joinAll([directory.path, ...relativeBasePath.split('/')]);

Future<String> _extractStarDictTarXzPackage(
  String archivePath,
  String destinationPath,
) async {
  final tarPath = p.join(destinationPath, '.dictionary.tar');
  final input = InputFileStream(archivePath);
  final output = OutputFileStream(tarPath);
  try {
    final decoded = XZDecoder().decodeStream(
      input,
      output,
      verify: true,
      maxOutputSize: DictionaryLibrary._maxExpandedBytes,
    );
    if (!decoded) {
      throw const DictionaryImportException(
        AppStrings.dictionaryPackageInvalid,
      );
    }
  } finally {
    input.closeSync();
    output.closeSync();
  }

  try {
    final names = <String>[];
    final foldedNames = <String>{};
    var entryCount = 0;
    var expandedBytes = 0;
    final archive = File(tarPath);
    await for (final entry in archive.openRead().transform(
      const TarDecoderTransformer(),
    )) {
      entryCount++;
      if (entryCount > DictionaryLibrary._maxPackageEntries) {
        throw const DictionaryImportException(
          AppStrings.dictionaryPackageInvalid,
        );
      }
      if (!entry.isFile && !entry.isDirectory) {
        throw const DictionaryImportException(
          AppStrings.dictionaryPackageInvalid,
        );
      }
      final name = _safeTarEntryName(
        entry.name,
        isDirectory: entry.isDirectory,
      );
      if (name == null) continue;
      if (entry.isDirectory) continue;
      expandedBytes += entry.size;
      if (entry.size < 0 ||
          expandedBytes > DictionaryLibrary._maxExpandedBytes) {
        throw const DictionaryImportException(
          AppStrings.dictionaryPackageTooLarge,
        );
      }
      if (name == '.dictionary.tar' || !foldedNames.add(name.toLowerCase())) {
        throw const DictionaryImportException(
          AppStrings.dictionaryPackageInvalid,
        );
      }
      final destination = File(
        p.joinAll([destinationPath, ...name.split('/')]),
      );
      await destination.parent.create(recursive: true);
      await entry.writeToFile(destination.path);
      if (await destination.length() != entry.size) {
        throw const DictionaryImportException(
          AppStrings.dictionaryPackageInvalid,
        );
      }
      names.add(name);
    }
    return _findStarDictBase(names);
  } finally {
    final tarFile = File(tarPath);
    if (await tarFile.exists()) await tarFile.delete();
  }
}

String? _safeTarEntryName(String name, {required bool isDirectory}) {
  var normalized = name.replaceAll('\\', '/');
  while (normalized.startsWith('./')) {
    normalized = normalized.substring(2);
  }
  if (isDirectory && normalized.endsWith('/')) {
    normalized = normalized.substring(0, normalized.length - 1);
  }
  if (normalized.isEmpty && isDirectory) return null;
  if (normalized.isEmpty ||
      normalized.length > 1024 ||
      normalized.contains(':') ||
      normalized.contains('\u0000') ||
      normalized.startsWith('/')) {
    throw const DictionaryImportException(AppStrings.dictionaryPackageInvalid);
  }
  final parts = normalized.split('/');
  if (parts.any((part) => part.isEmpty || part == '.' || part == '..')) {
    throw const DictionaryImportException(AppStrings.dictionaryPackageInvalid);
  }
  return p.posix.joinAll(parts);
}

String _findStarDictBase(List<String> names) {
  final files = <String, String>{
    for (final name in names) name.toLowerCase(): name,
  };
  String? companion(String base, List<String> suffixes) {
    for (final suffix in suffixes) {
      final name = files['$base$suffix'.toLowerCase()];
      if (name != null) return name;
    }
    return null;
  }

  final candidates = <String>[];
  for (final infoName in names.where(
    (name) => name.toLowerCase().endsWith('.ifo'),
  )) {
    final base = infoName.substring(0, infoName.length - 4);
    final indexName = companion(base, ['.idx', '.idx.gz', '.idx.dz']);
    final dataName = companion(base, ['.dict', '.dict.dz']);
    if (indexName != null && dataName != null) candidates.add(base);
  }
  if (candidates.length != 1) {
    throw const DictionaryImportException(
      AppStrings.dictionaryPackageIncomplete,
    );
  }
  return candidates.single;
}

bool _isDictionaryId(String value) =>
    RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(value);

bool _isSafeCatalogId(String value) =>
    RegExp(r'^(?:[a-z][a-z0-9-]*:)?[a-z]{2,3}-[a-z]{2,3}$').hasMatch(value);

bool _isSafeRelativePath(String value) {
  if (value.isEmpty ||
      value.contains('\\') ||
      value.contains(':') ||
      value.contains('\u0000') ||
      p.posix.isAbsolute(value)) {
    return false;
  }
  final parts = value.split('/');
  return parts.every((part) => part.isNotEmpty && part != '.' && part != '..');
}

String _extractStarDictPackage(String archivePath, String destinationPath) {
  final input = InputFileStream(archivePath);
  try {
    final archive = ZipDecoder().decodeStream(input, verify: true);
    return _extractStarDictArchive(archive, destinationPath);
  } finally {
    input.closeSync();
  }
}

String _extractStarDictArchive(Archive archive, String destinationPath) {
  if (archive.length > DictionaryLibrary._maxPackageEntries) {
    throw const DictionaryImportException(AppStrings.dictionaryPackageInvalid);
  }
  final files = <String, ArchiveFile>{};
  final foldedNames = <String>{};
  var expandedBytes = 0;
  for (final entry in archive) {
    if (!entry.isFile) continue;
    expandedBytes += entry.size;
    if (entry.size < 0 || expandedBytes > DictionaryLibrary._maxExpandedBytes) {
      throw const DictionaryImportException(
        AppStrings.dictionaryPackageTooLarge,
      );
    }
    final name = entry.name.replaceAll('\\', '/');
    if (name.isEmpty ||
        name.length > 1024 ||
        name.contains(':') ||
        name.contains('\u0000') ||
        name.startsWith('/')) {
      throw const DictionaryImportException(
        AppStrings.dictionaryPackageInvalid,
      );
    }
    final parts = name.split('/');
    if (parts.any((part) => part.isEmpty || part == '.' || part == '..')) {
      throw const DictionaryImportException(
        AppStrings.dictionaryPackageInvalid,
      );
    }
    final normalized = p.posix.joinAll(parts);
    if (!foldedNames.add(normalized.toLowerCase())) {
      throw const DictionaryImportException(
        AppStrings.dictionaryPackageInvalid,
      );
    }
    files[normalized] = entry;
  }

  String? companion(String base, List<String> suffixes) {
    for (final suffix in suffixes) {
      for (final name in files.keys) {
        if (name.toLowerCase() == '$base$suffix'.toLowerCase()) return name;
      }
    }
    return null;
  }

  final candidates = <({String base, Map<String, String> files})>[];
  for (final infoName in files.keys.where(
    (name) => name.toLowerCase().endsWith('.ifo'),
  )) {
    final base = infoName.substring(0, infoName.length - 4);
    final indexName = companion(base, ['.idx', '.idx.gz', '.idx.dz']);
    final dataName = companion(base, ['.dict', '.dict.dz']);
    if (indexName == null || dataName == null) continue;
    final selected = <String, String>{
      infoName: '.ifo',
      indexName: p.extension(indexName).toLowerCase() == '.idx'
          ? '.idx'
          : indexName.toLowerCase().endsWith('.idx.gz')
          ? '.idx.gz'
          : '.idx.dz',
      dataName: dataName.toLowerCase().endsWith('.dict.dz')
          ? '.dict.dz'
          : '.dict',
    };
    final synonymName = companion(base, ['.syn', '.syn.gz', '.syn.dz']);
    if (synonymName != null) {
      selected[synonymName] = synonymName.toLowerCase().endsWith('.syn.gz')
          ? '.syn.gz'
          : synonymName.toLowerCase().endsWith('.syn.dz')
          ? '.syn.dz'
          : '.syn';
    }
    candidates.add((base: base, files: selected));
  }

  if (candidates.length != 1) {
    throw const DictionaryImportException(
      AppStrings.dictionaryPackageIncomplete,
    );
  }
  final candidate = candidates.single;
  final baseParts = candidate.base.split('/');
  for (final entry in candidate.files.entries) {
    final destination = File(
      p.joinAll([
        destinationPath,
        ...baseParts.sublist(0, baseParts.length - 1),
        '${baseParts.last}${entry.value}',
      ]),
    );
    destination.parent.createSync(recursive: true);
    final output = OutputFileStream(destination.path);
    try {
      files[entry.key]!.writeContent(output);
    } finally {
      output.closeSync();
    }
    if (destination.lengthSync() != files[entry.key]!.size) {
      throw const DictionaryImportException(
        AppStrings.dictionaryPackageInvalid,
      );
    }
  }
  for (final entry in files.entries.where(
    (entry) => _isLicenseOrAttributionFile(entry.key),
  )) {
    final destination = File(
      p.joinAll([destinationPath, ...entry.key.split('/')]),
    );
    destination.parent.createSync(recursive: true);
    final output = OutputFileStream(destination.path);
    try {
      entry.value.writeContent(output);
    } finally {
      output.closeSync();
    }
  }
  return candidate.base;
}

bool _isLicenseOrAttributionFile(String path) {
  final name = p.posix.basename(path).toLowerCase();
  return name == 'license' ||
      name.startsWith('license.') ||
      name == 'attribution' ||
      name.startsWith('attribution.');
}
