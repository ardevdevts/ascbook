import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:unorm_dart/unorm_dart.dart' as unorm;

class LazyStarDictField {
  const LazyStarDictField({required this.type, this.text});

  final String type;
  final String? text;
}

class LazyStarDictEntry {
  const LazyStarDictEntry({required this.headword, required this.fields});

  final String headword;
  final List<LazyStarDictField> fields;
}

class LazyStarDictReader {
  LazyStarDictReader(this.path);

  final String path;
  final Map<String, String> _ifo = {};
  bool _metadataLoaded = false;

  _IndexFile? _idx;
  Future<_IndexFile>? _idxFuture;
  _IndexFile? _syn;
  Future<_IndexFile?>? _synFuture;
  bool _synChecked = false;
  _DictSource? _dictSource;
  Future<_DictSource>? _dictFuture;

  Future<void> _ioLock = Future.value();
  int _dictBytesRead = 0;
  bool _indexCacheHit = false;
  bool _synonymCacheHit = false;

  Map<String, String> get ifo => Map.unmodifiable(_ifo);
  String get bookName => _ifo['bookname'] ?? '';
  String get version => _ifo['version'] ?? '';
  String? get sameTypeSequence => _ifo['sametypesequence'];
  int get wordCount =>
      int.tryParse(_ifo['wordcount'] ?? '') ?? _idx?.recordCount ?? 0;

  int get debugDictBytesRead => _dictBytesRead;
  int get debugIndexRecordCount => _idx?.recordCount ?? 0;
  int get debugSparseStartCount => _idx?.sparseStarts.length ?? 0;
  bool get debugIndexCacheHit => _indexCacheHit;
  bool get debugSynonymCacheHit => _synonymCacheHit;

  int get _idxOffsetWidth => _ifo['idxoffsetbits'] == '64' ? 8 : 4;

  Future<void> initMetadata() async {
    if (_metadataLoaded) return;
    final file = File('$path.ifo');
    if (!await file.exists()) {
      throw StateError('StarDict .ifo file not found: ${file.path}');
    }
    final lines = await file.readAsLines();
    for (final line in lines.skip(1)) {
      final eq = line.indexOf('=');
      if (eq > 0) {
        _ifo[line.substring(0, eq).trim()] = line.substring(eq + 1).trim();
      }
    }
    if (bookName.isEmpty) {
      throw const FormatException('StarDict .ifo has no bookname');
    }
    _metadataLoaded = true;
  }

  Future<void> init() async {
    await initMetadata();
  }

  Future<void> prewarm() async {
    await initMetadata();
    await _ensureIndex();
    await _ensureSynIndex();
    await _ensureDictSource();
  }

  Future<List<LazyStarDictEntry>> lookup(String word) async {
    await initMetadata();
    if (word.isEmpty) return const [];
    final idx = await _ensureIndex();
    final records = await _lookupRecords(idx, word);
    if (records.isEmpty) return const [];
    final dict = await _ensureDictSource();
    final entries = <LazyStarDictEntry>[];
    for (final record in records) {
      final raw = await _withLock(() => dict.read(record.offset, record.size));
      _dictBytesRead += raw.length;
      entries.add(
        LazyStarDictEntry(
          headword: utf8.decode(record.wordBytes, allowMalformed: true),
          fields: _decodeEntry(raw),
        ),
      );
    }
    return entries;
  }

  Future<List<_IndexRecord>> _lookupRecords(_IndexFile idx, String word) async {
    final candidates = _candidateSpellings(word);
    final normalized = _nfc(word);
    final normalizedDiffers = normalized != word;
    for (final candidate in candidates) {
      final records = await idx.findRecords(utf8.encode(candidate));
      if (records.isNotEmpty) return records;
    }
    for (final candidate in candidates) {
      final synTarget = await _findSynonym(idx, utf8.encode(candidate));
      if (synTarget != null) {
        final targetRecord = await idx.recordAtSortedIndex(synTarget);
        if (normalizedDiffers) {
          final range = await idx.findRecords(targetRecord.wordBytes);
          if (range.isNotEmpty) return range;
        }
        return [targetRecord];
      }
    }
    return const [];
  }

  Future<int?> _findSynonym(_IndexFile idx, List<int> queryBytes) async {
    final syn = await _ensureSynIndex();
    if (syn == null) return null;
    final records = await syn.findRecords(queryBytes);
    if (records.isEmpty) return null;
    final target = records.first.offset;
    if (target < 0 || target >= idx.recordCount) return null;
    if (idx.sorted) return target;
    final map = idx.fileToSorted;
    if (map == null || target >= map.length) return null;
    return map[target];
  }

  List<String> _candidateSpellings(String word) {
    final result = <String>[];
    void add(String value) {
      if (value.isNotEmpty && !result.contains(value)) result.add(value);
    }

    add(word);
    final nfc = _nfc(word);
    add(nfc);
    final nfd = _nfd(word);
    add(nfd);
    add(word.toLowerCase());
    add(nfc.toLowerCase());
    add(nfd.toLowerCase());
    return result;
  }

  Future<_IndexFile> _ensureIndex() {
    final existing = _idx;
    if (existing != null) return Future.value(existing);
    final existingFuture = _idxFuture;
    if (existingFuture != null) return existingFuture;
    final future = _loadIndex().then((value) {
      _idx = value;
      return value;
    });
    _idxFuture = future;
    unawaited(
      future.then<void>(
        (_) {},
        onError: (Object _) {
          if (identical(_idxFuture, future)) _idxFuture = null;
        },
      ),
    );
    return future;
  }

