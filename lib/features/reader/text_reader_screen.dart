import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;
import 'package:path/path.dart' as p;

import '../../core/app_icons.dart';
import '../../core/device_controls.dart';
import '../../core/m3_motion.dart';
import '../../l10n/strings.dart';
import '../library/book_record.dart';
import '../library/library_repository.dart';
import '../settings/app_settings.dart';
import '../stats/reading_tracker.dart';
import '../text/plain_text.dart';
import '../tts/sentence_splitter.dart';
import '../tts/speech_engine.dart';
import '../tts/tts_controller.dart';
import 'reader_chrome_style.dart';
import '../tts/tts_sources.dart';
import 'markdown_view.dart';
import 'reader_gesture_layer.dart';
import 'reader_gestures.dart';
import 'reader_quick_actions_sheet.dart';
import 'reader_tts_bar.dart';
import '../../core/app_icon_button.dart';

/// Opens a plain text or Markdown file with a rendered Markdown preview and
/// simple in-place editing.
///
/// Position is saved as a scroll offset in [BookRecord.positionJson], and
/// progress as the scrolled fraction of the document.
class TextReaderScreen extends StatefulWidget {
  const TextReaderScreen({
    super.key,
    required this.book,
    required this.rootDirectory,
    required this.settings,
    this.repository,
    required this.onPosition,
  });

  final BookRecord book;

  /// Directory the book file is resolved from.
  final Directory rootDirectory;

  final AppSettingsController settings;

  /// Database repository used to record reading statistics.
  final LibraryRepository? repository;

  final void Function(Map<String, Object?> positionJson, double progress)
  onPosition;

  @override
  State<TextReaderScreen> createState() => _TextReaderScreenState();
}

