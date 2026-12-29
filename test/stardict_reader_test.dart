import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:ascbook/features/dictionary/stardict_reader.dart';
import 'package:flutter_test/flutter_test.dart';

class _Entry {
  const _Entry(this.word, this.definition);

  final String word;
  final String definition;
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ascbook-stardict-test-');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('looks up headwords from plain StarDict files', () async {
    final basePath = await _writeDictionary(
      tempDir,
      entries: const [
        _Entry('apple', 'A fruit.'),
        _Entry('banana', 'A yellow fruit.'),
      ],
    );
    final reader = LazyStarDictReader(basePath);
    await reader.init();

    expect(reader.bookName, 'Test dictionary');
    expect(reader.wordCount, 2);

    final entries = await reader.lookup('apple');
    expect(entries, hasLength(1));
    expect(entries.single.headword, 'apple');
    expect(entries.single.fields.single.text, 'A fruit.');
    expect((await reader.lookup('APPLE')).single.headword, 'apple');
    expect(await reader.lookup('missing'), isEmpty);

    await reader.close();
  });

  test('reads only the requested entry from a dictzip dictionary', () async {
    final entries = [
      for (var i = 0; i < 200; i++)
        _Entry('word$i', 'Definition $i ${'x' * 200}'),
    ];
    final basePath = await _writeDictionary(
      tempDir,
      entries: entries,
      compressDict: true,
      dictChunkLength: 64,
    );
    final reader = LazyStarDictReader(basePath);

    final result = await reader.lookup('word150');
    expect(result.single.headword, 'word150');
    expect(result.single.fields.single.text, startsWith('Definition 150 '));
    expect(reader.debugDictBytesRead, lessThan(500));
    expect(reader.debugIndexRecordCount, 200);
    expect(reader.debugSparseStartCount, lessThan(10));

    await reader.close();
  });

  test('reads gzip-compressed index and synonym files', () async {
    final basePath = await _writeDictionary(
      tempDir,
      entries: const [
        _Entry('run', 'To move fast.'),
        _Entry('walk', 'To move slowly.'),
      ],
      synonyms: const [('ran', 'run'), ('runs', 'run')],
      compressIdx: true,
      compressSyn: true,
    );
    final reader = LazyStarDictReader(basePath);

    expect(
      (await reader.lookup('run')).single.fields.single.text,
      'To move fast.',
    );
    final ran = await reader.lookup('ran');
    expect(ran.single.headword, 'run');
    expect(ran.single.fields.single.text, 'To move fast.');
    expect((await reader.lookup('RAN')).single.headword, 'run');

    await reader.close();
  });

  test('reads dictzip-compressed index and synonym files', () async {
    final basePath = await _writeDictionary(
      tempDir,
      entries: const [
        _Entry('run', 'To move fast.'),
        _Entry('walk', 'To move slowly.'),
      ],
      synonyms: const [('ran', 'run')],
      idxDictZip: true,
      synDictZip: true,
    );
    final reader = LazyStarDictReader(basePath);

    expect(
      (await reader.lookup('run')).single.fields.single.text,
      'To move fast.',
    );
    final ran = await reader.lookup('ran');
    expect(ran.single.headword, 'run');
    expect(ran.single.fields.single.text, 'To move fast.');

    await reader.close();
  });

  test('returns every entry sharing a headword', () async {
    final basePath = await _writeDictionary(
      tempDir,
      entries: const [
        _Entry('bank', 'A financial institution.'),
        _Entry('bank', 'The side of a river.'),
      ],
    );
    final reader = LazyStarDictReader(basePath);

    final entries = await reader.lookup('bank');
    expect(entries, hasLength(2));
    expect(
      entries.map((entry) => entry.fields.single.text),
      containsAll(['A financial institution.', 'The side of a river.']),
    );

    await reader.close();
  });

  test('matches a decomposed query against a composed headword', () async {
    final basePath = await _writeDictionary(
      tempDir,
      entries: const [_Entry('café', 'A coffee shop.')],
    );
    final reader = LazyStarDictReader(basePath);

    final entries = await reader.lookup('cafe\u0301');
    expect(entries.single.headword, 'café');
    expect(entries.single.fields.single.text, 'A coffee shop.');

    await reader.close();
  });

  test('matches a composed query against a decomposed headword', () async {
    final basePath = await _writeDictionary(
      tempDir,
      entries: const [_Entry('cafe\u0301', 'A coffee shop.')],
    );
    final reader = LazyStarDictReader(basePath);

    final entries = await reader.lookup('café');
    expect(entries.single.headword, 'cafe\u0301');
    expect(entries.single.fields.single.text, 'A coffee shop.');

    await reader.close();
  });

  test('decodes per-field type markers without sametypesequence', () async {
    final basePath = await _writeDictionary(
      tempDir,
      entries: const [_Entry('apple', 'A fruit.')],
      sametypesequence: false,
    );
    final reader = LazyStarDictReader(basePath);

    final entries = await reader.lookup('apple');
    expect(entries.single.fields.single.type, 'm');
    expect(entries.single.fields.single.text, 'A fruit.');

    await reader.close();
  });

  test('reads 64-bit index offsets', () async {
    final basePath = await _writeDictionary(
      tempDir,
      entries: const [_Entry('apple', 'A fruit.')],
      idxOffsetBits: 64,
    );
    final reader = LazyStarDictReader(basePath);

    expect(
      (await reader.lookup('apple')).single.fields.single.text,
      'A fruit.',
    );

    await reader.close();
  });

  test('handles unsorted index files and synonyms', () async {
    final basePath = await _writeDictionary(
      tempDir,
      entries: const [
        _Entry('zebra', 'A striped animal.'),
        _Entry('apple', 'A fruit.'),
        _Entry('mango', 'A tropical fruit.'),
      ],
      synonyms: const [('zebras', 'zebra')],
      sortIdx: false,
    );
    final reader = LazyStarDictReader(basePath);

    expect(
      (await reader.lookup('apple')).single.fields.single.text,
      'A fruit.',
    );
    expect(
      (await reader.lookup('zebra')).single.fields.single.text,
      'A striped animal.',
    );
    final zebras = await reader.lookup('zebras');
    expect(zebras.single.headword, 'zebra');
    expect(zebras.single.fields.single.text, 'A striped animal.');

    await reader.close();
  });

  test('reuses prepared index caches across reader instances', () async {
    final basePath = await _writeDictionary(
      tempDir,
      entries: const [
        _Entry('zebra', 'A striped animal.'),
        _Entry('apple', 'A fruit.'),
      ],
      synonyms: const [('zebras', 'zebra')],
      sortIdx: false,
    );
    final first = LazyStarDictReader(basePath);
    expect((await first.lookup('apple')).single.fields.single.text, 'A fruit.');
    expect((await first.lookup('zebras')).single.headword, 'zebra');
    expect(first.debugIndexCacheHit, isFalse);
    expect(first.debugSynonymCacheHit, isFalse);
    await first.close();

    final second = LazyStarDictReader(basePath);
    expect(
      (await second.lookup('apple')).single.fields.single.text,
      'A fruit.',
    );
    expect((await second.lookup('zebras')).single.headword, 'zebra');
    expect(second.debugIndexCacheHit, isTrue);
    expect(second.debugSynonymCacheHit, isTrue);
    await second.close();
  });

  test('stores decompressed index caches beside the dictionary', () async {
    final basePath = await _writeDictionary(
      tempDir,
      entries: const [
        _Entry('run', 'To move fast.'),
        _Entry('walk', 'To move slowly.'),
      ],
      synonyms: const [('ran', 'run')],
      compressIdx: true,
      compressSyn: true,
    );
    final first = LazyStarDictReader(basePath);
    expect(
      (await first.lookup('ran')).single.fields.single.text,
      'To move fast.',
    );
    await first.close();

    expect(
      File('$basePath.idx.ascbook-cache${Platform.pathSeparator}data')
          .existsSync(),
      isTrue,
    );
    expect(
      File('$basePath.syn.ascbook-cache${Platform.pathSeparator}data')
          .existsSync(),
      isTrue,
    );

    final second = LazyStarDictReader(basePath);
    expect(
      (await second.lookup('ran')).single.fields.single.text,
      'To move fast.',
    );
    expect(second.debugIndexCacheHit, isTrue);
    expect(second.debugSynonymCacheHit, isTrue);
    await second.close();
  });

  test('rebuilds cached index metadata when the source changes', () async {
    final basePath = await _writeDictionary(
      tempDir,
      entries: const [_Entry('apple', 'A fruit.')],
    );
    final first = LazyStarDictReader(basePath);
    expect((await first.lookup('apple')).single.fields.single.text, 'A fruit.');
    await first.close();

    await _writeDictionary(
      tempDir,
      entries: const [_Entry('banana', 'A longer yellow fruit.')],
    );
    final second = LazyStarDictReader(basePath);
    expect(await second.lookup('apple'), isEmpty);
    expect(
      (await second.lookup('banana')).single.fields.single.text,
      'A longer yellow fruit.',
    );
    expect(second.debugIndexCacheHit, isFalse);
    await second.close();
  });
}