  Future<_IndexFile> _loadIndex() async {
    final basePath = '$path.idx';
    final offsetWidth = _idxOffsetWidth;
    final cached = await _readPreparedIndexCache(
      basePath,
      needFileToSorted: true,
    );
    _indexCacheHit = cached != null;
    final prepared =
        cached ??
        await Isolate.run(
          () => _prepareIndex(basePath, offsetWidth, false, true),
        );
    if (prepared == null) {
      throw StateError(
        'StarDict index (.idx/.idx.gz/.idx.dz) not found for $path',
      );
    }
    final file = await File(prepared.filePath).open();
    return _IndexFile(
      file: file,
      length: prepared.length,
      offsetWidth: offsetWidth,
      isSynonym: false,
      recordCount: prepared.recordCount,
      sparseStarts: prepared.sparseStarts,
      sorted: prepared.sorted,
      sortedStarts: prepared.sortedStarts,
      fileToSorted: prepared.fileToSorted,
    );
  }

  Future<_IndexFile?> _ensureSynIndex() {
    if (_synChecked) return Future.value(_syn);
    final existingFuture = _synFuture;
    if (existingFuture != null) return existingFuture;
    final future = _loadSynIndex().then((value) {
      _syn = value;
      _synChecked = true;
      return value;
    });
    _synFuture = future;
    unawaited(
      future.then<void>(
        (_) {},
        onError: (Object _) {
          if (identical(_synFuture, future)) _synFuture = null;
        },
      ),
    );
    return future;
  }

  Future<_IndexFile?> _loadSynIndex() async {
    final basePath = '$path.syn';
    final cached = await _readPreparedIndexCache(
      basePath,
      needFileToSorted: false,
    );
    _synonymCacheHit = cached != null;
    final prepared =
        cached ??
        await Isolate.run(() => _prepareIndex(basePath, 4, true, false));
    if (prepared == null) return null;
    final file = await File(prepared.filePath).open();
    return _IndexFile(
      file: file,
      length: prepared.length,
      offsetWidth: 4,
      isSynonym: true,
      recordCount: prepared.recordCount,
      sparseStarts: prepared.sparseStarts,
      sorted: prepared.sorted,
      sortedStarts: prepared.sortedStarts,
      fileToSorted: prepared.fileToSorted,
    );
  }

  Future<_DictSource> _ensureDictSource() {
    final existing = _dictSource;
    if (existing != null) return Future.value(existing);
    final existingFuture = _dictFuture;
    if (existingFuture != null) return existingFuture;
    final future = _loadDictSource().then((value) {
      _dictSource = value;
      return value;
    });
    _dictFuture = future;
    unawaited(
      future.then<void>(
        (_) {},
        onError: (Object _) {
          if (identical(_dictFuture, future)) _dictFuture = null;
        },
      ),
    );
    return future;
  }

  Future<_DictSource> _loadDictSource() async {
    final plain = File('$path.dict');
    if (await plain.exists()) {
      return _PlainDictSource(await plain.open());
    }
    final dz = File('$path.dict.dz');
    if (await dz.exists()) {
      final file = await dz.open();
      try {
        final zip = await _DictZipReader.open(file);
        return _DictZipDictSource(zip);
      } on FormatException {
        await file.close();
      } on Object {
        await file.close();
        rethrow;
      }
      final cachedPath = await Isolate.run(
        () => _preparePlainDictData(dz.path, '$path.ascbook-cache'),
      );
      return _PlainDictSource(await File(cachedPath).open());
    }
    throw StateError(
      'StarDict dictionary data (.dict/.dict.dz) not found for $path',
    );
  }

  List<LazyStarDictField> _decodeEntry(Uint8List raw) {
    final fields = <LazyStarDictField>[];
    final sequence = sameTypeSequence;
    var pos = 0;

    LazyStarDictField readField(String type) {
      if (_isBinaryType(type)) {
        if (pos + 4 > raw.length) {
          pos = raw.length;
          return LazyStarDictField(type: type);
        }
        final length = ByteData.sublistView(raw).getUint32(pos, Endian.big);
        pos += 4;
        final end = pos + length;
        pos = end > raw.length ? raw.length : end;
        return LazyStarDictField(type: type);
      }
      final end = raw.indexOf(0, pos);
      final stop = end < 0 ? raw.length : end;
      final text = utf8.decode(
        Uint8List.sublistView(raw, pos, stop),
        allowMalformed: true,
      );
      pos = end < 0 ? raw.length : end + 1;
      return LazyStarDictField(type: type, text: text);
    }

    if (sequence != null && sequence.isNotEmpty) {
      for (var i = 0; i < sequence.length && pos < raw.length; i++) {
        fields.add(readField(sequence[i]));
      }
    } else {
      while (pos < raw.length) {
        final type = String.fromCharCode(raw[pos]);
        pos++;
        fields.add(readField(type));
      }
    }
    return fields;
  }

  Future<T> _withLock<T>(Future<T> Function() action) async {
    final previous = _ioLock;
    final gate = Completer<void>();
    _ioLock = gate.future;
    await previous;
    try {
      return await action();
    } finally {
      gate.complete();
    }
  }

