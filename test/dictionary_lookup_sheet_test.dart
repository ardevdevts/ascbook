import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:ascbook/features/dictionary/dictionary_library.dart';
import 'package:ascbook/features/dictionary/dictionary_lookup_sheet.dart';
import 'package:ascbook/l10n/strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late Directory rootDirectory;
  late Directory packageDirectory;
  late DictionaryLibrary library;

  setUp(() async {
    rootDirectory = await Directory.systemTemp.createTemp(
      'ascbook-dictionary-sheet-',
    );
    packageDirectory = await Directory.systemTemp.createTemp(
      'ascbook-dictionary-sheet-package-',
    );
    library = DictionaryLibrary(rootDirectory: rootDirectory);
    await library.importPackage(
      await _makeHtmlPackage(packageDirectory, name: 'Sample'),
    );
    await library.importPackage(
      await _makeHtmlPackage(
        packageDirectory,
        name: 'Other',
        definition: '<p>Other definition.</p>',
      ),
    );
  });

  tearDown(() async {
    await library.close();
    if (await rootDirectory.exists()) {
      await rootDirectory.delete(recursive: true);
    }
    if (await packageDirectory.exists()) {
      await packageDirectory.delete(recursive: true);
    }
  });

  testWidgets('shows only the lookup result for the selected word', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () => showDictionaryLookupSheet(
                context: context,
                library: library,
                query: 'fruit',
              ),
              child: const Text('Open lookup'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open lookup'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(find.text(AppStrings.dictionaryLookupTitle), findsOneWidget);
    expect(find.text('Fruit'), findsOneWidget);
    expect(find.text('definition & uses'), findsOneWidget);

    // No search input or other actions are offered.
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
  });

  testWidgets('shows no matches when the word is absent', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () => showDictionaryLookupSheet(
                context: context,
                library: library,
                query: 'absent',
              ),
              child: const Text('Open lookup'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open lookup'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(find.text(AppStrings.dictionaryNoMatches), findsOneWidget);
  });
}

Future<File> _makeHtmlPackage(
  Directory directory, {
  required String name,
  String definition = '<p><b>Fruit</b><br>definition &amp; uses</p>',
}) async {
  final package = File('${directory.path}${Platform.pathSeparator}$name.zip');
  final wordBytes = utf8.encode('fruit');
  final definitionBytes = utf8.encode('$definition\u0000');
  final indexBytes = Uint8List(wordBytes.length + 1 + 8);
  indexBytes.setRange(0, wordBytes.length, wordBytes);
  indexBytes[wordBytes.length] = 0;
  final index = ByteData.sublistView(indexBytes);
  index.setUint32(wordBytes.length + 1, 0, Endian.big);
  index.setUint32(wordBytes.length + 5, definitionBytes.length, Endian.big);
  final archive = Archive()
    ..add(
      ArchiveFile.string(
        'sample/fruit.ifo',
        "StarDict's dict ifo file\nversion=2.4.2\n"
            'bookname=$name\nwordcount=1\n'
            'idxfilesize=${indexBytes.length}\n'
            'sametypesequence=h\n',
      ),
    )
    ..add(ArchiveFile.bytes('sample/fruit.idx', indexBytes))
    ..add(ArchiveFile.bytes('sample/fruit.dict', definitionBytes));
  await package.writeAsBytes(ZipEncoder().encode(archive));
  return package;
}
