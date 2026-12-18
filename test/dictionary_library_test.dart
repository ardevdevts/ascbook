import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:ascbook/features/dictionary/dictionary_library.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory rootDirectory;
  late Directory fixtureDirectory;
  late DictionaryLibrary library;

  setUp(() async {
    rootDirectory = await Directory.systemTemp.createTemp(
      'ascbook-dictionary-',
    );
    fixtureDirectory = await Directory.systemTemp.createTemp(
      'ascbook-dictionary-package-',
    );
    library = DictionaryLibrary(rootDirectory: rootDirectory);
  });

  tearDown(() async {
    await library.close();
    if (await rootDirectory.exists()) {
      await rootDirectory.delete(recursive: true);
    }
    if (await fixtureDirectory.exists()) {
      await fixtureDirectory.delete(recursive: true);
    }
  });

  test('imports a StarDict ZIP and looks up a headword', () async {
    final package = await _makePackage(
      fixtureDirectory,
      name: 'English sample',
      word: 'apple',
      definition: 'A fruit.',
    );

    final installed = await library.importPackage(package);
    final entries = await library.lookup('apple');

    expect(installed.name, 'English sample');
    expect(library.activeDictionary?.id, installed.id);
    expect(entries, hasLength(1));
    expect(entries.single.headword, 'apple');
    expect(entries.single.definitions.single.text, 'A fruit.');
  });

  test('persists dictionary choice across a new library instance', () async {
    final firstPackage = await _makePackage(
      fixtureDirectory,
      name: 'First dictionary',
      word: 'apple',
      definition: 'First definition.',
    );
    final secondDirectory = Directory(
      '${fixtureDirectory.path}${Platform.pathSeparator}second',
    )..createSync();
    final secondPackage = await _makePackage(
      secondDirectory,
      name: 'Second dictionary',
      word: 'apple',
      definition: 'Second definition.',
    );
    await library.importPackage(firstPackage);
    final second = await library.importPackage(secondPackage);
    await library.selectDictionary(second.id);
    await library.close();
    library = DictionaryLibrary(rootDirectory: rootDirectory);
    await library.load();

    final entries = await library.lookup('apple');

    expect(library.dictionaries, hasLength(2));
    expect(library.activeDictionary?.name, 'Second dictionary');
    expect(entries.single.definitions.single.text, 'Second definition.');
  });

  test('rejects ZIP paths that escape the import directory', () async {
    final package = File(
      '${fixtureDirectory.path}${Platform.pathSeparator}unsafe.zip',
    );
    final archive = Archive()
      ..add(ArchiveFile.string('../outside.txt', 'unsafe'));
    await package.writeAsBytes(ZipEncoder().encode(archive));

    await expectLater(
      library.importPackage(package),
      throwsA(isA<DictionaryImportException>()),
    );
    expect(
      File('${rootDirectory.path}${Platform.pathSeparator}outside.txt')
          .existsSync(),
      isFalse,
    );
  });

  test('rejects packages without a complete StarDict dictionary', () async {
    final package = File(
      '${fixtureDirectory.path}${Platform.pathSeparator}bad.zip',
    );
    final archive = Archive()
      ..add(ArchiveFile.string('readme.txt', 'not a dictionary'));
    await package.writeAsBytes(ZipEncoder().encode(archive));

    await expectLater(
      library.importPackage(package),
      throwsA(isA<DictionaryImportException>()),
    );
    expect(library.dictionaries, isEmpty);
  });
}

Future<File> _makePackage(
  Directory directory, {
  required String name,
  required String word,
  required String definition,
}) async {
  final package = File('${directory.path}${Platform.pathSeparator}sample.zip');
  final definitionBytes = utf8.encode('$definition\u0000');
  final wordBytes = utf8.encode(word);
  final indexBytes = Uint8List(wordBytes.length + 1 + 8);
  indexBytes.setRange(0, wordBytes.length, wordBytes);
  indexBytes[wordBytes.length] = 0;
  final index = ByteData.sublistView(indexBytes);
  index.setUint32(wordBytes.length + 1, 0, Endian.big);
  index.setUint32(wordBytes.length + 5, definitionBytes.length, Endian.big);
  final archive = Archive()
    ..add(
      ArchiveFile.string(
        'sample/$word.ifo',
        "StarDict's dict ifo file\nversion=2.4.2\n"
            'bookname=$name\nwordcount=1\n'
            'idxfilesize=${indexBytes.length}\n'
            'sametypesequence=m\n',
      ),
    )
    ..add(ArchiveFile.bytes('sample/$word.idx', indexBytes))
    ..add(ArchiveFile.bytes('sample/$word.dict', definitionBytes));
  await package.writeAsBytes(ZipEncoder().encode(archive));
  return package;
}