  Future<void> close() async {
    await _withLock(() async {
      final idxFuture = _idxFuture;
      if (idxFuture != null) {
        try {
          await idxFuture;
        } on Object {
          // The failed load has nothing to close.
        }
      }
      final synFuture = _synFuture;
      if (synFuture != null) {
        try {
          await synFuture;
        } on Object {
          // The failed load has nothing to close.
        }
      }
      final dictFuture = _dictFuture;
      if (dictFuture != null) {
        try {
          await dictFuture;
        } on Object {
          // The failed load has nothing to close.
        }
      }
      await _idx?.close();
      _idx = null;
      _idxFuture = null;
      await _syn?.close();
      _syn = null;
      _synFuture = null;
      _synChecked = false;
      await _dictSource?.close();
      _dictSource = null;
      _dictFuture = null;
    });
    _ifo.clear();
    _metadataLoaded = false;
    _dictBytesRead = 0;
  }
}

bool _isBinaryType(String type) =>
    type.isNotEmpty && type == type.toUpperCase() && type != type.toLowerCase();

String _nfc(String raw) {
  if (raw.isEmpty) return raw;
  for (var i = 0; i < raw.length; i++) {
    if (raw.codeUnitAt(i) > 0x7F) {
      try {
        return unorm.nfc(raw);
      } on Object {
        return raw;
      }
    }
  }
  return raw;
}

String _nfd(String raw) {
  if (raw.isEmpty) return raw;
  for (var i = 0; i < raw.length; i++) {
    if (raw.codeUnitAt(i) > 0x7F) {
      try {
        return unorm.nfd(raw);
      } on Object {
        return raw;
      }
    }
  }
  return raw;
}

int _compareWord(List<int> a, List<int> b) {
  final n = a.length < b.length ? a.length : b.length;
  for (var i = 0; i < n; i++) {
    final diff = a[i] - b[i];
    if (diff != 0) return diff;
  }
  return a.length - b.length;
}

class _IndexRecord {
  const _IndexRecord({
    required this.start,
    required this.wordBytes,
    required this.offset,
    required this.size,
  });

  final int start;
  final Uint8List wordBytes;
  final int offset;
  final int size;
}

class _IndexFile {
  _IndexFile({
    required this.file,
    required this.length,
    required this.offsetWidth,
    required this.isSynonym,
    required this.recordCount,
    required this.sparseStarts,
    required this.sorted,
    this.sortedStarts,
    this.fileToSorted,
  });

  static const int sparseStride = 64;

  final RandomAccessFile file;
  final int length;
  final int offsetWidth;
  final bool isSynonym;
  final int recordCount;
  final Uint32List sparseStarts;
  final bool sorted;
  final Uint32List? sortedStarts;
  final Uint32List? fileToSorted;

  Future<void> _lock = Future.value();

  int get suffixLength => isSynonym ? 4 : offsetWidth + 4;

  Future<T> _withLock<T>(Future<T> Function() action) async {
    final previous = _lock;
    final gate = Completer<void>();
    _lock = gate.future;
    await previous;
    try {
      return await action();
    } finally {
      gate.complete();
    }
  }

  Future<Uint8List> _readAt(int offset, int count) {
    if (count <= 0 || offset >= length) return Future.value(Uint8List(0));
    final safeCount = math.min(count, length - offset);
    return _withLock(() async {
      await file.setPosition(offset);
      final out = Uint8List(safeCount);
      var filled = 0;
      while (filled < safeCount) {
        final chunk = await file.read(safeCount - filled);
        if (chunk.isEmpty) break;
        out.setRange(filled, filled + chunk.length, chunk);
        filled += chunk.length;
      }
      return filled == safeCount ? out : Uint8List.sublistView(out, 0, filled);
    });
  }

  Future<Uint8List> _readWordAt(int start) async {
    final builder = BytesBuilder(copy: false);
    var pos = start;
    while (pos < length) {
      final chunk = await _readAt(pos, math.min(256, length - pos));
      if (chunk.isEmpty) break;
      final nul = chunk.indexOf(0);
      if (nul >= 0) {
        builder.add(Uint8List.sublistView(chunk, 0, nul));
        return builder.takeBytes();
      }
      builder.add(chunk);
      pos += chunk.length;
    }
    return builder.takeBytes();
  }

  Future<_IndexRecord> _readRecordAt(int start) async {
    final initial = math.min(256, length - start);
    final bytes = await _readAt(start, initial);
    final nul = bytes.indexOf(0);
    if (nul >= 0) {
      final suffixStart = nul + 1;
      final suffixEnd = suffixStart + suffixLength;
      final suffix = suffixEnd <= bytes.length
          ? Uint8List.sublistView(bytes, suffixStart, suffixEnd)
          : await _readAt(start + suffixStart, suffixLength);
      return _parseRecord(start, Uint8List.sublistView(bytes, 0, nul), suffix);
    }
    final builder = BytesBuilder(copy: false)..add(bytes);
    var pos = start + bytes.length;
    while (pos < length) {
      final chunk = await _readAt(pos, math.min(256, length - pos));
      if (chunk.isEmpty) break;
      final index = chunk.indexOf(0);
      if (index >= 0) {
        builder.add(Uint8List.sublistView(chunk, 0, index));
        final word = builder.takeBytes();
        final suffix = await _readAt(start + word.length + 1, suffixLength);
        return _parseRecord(start, word, suffix);
      }
      builder.add(chunk);
      pos += chunk.length;
    }
    throw const FormatException('Truncated StarDict index record');
  }