Future<String> _writeDictionary(
  Directory directory, {
  required List<_Entry> entries,
  List<(String, String)> synonyms = const [],
  bool compressDict = false,
  bool compressIdx = false,
  bool compressSyn = false,
  bool idxDictZip = false,
  bool synDictZip = false,
  bool sortIdx = true,
  bool sortSyn = true,
  bool sametypesequence = true,
  int idxOffsetBits = 32,
  int dictChunkLength = 64,
  String name = 'Test dictionary',
}) async {
  final basePath = '${directory.path}${Platform.pathSeparator}test';
  final dictBuilder = BytesBuilder();
  final records = <({String word, int offset, int size})>[];
  for (final entry in entries) {
    final offset = dictBuilder.length;
    final definitionBytes = utf8.encode(entry.definition);
    if (sametypesequence) {
      dictBuilder.add(definitionBytes);
      dictBuilder.addByte(0);
    } else {
      dictBuilder.addByte(0x6d);
      dictBuilder.add(definitionBytes);
      dictBuilder.addByte(0);
    }
    records.add((
      word: entry.word,
      offset: offset,
      size: dictBuilder.length - offset,
    ));
  }
  final dictBytes = dictBuilder.takeBytes();
  if (compressDict) {
    await File('$basePath.dict.dz')
        .writeAsBytes(_encodeDictZip(dictBytes, dictChunkLength));
  } else {
    await File('$basePath.dict').writeAsBytes(dictBytes);
  }

  final idxRecords = [...records];
  if (sortIdx) {
    idxRecords.sort(
      (a, b) => _compareBytes(utf8.encode(a.word), utf8.encode(b.word)),
    );
  }
  final idxBytes = _encodeIndex([
    for (final record in idxRecords) (record.word, record.offset, record.size),
  ], offsetWidth: idxOffsetBits ~/ 8);
  if (idxDictZip) {
    await File('$basePath.idx.dz').writeAsBytes(_encodeDictZip(idxBytes, 64));
  } else if (compressIdx) {
    await File('$basePath.idx.gz').writeAsBytes(gzip.encode(idxBytes));
  } else {
    await File('$basePath.idx').writeAsBytes(idxBytes);
  }

  if (synonyms.isNotEmpty) {
    final synRecords = <(String, int)>[];
    for (final (synonym, targetWord) in synonyms) {
      final target = idxRecords.indexWhere(
        (record) => record.word == targetWord,
      );
      if (target < 0) {
        throw StateError('Synonym target not found: $targetWord');
      }
      synRecords.add((synonym, target));
    }
    if (sortSyn) {
      synRecords.sort(
        (a, b) => _compareBytes(utf8.encode(a.$1), utf8.encode(b.$1)),
      );
    }
    final synBytes = _encodeSynIndex(synRecords);
    if (synDictZip) {
      await File('$basePath.syn.dz').writeAsBytes(_encodeDictZip(synBytes, 64));
    } else if (compressSyn) {
      await File('$basePath.syn.gz').writeAsBytes(gzip.encode(synBytes));
    } else {
      await File('$basePath.syn').writeAsBytes(synBytes);
    }
  }

  final ifo = StringBuffer()
    ..writeln("StarDict's dict ifo file")
    ..writeln('version=2.4.2')
    ..writeln('bookname=$name')
    ..writeln('wordcount=${entries.length}')
    ..writeln('idxfilesize=${idxBytes.length}')
    ..writeln('idxoffsetbits=$idxOffsetBits');
  if (sametypesequence) ifo.writeln('sametypesequence=m');
  if (synonyms.isNotEmpty) ifo.writeln('synwordcount=${synonyms.length}');
  await File('$basePath.ifo').writeAsString(ifo.toString());
  return basePath;
}

