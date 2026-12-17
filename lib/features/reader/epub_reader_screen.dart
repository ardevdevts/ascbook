import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:galley/galley.dart';
import 'package:path/path.dart' as p;

import '../../l10n/strings.dart';
import '../library/book_record.dart';

/// Opens one EPUB with the vendored Galley engine.
///
/// Position and progress are reported through [onPosition] whenever the reader
/// settles on a page; the library persists them on the [BookRecord].
class EpubReaderScreen extends StatefulWidget {
  const EpubReaderScreen({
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
  State<EpubReaderScreen> createState() => _EpubReaderScreenState();
}

class _EpubReaderScreenState extends State<EpubReaderScreen> {
  EpubBook? _book;
  GalleyController? _controller;
  StreamSubscription<ReaderEvent>? _subscription;
  Object? _error;
  double _fontScale = 1;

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
        layout: const GalleyLayout(
          mode: ReadingMode.singlePage,
          margins: PageInsets.all(24),
        ),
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

  void _setFontScale(double value) {
    final controller = _controller;
    if (controller == null) return;
    setState(() => _fontScale = value.clamp(0.7, 2).toDouble());
    controller.preferences = ReaderPreferences(
      fontSize: Preference<double>(_fontScale),
    );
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
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.book.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: AppStrings.decreaseFont,
            onPressed: controller == null
                ? null
                : () => _setFontScale(_fontScale - 0.1),
            icon: const Icon(Icons.text_decrease),
          ),
          IconButton(
            tooltip: AppStrings.increaseFont,
            onPressed: controller == null
                ? null
                : () => _setFontScale(_fontScale + 0.1),
            icon: const Icon(Icons.text_increase),
          ),
        ],
      ),
      body: _error != null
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
            ),
      bottomNavigationBar: controller == null
          ? null
          : AnimatedBuilder(
              animation: controller,
              builder: (context, _) {
                final progress = controller.value.progress.clamp(0.0, 1.0);
                return SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: LinearProgressIndicator(value: progress),
                        ),
                        const SizedBox(width: 12),
                        Text('${(progress * 100).round()}%'),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