  _IndexRecord _parseRecord(int start, Uint8List wordBytes, Uint8List suffix) {
    final data = ByteData.sublistView(suffix);
    if (isSynonym) {
      final target = data.getUint32(0, Endian.big);
      return _IndexRecord(
        start: start,
        wordBytes: Uint8List.fromList(wordBytes),
        offset: target,
        size: 0,
      );
    }
    final int offset;
    final int size;
    if (offsetWidth == 8) {
      offset = data.getUint64(0, Endian.big);
      size = data.getUint32(8, Endian.big);
    } else {
      offset = data.getUint32(0, Endian.big);
      size = data.getUint32(4, Endian.big);
    }
    return _IndexRecord(
      start: start,
      wordBytes: Uint8List.fromList(wordBytes),
      offset: offset,
      size: size,
    );
  }

  Future<List<_IndexRecord>> findRecords(List<int> queryBytes) async {
    if (!sorted) {
      final starts = sortedStarts!;
      var lo = 0;
      var hi = starts.length;
      while (lo < hi) {
        final mid = (lo + hi) >> 1;
        final word = await _readWordAt(starts[mid]);
        if (_compareWord(word, queryBytes) < 0) {
          lo = mid + 1;
        } else {
          hi = mid;
        }
      }
      final results = <_IndexRecord>[];
      for (var i = lo; i < starts.length; i++) {
        final record = await _readRecordAt(starts[i]);
        if (_compareWord(record.wordBytes, queryBytes) != 0) break;
        results.add(record);
      }
      return results;
    }
    final firstStart = await _findFirstStartSorted(queryBytes);
    if (firstStart == null) return const [];
    final first = await _readRecordAt(firstStart);
    if (_compareWord(first.wordBytes, queryBytes) != 0) return const [];
    final results = <_IndexRecord>[first];
    var nextStart = first.start + first.wordBytes.length + 1 + suffixLength;
    while (nextStart < length) {
      final next = await _readRecordAt(nextStart);
      if (_compareWord(next.wordBytes, queryBytes) != 0) break;
      results.add(next);
      nextStart = next.start + next.wordBytes.length + 1 + suffixLength;
    }
    return results;
  }

  Future<int?> _findFirstStartSorted(List<int> queryBytes) async {
    final sparse = sparseStarts;
    if (sparse.isEmpty) return null;
    var lo = 0;
    var hi = sparse.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      final word = await _readWordAt(sparse[mid]);
      if (_compareWord(word, queryBytes) < 0) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    final blockIndex = lo == 0 ? 0 : lo - 1;
    final blockStart = sparse[blockIndex];
    final blockEnd = blockIndex + 1 < sparse.length
        ? sparse[blockIndex + 1]
        : length;
    final block = await _readAt(blockStart, blockEnd - blockStart);
    var pos = 0;
    while (pos < block.length) {
      final nul = block.indexOf(0, pos);
      if (nul < 0) break;
      final word = Uint8List.sublistView(block, pos, nul);
      if (_compareWord(word, queryBytes) >= 0) return blockStart + pos;
      pos = nul + 1 + suffixLength;
    }
    if (lo < sparse.length) return sparse[lo];
    return null;
  }

  Future<_IndexRecord> recordAtSortedIndex(int sortedIndex) async {
    if (!sorted) {
      final starts = sortedStarts!;
      if (sortedIndex < 0 || sortedIndex >= starts.length) {
        throw RangeError.index(sortedIndex, starts);
      }
      return _readRecordAt(starts[sortedIndex]);
    }
    if (sortedIndex < 0 || sortedIndex >= recordCount) {
      throw RangeError.index(sortedIndex, this);
    }
    final blockIndex = sortedIndex ~/ sparseStride;
    final blockStart = sparseStarts[blockIndex];
    final blockEnd = blockIndex + 1 < sparseStarts.length
        ? sparseStarts[blockIndex + 1]
        : length;
    final block = await _readAt(blockStart, blockEnd - blockStart);
    var pos = 0;
    var index = blockIndex * sparseStride;
    while (pos < block.length) {
      final nul = block.indexOf(0, pos);
      if (nul < 0) break;
      if (index == sortedIndex) {
        final suffixStart = nul + 1;
        final suffixEnd = suffixStart + suffixLength;
        final suffix = suffixEnd <= block.length
            ? Uint8List.sublistView(block, suffixStart, suffixEnd)
            : await _readAt(blockStart + suffixStart, suffixLength);
        return _parseRecord(
          blockStart + pos,
          Uint8List.sublistView(block, pos, nul),
          suffix,
        );
      }
      pos = nul + 1 + suffixLength;
      index++;
    }
    throw StateError('StarDict index record $sortedIndex not found');
  }

  Future<void> close() => _withLock(() => file.close());
}

class _PreparedIndex {
  const _PreparedIndex({
    required this.filePath,
    required this.length,
    required this.recordCount,
    required this.sparseStarts,
    required this.sorted,
    this.sortedStarts,
    this.fileToSorted,
  });

  final String filePath;
  final int length;
  final int recordCount;
  final Uint32List sparseStarts;
  final bool sorted;
  final Uint32List? sortedStarts;
  final Uint32List? fileToSorted;
}

const int _indexCacheMagic = 0x41534331;
const int _indexCacheVersion = 1;
const int _indexCacheHeaderSize = 52;

class _IndexSource {
  const _IndexSource({
    required this.sourcePath,
    required this.compressed,
    required this.dataPath,
    required this.metaPath,
    required this.sourceLength,
    required this.sourceModified,
  });

  final String sourcePath;
  final bool compressed;
  final String dataPath;
  final String metaPath;
  final int sourceLength;
  final int sourceModified;
}

