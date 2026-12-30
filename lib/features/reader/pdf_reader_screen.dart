import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';
import 'package:uuid/uuid.dart';

import '../../core/device_controls.dart';
import '../../core/m3_motion.dart';
import '../../l10n/strings.dart';
import '../annotations/book_note.dart';
import '../dictionary/dictionary_library.dart';
import '../dictionary/dictionary_lookup_sheet.dart';
import '../library/book_record.dart';
import '../library/library_repository.dart';
import '../library/pdf_password_dialog.dart';
import '../settings/app_settings.dart';
import '../stats/reading_pace.dart';
import '../stats/reading_tracker.dart';
import '../tts/speech_engine.dart';
import '../tts/tts_controller.dart';
import '../tts/tts_sources.dart';
import 'reader_gesture_layer.dart';
import 'reader_gestures.dart';
import 'reader_navigation_screen.dart';
import 'reader_quick_actions_sheet.dart';
import 'reader_ribbon.dart';
import 'reader_tts_bar.dart';
import 'reading_position.dart';

const int _pdfImageCacheBudgetBytes = 48 << 20;
const double _pdfMaxRenderDimension = 2600;

/// Opens one PDF with the `pdfrx` engine.
///
/// Position is saved as page number plus zoom in [BookRecord.positionJson].
/// Progress is the content fraction `(page - 1) / (pages - 1)`, clamped for
/// (see docs/04-readers.md).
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

  /// App settings; supplies the reader colors for the current reader mode.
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
  final PdfImageCacheBudget _imageBudget = PdfImageCacheBudget(
    maximumBytes: _pdfImageCacheBudgetBytes,
  );
  Timer? _chromeTimer;
  Timer? _reportTimer;
  bool _listeningToController = false;
  ReadingTracker? _tracker;
  late final DictionaryLibrary _dictionaryLibrary;
  PdfDocument? _document;
  Future<List<PdfOutlineNode>>? _outline;
  int? _pageCount;
  int _pageNumber = 1;
  double _zoom = 1;
  bool _chromeVisible = true;
  bool _keepAwake = true;
  String? _pdfPassword;
  int _passwordAttempt = 0;
  bool _promptingPassword = false;
  bool _pagedMode = false;
  BookReadingPace? _pace;
  Timer? _paceTimer;
  List<int> _chapterStartPages = const [];
  bool _outlineLoaded = false;
  TtsController? _tts;
  bool _ttsNavigating = false;
  late final ReaderGestureController _gestureController;

  ReaderColors get _colors =>
      widget.settings.activeReaderColorsFor(widget.book.id);

  ReadingPrefs get _readingPrefs =>
      widget.settings.readingPrefsFor(widget.book.id);

  int get _initialPage => resumePageForPdf(widget.book);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
    _dictionaryLibrary = DictionaryLibrary(rootDirectory: widget.rootDirectory);
    unawaited(_dictionaryLibrary.prewarm());
    final reading = _readingPrefs;
    _keepAwake = reading.keepAwake;
    _pagedMode = widget.book.positionJson?['paging'] == 'paged';
    widget.settings.addListener(_onSettingsChanged);
    _gestureController = ReaderGestureController(
      settings: widget.settings,
      bookId: widget.book.id,
    );
    unawaited(_gestureController.init());
    _tts = TtsController(onEnded: _onTtsEnded, onNotice: _onTtsNotice)
      ..addListener(_onTtsChanged);
    unawaited(setKeepAwake(_keepAwake));
    unawaited(setReaderFullscreen(true));
    unawaited(applyReadingOrientation(reading.orientation));
    _refreshPace();
    _paceTimer = Timer.periodic(paceRefreshInterval, (_) {
      if (!mounted) return;
      _refreshPace();
      setState(() {});
    });
  }

  void _refreshPace() {
    final repository = widget.repository;
    if (repository == null) return;
    _pace = estimateBookPace(
      events: repository.readingEvents(
        bookId: widget.book.id,
        startTime: paceWindowStartSeconds(),
      ),
      format: 'pdf',
    );
  }

  bool get _isForeground {
    final state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  }

  void _onSettingsChanged() {
    if (!mounted) return;
    final reading = _readingPrefs;
    if (reading.keepAwake != _keepAwake) {
      _keepAwake = reading.keepAwake;
      unawaited(setKeepAwake(_keepAwake && _isForeground));
    }
    setState(() {});
    _scheduleAutoHide();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _tracker?.resume();
      _refreshPace();
      if (mounted) setState(() {});
      if (_keepAwake) unawaited(setKeepAwake(true));
      unawaited(setReaderFullscreen(true));
      unawaited(_gestureController.resumeDeviceControls());
    } else {
      _tracker?.pause();
      unawaited(setKeepAwake(false));
      unawaited(_gestureController.pauseDeviceControls());
    }
  }

  @override
  void dispose() {
    _chromeTimer?.cancel();
    _reportTimer?.cancel();
    _paceTimer?.cancel();
    if (_listeningToController) {
      _controller.removeListener(_onControllerChanged);
      _listeningToController = false;
    }
    _gestureController.dispose();
    widget.settings.removeListener(_onSettingsChanged);
    unawaited(setKeepAwake(false));
    unawaited(setReaderFullscreen(false));
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    WidgetsBinding.instance.removeObserver(this);
    _tracker?.dispose();
    final tts = _tts;
    _tts = null;
    tts?.removeListener(_onTtsChanged);
    tts?.dispose();
    unawaited(_dictionaryLibrary.close());
    _imageBudget.dispose();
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
      'paging': _pagedMode ? 'paged' : 'continuous',
    }, progress);
  }

  void _togglePaging() {
    _tracker?.activity();
    setState(() => _pagedMode = !_pagedMode);
    _report(_pageNumber, _pageCount, _zoom);
    _scheduleAutoHide();
  }

  void _onTtsChanged() {
    if (mounted) setState(() {});
  }

  void _onTtsEnded(TtsEndReason reason) {
    if (!mounted) return;
    _showSnackBar(
      reason == TtsEndReason.endOfBook
          ? AppStrings.speechEnded
          : AppStrings.listenNoTextLayer,
    );
  }

  void _onTtsNotice(TtsNotice notice) {
    if (!mounted) return;
    final message = switch (notice) {
      TtsNotice.voiceUnavailable => AppStrings.speechVoiceUnavailable,
    };
    _showSnackBar(message);
  }

  Future<void> _startListening() async {
    final tts = _tts;
    if (tts == null) return;
    if (!ttsPlatformSupported) {
      _showSnackBar(AppStrings.listenUnavailablePlatform);
      return;
    }
    if (_document == null) {
      _showSnackBar(AppStrings.listenNoText);
      return;
    }
    _hideChrome();
    await tts.start(
      settings: widget.settings.tts,
      sourceFactory: _createTtsSource,
    );
    final error = tts.error;
    if (error != null && mounted) _showSnackBar(speechErrorMessage(error));
  }

  Future<TtsSource?> _createTtsSource(
    TtsSettings settings,
    TtsUtterance? from,
  ) async {
    final document = _document;
    if (document == null) return null;
    final token = from?.token;
    final startPage = token is PdfSentenceRange ? token.page : _pageNumber;
    return PdfTtsSource(
      document: document,
      startPage: startPage,
      onPage: (page) {
        if (!mounted) return;
        _ttsNavigating = true;
        unawaited(
          _controller.goToPage(pageNumber: page).whenComplete(() {
            Future<void>.delayed(const Duration(milliseconds: 400), () {
              _ttsNavigating = false;
            });
          }),
        );
      },
      onEmptyPage: () {
        if (mounted) _showSnackBar(AppStrings.listenNoTextLayer);
      },
    );
  }

  Future<void> _openTtsSheet() async {
    await showTtsSheet(context, settings: widget.settings, controller: _tts);
    if (!mounted) return;
    _hideChrome();
  }

  void _onViewerReady(PdfDocument document, PdfViewerController controller) {
    final pageCount = document.pages.length;
    final page = controller.pageNumber ?? _initialPage;
    _document = document;
    _pageCount = pageCount;
    _pageNumber = page;
    _zoom = controller.currentZoom;
    if (!_listeningToController) {
      _controller.addListener(_onControllerChanged);
      _listeningToController = true;
    }
    _refreshPace();
    unawaited(_loadChapterStarts());
    _report(page, pageCount, _zoom);
    _startTracker(page, pageCount);
    _scheduleAutoHide();
  }

  void _onPageChanged(int? pageNumber) {
    if (pageNumber == null) return;
    _reportTimer?.cancel();
    _reportTimer = null;
    _pageNumber = pageNumber;
    _zoom = _controller.currentZoom;
    _report(pageNumber, _pageCount, _zoom);
    _tracker?.pageChanged(pageNumber, _pageCount);
    if (_tts?.isActive == true && !_ttsNavigating) {
      unawaited(_tts!.jumpToVisible());
    }
    if (mounted) setState(() {});
  }

  void _onControllerChanged() {
    if (!mounted || !_controller.isReady) return;
    final zoom = _controller.currentZoom;
    final page = _controller.pageNumber ?? _pageNumber;
    var changed = false;
    if (page != _pageNumber) {
      _pageNumber = page;
      changed = true;
    }
    if ((zoom - _zoom).abs() > 0.0001) {
      _zoom = zoom;
      changed = true;
      _reportTimer?.cancel();
      _reportTimer = Timer(const Duration(milliseconds: 250), () {
        _reportTimer = null;
        if (mounted) _report(_pageNumber, _pageCount, _zoom);
      });
    }
    if (changed) setState(() {});
  }

  bool _isEditingText() {
    final context = FocusManager.instance.primaryFocus?.context;
    if (context == null) return false;
    if (context.widget is EditableText) return true;
    var editing = false;
    context.visitAncestorElements((element) {
      if (element.widget is EditableText) editing = true;
      return !editing;
    });
    return editing;
  }

  bool _onHardwareKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return false;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      if (!_chromeVisible) return false;
      _hideChrome();
      return true;
    }
    if (_isEditingText()) return false;
    final keyboard = HardwareKeyboard.instance;
    final previous =
        key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.pageUp ||
        (key == LogicalKeyboardKey.space && keyboard.isShiftPressed);
    final next =
        key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.pageDown ||
        (key == LogicalKeyboardKey.space && !keyboard.isShiftPressed);
    if (previous) {
      final count = _pageCount;
      if (count != null && _pageNumber > 1) {
        _tracker?.activity();
        _goToPage(_pageNumber - 1);
        _scheduleAutoHide();
      }
      return true;
    }
    if (next) {
      final count = _pageCount;
      if (count != null && _pageNumber < count) {
        _tracker?.activity();
        _goToPage(_pageNumber + 1);
        _scheduleAutoHide();
      }
      return true;
    }
    if (_pageCount == null) return false;
    if (key == LogicalKeyboardKey.minus ||
        key == LogicalKeyboardKey.numpadSubtract) {
      unawaited(_zoomOut());
      return true;
    }
    if (key == LogicalKeyboardKey.equal ||
        key == LogicalKeyboardKey.add ||
        key == LogicalKeyboardKey.numpadAdd) {
      unawaited(_zoomIn());
      return true;
    }
    if (key == LogicalKeyboardKey.digit0 &&
        (keyboard.isControlPressed || keyboard.isMetaPressed)) {
      unawaited(_fitPage());
      return true;
    }
    if (key == LogicalKeyboardKey.digit1 &&
        (keyboard.isControlPressed || keyboard.isMetaPressed)) {
      unawaited(_fitWidth());
      return true;
    }
    return false;
  }

  void _toggleChrome() {
    if (_chromeVisible) {
      _hideChrome();
    } else {
      _showChrome();
    }
  }

  void _showChrome() {
    _tracker?.activity();
    if (mounted) setState(() => _chromeVisible = true);
    _scheduleAutoHide();
  }

  void _scheduleAutoHide() {
    _chromeTimer?.cancel();
    _chromeTimer = null;
    if (!_chromeVisible) return;
    final seconds = _readingPrefs.autoHideSeconds;
    if (seconds <= 0) return;
    _chromeTimer = Timer(Duration(seconds: seconds), () {
      _chromeTimer = null;
      if (mounted) setState(() => _chromeVisible = false);
    });
  }

  void _hideChrome() {
    _chromeTimer?.cancel();
    _chromeTimer = null;
    if (_chromeVisible && mounted) setState(() => _chromeVisible = false);
  }

  void _goToPage(int page) {
    final count = _pageCount;
    if (count == null) return;
    final target = page.clamp(1, count);
    if (target == _pageNumber) return;
    unawaited(_controller.goToPage(pageNumber: target));
  }

  Future<void> _zoomIn() async {
    if (_pageCount == null) return;
    _tracker?.activity();
    await _controller.zoomUp();
    if (mounted) _scheduleAutoHide();
  }

  Future<void> _zoomOut() async {
    if (_pageCount == null) return;
    _tracker?.activity();
    await _controller.zoomDown();
    if (mounted) _scheduleAutoHide();
  }

  Future<void> _fitWidth() async {
    if (_pageCount == null || !_controller.isReady) return;
    final matrix = _controller.calcMatrixFitWidthForPage(
      pageNumber: _pageNumber,
    );
    if (matrix == null) return;
    _tracker?.activity();
    await _controller.goTo(matrix);
    if (mounted) _scheduleAutoHide();
  }

  Future<void> _fitPage() async {
    if (_pageCount == null || !_controller.isReady) return;
    final matrix = _controller.calcMatrixForFit(pageNumber: _pageNumber);
    if (matrix == null) return;
    _tracker?.activity();
    await _controller.goTo(matrix);
    if (mounted) _scheduleAutoHide();
  }

  Future<void> _promptPageJump() async {
    final count = _pageCount;
    if (count == null) return;
    _tracker?.activity();
    final page = await showDialog<int>(
      context: context,
      builder: (_) =>
          _PageJumpDialog(pageCount: count, initialPage: _pageNumber),
    );
    if (page == null || !mounted) return;
    _goToPage(page);
    _scheduleAutoHide();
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
    _scheduleAutoHide();
    _showSnackBar(AppStrings.bookmarked);
  }

  void _applyNoteChange(BookNote updated) {
    widget.repository?.saveBookNotes(widget.book.id, [updated]);
    _tracker?.activity();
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
    _updateChapterStarts(outline);
    _hideChrome();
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
          onUpdateNote: widget.repository == null ? null : _applyNoteChange,
          onDeleteNote: widget.repository == null ? null : _applyNoteChange,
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

  Future<void> _loadChapterStarts() async {
    final outline = await _loadOutline();
    if (!mounted) return;
    _updateChapterStarts(outline);
  }

  void _updateChapterStarts(List<PdfOutlineNode> outline) {
    final starts = <int>{};
    void visit(List<PdfOutlineNode> nodes) {
      for (final node in nodes) {
        final page = node.dest?.pageNumber;
        if (page != null && page > 0) starts.add(page);
        visit(node.children);
      }
    }

    visit(outline);
    final sorted = starts.toList()..sort();
    if (!mounted) return;
    setState(() {
      _chapterStartPages = sorted;
      _outlineLoaded = true;
    });
  }

  int? _pagesLeftInChapter(int? pageCount) {
    if (pageCount == null || !_outlineLoaded) return null;
    return remainingPagesInChapter(
      page: _pageNumber,
      pageCount: pageCount,
      chapterStartPages: _chapterStartPages,
    );
  }

  ReaderGestureSettings get _gestureSettings => widget.settings.readerGestures;

  void _handleReaderTap(Offset localPosition, double width) {
    final prefs = _gestureSettings;
    if (!prefs.enabled) {
      _toggleChrome();
      return;
    }
    final gesture = switch (readerTapZoneFor(localPosition.dx, width)) {
      ReaderTapZone.left => ReaderGesture.tapLeft,
      ReaderTapZone.center => ReaderGesture.tapCenter,
      ReaderTapZone.right => ReaderGesture.tapRight,
    };
    _runGestureAction(prefs.actionFor(gesture));
  }

  void _runGestureAction(ReaderGestureAction action) {
    switch (action) {
      case ReaderGestureAction.none:
        break;
      case ReaderGestureAction.previousPage:
        _stepPage(-1);
      case ReaderGestureAction.nextPage:
        _stepPage(1);
      case ReaderGestureAction.toggleChrome:
        _toggleChrome();
      case ReaderGestureAction.bookmark:
        _bookmarkCurrentPage();
      case ReaderGestureAction.contents:
        unawaited(_openContents());
      case ReaderGestureAction.search:
        _showSnackBar(AppStrings.readerActionUnavailable);
      case ReaderGestureAction.readAloud:
        unawaited(_toggleGestureListening());
      case ReaderGestureAction.quickActions:
      case ReaderGestureAction.brightness:
      case ReaderGestureAction.volume:
        unawaited(_openQuickActions());
    }
  }

  void _stepPage(int direction) {
    final count = _pageCount;
    if (count == null) return;
    final target = _pageNumber + direction;
    if (target < 1 || target > count) return;
    _tracker?.activity();
    _goToPage(target);
    _scheduleAutoHide();
  }

  Future<void> _toggleGestureListening() async {
    final tts = _tts;
    if (tts == null) return;
    if (tts.isActive) {
      await tts.stop();
      return;
    }
    await _startListening();
  }

  Future<void> _openQuickActions() async {
    _hideChrome();
    await showReaderQuickActionsSheet(
      context,
      settings: widget.settings,
      gestures: _gestureController,
      onBookmark: widget.repository == null ? null : _bookmarkCurrentPage,
      onContents: _openContents,
      onReadAloud: () => unawaited(_toggleGestureListening()),
    );
  }

  Future<void> _openThemeDrawer() async {
    await showReaderThemeDrawer(
      context,
      settings: widget.settings,
      bookId: widget.book.id,
    );
    _hideChrome();
  }

  Future<void> _promptPassword() async {
    if (_promptingPassword || !mounted) return;
    _promptingPassword = true;
    final password = await showPdfPasswordDialog(
      context,
      errorText: _passwordAttempt > 0 ? AppStrings.pdfPasswordIncorrect : null,
    );
    _promptingPassword = false;
    if (!mounted || password == null) return;
    setState(() {
      _pdfPassword = password;
      _passwordAttempt++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final path = p.join(
      widget.rootDirectory.path,
      widget.book.fileRelativePath,
    );
    final pageCount = _pageCount;
    final colors = _colors;
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final ttsActive = _tts?.isActive == true;
    final pdfProgress = pageCount == null
        ? null
        : pageCount <= 1
        ? 0.0
        : ((_pageNumber - 1) / (pageCount - 1)).clamp(0.0, 1.0).toDouble();
    final pace = _pace;
    final timeLeftMinutes =
        pace == null || pdfProgress == null || pageCount == null
        ? null
        : estimatedTimeLeftMinutes(
            format: 'pdf',
            progress: pdfProgress,
            pageCount: pageCount,
            pace: pace,
          );
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final animate = !reduceMotion;
    return Scaffold(
      backgroundColor: colors.backgroundColor,
      body: Stack(
        children: [
          Positioned.fill(
            child: Padding(
              padding: EdgeInsets.only(
                top: topInset,
                bottom:
                    bottomInset +
                    readerStatusBarTotalHeight +
                    (ttsActive ? readerTtsBarTotalHeight : 0),
              ),
              child: LayoutBuilder(
                builder: (layoutContext, constraints) {
                  final prefs = _gestureSettings;
                  Widget viewer = PdfViewer.file(
                    path,
                    key: ValueKey('pdf-viewer-$_passwordAttempt'),
                    controller: _controller,
                    initialPageNumber: _initialPage,
                    passwordProvider: _pdfPassword == null
                        ? null
                        : createSimplePasswordProvider(_pdfPassword),
                    params: PdfViewerParams(
                      backgroundColor: colors.backgroundColor,
                      imageCacheBudget: _imageBudget,
                      maxImageBytesCachedOnMemory: _pdfImageCacheBudgetBytes,
                      verticalCacheExtent: 0.5,
                      horizontalCacheExtent: 0.5,
                      getPageRenderingScale:
                          (context, page, controller, estimatedScale) {
                            final width = page.width * estimatedScale;
                            final height = page.height * estimatedScale;
                            if (width > _pdfMaxRenderDimension ||
                                height > _pdfMaxRenderDimension) {
                              return math.min(
                                _pdfMaxRenderDimension / page.width,
                                _pdfMaxRenderDimension / page.height,
                              );
                            }
                            return estimatedScale;
                          },
                      onGeneralTap: (context, controller, details) {
                        if (details.type != PdfViewerGeneralTapType.tap) {
                          return false;
                        }
                        _handleReaderTap(
                          details.localPosition,
                          constraints.maxWidth,
                        );
                        return true;
                      },
                      paging: _pagedMode
                          ? PdfPaging(
                              duration: reduceMotion
                                  ? Duration.zero
                                  : const Duration(milliseconds: 250),
                            )
                          : null,
                      layoutStrategy: _pagedMode
                          ? const SequentialPagesLayout(fitMode: PdfFitMode.fit)
                          : const SequentialPagesLayout(),
                      onViewerReady: _onViewerReady,
                      onPageChanged: _onPageChanged,
                      errorBannerBuilder:
                          (context, error, stackTrace, documentRef) {
                            if (error is PdfPasswordException) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                unawaited(_promptPassword());
                              });
                              return Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Text(
                                    _passwordAttempt > 0
                                        ? AppStrings.pdfPasswordIncorrect
                                        : AppStrings.passwordProtectedPdf,
                                    textAlign: TextAlign.center,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                          color: colors.foregroundColor,
                                        ),
                                  ),
                                ),
                              );
                            }
                            return Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  AppStrings.readerFailed,
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(color: colors.foregroundColor),
                                ),
                              ),
                            );
                          },
                      // pdfrx selects by default; show its Copy toolbar right
                      // after the selection on every platform, not only touch.
                      textSelectionParams: const PdfTextSelectionParams(
                        enabled: true,
                        showContextMenuAutomatically: true,
                      ),
                      customizeContextMenuItems: (params, items) {
                        final selection = params.textSelectionDelegate;
                        if (params.contextMenuFor !=
                                PdfViewerPart.selectedText ||
                            !selection.isCopyAllowed ||
                            !selection.hasSelectedText) {
                          return;
                        }
                        items.add(
                          ContextMenuButtonItem(
                            onPressed: () {
                              params.dismissContextMenu();
                              unawaited(
                                _openDictionaryFromSelection(selection),
                              );
                            },
                            type: ContextMenuButtonType.custom,
                            label: AppStrings.dictionaryAction,
                          ),
                        );
                      },
                    ),
                  );
                  if (!prefs.enabled) return viewer;
                  final swipesEnabled =
                      (_pagedMode || _zoom <= 1.05) &&
                      (prefs.actionFor(ReaderGesture.swipeLeft) !=
                              ReaderGestureAction.none ||
                          prefs.actionFor(ReaderGesture.swipeRight) !=
                              ReaderGestureAction.none);
                  if (swipesEnabled) {
                    viewer = ReaderRawSwipeDetector(
                      onSwipe: (direction) {
                        final gesture = direction == ReaderSwipeDirection.left
                            ? ReaderGesture.swipeLeft
                            : ReaderGesture.swipeRight;
                        _runGestureAction(prefs.actionFor(gesture));
                      },
                      child: viewer,
                    );
                  }
                  return ReaderGestureLayer(
                    controller: _gestureController,
                    enabled: prefs.enabled,
                    onAction: _runGestureAction,
                    showControlOverlay: false,
                    child: viewer,
                  );
                },
              ),
            ),
          ),
          if (pageCount != null && _readingPrefs.dimLevel > 0)
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: _readingPrefs.dimLevel),
                ),
              ),
            ),
          Positioned.fill(
            child: IgnorePointer(
              child: ReaderQuickControlOverlay(controller: _gestureController),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              ignoring: !_chromeVisible,
              child: SpringSlide(
                offset: _chromeVisible ? Offset.zero : const Offset(0, -1.2),
                spring: M3Motion.spatialFast,
                animate: animate,
                child: SpringFade(
                  opacity: _chromeVisible ? 1 : 0,
                  spring: M3Motion.effectsFast,
                  animate: animate,
                  child: ReaderTopBar(
                    colors: colors,
                    title: widget.book.title,
                    onBookmark: widget.repository == null
                        ? null
                        : _bookmarkCurrentPage,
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
            bottom: readerStatusBarTotalHeight,
            child: IgnorePointer(
              ignoring: !_chromeVisible,
              child: SpringAnimated(
                value: ttsActive ? readerTtsBarTotalHeight : 0,
                spring: M3Motion.spatialDefault,
                animate: animate,
                builder: (context, ttsOffset, child) => Padding(
                  padding: EdgeInsets.only(
                    bottom: ttsOffset.clamp(0.0, double.infinity),
                  ),
                  child: child,
                ),
                child: SpringSlide(
                  offset: _chromeVisible ? Offset.zero : const Offset(0, 1.2),
                  spring: M3Motion.spatialFast,
                  animate: animate,
                  child: SpringFade(
                    opacity: _chromeVisible ? 1 : 0,
                    spring: M3Motion.effectsFast,
                    animate: animate,
                    child: ReaderBottomBar(
                      colors: colors,
                      progress: pageCount == null
                          ? null
                          : pageCount <= 1
                          ? 0.0
                          : ((_pageNumber - 1) / (pageCount - 1)).clamp(
                              0.0,
                              1.0,
                            ),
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
                      onQuickActions: () => unawaited(_openQuickActions()),
                      onListen: ttsActive
                          ? null
                          : () => unawaited(_startListening()),
                      onTheme: _openThemeDrawer,
                      onZoomOut: pageCount == null
                          ? null
                          : () => unawaited(_zoomOut()),
                      onZoomIn: pageCount == null
                          ? null
                          : () => unawaited(_zoomIn()),
                      onFitWidth: pageCount == null
                          ? null
                          : () => unawaited(_fitWidth()),
                      onFitPage: pageCount == null
                          ? null
                          : () => unawaited(_fitPage()),
                      onPageJump: pageCount == null
                          ? null
                          : () => unawaited(_promptPageJump()),
                      onTogglePaging: _togglePaging,
                      pagedMode: _pagedMode,
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (ttsActive)
            Positioned(
              left: 0,
              right: 0,
              bottom: readerStatusBarTotalHeight,
              child: SpringSlide(
                offset: Offset.zero,
                initialOffset: const Offset(0, 1),
                spring: M3Motion.spatialDefault,
                animate: animate,
                child: ReaderTtsBar(
                  colors: colors,
                  controller: _tts!,
                  onSettings: _openTtsSheet,
                ),
              ),
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: ReaderStatusBar(
              colors: colors,
              settings: widget.settings,
              timeLeft: timeLeftMinutes == null
                  ? null
                  : formatTimeLeftMinutes(timeLeftMinutes),
              pagesLeft: _pagesLeftInChapter(pageCount),
              progress: pdfProgress,
            ),
          ),
        ],
      ),
    );
  }
}

class _PageJumpDialog extends StatefulWidget {
  const _PageJumpDialog({required this.pageCount, required this.initialPage});

  final int pageCount;
  final int initialPage;

  @override
  State<_PageJumpDialog> createState() => _PageJumpDialogState();
}

class _PageJumpDialogState extends State<_PageJumpDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    final text = '${widget.initialPage}';
    _controller = TextEditingController(text: text)
      ..selection = TextSelection(baseOffset: 0, extentOffset: text.length);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = int.tryParse(_controller.text.trim());
    if (value == null || value < 1 || value > widget.pageCount) {
      setState(() => _error = AppStrings.pageJumpRange(widget.pageCount));
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(AppStrings.goToPageTitle),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.go,
        decoration: InputDecoration(
          hintText: AppStrings.pageNumberHint,
          errorText: _error,
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(AppStrings.cancel),
        ),
        TextButton(onPressed: _submit, child: const Text(AppStrings.go)),
      ],
    );
  }
}
