import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';
import 'package:uuid/uuid.dart';

import '../../l10n/strings.dart';
import '../annotations/book_note.dart';
import '../dictionary/dictionary_library.dart';
import '../dictionary/dictionary_lookup_sheet.dart';
import '../library/book_record.dart';
import '../library/library_repository.dart';
import '../settings/app_settings.dart';
import '../stats/reading_tracker.dart';
import 'reader_navigation_screen.dart';
import 'reader_ribbon.dart';
import 'reading_position.dart';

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
    this.repository,
    required this.onPosition,
  });

  final BookRecord book;

  /// App documents directory; the book file is resolved relative to it.
  final Directory rootDirectory;

  /// App settings; supplies the reader colors for the current app mode.
  final AppSettingsController settings;

  /// Database repository used to record reading statistics.
  final LibraryRepository? repository;

  final void Function(Map<String, Object?> positionJson, double progress)
  onPosition;

  @override
  State<PdfReaderScreen> createState() => _PdfReaderScreenState();
}

class _PdfReaderScreenState extends State<PdfReaderScreen>
    with WidgetsBindingObserver {
  final PdfViewerController _controller = PdfViewerController();
  ReadingTracker? _tracker;
  late final DictionaryLibrary _dictionaryLibrary;
  PdfDocument? _document;
  Future<List<PdfOutlineNode>>? _outline;
  int? _pageCount;
  int _pageNumber = 1;
  double _zoom = 1;
  bool _chromeVisible = false;

  ReaderColors get _colors => widget.settings.activeReaderColors;

  int get _initialPage => resumePageForPdf(widget.book);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _dictionaryLibrary = DictionaryLibrary(rootDirectory: widget.rootDirectory);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _tracker?.resume();
    } else {
      _tracker?.pause();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tracker?.dispose();
    unawaited(_dictionaryLibrary.close());
    super.dispose();
  }

  void _startTracker(int page, int? pageCount) {
    final repository = widget.repository;
    if (repository == null || _tracker != null) return;
    _tracker = ReadingTracker(repository: repository, bookId: widget.book.id);
    _tracker!.start(
      isForeground:
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
      initialPage: page,
      totalPages: pageCount,
    );
  }

  void _report(int page, int? pageCount, double zoom) {
    final pages = pageCount ?? widget.book.pageCount;
    final clampedPage = pages == null ? page : page.clamp(1, pages);
    final progress = (pages == null || pages <= 1)
        ? 0.0
        : ((clampedPage - 1) / (pages - 1)).clamp(0.0, 1.0).toDouble();
    widget.onPosition({
      'page': clampedPage,
      'pageCount': pages,
      'zoom': zoom,
    }, progress);
  }

  void _onViewerReady(PdfDocument document, PdfViewerController controller) {
    final pageCount = document.pages.length;
    final page = controller.pageNumber ?? _initialPage;
    _document = document;
    _pageCount = pageCount;
    _pageNumber = page;
    _zoom = controller.currentZoom;
    _report(page, pageCount, _zoom);
    _startTracker(page, pageCount);
  }

  void _onPageChanged(int? pageNumber) {
    if (pageNumber == null) return;
    _pageNumber = pageNumber;
    _zoom = _controller.currentZoom;
    _report(pageNumber, _pageCount, _zoom);
    _tracker?.pageChanged(pageNumber, _pageCount);
    if (mounted) setState(() {});
  }

  void _toggleChrome() {
    _tracker?.activity();
    setState(() => _chromeVisible = !_chromeVisible);
  }

  void _goToPage(int page) {
    final count = _pageCount;
    if (count == null) return;
    final target = page.clamp(1, count);
    if (target == _pageNumber) return;
    unawaited(_controller.goToPage(pageNumber: target));
  }

  Future<void> _openDictionary(String text) async {
    _tracker?.activity();
    await showDictionaryLookupSheet(
      context: context,
      library: _dictionaryLibrary,
      query: text,
    );
  }

  Future<void> _openDictionaryFromSelection(
    PdfTextSelectionDelegate selection,
  ) async {
    try {
      final text = await selection.getSelectedText();
      if (!mounted || text.trim().isEmpty) return;
      await _openDictionary(text);
    } on Object {
      if (mounted) _showSnackBar(AppStrings.dictionaryLookupFailed);
    }
  }

  void _bookmarkCurrentPage() {
    final repository = widget.repository;
    if (repository == null) return;
    final existing = repository
        .bookNotes(widget.book.id)
        .any((note) => note.isBookmark && note.page == _pageNumber);
    if (existing) {
      _showSnackBar(AppStrings.alreadyBookmarked);
      return;
    }
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final bookmark = BookNote(
      id: const Uuid().v4(),
      type: BookNoteType.bookmark.value,
      page: _pageNumber,
      positionJson: {
        'page': _pageNumber,
        'pageCount': _pageCount,
        'zoom': _zoom,
      },
      createdAt: now,
      updatedAt: now,
    );
    repository.saveBookNotes(widget.book.id, [bookmark]);
    _tracker?.activity();
    _showSnackBar(AppStrings.bookmarked);
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<List<PdfOutlineNode>> _loadOutline() {
    final existing = _outline;
    if (existing != null) return existing;
    final document = _document;
    final future = document == null
        ? Future.value(const <PdfOutlineNode>[])
        : document.loadOutline().catchError(
            (Object _) => const <PdfOutlineNode>[],
          );
    _outline = future;
    return future;
  }

  Future<void> _openContents() async {
    final outline = await _loadOutline();
    if (!mounted) return;
    if (mounted) setState(() => _chromeVisible = false);
    final pages = _pageCount ?? widget.book.pageCount;
    final progress = pages == null
        ? null
        : pages <= 1
        ? 0.0
        : ((_pageNumber - 1) / (pages - 1)).clamp(0.0, 1.0);
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ReaderNavigationScreen(
          title: AppStrings.contentsTitle,
          contents: _outlineEntries(outline),
          notes: widget.repository?.bookNotes(widget.book.id) ?? const [],
          emptyContentsMessage: AppStrings.contentsEmptyPdf,
          currentTitle:
              _outlineTitleForPage(outline, _pageNumber) ??
              AppStrings.pageNumberLabel(_pageNumber),
          currentPageLabel: pages == null
              ? null
              : AppStrings.pdfPageOf(_pageNumber, pages),
          progress: progress,
          onOpenNote: _openNote,
        ),
      ),
    );
  }

  void _openNote(BookNote note) {
    // Imported notes usually carry a page; otherwise return to the saved spot.
    var page = note.page ?? resumePageForPdf(widget.book);
    if (page < 1) page = 1;
    final pages = _pageCount ?? widget.book.pageCount;
    if (pages != null && page > pages) page = pages;
    unawaited(_controller.goToPage(pageNumber: page));
  }

  List<ContentsEntry> _outlineEntries(List<PdfOutlineNode> nodes) {
    return [
      for (final node in nodes)
        ContentsEntry(
          title: node.title.trim().isEmpty
              ? (node.dest == null
                    ? AppStrings.untitledChapter
                    : AppStrings.pageNumberLabel(node.dest!.pageNumber))
              : node.title.trim(),
          trailing: node.dest == null
              ? null
              : AppStrings.pageShort(node.dest!.pageNumber),
          selected: node.dest != null && node.dest!.pageNumber == _pageNumber,
          onTap: () {
            if (_pageCount == null) return;
            final dest = _firstOpenableOutline(node)?.dest;
            if (dest != null) unawaited(_controller.goToDest(dest));
          },
          children: _outlineEntries(node.children),
        ),
    ];
  }

  String? _outlineTitleForPage(List<PdfOutlineNode> nodes, int page) {
    String? found;
    for (final node in nodes) {
      final dest = _firstOpenableOutline(node)?.dest;
      if (dest != null && dest.pageNumber <= page) {
        final title = node.title.trim();
        if (title.isNotEmpty) found = title;
        final child = _outlineTitleForPage(node.children, page);
        if (child != null) found = child;
      }
    }
    return found;
  }

  PdfOutlineNode? _firstOpenableOutline(PdfOutlineNode node) {
    if (node.dest != null) return node;
    for (final child in node.children) {
      final found = _firstOpenableOutline(child);
      if (found != null) return found;
    }
    return null;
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
                  // pdfrx selects by default; show its Copy toolbar right
                  // after the selection on every platform, not only touch.
                  textSelectionParams: const PdfTextSelectionParams(
                    enabled: true,
                    showContextMenuAutomatically: true,
                  ),
                  customizeContextMenuItems: (params, items) {
                    final selection = params.textSelectionDelegate;
                    if (params.contextMenuFor != PdfViewerPart.selectedText ||
                        !selection.isCopyAllowed ||
                        !selection.hasSelectedText) {
                      return;
                    }
                    items.add(
                      ContextMenuButtonItem(
                        onPressed: () {
                          params.dismissContextMenu();
                          unawaited(_openDictionaryFromSelection(selection));
                        },
                        type: ContextMenuButtonType.custom,
                        label: AppStrings.dictionaryAction,
                      ),
                    );
                  },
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
                        : Text(AppStrings.pdfPageOf(_pageNumber, pageCount)),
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
                    progress: pageCount == null
                        ? null
                        : pageCount <= 1
                        ? 0.0
                        : ((_pageNumber - 1) / (pageCount - 1)).clamp(0.0, 1.0),
                    pageLabel: pageCount == null
                        ? null
                        : AppStrings.pageOf(_pageNumber, pageCount),
                    onPrevious: pageCount == null || _pageNumber <= 1
                        ? null
                        : () => _goToPage(_pageNumber - 1),
                    onNext: pageCount == null || _pageNumber >= pageCount
                        ? null
                        : () => _goToPage(_pageNumber + 1),
                    onContents: _openContents,
                    onBookmark: widget.repository == null
                        ? null
                        : _bookmarkCurrentPage,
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