_IndexSource? _resolveIndexSource(String basePath) {
  final plain = File(basePath);
  File? source;
  var compressed = false;
  if (plain.existsSync()) {
    source = plain;
  } else {
    for (final suffix in const ['.gz', '.dz']) {
      final candidate = File('$basePath$suffix');
      if (candidate.existsSync()) {
        source = candidate;
        compressed = true;
        break;
      }
    }
  }
  if (source == null) return null;
  final stat = source.statSync();
  final cacheDirPath = '$basePath.ascbook-cache';
  return _IndexSource(
    sourcePath: source.path,
    compressed: compressed,
    dataPath: compressed ? p.join(cacheDirPath, 'data') : source.path,
    metaPath: p.join(cacheDirPath, 'meta'),
    sourceLength: stat.size,
    sourceModified: stat.modified.millisecondsSinceEpoch,
  );
}

Future<_PreparedIndex?> _readPreparedIndexCache(
  String basePath, {
  required bool needFileToSorted,
}) async {
  final source = _resolveIndexSource(basePath);
  if (source == null) return null;
  final metaFile = File(source.metaPath);
  if (!await metaFile.exists()) return null;
  try {
    return _decodeIndexCache(
      await metaFile.readAsBytes(),
      source: source,
      needFileToSorted: needFileToSorted,
    );
  } on Object {
    return null;
  }
}

_PreparedIndex? _decodeIndexCache(
  Uint8List bytes, {
  required _IndexSource source,
  required bool needFileToSorted,
}) {
  if (bytes.length < _indexCacheHeaderSize) return null;
  final data = ByteData.sublistView(bytes);
  if (data.getUint32(0, Endian.little) != _indexCacheMagic ||
      data.getUint32(4, Endian.little) != _indexCacheVersion) {
    return null;
  }
  if (data.getUint64(8, Endian.little) != source.sourceLength ||
      data.getInt64(16, Endian.little) != source.sourceModified) {
    return null;
  }
  final dataLength = data.getUint64(24, Endian.little);
  final recordCount = data.getUint32(32, Endian.little);
  final flags = data.getUint32(36, Endian.little);
  final sparseCount = data.getUint32(40, Endian.little);
  final sortedCount = data.getUint32(44, Endian.little);
  final fileToSortedCount = data.getUint32(48, Endian.little);
  final sorted = flags & 1 != 0;
  final hasSortedStarts = flags & 2 != 0;
  final hasFileToSorted = flags & 4 != 0;
  if (!sorted && !hasSortedStarts) return null;
  if (sorted && (hasSortedStarts || hasFileToSorted)) return null;
  if (!sorted && sortedCount != recordCount) return null;
  if (!sorted && needFileToSorted && !hasFileToSorted) return null;
  final expectedLength =
      _indexCacheHeaderSize +
      (sparseCount + sortedCount + fileToSortedCount) * 4;
  if (bytes.length != expectedLength) return null;
  final dataFile = File(source.dataPath);
  if (!dataFile.existsSync() || dataFile.lengthSync() != dataLength) {
    return null;
  }
  var offset = _indexCacheHeaderSize;
  final sparseStarts = _readUint32Array(bytes, offset, sparseCount);
  offset += sparseCount * 4;
  Uint32List? sortedStarts;
  if (hasSortedStarts) {
    sortedStarts = _readUint32Array(bytes, offset, sortedCount);
    offset += sortedCount * 4;
  }
  Uint32List? fileToSorted;
  if (hasFileToSorted) {
    fileToSorted = _readUint32Array(bytes, offset, fileToSortedCount);
  }
  return _PreparedIndex(
    filePath: source.dataPath,
    length: dataLength,
    recordCount: recordCount,
    sparseStarts: sparseStarts,
    sorted: sorted,
    sortedStarts: sortedStarts,
    fileToSorted: fileToSorted,
  );
}

void _writeIndexCache(
  String metaPath,
  _IndexSource source,
  _PreparedIndex prepared,
) {
  final sparseStarts = prepared.sparseStarts;
  final sortedStarts = prepared.sortedStarts;
  final fileToSorted = prepared.fileToSorted;
  final sparseCount = sparseStarts.length;
  final sortedCount = sortedStarts?.length ?? 0;
  final fileToSortedCount = fileToSorted?.length ?? 0;
  final totalLength =
      _indexCacheHeaderSize +
      (sparseCount + sortedCount + fileToSortedCount) * 4;
  final bytes = Uint8List(totalLength);
  final data = ByteData.sublistView(bytes);
  data.setUint32(0, _indexCacheMagic, Endian.little);
  data.setUint32(4, _indexCacheVersion, Endian.little);
  data.setUint64(8, source.sourceLength, Endian.little);
  data.setInt64(16, source.sourceModified, Endian.little);
  data.setUint64(24, prepared.length, Endian.little);
  data.setUint32(32, prepared.recordCount, Endian.little);
  var flags = 0;
  if (prepared.sorted) flags |= 1;
  if (sortedStarts != null) flags |= 2;
  if (fileToSorted != null) flags |= 4;
  data.setUint32(36, flags, Endian.little);
  data.setUint32(40, sparseCount, Endian.little);
  data.setUint32(44, sortedCount, Endian.little);
  data.setUint32(48, fileToSortedCount, Endian.little);
  var offset = _indexCacheHeaderSize;
  offset = _writeUint32Array(bytes, offset, sparseStarts);
  if (sortedStarts != null) {
    offset = _writeUint32Array(bytes, offset, sortedStarts);
  }
  if (fileToSorted != null) {
    _writeUint32Array(bytes, offset, fileToSorted);
  }
  final temp = File('$metaPath.tmp');
  temp.writeAsBytesSync(bytes, flush: true);
  final target = File(metaPath);
  if (target.existsSync()) target.deleteSync();
  temp.renameSync(metaPath);
}

