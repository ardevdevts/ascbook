import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;
import 'package:galley/galley.dart' hide HighlightStyle;
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../../core/app_drawer_theme.dart';
import '../../core/app_icons.dart';
import '../../core/device_controls.dart';
import '../../core/m3_motion.dart';
import '../../core/m3_surface.dart';
import '../../l10n/strings.dart';
import '../annotations/book_note.dart';
import '../dictionary/dictionary_library.dart';
import '../dictionary/dictionary_lookup_sheet.dart';
import '../library/book_record.dart';
import '../library/library_repository.dart';
import '../settings/app_settings.dart';
import '../soundtrack/reader_soundtrack_sheet.dart';
import '../soundtrack/soundtrack_controller.dart';
import '../soundtrack/soundtrack_library.dart';
import '../soundtrack/soundtrack_models.dart';
import '../soundtrack/soundtrack_settings_screen.dart';
import '../stats/reading_pace.dart';
import '../stats/reading_tracker.dart';
import '../tts/speech_engine.dart';
import '../tts/tts_controller.dart';
import '../tts/tts_sources.dart';
import 'reader_footnote_popup.dart';
import 'reader_gesture_layer.dart';
import 'reader_gestures.dart';
import 'reader_navigation_screen.dart';
import 'reader_quick_actions_sheet.dart';
import 'reader_ribbon.dart';
import 'reader_search_sheet.dart';
import 'reader_selection_toolbar.dart';
import 'reader_tts_bar.dart';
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

  /// App settings; supplies the reader colors for the current reader mode.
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
  late final DictionaryLibrary _dictionaryLibrary;
  Object? _error;
  GalleyLayout _layout = const GalleyLayout(
    mode: ReadingMode.singlePage,
    margins: PageInsets.all(24),
  );
  bool _chromeVisible = false;
  Timer? _chromeTimer;
  bool _keepAwake = true;
  List<BookNote> _annotations = const [];
  BookReadingPace? _pace;
  Timer? _paceTimer;
  TtsController? _tts;
  SoundtrackController? _soundtrack;
  SoundtrackPlayingCue? _soundtrackHudCue;
  Timer? _soundtrackHudTimer;
  String? _shownSoundtrackError;
  bool _soundtrackBackground = false;
  bool _soundtrackCovered = false;
  ReaderNote? _footnote;
  late final ReaderGestureController _gestureController;
  ReaderColors? _appliedColors;

  /// Total pages shown in the ribbon. Kept steady while the layout is
  /// incomplete: it changes only when the whole-book estimate first arrives,
  /// when it drifts by more than 15%, or when the layout finishes.
  int? _displayTotal;

  ReaderColors get _colors =>
      widget.settings.activeReaderColorsFor(widget.book.id);

  ReadingPrefs get _readingPrefs =>
      widget.settings.readingPrefsFor(widget.book.id);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
    _dictionaryLibrary = DictionaryLibrary(rootDirectory: widget.rootDirectory);
    unawaited(_dictionaryLibrary.prewarm());
    final reading = _readingPrefs;
    _keepAwake = reading.keepAwake;
    _layout = _layout.copyWith(
      margins: PageInsets(
        top: reading.marginTop,
        right: reading.marginRight,
        bottom: reading.marginBottom,
        left: reading.marginLeft,
      ),
    );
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
    unawaited(_open());
  }

  void _refreshPace() {
    final repository = widget.repository;
    if (repository == null) return;
    _pace = estimateBookPace(
      events: repository.readingEvents(
        bookId: widget.book.id,
        startTime: paceWindowStartSeconds(),
      ),
      format: 'epub',
    );
  }

  String? _timeLeftLabel(double progress) {
    final pace = _pace;
    if (pace == null) return null;
    final minutes = estimatedTimeLeftMinutes(
      format: 'epub',
      progress: progress,
      wordCount: widget.book.wordCount,
      pace: pace,
    );
    return minutes == null ? null : formatTimeLeftMinutes(minutes);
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
    final colors = _colors;
    if (colors.background != _appliedColors?.background ||
        colors.foreground != _appliedColors?.foreground) {
      _applyPreferences();
    }
    setState(() {});
    _scheduleAutoHide();
  }

  /// Keyboard page turns, chrome toggle, copy, and in-book search. A text
  /// field or an open selection keeps its own key handling.
  bool _onHardwareKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    final keyboard = HardwareKeyboard.instance;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.keyC &&
        (keyboard.isControlPressed || keyboard.isMetaPressed)) {
      if (_isEditingText()) return false;
      final selection = _controller?.selection.value;
      if (selection == null || selection.text.isEmpty) return false;
      unawaited(_copySelection(selection.text));
      return true;
    }
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return false;
    if (key == LogicalKeyboardKey.escape) {
      if (_footnote != null) {
        _closeFootnote();
        return true;
      }
      if (!_chromeVisible) return false;
      _hideChrome();
      return true;
    }
    if (_footnote != null) return true;
    if (_isEditingText()) return false;
    if (key == LogicalKeyboardKey.keyF &&
        (keyboard.isControlPressed || keyboard.isMetaPressed)) {
      unawaited(_openSearch());
      return true;
    }
    final controller = _controller;
    if (controller == null) return false;
    if (controller.selection.value != null) return false;
    final state = controller.value;
    final previous =
        key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.pageUp ||
        (key == LogicalKeyboardKey.space && keyboard.isShiftPressed);
    final next =
        key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.pageDown ||
        (key == LogicalKeyboardKey.space && !keyboard.isShiftPressed);
    if (previous) {
      if (!state.isFirstPage) {
        _tracker?.activity();
        unawaited(controller.previous());
        _scheduleAutoHide();
      }
      return true;
    }
    if (next) {
      if (!state.isLastPage) {
        _tracker?.activity();
        unawaited(controller.next());
        _scheduleAutoHide();
      }
      return true;
    }
    return false;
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
    _showSnackBar(AppStrings.textCopied);
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openDictionary(ReaderSelection selection) async {
    _tracker?.activity();
    await showDictionaryLookupSheet(
      context: context,
      library: _dictionaryLibrary,
      query: selection.text,
    );
  }

  /// Repaints every saved highlight through Galley (only layers repaint).
  void _paintHighlights() {
    _controller?.highlights = [
      for (final note in _annotations)
        if (note.isHighlight) ?galleyHighlight(note),
    ];
  }

  Future<void> _highlightSelection(ReaderSelection selection) async {
    final color = await showM3Sheet<String>(
      context: context,
      theme: appDrawerBottomSheetTheme(context),
      builder: (sheetContext) => AppDrawerTheme(
        child: Builder(
          builder: (context) {
            final theme = Theme.of(context);
            final scheme = theme.colorScheme;
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final color in defaultHighlightColors)
                          AppCard(
                            color: scheme.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(16),
                            width: 96,
                            padding: const EdgeInsets.all(12),
                            onPressed: () => Navigator.of(context).pop(color),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CircleAvatar(
                                  radius: 20,
                                  backgroundColor: Color(
                                    highlightColorArgb(color),
                                  ),
                                  child: AppIcon(
                                    AppIcons.colorFill,
                                    size: 20,
                                    color: scheme.onSurface,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  AppStrings.highlightColorName(color),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelMedium,
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
    if (color == null || !mounted) return;
    if (isRangeAlreadyHighlighted(
      selection.start,
      selection.end,
      _annotations,
    )) {
      _controller?.clearSelection();
      _showSnackBar(AppStrings.alreadyHighlighted);
      return;
    }
    _saveAnnotation(selection, note: '', color: color);
  }

  void _bookmarkCurrentPosition() {
    final position = _controller?.value.position;
    if (position == null) return;
    for (final note in _annotations) {
      if (!note.isBookmark || note.positionJson == null) continue;
      try {
        if (DocumentPosition.fromJson(note.positionJson) == position) {
          _showSnackBar(AppStrings.alreadyBookmarked);
          return;
        }
      } on Object {
        continue;
      }
    }
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final hrefs = [for (final item in _book!.spine.items) item.item.path];
    final cfi = position.spineIndex < hrefs.length
        ? 'epubcfi(/6/${(position.spineIndex + 1) * 2})'
        : '';
    final bookmark = BookNote(
      id: const Uuid().v4(),
      type: BookNoteType.bookmark.value,
      cfi: cfi,
      positionJson: position.toJson(),
      createdAt: now,
      updatedAt: now,
    );
    _annotations = [..._annotations, bookmark];
    widget.repository?.saveBookNotes(widget.book.id, [bookmark]);
    _tracker?.activity();
    _scheduleAutoHide();
    _showSnackBar(AppStrings.bookmarked);
  }

  Future<void> _noteForSelection(ReaderSelection selection) async {
    final body = await showDialog<String>(
      context: context,
      builder: (_) => _NoteDialog(text: selection.text),
    );
    if (body == null || !mounted) return;
    _saveAnnotation(selection, note: body);
  }

  /// A note is a highlight carrying [note] as its body (the Readest model),
  /// so it shows in both the Highlights and Notes tabs and paints the passage.
  void _saveAnnotation(
    ReaderSelection selection, {
    required String note,
    String color = 'yellow',
  }) {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final annotation = BookNote(
      id: const Uuid().v4(),
      type: BookNoteType.annotation.value,
      text: selection.text,
      style: HighlightStyle.highlight.value,
      color: color,
      note: note,
      positionJson: annotationRangeJson(selection.start, selection.end),
      createdAt: now,
      updatedAt: now,
    );
    _annotations = [..._annotations, annotation];
    widget.repository?.saveBookNotes(widget.book.id, [annotation]);
    _paintHighlights();
    _controller?.clearSelection();
    _tracker?.activity();
    if (!mounted) return;
    _showSnackBar(note.isEmpty ? AppStrings.highlighted : AppStrings.noteSaved);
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
      _soundtrackBackground = false;
      _syncSoundtrackSuspension();
    } else {
      _tracker?.pause();
      unawaited(setKeepAwake(false));
      unawaited(_gestureController.pauseDeviceControls());
      _soundtrackBackground = true;
      _syncSoundtrackSuspension();
    }
  }

  void _syncSoundtrackSuspension() {
    _soundtrack?.setLifecycleSuspended(
      _soundtrackBackground || _soundtrackCovered,
    );
  }

  int get _trackTotalPages =>
      math.max(1, ((widget.book.wordCount ?? 0) / 300).ceil());

  int _trackPage(double progress) =>
      1 + (progress.clamp(0.0, 1.0) * (_trackTotalPages - 1)).round();

  void _trackProgress(double progress) {
    _tracker?.pageChanged(_trackPage(progress), _trackTotalPages);
  }

  void _onTtsChanged() {
    _soundtrack?.setSpeechActive(_tts?.isActive == true);
    if (mounted) setState(() {});
  }

  void _onTtsEnded(TtsEndReason reason) {
    if (!mounted) return;
    _showSnackBar(
      reason == TtsEndReason.endOfBook
          ? AppStrings.speechEnded
          : AppStrings.listenNoText,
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
    _hideChrome();
    await tts.start(
      settings: widget.settings.tts,
      sourceFactory: _createTtsSource,
      bookLanguage: _book?.metadata.language,
    );
    final error = tts.error;
    if (error != null && mounted) _showSnackBar(speechErrorMessage(error));
  }

  Future<TtsSource?> _createTtsSource(
    TtsSettings settings,
    TtsUtterance? from,
  ) async {
    final controller = _controller;
    if (controller == null) return null;
    final token = from?.token;
    final position = token is Sentence
        ? token.start
        : controller.value.position;
    if (position == null) return null;
    final reader = await controller.sentencesFrom(
      position,
      options: speechOptionsFor(settings),
    );
    return EpubTtsSource(controller: controller, reader: reader);
  }

  Future<void> _openTtsSheet() async {
    await showTtsSheet(
      context,
      settings: widget.settings,
      controller: _tts,
      bookLanguage: _book?.metadata.language,
      supportChapterSleep: true,
    );
    if (!mounted) return;
    _hideChrome();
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
      _appliedColors = _colors;
      controller.addListener(_onControllerChanged);
      _subscription = controller.events.listen((event) {
        switch (event) {
          case PositionSettled(:final position, :final progress):
            widget.onPosition(position.toJson(), progress);
            _trackProgress(progress);
          case PageChanged(:final position, :final origin):
            widget.onPosition(position.toJson(), widget.book.progress);
            _trackProgress(widget.book.progress);
            if (_tts?.isActive == true && origin != PageChangeOrigin.speech) {
              unawaited(_tts!.jumpToVisible());
            }
          case NoteTapped(:final note):
            _showFootnote(note);
          case InternalLinkTapped(:final target):
            _followInternalLink(target);
          case ExternalLinkTapped(:final uri):
            unawaited(_followExternalLink(uri));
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
      final soundtrackLibrary = await SoundtrackLibrary.load(
        store: widget.repository ?? InMemorySoundtrackTrackStore(),
        rootDirectory: widget.rootDirectory,
      );
      if (!mounted) {
        controller.dispose();
        await book.close();
        return;
      }
      final soundtrack = SoundtrackController(
        settings: widget.settings,
        bookTitle: widget.book.title,
        chapterCount: book.spine.items.length,
        loadChapter: _loadSoundtrackChapter,
        resolveCueRange: _resolveSoundtrackCueRange,
        planStore: widget.repository,
        bookId: widget.book.id,
        library: soundtrackLibrary,
      )..addListener(_onSoundtrackChanged);
      _soundtrack = soundtrack;
      if (_tts?.isActive == true) soundtrack.setSpeechActive(true);
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      _soundtrackBackground =
          lifecycle != null && lifecycle != AppLifecycleState.resumed;
      _syncSoundtrackSuspension();
      _syncSoundtrackPosition();
      final repository = widget.repository;
      if (repository != null) {
        _annotations = repository.bookNotes(widget.book.id);
        _paintHighlights();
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
    final t = widget.settings.typographyFor(widget.book.id);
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
      fontSize: Preference<double>(
        t.fontSize.clamp(readerFontSizeMin, readerFontSizeMax).toDouble(),
        policy: PreferencePolicy.force,
      ),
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
      overridePublisherLayout: true,
    );
  }

  void _syncSoundtrackPosition() {
    final state = _controller?.value;
    final chapter = state?.chapter;
    if (state == null || chapter == null) return;
    _soundtrack?.setReadingPosition(chapter.spineIndex, state.position);
  }

  void _onSoundtrackChanged() {
    if (!mounted) return;
    final controller = _soundtrack;
    final playing = controller?.playingCue;
    if (playing?.key != _soundtrackHudCue?.key) {
      _soundtrackHudTimer?.cancel();
      _soundtrackHudCue = playing;
      if (playing != null) {
        _soundtrackHudTimer = Timer(const Duration(seconds: 6), () {
          if (mounted) setState(() => _soundtrackHudCue = null);
        });
      }
    }
    final error = controller?.playbackError;
    if (error != null && error != _shownSoundtrackError) {
      _shownSoundtrackError = error;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _showSnackBar(AppStrings.soundtrackPlaybackFailed(error));
        }
      });
    }
    setState(() {});
  }

  Future<SoundtrackChapterContent?> _loadSoundtrackChapter(int spine) async {
    final book = _book;
    final controller = _controller;
    if (book == null ||
        controller == null ||
        spine < 0 ||
        spine >= book.spine.items.length) {
      return null;
    }
    final text = await controller.textBetween(
      DocumentPosition(spine, 0, 0),
      DocumentPosition(spine, 1 << 30, 0),
    );
    return SoundtrackChapterContent(
      spineIndex: spine,
      title: _soundtrackChapterTitle(book, spine),
      text: text,
    );
  }

  String _soundtrackChapterTitle(EpubBook book, int spine) {
    final path = book.spine.items[spine].item.path;
    String? title;
    void visit(List<NavPoint> points) {
      for (final point in points) {
        final label = point.label.trim();
        if (point.path == path && label.isNotEmpty) title = label;
        visit(point.children);
      }
    }

    visit(book.navigation.toc);
    return title ?? AppStrings.chapterNumber(spine + 1);
  }

  Future<SoundtrackCueRange?> _resolveSoundtrackCueRange(
    int spine,
    int startOffset,
    int endOffset,
  ) async {
    final controller = _controller;
    if (controller == null) return null;
    final chapterStart = DocumentPosition(spine, 0, 0);
    final start = await controller.positionAfter(chapterStart, startOffset);
    final end = await controller.positionAfter(chapterStart, endOffset);
    return SoundtrackCueRange(start: start, end: end);
  }

  Future<void> _openSoundtrack() async {
    final soundtrack = _soundtrack;
    if (soundtrack == null) return;
    _hideChrome();
    await showReaderSoundtrackSheet(
      context,
      controller: soundtrack,
      onOpenSettings: () => unawaited(_openSoundtrackSettings()),
    );
  }

  Future<void> _openSoundtrackSettings() async {
    if (!mounted) return;
    _soundtrackCovered = true;
    _syncSoundtrackSuspension();
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => SoundtrackSettingsScreen(
          settings: widget.settings,
          rootDirectory: widget.rootDirectory,
          trackStore: widget.repository,
          library: _soundtrack?.library,
        ),
      ),
    );
    if (!mounted) return;
    _soundtrackCovered = false;
    _syncSoundtrackSuspension();
  }

  void _onControllerChanged() {
    final state = _controller?.value;
    if (state == null) return;
    _syncSoundtrackPosition();
    final next = state.estimatedTotalPages;
    if (next <= 0) return;
    if (state.layoutComplete) {
      _displayTotal = next;
      return;
    }
    if (!state.hasPageEstimate) return;
    final current = _displayTotal;
    if (current == null || next > current * 1.15 || next < current * 0.85) {
      _displayTotal = next;
    }
  }

  void _applyPreferences() {
    final controller = _controller;
    if (controller == null) return;
    _displayTotal = null;
    _appliedColors = _colors;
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
    _displayTotal = null;
    setState(() => _layout = _layout.copyWith(mode: next));
    controller.layout = _layout;
  }

  void _setMargins(ReaderMargins margins) {
    final controller = _controller;
    if (controller == null) return;
    final next = PageInsets(
      top: margins.top,
      right: margins.right,
      bottom: margins.bottom,
      left: margins.left,
    );
    if (_layout.margins == next) return;
    _displayTotal = null;
    setState(() => _layout = _layout.copyWith(margins: next));
    controller.layout = _layout;
    widget.settings.setBookReaderMargins(
      widget.book.id,
      top: next.top,
      right: next.right,
      bottom: next.bottom,
      left: next.left,
    );
  }

  String get _modeKey => switch (_layout.mode) {
    ReadingMode.spread => 'spread',
    ReadingMode.scroll => 'scroll',
    _ => 'single',
  };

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

  void _showFootnote(ReaderNote note) {
    if (!mounted) return;
    _hideChrome();
    _tracker?.activity();
    setState(() => _footnote = note);
  }

  void _closeFootnote() {
    if (_footnote == null || !mounted) return;
    setState(() => _footnote = null);
  }

  void _goToFootnote(ReaderNote note) {
    if (!mounted) return;
    _closeFootnote();
    _tracker?.activity();
    unawaited(_controller?.goTo(note.target));
  }

  void _followInternalLink(DocumentPosition target) {
    if (!mounted) return;
    _closeFootnote();
    _tracker?.activity();
    unawaited(_controller?.goTo(target));
  }

  Future<void> _followExternalLink(Uri uri) async {
    _tracker?.activity();
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on Object {
      opened = false;
    }
    if (!opened && mounted) _showSnackBar(AppStrings.readerLinkOpenFailed);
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
        _turnPage(-1);
      case ReaderGestureAction.nextPage:
        _turnPage(1);
      case ReaderGestureAction.toggleChrome:
        _toggleChrome();
      case ReaderGestureAction.bookmark:
        _bookmarkCurrentPosition();
      case ReaderGestureAction.contents:
        unawaited(_openContents());
      case ReaderGestureAction.search:
        unawaited(_openSearch());
      case ReaderGestureAction.readAloud:
        unawaited(_toggleGestureListening());
      case ReaderGestureAction.quickActions:
      case ReaderGestureAction.brightness:
      case ReaderGestureAction.volume:
        unawaited(_openQuickActions());
    }
  }

  void _turnPage(int direction) {
    final controller = _controller;
    if (controller == null) return;
    final state = controller.value;
    if (direction < 0 && state.isFirstPage) return;
    if (direction > 0 && state.isLastPage) return;
    _tracker?.activity();
    unawaited(direction < 0 ? controller.previous() : controller.next());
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
      onBookmark: _bookmarkCurrentPosition,
      onContents: _openContents,
      onSearch: _openSearch,
      onReadAloud: () => unawaited(_toggleGestureListening()),
    );
  }

  Future<void> _openSearch() async {
    final controller = _controller;
    if (controller == null) return;
    _hideChrome();
    final hit = await showBookSearchSheet(context, reader: controller);
    if (!mounted) return;
    if (hit == null) {
      controller.clearSearchHighlight();
      return;
    }
    _tracker?.activity();
    await controller.showSearchHit(hit);
  }

  void _applyNoteChange(BookNote updated) {
    final deleted = updated.deletedAt != null;
    _annotations = [
      for (final note in _annotations)
        if (note.id != updated.id) note else if (!deleted) updated,
    ];
    widget.repository?.saveBookNotes(widget.book.id, [updated]);
    _paintHighlights();
    _tracker?.activity();
  }

  Future<void> _openContents() async {
    final book = _book;
    final controller = _controller;
    if (book == null || controller == null) return;
    final toc = book.navigation.toc;
    final spineByPath = {
      for (var i = 0; i < book.spine.items.length; i++)
        book.spine.items[i].item.path: i,
    };
    final state = controller.value;
    final currentToc = state.chapter?.tocEntry;
    final currentTitle =
        currentToc != null && currentToc.label.trim().isNotEmpty
        ? currentToc.label.trim()
        : state.chapter == null
        ? null
        : AppStrings.chapterNumber(state.chapter!.spineIndex + 1);
    final total = _displayTotal ?? 0;
    final page = state.page;
    final entries = toc.isEmpty
        ? _spineEntries(book, controller)
        : _tocEntries(toc, controller, currentToc, spineByPath);
    _hideChrome();
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ReaderNavigationScreen(
          title: AppStrings.contentsTitle,
          contents: entries,
          notes: widget.repository?.bookNotes(widget.book.id) ?? const [],
          emptyContentsMessage: AppStrings.contentsEmptyEpub,
          currentTitle: currentTitle,
          currentPageLabel: page == null || total <= 0
              ? null
              : AppStrings.pageOf(page, total),
          progress: state.progress.clamp(0.0, 1.0),
          onOpenNote: _openNote,
          onUpdateNote: widget.repository == null ? null : _applyNoteChange,
          onDeleteNote: widget.repository == null ? null : _applyNoteChange,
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
    Map<String, int> spineByPath,
  ) {
    return [
      for (final point in points)
        ContentsEntry(
          title: point.label.trim().isEmpty
              ? AppStrings.untitledChapter
              : point.label.trim(),
          trailing: _pageTrailingForPath(point.path, controller, spineByPath),
          selected: identical(point, current),
          onTap: () {
            final target = _firstOpenableNavPoint(point);
            if (target != null) unawaited(controller.goToTocEntry(target));
          },
          children: _tocEntries(
            point.children,
            controller,
            current,
            spineByPath,
          ),
        ),
    ];
  }

  String? _pageTrailingForPath(
    String? path,
    GalleyController controller,
    Map<String, int> spineByPath,
  ) {
    if (path == null) return null;
    final spine = spineByPath[path];
    if (spine == null) return null;
    final page = controller.estimatedPageOfSpine(spine);
    return page == null ? null : AppStrings.pageShort(page);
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
          trailing: switch (controller.estimatedPageOfSpine(i)) {
            final page? => AppStrings.pageShort(page),
            null => null,
          },
          selected: currentSpine == i,
          onTap: () => unawaited(controller.goToSpine(i)),
        ),
    ];
  }

  Future<void> _openThemeDrawer() async {
    await showReaderThemeDrawer(
      context,
      settings: widget.settings,
      bookId: widget.book.id,
    );
    if (!mounted) return;
    _hideChrome();
    _applyPreferences();
  }

  Future<void> _openLayoutDrawer() async {
    final margins = _layout.margins;
    await showReaderLayoutDrawer(
      context,
      isEpub: true,
      mode: _modeKey,
      margins: (
        top: margins.top,
        right: margins.right,
        bottom: margins.bottom,
        left: margins.left,
      ),
      onModeChanged: _setMode,
      onMarginsChanged: _setMargins,
    );
    _hideChrome();
  }

  Future<void> _openFontDrawer() async {
    await showReaderFontDrawer(
      context,
      isEpub: true,
      settings: widget.settings,
      onChanged: _onTypographyChanged,
      bookId: widget.book.id,
    );
    _hideChrome();
  }

  @override
  void dispose() {
    _chromeTimer?.cancel();
    _paceTimer?.cancel();
    _soundtrackHudTimer?.cancel();
    final soundtrack = _soundtrack;
    _soundtrack = null;
    soundtrack?.removeListener(_onSoundtrackChanged);
    soundtrack?.dispose();
    _gestureController.dispose();
    widget.settings.removeListener(_onSettingsChanged);
    unawaited(setKeepAwake(false));
    unawaited(setReaderFullscreen(false));
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    _tracker?.dispose();
    final tts = _tts;
    _tts = null;
    tts?.removeListener(_onTtsChanged);
    tts?.dispose();
    unawaited(_dictionaryLibrary.close());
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
    final showTopBar = _chromeVisible || _error != null;
    final ttsActive = _tts?.isActive == true;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final animate = !reduceMotion;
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
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(color: colors.foregroundColor),
                      ),
                    ),
                  )
                : controller == null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(
                          color: colors.foregroundColor,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          AppStrings.readerLoading,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: colors.foregroundColor),
                        ),
                      ],
                    ),
                  )
                : SafeArea(
                    child: Padding(
                      padding: EdgeInsets.only(
                        bottom:
                            readerStatusBarTotalHeight +
                            (ttsActive ? readerTtsBarTotalHeight : 0),
                      ),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final prefs = _gestureSettings;
                          final nativeSwipe =
                              !prefs.enabled ||
                              (_layout.mode != ReadingMode.scroll &&
                                  prefs.actionFor(ReaderGesture.swipeLeft) ==
                                      ReaderGestureAction.nextPage &&
                                  prefs.actionFor(ReaderGesture.swipeRight) ==
                                      ReaderGestureAction.previousPage);
                          Widget surface = GalleyReader(
                            controller: controller,
                            transition: reduceMotion
                                ? PageTransitions.none
                                : PageTransitions.slide,
                            edgeTaps: prefs.enabled
                                ? null
                                : const EdgeTapZones(fraction: 0.28),
                            enableSwipe: nativeSwipe,
                            onTap: (position) => _handleReaderTap(
                              position,
                              constraints.maxWidth,
                            ),
                          );
                          if (prefs.enabled && !nativeSwipe) {
                            surface = ReaderHorizontalSwipeDetector(
                              onSwipe: (direction) {
                                final gesture =
                                    direction == ReaderSwipeDirection.left
                                    ? ReaderGesture.swipeLeft
                                    : ReaderGesture.swipeRight;
                                _runGestureAction(prefs.actionFor(gesture));
                              },
                              child: surface,
                            );
                          }
                          return ReaderGestureLayer(
                            controller: _gestureController,
                            enabled: prefs.enabled,
                            onAction: _runGestureAction,
                            showControlOverlay: false,
                            child: surface,
                          );
                        },
                      ),
                    ),
                  ),
          ),
          if (controller != null && _readingPrefs.dimLevel > 0)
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
          if (_soundtrackHudCue != null &&
              (_soundtrack?.trackForCue(_soundtrackHudCue!.cue) ??
                      _soundtrackHudCue!.cue.track) !=
                  null)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: ReaderSoundtrackHud(
                    colors: colors,
                    track:
                        (_soundtrack?.trackForCue(_soundtrackHudCue!.cue) ??
                            _soundtrackHudCue!.cue.track)!,
                    onStop: () => _soundtrack?.stopCurrentCue(),
                    animate: animate,
                  ),
                ),
              ),
            ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              ignoring: !showTopBar,
              child: SpringSlide(
                offset: showTopBar ? Offset.zero : const Offset(0, -1.2),
                spring: M3Motion.spatialFast,
                animate: animate,
                child: SpringFade(
                  opacity: showTopBar ? 1 : 0,
                  spring: M3Motion.effectsFast,
                  animate: animate,
                  child: ReaderTopBar(
                    colors: colors,
                    title: widget.book.title,
                    onBookmark: widget.repository == null
                        ? null
                        : _bookmarkCurrentPosition,
                  ),
                ),
              ),
            ),
          ),
          if (controller != null)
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
                      child: AnimatedBuilder(
                        animation: controller,
                        builder: (context, _) {
                          final state = controller.value;
                          final progress = state.progress.clamp(0.0, 1.0);
                          final page = state.page;
                          final total = _displayTotal ?? 0;
                          return ReaderBottomBar(
                            colors: colors,
                            progress: progress,
                            pageLabel: page == null || total <= 0
                                ? null
                                : AppStrings.pageOf(page, total),
                            onPrevious: state.isFirstPage
                                ? null
                                : () {
                                    unawaited(controller.previous());
                                    _scheduleAutoHide();
                                  },
                            onNext: state.isLastPage
                                ? null
                                : () {
                                    unawaited(controller.next());
                                    _scheduleAutoHide();
                                  },
                            onContents: _openContents,
                            onSoundtrack: _soundtrack == null
                                ? null
                                : () => unawaited(_openSoundtrack()),
                            onQuickActions: () =>
                                unawaited(_openQuickActions()),
                            onListen: _tts?.isActive == true
                                ? null
                                : () => unawaited(_startListening()),
                            onSearch: _openSearch,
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
          if (controller != null)
            Positioned.fill(
              child: ValueListenableBuilder<ReaderSelection?>(
                valueListenable: controller.selection,
                builder: (context, selection, _) => ReaderSelectionToolbar(
                  selection: selection,
                  onHighlight: _highlightSelection,
                  onNote: (selection) =>
                      unawaited(_noteForSelection(selection)),
                  onDictionary: (selection) =>
                      unawaited(_openDictionary(selection)),
                  onCopy: (text) => unawaited(_copySelection(text)),
                ),
              ),
            ),
          if (controller != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: AnimatedBuilder(
                animation: controller,
                builder: (context, _) {
                  final state = controller.value;
                  final progress = state.progress.clamp(0.0, 1.0);
                  return ReaderStatusBar(
                    colors: colors,
                    settings: widget.settings,
                    timeLeft: _timeLeftLabel(progress),
                    pagesLeft: state.pagesLeftInChapter,
                    progress: progress,
                  );
                },
              ),
            ),
          if (controller != null && _footnote != null)
            Positioned.fill(
              child: PopScope(
                canPop: false,
                onPopInvokedWithResult: (didPop, _) {
                  if (!didPop) _closeFootnote();
                },
                child: ReaderFootnotePopup(
                  controller: controller,
                  note: _footnote!,
                  colors: colors,
                  onClose: _closeFootnote,
                  onGoTo: () => _goToFootnote(_footnote!),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Asks for the body of a note on the selected [text]; pops with the trimmed
/// body, or `null` when cancelled. An empty body saves as a plain highlight.
class _NoteDialog extends StatefulWidget {
  const _NoteDialog({required this.text});

  final String text;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text(AppStrings.addNote),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              autofocus: true,
              minLines: 3,
              maxLines: 6,
              decoration: InputDecoration(hintText: AppStrings.noteHint),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(AppStrings.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text(AppStrings.save),
        ),
      ],
    );
  }
}
