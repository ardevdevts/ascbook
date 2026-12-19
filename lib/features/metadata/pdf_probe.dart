import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:image/image.dart' as img;
import 'package:pdfium_dart/pdfium_dart.dart' as pdfium;
import 'package:pdfrx/pdfrx.dart';

import '../../l10n/strings.dart';
import 'book_metadata.dart';
import 'metadata_probe.dart';

/// Reads PDF metadata with PDFium and renders page 1 as the cover.
class PdfProbe implements MetadataProbe {
  const PdfProbe();

  static const _coverWidth = 400;

  @override
  Future<ProbedBook> probe(String filePath, {String? password}) async {
    await pdfrxFlutterInitialize();
    final PdfDocument document;
    try {
      document = await PdfDocument.openFile(
        filePath,
        useProgressiveLoading: true,
        passwordProvider: password == null
            ? null
            : createSimplePasswordProvider(password),
      );
    } on PdfPasswordException {
      if (password == null) {
        throw const MetadataProbeException(
          AppStrings.passwordProtectedPdf,
          needsPassword: true,
        );
      }
      throw const MetadataProbeException(
        AppStrings.pdfPasswordIncorrect,
        wrongPassword: true,
      );
    }

    try {
      final info = await _readInfoDictionary(document);
      final title = normalizeText(info['Title']);
      final authors = _splitAuthors(info['Author']);
      final keywords = normalizeText(info['Keywords']);

      BookCover? cover;
      if (document.pages.isNotEmpty) {
        cover = await _renderFirstPageCover(document.pages.first);
      }

      return ProbedBook(
        metadata: BookMetadata(
          title: title,
          authors: authors,
          description: normalizeText(info['Subject']),
          subjects: keywords == null
              ? const []
              : [
                  for (final part in keywords.split(RegExp(r'[,;]')))
                    if (normalizeText(part) != null) part.trim(),
                ],
        ),
        cover: cover,
        pageCount: document.pages.length,
      );
    } finally {
      await document.dispose();
    }
  }

  Future<Map<String, String>> _readInfoDictionary(PdfDocument document) {
    return document.useNativeDocumentHandle((handle) {
      final lib = pdfium.getPdfium();
      final doc = Pointer<pdfium.fpdf_document_t__>.fromAddress(handle);
      final values = <String, String>{};
      for (final tag in const [
        'Title',
        'Author',
        'Subject',
        'Keywords',
        'Creator',
        'Producer',
        'CreationDate',
      ]) {
        final value = _readMetaText(lib, doc, tag);
        if (value != null) values[tag] = value;
      }
      return values;
    });
  }

  /// Calls `FPDF_GetMetaText`. The result is UTF-16LE with a trailing NUL.
  String? _readMetaText(
    pdfium.PDFium lib,
    pdfium.FPDF_DOCUMENT document,
    String tag,
  ) {
    final tagPtr = tag.toNativeUtf8(allocator: calloc);
    try {
      final tagString = tagPtr.cast<Char>();
      final length = lib.FPDF_GetMetaText(document, tagString, nullptr, 0);
      if (length <= 2) return null;
      final buffer = calloc<Uint8>(length);
      try {
        final written = lib.FPDF_GetMetaText(
          document,
          tagString,
          buffer.cast<Void>(),
          length,
        );
        if (written <= 2) return null;
        final bytes = buffer.asTypedList(written);
        final units = <int>[];
        for (var i = 0; i + 1 < bytes.length; i += 2) {
          final unit = bytes[i] | (bytes[i + 1] << 8);
          if (unit == 0) break;
          units.add(unit);
        }
        return normalizeText(String.fromCharCodes(units));
      } finally {
        calloc.free(buffer);
      }
    } finally {
      calloc.free(tagPtr);
    }
  }

  List<String> _splitAuthors(String? raw) {
    final value = normalizeText(raw);
    if (value == null) return const [];
    return [
      for (final part in value.split(
        RegExp(r';|\n|\band\b', caseSensitive: false),
      ))
        if (normalizeText(part) != null) part.trim(),
    ];
  }

  Future<BookCover?> _renderFirstPageCover(PdfPage page) async {
    if (page.width <= 0 || page.height <= 0) return null;
    final width = _coverWidth;
    final height = (width * page.height / page.width).round().clamp(1, 10000);
    final rendered = await page.render(
      width: width,
      height: height,
      fullWidth: page.width,
      fullHeight: page.height,
      backgroundColor: 0xFFFFFFFF,
    );
    if (rendered == null) return null;
    try {
      final image = img.Image.fromBytes(
        width: rendered.width,
        height: rendered.height,
        bytes: rendered.pixels.buffer,
        order: img.ChannelOrder.bgra,
      );
      final jpg = img.encodeJpg(image, quality: 85);
      return BookCover(bytes: jpg, extension: '.jpg', source: 'rendered');
    } finally {
      rendered.dispose();
    }
  }
}