int _writeUint32Array(Uint8List bytes, int offset, Uint32List values) {
  if (values.isEmpty) return offset;
  if (Endian.host == Endian.little) {
    bytes.setRange(
      offset,
      offset + values.length * 4,
      Uint8List.sublistView(values),
    );
  } else {
    final data = ByteData.sublistView(bytes);
    for (var i = 0; i < values.length; i++) {
      data.setUint32(offset + i * 4, values[i], Endian.little);
    }
  }
  return offset + values.length * 4;
}

Uint32List _readUint32Array(Uint8List bytes, int offset, int count) {
  if (count == 0) return Uint32List(0);
  if (Endian.host == Endian.little) {
    return Uint32List.sublistView(bytes, offset, offset + count * 4);
  }
  final out = Uint32List(count);
  final data = ByteData.sublistView(bytes);
  for (var i = 0; i < count; i++) {
    out[i] = data.getUint32(offset + i * 4, Endian.little);
  }
  return out;
}

Future<void> _decompressToFile(File source, File target) async {
  final temp = File(
    '${target.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
  );
  try {
    await source.openRead().transform(gzip.decoder).pipe(temp.openWrite());
    if (await target.exists()) await target.delete();
    await temp.rename(target.path);
  } on Object {
    try {
      if (await temp.exists()) await temp.delete();
    } on Object {
      // Best-effort cleanup.
    }
    rethrow;
  }
}

Future<String> _preparePlainDictData(String dzPath, String cacheDirPath) async {
  final source = File(dzPath);
  final stat = source.statSync();
  final sourceModified = stat.modified.millisecondsSinceEpoch;
  final cacheDir = Directory(cacheDirPath);
  final dataFile = File(p.join(cacheDirPath, 'dict'));
  final metaFile = File(p.join(cacheDirPath, 'dict.meta'));
  if (metaFile.existsSync()) {
    try {
      final decoded = jsonDecode(metaFile.readAsStringSync());
      if (decoded is Map<String, dynamic> &&
          decoded['sourceLength'] == stat.size &&
          decoded['sourceModified'] == sourceModified) {
        final dataLength = decoded['dataLength'];
        if (dataLength is int &&
            dataFile.existsSync() &&
            dataFile.lengthSync() == dataLength) {
          return dataFile.path;
        }
      }
    } on Object {
      // Rebuild stale or unreadable cache.
    }
  }
  await cacheDir.create(recursive: true);
  await _decompressToFile(source, dataFile);
  final dataLength = dataFile.lengthSync();
  try {
    final temp = File('${metaFile.path}.tmp');
    temp.writeAsStringSync(
      jsonEncode({
        'sourceLength': stat.size,
        'sourceModified': sourceModified,
        'dataLength': dataLength,
      }),
      flush: true,
    );
    if (metaFile.existsSync()) metaFile.deleteSync();
    temp.renameSync(metaFile.path);
  } on Object {
    // Caching is best-effort.
  }
  return dataFile.path;
}

class _IndexScan {
  const _IndexScan({
    required this.length,
    required this.recordCount,
    required this.sparseStarts,
    required this.sorted,
    this.sortedStarts,
    this.fileToSorted,
  });

  final int length;
  final int recordCount;
  final Uint32List sparseStarts;
  final bool sorted;
  final Uint32List? sortedStarts;
  final Uint32List? fileToSorted;
}

Future<_PreparedIndex?> _prepareIndex(
  String basePath,
  int offsetWidth,
  bool isSynonym,
  bool needFileToSorted,
) async {
  final source = _resolveIndexSource(basePath);
  if (source == null) return null;
  final metaFile = File(source.metaPath);
  if (metaFile.existsSync()) {
    try {
      final cached = _decodeIndexCache(
        metaFile.readAsBytesSync(),
        source: source,
        needFileToSorted: needFileToSorted,
      );
      if (cached != null) return cached;
    } on Object {
      // Rebuild stale or unreadable cache.
    }
  }
  final cacheDir = Directory(p.dirname(source.metaPath));
  await cacheDir.create(recursive: true);
  final dataPath = source.dataPath;
  if (source.compressed) {
    await _decompressToFile(File(source.sourcePath), File(dataPath));
  }
  final scan = _scanIndexFileSync(
    dataPath,
    offsetWidth,
    isSynonym,
    needFileToSorted,
  );
  final prepared = _PreparedIndex(
    filePath: dataPath,
    length: scan.length,
    recordCount: scan.recordCount,
    sparseStarts: scan.sparseStarts,
    sorted: scan.sorted,
    sortedStarts: scan.sortedStarts,
    fileToSorted: scan.fileToSorted,
  );
  try {
    _writeIndexCache(source.metaPath, source, prepared);
  } on Object {
    // Caching is best-effort; the prepared index is still usable.
  }
  return prepared;
}