Uint8List _encodeIndex(
  List<(String, int, int)> records, {
  required int offsetWidth,
}) {
  final builder = BytesBuilder();
  for (final (word, offset, size) in records) {
    builder.add(utf8.encode(word));
    builder.addByte(0);
    final suffix = Uint8List(offsetWidth + 4);
    final data = ByteData.sublistView(suffix);
    if (offsetWidth == 8) {
      data.setUint64(0, offset, Endian.big);
      data.setUint32(8, size, Endian.big);
    } else {
      data.setUint32(0, offset, Endian.big);
      data.setUint32(4, size, Endian.big);
    }
    builder.add(suffix);
  }
  return builder.takeBytes();
}

Uint8List _encodeSynIndex(List<(String, int)> records) {
  final builder = BytesBuilder();
  for (final (word, target) in records) {
    builder.add(utf8.encode(word));
    builder.addByte(0);
    final suffix = Uint8List(4);
    ByteData.sublistView(suffix).setUint32(0, target, Endian.big);
    builder.add(suffix);
  }
  return builder.takeBytes();
}

Uint8List _encodeDictZip(Uint8List data, int chunkLength) {
  final chunks = <Uint8List>[];
  for (var offset = 0; offset < data.length; offset += chunkLength) {
    final end = offset + chunkLength < data.length
        ? offset + chunkLength
        : data.length;
    chunks.add(Uint8List.sublistView(data, offset, end));
  }
  if (chunks.isEmpty) chunks.add(Uint8List(0));
  final compressed = [
    for (final chunk in chunks)
      Uint8List.fromList(ZLibCodec(raw: true).encode(chunk)),
  ];
  final extraLength = 10 + compressed.length * 2;
  final header = BytesBuilder()
    ..add([0x1f, 0x8b, 8, 0x04])
    ..add([0, 0, 0, 0])
    ..add([0, 3]);
  final xlen = Uint8List(2);
  ByteData.sublistView(xlen).setUint16(0, extraLength, Endian.little);
  header.add(xlen);
  header.add([0x52, 0x41]);
  final slen = Uint8List(2);
  ByteData.sublistView(slen)
      .setUint16(0, 6 + compressed.length * 2, Endian.little);
  header.add(slen);
  final ra = Uint8List(6 + compressed.length * 2);
  final raData = ByteData.sublistView(ra);
  raData.setUint16(0, 1, Endian.little);
  raData.setUint16(2, chunkLength, Endian.little);
  raData.setUint16(4, compressed.length, Endian.little);
  for (var i = 0; i < compressed.length; i++) {
    raData.setUint16(6 + i * 2, compressed[i].length, Endian.little);
  }
  header.add(ra);
  for (final chunk in compressed) {
    header.add(chunk);
  }
  final trailer = Uint8List(8);
  final trailerData = ByteData.sublistView(trailer);
  trailerData.setUint32(0, getCrc32(data), Endian.little);
  trailerData.setUint32(4, data.length, Endian.little);
  header.add(trailer);
  return header.takeBytes();
}

int _compareBytes(List<int> a, List<int> b) {
  final n = a.length < b.length ? a.length : b.length;
  for (var i = 0; i < n; i++) {
    final diff = a[i] - b[i];
    if (diff != 0) return diff;
  }
  return a.length - b.length;
}
