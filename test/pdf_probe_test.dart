import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ascbook/features/metadata/pdf_probe.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('reads PDF info dictionary and renders a cover', () async {
    Pdfrx.cacheDirectoryPath ??= Directory.systemTemp.path;
    final dir = await Directory.systemTemp.createTemp('ascbook_pdf_probe');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/sample.pdf');
    await file.writeAsBytes(_minimalPdf());

    final probed = await const PdfProbe().probe(file.path);

    expect(probed.metadata.title, 'Test Book');
    expect(probed.metadata.authors, ['Jane Doe']);
    expect(probed.metadata.description, 'A test');
    expect(probed.pageCount, 1);
    expect(probed.cover, isNotNull);
    expect(probed.cover!.extension, '.jpg');
    expect(probed.cover!.bytes, isNotEmpty);
  });
}

/// Builds a valid one-page PDF with an Info dictionary.
Uint8List _minimalPdf() {
  final objects = <String>[
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 300] '
        '/Contents 4 0 R /Resources << >> >>',
    '<< /Length 0 >>\nstream\n\nendstream',
    '<< /Title <FEFF005400650073007400200042006F006F006B> '
        '/Author (Jane Doe) /Subject (A test) >>',
  ];
  final buffer = StringBuffer('%PDF-1.4\n');
  final offsets = <int>[];
  for (var i = 0; i < objects.length; i++) {
    offsets.add(utf8.encode(buffer.toString()).length);
    buffer.write('${i + 1} 0 obj\n${objects[i]}\nendobj\n');
  }
  final xrefOffset = utf8.encode(buffer.toString()).length;
  buffer.write('xref\n0 ${objects.length + 1}\n');
  buffer.write('0000000000 65535 f \n');
  for (final offset in offsets) {
    buffer.write('${offset.toString().padLeft(10, '0')} 00000 n \n');
  }
  buffer.write(
    'trailer\n<< /Size ${objects.length + 1} /Root 1 0 R /Info 5 0 R >>\n'
    'startxref\n$xrefOffset\n%%EOF\n',
  );
  return Uint8List.fromList(utf8.encode(buffer.toString()));
}