_IndexScan _scanIndexFileSync(
  String filePath,
  int offsetWidth,
  bool isSynonym,
  bool needFileToSorted,
) {
  final suffixLength = isSynonym ? 4 : offsetWidth + 4;
  final raf = File(filePath).openSync();
  try {
    final length = raf.lengthSync();
    if (length > 0xFFFFFFFF) {
      throw const FormatException('StarDict index is too large');
    }
    final sparseStarts = <int>[];
    var recordCount = 0;
    var sorted = true;
    Uint8List? prevWord;
    var carry = Uint8List(0);
    var fileOffset = 0;
    scanLoop:
    while (true) {
      final chunk = raf.readSync(64 * 1024);
      if (chunk.isEmpty) break;
      final Uint8List data;
      if (carry.isEmpty) {
        data = chunk;
      } else {
        data = Uint8List(carry.length + chunk.length);
        data.setRange(0, carry.length, carry);
        data.setRange(carry.length, data.length, chunk);
      }
      final dataStartOffset = fileOffset - carry.length;
      var pos = 0;
      while (pos < data.length) {
        final nul = data.indexOf(0, pos);
        if (nul < 0) break;
        final recordEnd = nul + 1 + suffixLength;
        if (recordEnd > data.length) break;
        final recordStart = dataStartOffset + pos;
        if (recordCount % _IndexFile.sparseStride == 0) {
          sparseStarts.add(recordStart);
        }
        final word = Uint8List.sublistView(data, pos, nul);
        if (prevWord != null && _compareWord(prevWord, word) > 0) {
          sorted = false;
          break scanLoop;
        }
        prevWord = word;
        recordCount++;
        pos = recordEnd;
      }
      carry = pos < data.length
          ? Uint8List.fromList(Uint8List.sublistView(data, pos))
          : Uint8List(0);
      fileOffset += chunk.length;
    }
    if (sorted) {
      return _IndexScan(
        length: length,
        recordCount: recordCount,
        sparseStarts: Uint32List.fromList(sparseStarts),
        sorted: true,
      );
    }
    final bytes = File(filePath).readAsBytesSync();
    final starts = <int>[];
    final wordEnds = <int>[];
    var pos = 0;
    while (pos < bytes.length) {
      final nul = bytes.indexOf(0, pos);
      if (nul < 0) break;
      final recordEnd = nul + 1 + suffixLength;
      if (recordEnd > bytes.length) break;
      starts.add(pos);
      wordEnds.add(nul);
      pos = recordEnd;
    }
    final order = List<int>.generate(starts.length, (i) => i);
    order.sort((a, b) {
      final aStart = starts[a];
      final aLength = wordEnds[a] - aStart;
      final bStart = starts[b];
      final bLength = wordEnds[b] - bStart;
      final shared = aLength < bLength ? aLength : bLength;
      for (var i = 0; i < shared; i++) {
        final diff = bytes[aStart + i] - bytes[bStart + i];
        if (diff != 0) return diff;
      }
      return aLength - bLength;
    });
    final sortedStarts = Uint32List(starts.length);
    Uint32List? fileToSorted;
    if (needFileToSorted) {
      fileToSorted = Uint32List(starts.length);
    }
    for (var sortedIndex = 0; sortedIndex < order.length; sortedIndex++) {
      final fileIndex = order[sortedIndex];
      sortedStarts[sortedIndex] = starts[fileIndex];
      if (fileToSorted != null) fileToSorted[fileIndex] = sortedIndex;
    }
    return _IndexScan(
      length: length,
      recordCount: starts.length,
      sparseStarts: Uint32List(0),
      sorted: false,
      sortedStarts: sortedStarts,
      fileToSorted: fileToSorted,
    );
  } finally {
    raf.closeSync();
  }
}

abstract class _DictSource {
  Future<Uint8List> read(int offset, int size);
  Future<void> close();
}

class _PlainDictSource implements _DictSource {
  _PlainDictSource(this._file);

  final RandomAccessFile _file;

  @override
  Future<Uint8List> read(int offset, int size) async {
    if (size <= 0) return Uint8List(0);
    await _file.setPosition(offset);
    final out = Uint8List(size);
    var filled = 0;
    while (filled < size) {
      final chunk = await _file.read(size - filled);
      if (chunk.isEmpty) break;
      out.setRange(filled, filled + chunk.length, chunk);
      filled += chunk.length;
    }
    return filled == size ? out : Uint8List.sublistView(out, 0, filled);
  }

  @override
  Future<void> close() => _file.close();
}

class _DictZipDictSource implements _DictSource {
  _DictZipDictSource(this._zip);

  final _DictZipReader _zip;

  @override
  Future<Uint8List> read(int offset, int size) => _zip.read(offset, size);

  @override
  Future<void> close() => _zip.close();
}

class _DictZipReader {
  _DictZipReader._(
    this._file,
    this._headerSize,
    this._chunkLength,
    this._chunkCompressedLengths,
    this._chunkCompressedOffsets,
    this.totalSize,
  );

  final RandomAccessFile _file;
  final int _headerSize;
  final int _chunkLength;
  final List<int> _chunkCompressedLengths;
  final List<int> _chunkCompressedOffsets;
  final int totalSize;

  final LinkedHashMap<int, Uint8List> _chunkCache = LinkedHashMap();
  int _cacheBytes = 0;
  static const int _maxCacheBytes = 4 * 1024 * 1024;