class _TextReaderScreenState extends State<TextReaderScreen>
    with WidgetsBindingObserver {
  final ScrollController _scroll = ScrollController();
  final TextEditingController _editor = TextEditingController();
  final FocusNode _editorFocus = FocusNode();

  String _text = '';
  String _savedText = '';
  List<int> _textChunkEnds = const [];
  List<MarkdownBlock> _markdownBlocks = const [];
  bool _loading = true;
  Object? _error;
  bool _preview = false;
  bool _editing = false;
  bool _saving = false;
  bool _allowPop = false;
  bool _keepAwake = true;
  ReadingTracker? _tracker;
  TtsController? _tts;
  bool _ttsActive = false;
  bool _ttsFollowing = false;
  late final ReaderGestureController _gestureController;

  File get _file =>
      File(p.join(widget.rootDirectory.path, widget.book.fileRelativePath));

  bool get _isMarkdown =>
      isMarkdownPath(widget.book.fileRelativePath) ||
      isMarkdownPath(widget.book.originalFileName);

  bool get _dirty => _editing && _editor.text != _savedText;

  ReaderColors get _colors =>
      widget.settings.activeReaderColorsFor(widget.book.id);

  ReadingPrefs get _readingPrefs =>
      widget.settings.readingPrefsFor(widget.book.id);

  int get _trackTotalPages =>
      math.max(1, ((widget.book.wordCount ?? 0) / 300).ceil());

  int _trackPage(double progress) =>
      1 + (progress.clamp(0.0, 1.0) * (_trackTotalPages - 1)).round();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.settings.addListener(_onSettingsChanged);
    final reading = _readingPrefs;
    _keepAwake = reading.keepAwake;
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
    unawaited(_load());
  }

  @override
  void dispose() {
    _reportPosition();
    _gestureController.dispose();
    widget.settings.removeListener(_onSettingsChanged);
    unawaited(setKeepAwake(false));
    unawaited(setReaderFullscreen(false));
    WidgetsBinding.instance.removeObserver(this);
    _tracker?.dispose();
    final tts = _tts;
    _tts = null;
    tts?.removeListener(_onTtsChanged);
    tts?.dispose();
    _editor.dispose();
    _editorFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onSettingsChanged() {
    if (!mounted) return;
    final reading = _readingPrefs;
    if (reading.keepAwake != _keepAwake) {
      _keepAwake = reading.keepAwake;
      unawaited(setKeepAwake(_keepAwake));
    }
    setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _tracker?.resume();
      if (_keepAwake) unawaited(setKeepAwake(true));
      unawaited(setReaderFullscreen(true));
      unawaited(_gestureController.resumeDeviceControls());
    } else {
      _tracker?.pause();
      unawaited(setKeepAwake(false));
      unawaited(_gestureController.pauseDeviceControls());
    }
  }

  Future<void> _load() async {
    try {
      final text = decodeTextBytes(await _file.readAsBytes());
      if (!mounted) return;
      setState(() {
        _text = text;
        _savedText = text;
        _editor.text = text;
        _preview = _isMarkdown;
        _prepareTextLayout();
        _loading = false;
      });
      _restorePosition();
      _startTracker();
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  void _prepareTextLayout() {
    _textChunkEnds = _text.isEmpty ? const [] : textChunkEnds(_text);
    _markdownBlocks = _isMarkdown && _text.isNotEmpty
        ? parseMarkdownDocument(_text)
        : const [];
  }

  void _restorePosition() {
    final saved = widget.book.positionJson?['offset'];
    if (saved is! num) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final max = _scroll.position.maxScrollExtent;
      _scroll.jumpTo(saved.toDouble().clamp(0.0, max));
    });
  }

  void _startTracker() {
    final repository = widget.repository;
    if (repository == null || _tracker != null) return;
    final tracker = ReadingTracker(
      repository: repository,
      bookId: widget.book.id,
    );
    _tracker = tracker;
    tracker.start(
      isForeground:
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
      initialPage: _trackPage(widget.book.progress),
      totalPages: _trackTotalPages,
    );
  }

  void _reportPosition() {
    if (!_scroll.hasClients) return;
    final max = _scroll.position.maxScrollExtent;
    final offset = _scroll.offset;
    final progress = max <= 0 ? 0.0 : (offset / max).clamp(0.0, 1.0);
    widget.onPosition({'offset': offset}, progress);
    _tracker?.pageChanged(_trackPage(progress), _trackTotalPages);
  }

  int get _visibleTextOffset {
    if (!_scroll.hasClients || _text.isEmpty) return 0;
    final max = _scroll.position.maxScrollExtent;
    final fraction = max <= 0 ? 0.0 : (_scroll.offset / max).clamp(0.0, 1.0);
    return (fraction * _text.length).round();
  }

  void _onTtsChanged() {
    final active = _tts?.isActive == true;
    if (!mounted || active == _ttsActive) return;
    setState(() => _ttsActive = active);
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
    if (_text.trim().isEmpty) {
      _showSnackBar(AppStrings.listenNoText);
      return;
    }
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
    final token = from?.token;
    final fromOffset = token is TextSentence ? token.start : _visibleTextOffset;
    return TextTtsSource(
      text: _text,
      fromOffset: fromOffset,
      onShow: _showTtsSentence,
    );
  }

  Future<void> _showTtsSentence(TextSentence? sentence, bool follow) async {
    if (sentence == null || !follow || !_scroll.hasClients) return;
    final max = _scroll.position.maxScrollExtent;
    if (max <= 0 || _text.isEmpty) return;
    final target = (sentence.start / _text.length * max).clamp(0.0, max);
    _ttsFollowing = true;
    try {
      await _scroll.animateTo(
        target,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    } finally {
      _ttsFollowing = false;
    }
    _reportPosition();
  }

  Future<void> _openTtsSheet() async {
    await showTtsSheet(context, settings: widget.settings, controller: _tts);
  }

  ReaderGestureSettings get _gestureSettings => widget.settings.readerGestures;

  void _handleReaderTap(Offset localPosition, double width) {
    final prefs = _gestureSettings;
    if (!prefs.enabled) return;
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
      case ReaderGestureAction.toggleChrome:
        break;
      case ReaderGestureAction.previousPage:
        _scrollPage(-1);
      case ReaderGestureAction.nextPage:
        _scrollPage(1);
      case ReaderGestureAction.readAloud:
        unawaited(_toggleGestureListening());
      case ReaderGestureAction.quickActions:
      case ReaderGestureAction.brightness:
      case ReaderGestureAction.volume:
        unawaited(_openQuickActions());
      case ReaderGestureAction.bookmark:
      case ReaderGestureAction.contents:
      case ReaderGestureAction.search:
        _showSnackBar(AppStrings.readerActionUnavailable);
    }
  }

  void _scrollPage(int direction) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final target = (position.pixels + direction * position.viewportDimension)
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    if ((target - position.pixels).abs() < 1) return;
    _tracker?.activity();
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(target);
    } else {
      unawaited(
        _scroll.animateTo(
          target,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        ),
      );
    }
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
    await showReaderQuickActionsSheet(
      context,
      settings: widget.settings,
      gestures: _gestureController,
      onReadAloud: () => unawaited(_toggleGestureListening()),
    );
  }

  void _startEditing() {
    unawaited(_tts?.stop());
    setState(() {
      _editing = true;
      _preview = false;
      _editor.text = _text;
      _savedText = _text;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _editorFocus.requestFocus();
    });
  }

  Future<void> _cancelEditing() async {
    if (_dirty && !await _confirmDiscard()) return;
    if (!mounted) return;
    setState(() {
      _editing = false;
      _editor.text = _text;
    });
  }

  Future<bool> _confirmDiscard() async {
    final action = await showDialog<_UnsavedAction>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(AppStrings.textReaderUnsavedTitle),
        content: const Text(AppStrings.textReaderUnsavedBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text(AppStrings.cancel),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(_UnsavedAction.discard),
            child: const Text(AppStrings.textReaderDiscard),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(_UnsavedAction.save),
            child: const Text(AppStrings.save),
          ),
        ],
      ),
    );
    if (action == _UnsavedAction.save) return _save();
    return action == _UnsavedAction.discard;
  }

  Future<bool> _save() async {
    if (_saving) return false;
    setState(() => _saving = true);
    try {
      await _file.writeAsString(_editor.text, flush: true);
      if (!mounted) return true;
      setState(() {
        _text = _editor.text;
        _savedText = _text;
        _prepareTextLayout();
        _saving = false;
        _editing = false;
      });
      _showSnackBar(AppStrings.textReaderSaved);
      return true;
    } on Object {
      if (!mounted) return false;
      setState(() => _saving = false);
      _showSnackBar(AppStrings.textReaderSaveFailed);
      return false;
    }
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _onPopInvoked(bool didPop, Object? result) async {
    if (didPop) return;
    final leave = await _confirmDiscard();
    if (!mounted || !leave) return;
    setState(() {
      _allowPop = true;
      _editing = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  void _onSaveShortcut() {
    if (_editing && _dirty && !_saving) unawaited(_save());
  }

  void _onEscapeShortcut() {
    if (_editing && !_saving) unawaited(_cancelEditing());
  }

  @override
  Widget build(BuildContext context) {
    final colors = _colors;
    final animate = !MediaQuery.disableAnimationsOf(context);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true):
            _onSaveShortcut,
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true):
            _onSaveShortcut,
        const SingleActivator(LogicalKeyboardKey.escape): _onEscapeShortcut,
      },
      child: PopScope(
        canPop: !_dirty || _allowPop,
        onPopInvokedWithResult: _onPopInvoked,
        child: Scaffold(
          backgroundColor: colors.backgroundColor,
          appBar: AppBar(
            backgroundColor: colors.backgroundColor,
            foregroundColor: colors.foregroundColor,
            elevation: 0,
            centerTitle: true,
            leading: Padding(
              padding: const EdgeInsets.only(left: 8),
              child: _appBarButton(
                colors,
                AppIcons.back,
                AppStrings.back,
                () => Navigator.of(context).maybePop(),
              ),
            ),
            title: Text(
              widget.book.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleLargeEmphasized
                  ?.copyWith(color: colors.foregroundColor),
            ),
            actions: _actions(colors),
          ),
          body: _body(colors),
          bottomNavigationBar: _ttsActive && _tts != null
              ? SafeArea(
                  top: false,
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
                )
              : null,
        ),
      ),
    );
  }

  Widget _appBarButton(
    ReaderColors colors,
    AppIconData icon,
    String tooltip,
    VoidCallback? onPressed, {
    Widget? child,
  }) {
    final fg = colors.foregroundColor;
    return AppIconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      variant: AppIconButtonVariant.tonal,
      size: AppIconButtonSize.sm,
      decoration: AppIconButtonDecoration(
        backgroundColor: WidgetStatePropertyAll(fg.withValues(alpha: 0.08)),
        foregroundColor: WidgetStatePropertyAll(
          onPressed == null ? fg.withValues(alpha: 0.3) : fg,
        ),
      ),
      icon: child ?? AppIcon(icon, size: 20),
    );
  }

  List<Widget> _spacedActions(List<Widget> actions) {
    final result = <Widget>[];
    for (var i = 0; i < actions.length; i++) {
      if (i > 0) result.add(const SizedBox(width: 8));
      result.add(actions[i]);
    }
    return result;
  }

  List<Widget> _actions(ReaderColors colors) {
    if (_loading || _error != null) return const [];
    if (_editing) {
      return _spacedActions([
        _appBarButton(
          colors,
          AppIcons.check,
          AppStrings.save,
          _dirty && !_saving ? _save : null,
          child: _saving
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : null,
        ),
        _appBarButton(
          colors,
          AppIcons.close,
          AppStrings.cancel,
          _saving ? null : _cancelEditing,
        ),
      ]);
    }
    return _spacedActions([
      if (_isMarkdown)
        _appBarButton(
          colors,
          _preview ? AppIcons.code : AppIcons.preview,
          _preview
              ? AppStrings.textReaderShowSource
              : AppStrings.textReaderShowPreview,
          () => setState(() => _preview = !_preview),
        ),
      if (!_ttsActive && _text.trim().isNotEmpty)
        _appBarButton(
          colors,
          AppIcons.headphones,
          AppStrings.listenAction,
          () => unawaited(_startListening()),
        ),
      _appBarButton(
        colors,
        AppIcons.tune,
        AppStrings.readerQuickActionsTitle,
        () => unawaited(_openQuickActions()),
      ),
      _appBarButton(
        colors,
        AppIcons.edit,
        AppStrings.textReaderEdit,
        _startEditing,
      ),
    ]);
  }

  Widget _body(ReaderColors colors) {
    if (_loading) {
      return Center(
        child: CircularProgressIndicator(color: colors.foregroundColor),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(
                AppIcons.warning,
                size: 32,
                color: readerMutedTextColor(colors),
              ),
              const SizedBox(height: 10),
              Text(
                AppStrings.textReaderOpenFailed,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: colors.foregroundColor),
              ),
            ],
          ),
        ),
      );
    }
    return _editing ? _editorBody(colors) : _readingBody(colors);
  }

  TextStyle _baseStyle(ReaderColors colors) {
    final typography = widget.settings.typographyFor(widget.book.id);
    return TextStyle(
      color: colors.foregroundColor,
      fontSize: typography.fontSize
          .clamp(readerFontSizeMin, readerFontSizeMax)
          .toDouble(),
      height: typography.lineHeight ?? 1.55,
      fontFamily: typography.fontFamily,
      letterSpacing: typography.letterSpacing,
      wordSpacing: typography.wordSpacing,
      fontWeight: _fontWeight(typography.fontWeight),
    );
  }

  Widget _readingBody(ReaderColors colors) {
    final base = _baseStyle(colors);
    final measure = ((base.fontSize ?? 16) * 34).clamp(280.0, 640.0);
    final markdown = _preview && _isMarkdown;
    final itemCount = markdown ? _markdownBlocks.length : _textChunkEnds.length;
    final content = NotificationListener<ScrollEndNotification>(
      onNotification: (_) {
        _reportPosition();
        if (_tts?.isActive == true && !_ttsFollowing) {
          unawaited(_tts!.jumpToVisible());
        }
        return false;
      },
      child: Scrollbar(
        controller: _scroll,
        child: SelectionArea(
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 48),
            itemCount: itemCount,
            itemBuilder: (context, index) {
              final Widget child;
              if (markdown) {
                child = MarkdownBlockView(
                  block: _markdownBlocks[index],
                  baseStyle: base,
                  accentColor: colors.foregroundColor,
                  backgroundColor: colors.backgroundColor,
                );
              } else {
                final start = index == 0 ? 0 : _textChunkEnds[index - 1];
                final end = _textChunkEnds[index];
                child = Text(_text.substring(start, end), style: base);
              }
              return Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: measure),
                  child: child,
                ),
              );
            },
          ),
        ),
      ),
    );
    final prefs = _gestureSettings;
    if (!prefs.enabled) return content;
    return LayoutBuilder(
      builder: (context, constraints) {
        Widget surface = content;
        final hasSwipes =
            prefs.actionFor(ReaderGesture.swipeLeft) !=
                ReaderGestureAction.none ||
            prefs.actionFor(ReaderGesture.swipeRight) !=
                ReaderGestureAction.none;
        if (hasSwipes) {
          surface = ReaderHorizontalSwipeDetector(
            onSwipe: (direction) {
              final gesture = direction == ReaderSwipeDirection.left
                  ? ReaderGesture.swipeLeft
                  : ReaderGesture.swipeRight;
              _runGestureAction(prefs.actionFor(gesture));
            },
            child: surface,
          );
        }
        surface = ReaderTapListener(
          onTapAt: (position) =>
              _handleReaderTap(position, constraints.maxWidth),
          child: surface,
        );
        return ReaderGestureLayer(
          controller: _gestureController,
          enabled: prefs.enabled,
          onAction: _runGestureAction,
          child: surface,
        );
      },
    );
  }

  Widget _editorBody(ReaderColors colors) {
    final base = _baseStyle(colors);
    final measure = ((base.fontSize ?? 16) * 34).clamp(280.0, 640.0);
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: measure),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: TextField(
            controller: _editor,
            focusNode: _editorFocus,
            maxLines: null,
            expands: true,
            textAlignVertical: TextAlignVertical.top,
            cursorColor: colors.foregroundColor,
            style: base.copyWith(
              fontSize: math.min(base.fontSize ?? 17, 16),
              height: 1.5,
              fontFamily: monospaceFontFamily,
              fontFamilyFallback: const [
                'Consolas',
                'Menlo',
                'DejaVu Sans Mono',
              ],
            ),
            decoration: const InputDecoration(
              hintText: AppStrings.textReaderEmptyHint,
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: EdgeInsets.zero,
            ),
            onChanged: (_) => setState(() {}),
          ),
        ),
      ),
    );
  }
}

enum _UnsavedAction { discard, save }

FontWeight? _fontWeight(int? value) {
  if (value == null) return null;
  final index = ((value ~/ 100) - 1).clamp(0, FontWeight.values.length - 1);
  return FontWeight.values[index];
}
