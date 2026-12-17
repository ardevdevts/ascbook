import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

import '../../l10n/strings.dart';
import '../library/book_record.dart';

/// Opens one PDF with the `pdfrx` engine.
///
/// Position is saved as page number plus zoom in [BookRecord.positionJson].
/// Progress is the content fraction `(page - 1) / (pages - 1)`, clamped for
/// single-page files (see docs/09 §5).
class PdfReaderScreen extends StatefulWidget {
  const PdfReaderScreen({
    super.key,
    required this.book,
    required this.rootDirectory,
    required this.onPosition,
  });

  final BookRecord book;

  /// App documents directory; the book file is resolved relative to it.
  final Directory rootDirectory;

  final void Function(Map<String, Object?> positionJson, double progress)
  onPosition;

  @override
  State<PdfReaderScreen> createState() => _PdfReaderScreenState();
}

class _PdfReaderScreenState extends State<PdfReaderScreen> {
  final PdfViewerController _controller = PdfViewerController();
  int? _pageCount;
  int _pageNumber = 1;
  double _zoom = 1;

  int get _initialPage {
    final saved = widget.book.positionJson;
    final page = saved?['page'];
    if (page is int && page >= 1) return page;
    return 1;
  }

  void _report(int page, int? pageCount, double zoom) {
    final pages = pageCount ?? widget.book.pageCount;
    final clampedPage = pages == null ? page : page.clamp(1, pages);
    final progress = (pages == null || pages <= 1)
        ? 0.0
        : ((clampedPage - 1) / (pages - 1)).clamp(0.0, 1.0).toDouble();
    widget.onPosition(
      {'page': clampedPage, 'pageCount': pages, 'zoom': zoom},
      progress,
    );
  }

  void _onViewerReady(PdfDocument document, PdfViewerController controller) {
    final pageCount = document.pages.length;
    final page = controller.pageNumber ?? _initialPage;
    _pageCount = pageCount;
    _pageNumber = page;
    _zoom = controller.currentZoom;
    _report(page, pageCount, _zoom);
  }

  void _onPageChanged(int? pageNumber) {
    if (pageNumber == null) return;
    _pageNumber = pageNumber;
    _zoom = _controller.currentZoom;
    _report(pageNumber, _pageCount, _zoom);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final path = p.join(
      widget.rootDirectory.path,
      widget.book.fileRelativePath,
    );
    final pageCount = _pageCount;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.book.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (pageCount != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  AppStrings.pdfPageOf(_pageNumber, pageCount),
                ),
              ),
            ),
        ],
      ),
      body: PdfViewer.file(
        path,
        controller: _controller,
        initialPageNumber: _initialPage,
        params: PdfViewerParams(
          onViewerReady: _onViewerReady,
          onPageChanged: _onPageChanged,
        ),
      ),
    );
  }
}