  static Future<_DictZipReader> open(RandomAccessFile file) async {
    await file.setPosition(0);
    final reader = _HeaderReader(file);
    final b0 = await reader.readByte();
    final b1 = await reader.readByte();
    if (b0 != 0x1f || b1 != 0x8b) {
      throw const FormatException('Not a gzip file');
    }
    final method = await reader.readByte();
    if (method != 8) {
      throw const FormatException('Unsupported gzip compression method');
    }
    final flags = await reader.readByte();
    await reader.readBytes(6);
    int? chunkLength;
    List<int>? chunkLengths;
    if (flags & 0x04 != 0) {
      final xlenBytes = await reader.readBytes(2);
      final xlen = ByteData.sublistView(xlenBytes).getUint16(0, Endian.little);
      final extra = await reader.readBytes(xlen);
      final data = ByteData.sublistView(extra);
      var pos = 0;
      while (pos + 4 <= extra.length) {
        final si1 = extra[pos];
        final si2 = extra[pos + 1];
        final slen = data.getUint16(pos + 2, Endian.little);
        if (pos + 4 + slen > extra.length) {
          throw const FormatException('Truncated gzip extra field');
        }
        if (si1 == 0x52 && si2 == 0x41 && slen >= 6) {
          final dataStart = pos + 4;
          final chlen = data.getUint16(dataStart + 2, Endian.little);
          final chcnt = data.getUint16(dataStart + 4, Endian.little);
          if (dataStart + 6 + chcnt * 2 > pos + 4 + slen) {
            throw const FormatException('Truncated dictzip RA extra field');
          }
          chunkLength = chlen;
          chunkLengths = [
            for (var i = 0; i < chcnt; i++)
              data.getUint16(dataStart + 6 + i * 2, Endian.little),
          ];
        }
        pos += 4 + slen;
      }
    }
    if (flags & 0x08 != 0) await reader.skipUntilZero();
    if (flags & 0x10 != 0) await reader.skipUntilZero();
    if (flags & 0x02 != 0) await reader.readBytes(2);
    if (chunkLength == null || chunkLengths == null) {
      throw const FormatException('gzip file has no dictzip RA extra field');
    }
    if (chunkLength == 0) {
      throw const FormatException('dictzip chunk length is zero');
    }
    if (chunkLengths.isEmpty) {
      throw const FormatException('dictzip has no chunks');
    }
    final headerSize = reader.consumed;
    final offsets = <int>[0];
    for (final length in chunkLengths) {
      offsets.add(offsets.last + length);
    }
    final fileLength = await file.length();
    if (fileLength < 4) {
      throw const FormatException('Truncated gzip file');
    }
    await file.setPosition(fileLength - 4);
    final trailer = await file.read(4);
    if (trailer.length < 4) {
      throw const FormatException('Truncated gzip trailer');
    }
    final totalSize = ByteData.sublistView(trailer).getUint32(0, Endian.little);
    return _DictZipReader._(
      file,
      headerSize,
      chunkLength,
      chunkLengths,
      offsets,
      totalSize,
    );
  }

  Future<Uint8List> read(int offset, int length) async {
    if (offset < 0 || length <= 0 || offset >= totalSize) {
      return Uint8List(0);
    }
    final end = math.min(offset + length, totalSize);
    final out = BytesBuilder(copy: false);
    var pos = offset;
    while (pos < end) {
      final chunk = pos ~/ _chunkLength;
      final within = pos % _chunkLength;
      final data = await _readChunk(chunk);
      if (within >= data.length) {
        throw const FormatException('Truncated dictzip chunk');
      }
      final take = math.min(data.length - within, end - pos);
      out.add(Uint8List.sublistView(data, within, within + take));
      pos += take;
    }
    return out.takeBytes();
  }

  Future<Uint8List> _readChunk(int chunk) async {
    final cached = _chunkCache.remove(chunk);
    if (cached != null) {
      _chunkCache[chunk] = cached;
      return cached;
    }
    if (chunk < 0 || chunk >= _chunkCompressedLengths.length) {
      throw const FormatException('dictzip chunk out of range');
    }
    final compressedOffset = _headerSize + _chunkCompressedOffsets[chunk];
    final compressedLength = _chunkCompressedLengths[chunk];
    await _file.setPosition(compressedOffset);
    final compressed = await _file.read(compressedLength);
    if (compressed.length < compressedLength) {
      throw const FormatException('Truncated dictzip chunk');
    }
    final inflated = ZLibDecoder(raw: true).convert(compressed);
    final result = Uint8List.fromList(inflated);
    _cacheChunk(chunk, result);
    return result;
  }

  void _cacheChunk(int chunk, Uint8List bytes) {
    if (bytes.length > _maxCacheBytes) return;
    while (_cacheBytes + bytes.length > _maxCacheBytes &&
        _chunkCache.isNotEmpty) {
      final oldest = _chunkCache.keys.first;
      final evicted = _chunkCache.remove(oldest)!;
      _cacheBytes -= evicted.length;
    }
    _chunkCache[chunk] = bytes;
    _cacheBytes += bytes.length;
  }

  Future<void> close() => _file.close();
}

class _HeaderReader {
  _HeaderReader(this._file);

  final RandomAccessFile _file;
  Uint8List _buffer = Uint8List(0);
  int _pos = 0;
  int _consumed = 0;

  int get consumed => _consumed;

  Future<void> _fill() async {
    _buffer = await _file.read(4096);
    _pos = 0;
  }

  Future<int> readByte() async {
    if (_pos >= _buffer.length) await _fill();
    if (_pos >= _buffer.length) {
      throw const FormatException('Truncated gzip header');
    }
    _consumed++;
    return _buffer[_pos++];
  }

  Future<Uint8List> readBytes(int count) async {
    final out = Uint8List(count);
    var filled = 0;
    while (filled < count) {
      if (_pos >= _buffer.length) await _fill();
      if (_pos >= _buffer.length) {
        throw const FormatException('Truncated gzip header');
      }
      final take = math.min(count - filled, _buffer.length - _pos);
      out.setRange(filled, filled + take, _buffer, _pos);
      _pos += take;
      filled += take;
      _consumed += take;
    }
    return out;
  }

  Future<void> skipUntilZero() async {
    while (true) {
      final byte = await readByte();
      if (byte == 0) return;
    }
  }
}
