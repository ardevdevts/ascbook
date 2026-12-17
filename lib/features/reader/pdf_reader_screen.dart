import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

import '../../l10n/strings.dart';
import '../library/book_record.dart';
import '../settings/app_settings.dart';
import 'reader_ribbon.dart';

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
    required this.settings,
    required this.onPosition,
  });

  final BookRecord book;

  /// App documents directory; the book file is resolved relative to it.
  final Directory rootDirectory;

  /// App settings; supplies the reader colors for the current app mode.
  final AppSettingsController settings;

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
  bool _chromeVisible = false;

  ReaderColors get _colors => widget.settings.activeReaderColors;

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

  void _toggleChrome() {
    setState(() => _chromeVisible = !_chromeVisible);
  }

  Future<void> _openThemeDrawer() async {
    await showReaderThemeDrawer(context, settings: widget.settings);
    if (!mounted) return;
    setState(() => _chromeVisible = false);
  }

  Future<void> _openLayoutDrawer() async {
    await showReaderLayoutDrawer(
      context,
      isEpub: false,
      mode: 'single',
      margin: 24,
      onModeChanged: (_) {},
      onMarginChanged: (_) {},
    );
    if (mounted) setState(() => _chromeVisible = false);
  }

  Future<void> _openFontDrawer() async {
    await showReaderFontDrawer(
      context,
      isEpub: false,
      settings: widget.settings,
      onChanged: () {},
    );
    if (mounted) setState(() => _chromeVisible = false);
  }

  @override
  Widget build(BuildContext context) {
    final path = p.join(
      widget.rootDirectory.path,
      widget.book.fileRelativePath,
    );
    final pageCount = _pageCount;
    final colors = _colors;
    return Scaffold(
      backgroundColor: colors.backgroundColor,
      body: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _toggleChrome,
              child: PdfViewer.file(
                path,
                controller: _controller,
                initialPageNumber: _initialPage,
                params: PdfViewerParams(
                  backgroundColor: colors.backgroundColor,
                  onViewerReady: _onViewerReady,
                  onPageChanged: _onPageChanged,
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              ignoring: !_chromeVisible,
              child: AnimatedSlide(
                offset: _chromeVisible ? Offset.zero : const Offset(0, -1.2),
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                child: AnimatedOpacity(
                  opacity: _chromeVisible ? 1 : 0,
                  duration: const Duration(milliseconds: 150),
                  child: ReaderTopBar(
                    colors: colors,
                    title: widget.book.title,
                    trailing: pageCount == null
                        ? null
                        : Text(
                            AppStrings.pdfPageOf(_pageNumber, pageCount),
                          ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              ignoring: !_chromeVisible,
              child: AnimatedSlide(
                offset: _chromeVisible ? Offset.zero : const Offset(0, 1.2),
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                child: AnimatedOpacity(
                  opacity: _chromeVisible ? 1 : 0,
                  duration: const Duration(milliseconds: 150),
                  child: ReaderBottomBar(
                    colors: colors,
                    onTheme: _openThemeDrawer,
                    onLayout: _openLayoutDrawer,
                    onFont: _openFontDrawer,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
