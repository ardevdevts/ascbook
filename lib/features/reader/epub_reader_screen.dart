import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:galley/galley.dart';
import 'package:path/path.dart' as p;

import '../../l10n/strings.dart';
import '../library/book_record.dart';
import '../settings/app_settings.dart';
import 'reader_ribbon.dart';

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
  State<EpubReaderScreen> createState() => _EpubReaderScreenState();
}

class _EpubReaderScreenState extends State<EpubReaderScreen> {
  EpubBook? _book;
  GalleyController? _controller;
  StreamSubscription<ReaderEvent>? _subscription;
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
    unawaited(_open());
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
          case PageChanged(:final position):
            widget.onPosition(position.toJson(), widget.book.progress);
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
          : Preference<String>(
              t.fontFamily!,
              policy: PreferencePolicy.force,
            ),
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
          : Preference<ReaderTextAlign>(
              align,
              policy: PreferencePolicy.force,
            ),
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
    setState(() => _chromeVisible = !_chromeVisible);
  }

  void _hideChrome() {
    if (mounted) setState(() => _chromeVisible = false);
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
                  child: ReaderTopBar(
                    colors: colors,
                    title: widget.book.title,
                  ),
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
                  offset: _chromeVisible
                      ? Offset.zero
                      : const Offset(0, 1.2),
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  child: AnimatedOpacity(
                    opacity: _chromeVisible ? 1 : 0,
                    duration: const Duration(milliseconds: 150),
                    child: AnimatedBuilder(
                      animation: controller,
                      builder: (context, _) {
                        final progress = controller.value.progress.clamp(
                          0.0,
                          1.0,
                        );
                        return ReaderBottomBar(
                          colors: colors,
                          progress: progress,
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
        ],
      ),
    );
  }
}
