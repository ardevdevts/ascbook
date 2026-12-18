import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:galley/galley.dart';
import 'package:path/path.dart' as p;

import '../../l10n/strings.dart';
import '../annotations/book_note.dart';
import '../library/book_record.dart';
import '../library/library_repository.dart';
import '../settings/app_settings.dart';
import '../stats/reading_tracker.dart';
import 'reader_navigation_screen.dart';
import 'reader_ribbon.dart';
import 'reader_selection_toolbar.dart';
import 'reading_position.dart';

/// Opens one EPUB with the vendored Galley engine.
///
/// Position and progress are reported through [onPosition] whenever the reader
/// settles on a page; the library persists them on the [BookRecord].
class EpubReaderScreen extends StatefulWidget {
  const EpubReaderScreen({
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
  State<EpubReaderScreen> createState() => _EpubReaderScreenState();
}

class _EpubReaderScreenState extends State<EpubReaderScreen>
    with WidgetsBindingObserver {
  EpubBook? _book;
  GalleyController? _controller;
  StreamSubscription<ReaderEvent>? _subscription;
  ReadingTracker? _tracker;
  Object? _error;
  GalleyLayout _layout = const GalleyLayout(
    mode: ReadingMode.singlePage,
    margins: PageInsets.all(24),
  );
  bool _chromeVisible = false;

  ReaderColors get _colors => widget.settings.activeReaderColors;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
    unawaited(_open());
  }

  /// Ctrl/Cmd+C copies the current selection; the toolbar covers touch and
  /// mouse, this covers the keyboard. A text field keeps its own copy.
  bool _onHardwareKey(KeyEvent event) {
    if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.keyC) {
      return false;
    }
    final keyboard = HardwareKeyboard.instance;
    if (!keyboard.isControlPressed && !keyboard.isMetaPressed) return false;
    if (_isEditingText()) return false;
    final selection = _controller?.selection.value;
    if (selection == null || selection.text.isEmpty) return false;
    unawaited(_copySelection(selection.text));
    return true;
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

  Future<void> _copySelection(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    _tracker?.activity();
    _controller?.clearSelection();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text(AppStrings.textCopied)));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _tracker?.resume();
    } else {
      _tracker?.pause();
    }
  }

  int get _trackTotalPages =>
      math.max(1, ((widget.book.wordCount ?? 0) / 300).ceil());

  int _trackPage(double progress) =>
      1 + (progress.clamp(0.0, 1.0) * (_trackTotalPages - 1)).round();

  void _trackProgress(double progress) {
    _tracker?.pageChanged(_trackPage(progress), _trackTotalPages);
  }

  Future<void> _open() async {
    try {
      final path = p.join(
        widget.rootDirectory.path,
        widget.book.fileRelativePath,
      );
      final book = await EpubBook.open(path);
      final controller = GalleyController(
        layout: _layout,
        preferences: _preferences(),
      );
      _subscription = controller.events.listen((event) {
        switch (event) {
          case PositionSettled(:final position, :final progress):
            widget.onPosition(position.toJson(), progress);
            _trackProgress(progress);
          case PageChanged(:final position):
            widget.onPosition(position.toJson(), widget.book.progress);
            _trackProgress(widget.book.progress);
          case _:
            break;
        }
      });
      DocumentPosition? at;
      final saved = widget.book.positionJson;
      if (saved != null) {
        try {
          at = DocumentPosition.fromJson(saved);
        } on Object {
          at = null;
        }
      }
      at ??= resumePositionForEpub(widget.book, [
        for (final item in book.spine.items) item.item.path,
      ]);
      await controller.open(book, at: at);
      if (!mounted) {
        controller.dispose();
        await book.close();
        return;
      }
      setState(() {
        _book = book;
        _controller = controller;
      });
      final repository = widget.repository;
      if (repository != null) {
        _tracker = ReadingTracker(
          repository: repository,
          bookId: widget.book.id,
        );
        _tracker!.start(
          isForeground:
              WidgetsBinding.instance.lifecycleState ==
              AppLifecycleState.resumed,
          initialPage: _trackPage(widget.book.progress),
          totalPages: _trackTotalPages,
        );
      }
    } on Object catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  ReaderPreferences _preferences() {
    final colors = _colors;
    final text = colors.foregroundColor.toARGB32();
    final t = widget.settings.typography;
    final align = switch (t.textAlign) {
      'start' => ReaderTextAlign.start,
      'left' => ReaderTextAlign.left,
      'center' => ReaderTextAlign.center,
      'right' => ReaderTextAlign.right,
      'justify' => ReaderTextAlign.justify,
      _ => null,
    };
    return ReaderPreferences(
      fontFamily: t.fontFamily == null
          ? null
          : Preference<String>(t.fontFamily!, policy: PreferencePolicy.force),
      preserveHeadingFonts: t.preserveHeadingFonts,
      fontSize: Preference<double>(t.fontScale.clamp(0.7, 2).toDouble()),
      lineHeight: t.lineHeight == null
          ? null
          : Preference<double>(t.lineHeight!, policy: PreferencePolicy.force),
      paragraphSpacing: t.paragraphSpacing == null
          ? null
          : Preference<double>(t.paragraphSpacing!),
      textIndent: t.textIndent == null
          ? null
          : Preference<double>(t.textIndent!),
      textAlign: align == null
          ? null
          : Preference<ReaderTextAlign>(align, policy: PreferencePolicy.force),
      hyphenation: t.hyphenation == null
          ? null
          : Preference<bool>(t.hyphenation!, policy: PreferencePolicy.force),
      wordSpacing: t.wordSpacing == null
          ? null
          : Preference<double>(t.wordSpacing!),
      letterSpacing: t.letterSpacing == null
          ? null
          : Preference<double>(t.letterSpacing!),
      fontWeight: t.fontWeight == null
          ? null
          : Preference<int>(t.fontWeight!, policy: PreferencePolicy.force),
      theme: Preference<ReaderTheme>(
        ReaderTheme(
          background: colors.backgroundColor.toARGB32(),
          text: text,
          link: text,
        ),
        policy: PreferencePolicy.force,
      ),
    );
  }

  void _applyPreferences() {
    final controller = _controller;
    if (controller == null) return;
    controller.preferences = _preferences();
  }

  void _onTypographyChanged() {
    _applyPreferences();
    if (mounted) setState(() {});
  }

  void _setMode(String mode) {
    final controller = _controller;
    if (controller == null) return;
    final next = switch (mode) {
      'spread' => ReadingMode.spread,
      'scroll' => ReadingMode.scroll,
      _ => ReadingMode.singlePage,
    };
    if (next == _layout.mode) return;
    setState(() => _layout = _layout.copyWith(mode: next));
    controller.layout = _layout;
  }

  void _setMargin(double margin) {
    final controller = _controller;
    if (controller == null) return;
    if (_layout.margins.left == margin) return;
    setState(() => _layout = _layout.copyWith(margins: PageInsets.all(margin)));
    controller.layout = _layout;
  }

  String get _modeKey => switch (_layout.mode) {
    ReadingMode.spread => 'spread',
    ReadingMode.scroll => 'scroll',
    _ => 'single',
  };

  void _toggleChrome() {
    _tracker?.activity();
    setState(() => _chromeVisible = !_chromeVisible);
  }

  void _hideChrome() {
    if (mounted) setState(() => _chromeVisible = false);
  }

  Future<void> _openContents() async {
    final book = _book;
    final controller = _controller;
    if (book == null || controller == null) return;
    final toc = book.navigation.toc;
    final entries = toc.isEmpty
        ? _spineEntries(book, controller)
        : _tocEntries(toc, controller, controller.value.chapter?.tocEntry);
    _hideChrome();
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ReaderNavigationScreen(
          title: AppStrings.contentsTitle,
          contents: entries,
          notes: widget.repository?.bookNotes(widget.book.id) ?? const [],
          emptyContentsMessage: AppStrings.contentsEmptyEpub,
          onOpenNote: _openNote,
        ),
      ),
    );
  }

  void _openNote(BookNote note) {
    final controller = _controller;
    final book = _book;
    if (controller == null || book == null) return;
    final saved = note.positionJson;
    if (saved != null) {
      try {
        unawaited(controller.goTo(DocumentPosition.fromJson(saved)));
        return;
      } on Object {
        // A stale position falls back to the note's CFI.
      }
    }
    final hrefs = [for (final item in book.spine.items) item.item.path];
    final at =
        epubPositionFromCfi(note.cfi, hrefs) ??
        DocumentPosition(0, 0, 0, href: hrefs.isEmpty ? null : hrefs.first);
    unawaited(controller.goTo(at));
  }

  List<ContentsEntry> _tocEntries(
    List<NavPoint> points,
    GalleyController controller,
    NavPoint? current,
  ) {
    return [
      for (final point in points)
        ContentsEntry(
          title: point.label.trim().isEmpty
              ? AppStrings.untitledChapter
              : point.label.trim(),
          selected: identical(point, current),
          onTap: () {
            final target = _firstOpenableNavPoint(point);
            if (target != null) unawaited(controller.goToTocEntry(target));
          },
          children: _tocEntries(point.children, controller, current),
        ),
    ];
  }

  NavPoint? _firstOpenableNavPoint(NavPoint point) {
    if (point.path != null) return point;
    for (final child in point.children) {
      final found = _firstOpenableNavPoint(child);
      if (found != null) return found;
    }
    return null;
  }

  List<ContentsEntry> _spineEntries(
    EpubBook book,
    GalleyController controller,
  ) {
    final currentSpine = controller.value.chapter?.spineIndex;
    return [
      for (var i = 0; i < book.spine.items.length; i++)
        ContentsEntry(
          title: AppStrings.chapterNumber(i + 1),
          selected: currentSpine == i,
          onTap: () => unawaited(controller.goToSpine(i)),
        ),
    ];
  }

  Future<void> _openThemeDrawer() async {
    await showReaderThemeDrawer(context, settings: widget.settings);
    if (!mounted) return;
    setState(() => _chromeVisible = false);
    _applyPreferences();
  }

  Future<void> _openLayoutDrawer() async {
    await showReaderLayoutDrawer(
      context,
      isEpub: true,
      mode: _modeKey,
      margin: _layout.margins.left,
      onModeChanged: _setMode,
      onMarginChanged: _setMargin,
    );
    _hideChrome();
  }

  Future<void> _openFontDrawer() async {
    await showReaderFontDrawer(
      context,
      isEpub: true,
      settings: widget.settings,
      onChanged: _onTypographyChanged,
    );
    _hideChrome();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    _tracker?.dispose();
    unawaited(_subscription?.cancel());
    final controller = _controller;
    final book = _book;
    _controller = null;
    _book = null;
    controller?.dispose();
    if (book != null) unawaited(book.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final colors = _colors;
    final showTopBar = _chromeVisible || controller == null || _error != null;
    return Scaffold(
      backgroundColor: colors.backgroundColor,
      body: Stack(
        children: [
          Positioned.fill(
            child: _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        '${AppStrings.readerFailed}\n$_error',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : controller == null
                ? const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 16),
                        Text(AppStrings.readerLoading),
                      ],
                    ),
                  )
                : GalleyReader(
                    controller: controller,
                    transition: PageTransitions.slide,
                    edgeTaps: const EdgeTapZones(fraction: 0.28),
                    onTap: (_) => _toggleChrome(),
                  ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              ignoring: !showTopBar,
              child: AnimatedSlide(
                offset: showTopBar ? Offset.zero : const Offset(0, -1.2),
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                child: AnimatedOpacity(
                  opacity: showTopBar ? 1 : 0,
                  duration: const Duration(milliseconds: 150),
                  child: ReaderTopBar(colors: colors, title: widget.book.title),
                ),
              ),
            ),
          ),
          if (controller != null)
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
                    child: AnimatedBuilder(
                      animation: controller,
                      builder: (context, _) {
                        final state = controller.value;
                        final progress = state.progress.clamp(0.0, 1.0);
                        final page = state.page;
                        final total = state.estimatedTotalPages;
                        return ReaderBottomBar(
                          colors: colors,
                          progress: progress,
                          pageLabel: page == null || total <= 0
                              ? null
                              : AppStrings.pageOf(page, total),
                          onPrevious: state.isFirstPage
                              ? null
                              : () => unawaited(controller.previous()),
                          onNext: state.isLastPage
                              ? null
                              : () => unawaited(controller.next()),
                          onContents: _openContents,
                          onTheme: _openThemeDrawer,
                          onLayout: _openLayoutDrawer,
                          onFont: _openFontDrawer,
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          if (controller != null)
            Positioned.fill(
              child: ValueListenableBuilder<ReaderSelection?>(
                valueListenable: controller.selection,
                builder: (context, selection, _) => ReaderSelectionToolbar(
                  selection: selection,
                  onCopy: (text) => unawaited(_copySelection(text)),
                  onClear: controller.clearSelection,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
