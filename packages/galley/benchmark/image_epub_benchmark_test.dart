/// Benchmark for loading image-containing EPUBs (PER-67).
///
/// Run from `packages/galley`:
///
/// ```sh
/// flutter test benchmark/image_epub_benchmark_test.dart
/// ```
///
/// The benchmark builds synthetic EPUBs with high-resolution PNG
/// illustrations (the light-novel case) and measures:
///
/// 1. the bytes and time spent resolving image dimensions (`imageSizes`);
/// 2. cold open to the first ready page with the real isolate worker;
/// 3. time until the first page's illustration is decoded;
/// 4. turning to the next illustration page;
/// 5. re-laying out after a margin change (image size changes);
/// 6. the source calls crossing the worker boundary (`imageSizes` and
///    `resource`).
///
/// It prints `BENCH` lines with the median of the measured runs. The same
/// harness runs before and after the loading improvements so the numbers
/// are comparable.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:galley/galley.dart';
import 'package:galley/src/core/diagnostics/diagnostic.dart';
import 'package:galley/src/core/diagnostics/diagnostic_sink.dart';
import 'package:galley/src/features/container/data/zip/byte_source.dart';
import 'package:galley/src/features/container/data/zip/crc32.dart';
import 'package:galley/src/features/container/domain/epub_book.dart';
import 'package:galley/src/features/layout/data/flutter_text_measurer.dart';
import 'package:galley/src/features/layout/data/hyphenation/hyphenation_catalog.dart';
import 'package:galley/src/features/layout/domain/book_paginator.dart';
import 'package:galley/src/features/layout/domain/chapter_colors.dart';
import 'package:galley/src/features/layout/domain/estimate.dart';
import 'package:galley/src/features/layout/domain/image_size.dart';
import 'package:galley/src/features/layout/domain/paint_items.dart';
import 'package:galley/src/features/reader/data/chapter_pipeline.dart';
import 'package:galley/src/features/reader/data/hyphenator_pool.dart';
import 'package:galley/src/features/reader/data/image_cache.dart';
import 'package:galley/src/features/reader/data/isolate_chapter_source.dart';
import 'package:galley/src/features/reader/domain/chapter_source.dart';
import 'package:galley/src/features/reader/presentation/galley_controller.dart';
import 'package:galley/src/features/reader/presentation/page/galley_page.dart';
import 'package:galley/src/features/reader/presentation/painting/page_painter.dart';
import 'package:galley/src/features/reader/presentation/reader_engine.dart';
import 'package:galley/src/features/reading/domain/chapter_reading.dart';
import 'package:galley/src/features/reading/domain/quote_match.dart';
import 'package:galley/src/features/reading/domain/search_options.dart';
import 'package:galley/src/features/reading/domain/text_search.dart';
import 'package:galley/src/features/style/domain/reader_preferences.dart';
import 'package:galley/src/features/style/domain/style_environment.dart';

import '../test/support/counting_byte_source.dart';
import '../test/support/epub_builder.dart';
import '../test/support/fake_frame_driver.dart';
import '../test/support/layout_fixture.dart' show kLayoutTestEnvironment;
import '../test/support/zip_builder.dart';

final HyphenatorPool _syncHyphenators = HyphenatorPool(
  build: (key) async => HyphenationCatalog.buildForKey(key),
);

const int _imageWidth = 800;
const int _imageHeight = 1200;
const int _chapters = 6;
const int _imagesPerChapter = 1;
const double _viewportWidth = 448;
const double _viewportHeight = 624;
const double _dpr = 2;

Uint8List _u32be(int v) =>
    Uint8List.fromList([v >> 24 & 255, v >> 16 & 255, v >> 8 & 255, v & 255]);

/// A valid RGB8 PNG with pseudo-random pixels: incompressible enough to
/// look like a high-resolution illustration (about 2.9 MB at 800×1200).
Uint8List _makePng(int w, int h, {int seed = 1}) {
  final stride = w * 3 + 1;
  final raw = Uint8List(stride * h);
  var x = seed;
  for (var y = 0; y < h; y++) {
    final row = y * stride;
    raw[row] = 0;
    for (var i = 1; i < stride; i++) {
      x = (x * 1664525 + 1013904223) & 0xFFFFFFFF;
      raw[row + i] = (x >> 24) & 0xFF;
    }
  }
  final idat = ZLibEncoder(level: 6).convert(raw);
  final out = BytesBuilder(copy: false)
    ..add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  void chunk(String type, List<int> data) {
    final body = [...ascii.encode(type), ...data];
    out
      ..add(_u32be(data.length))
      ..add(body)
      ..add(_u32be(crc32(body)));
  }

  chunk('IHDR', [
    ..._u32be(w),
    ..._u32be(h),
    8,
    2,
    0,
    0,
    0,
  ]);
  chunk('IDAT', idat);
  chunk('IEND', const []);
  return out.takeBytes();
}

String _xhtml(String body) =>
    '<?xml version="1.0" encoding="UTF-8"?>'
    '<html xmlns="http://www.w3.org/1999/xhtml"><head><title>c</title>'
    '<link rel="stylesheet" type="text/css" href="style.css"/></head>'
    '<body>$body</body></html>';

/// Builds an EPUB with [chapters] chapters, each with [imagesPerChapter]
/// full-page illustrations. With [text] the chapters also carry text
/// paragraphs before the illustrations.
Uint8List _buildBook({
  required Uint8List imageBytes,
  int chapters = _chapters,
  int imagesPerChapter = _imagesPerChapter,
  bool text = false,
  bool deflateImages = true,
}) {
  final files = <String, Object>{};
  final manifest = StringBuffer()
    ..write('<item id="css" href="style.css" media-type="text/css"/>');
  final spine = StringBuffer();
  for (var c = 0; c < chapters; c++) {
    final body = StringBuffer();
    if (text) {
      for (var p = 0; p < 12; p++) {
        body.write('<p>${'texto de exemplo ' * 20}</p>');
      }
    }
    for (var i = 0; i < imagesPerChapter; i++) {
      final name = 'img_${c}_$i.png';
      files['OEBPS/images/$name'] = imageBytes;
      manifest.write(
        '<item id="i${c}_$i" href="images/$name" media-type="image/png"/>',
      );
      body.write('<div class="page"><img src="images/$name" alt="ilustração"/></div>');
    }
    files['OEBPS/ch$c.xhtml'] = _xhtml(body.toString());
    manifest.write(
      '<item id="c$c" href="ch$c.xhtml" media-type="application/xhtml+xml"/>',
    );
    spine.write('<itemref idref="c$c"/>');
  }
  files['OEBPS/style.css'] =
      'img{display:block;width:100%;height:auto;margin:0 auto}'
      'p{margin:0 0 1em 0}';
  files['OEBPS/content.opf'] = opf3(
    manifest: manifest.toString(),
    spine: spine.toString(),
  );
  final zip = ZipBuilder();
  zip.addFile(
    'mimetype',
    utf8.encode('application/epub+zip'),
    deflate: false,
  );
  zip.addFile(
    'META-INF/container.xml',
    utf8.encode(
      '<?xml version="1.0" encoding="UTF-8"?>'
      '<container version="1.0" '
      'xmlns="urn:oasis:names:tc:opendocument:xmlns:container">'
      '<rootfiles><rootfile full-path="OEBPS/content.opf" '
      'media-type="application/oebps-package+xml"/></rootfiles>'
      '</container>',
    ),
  );
  files.forEach((name, content) {
    zip.addFile(
      name,
      content is String ? utf8.encode(content) : content as List<int>,
      deflate: !name.startsWith('OEBPS/images/') || deflateImages,
    );
  });
  return zip.build();
}

/// A [ChapterSource] proxy that counts the calls crossing the worker
/// boundary and their wall-clock time.
final class _CountingSource implements ChapterSource {
  _CountingSource(this._inner);

  final ChapterSource _inner;

  int imageSizesCalls = 0;
  int imageSizesPaths = 0;
  int imageSizesMicros = 0;
  int resourceCalls = 0;
  int resourceBytes = 0;
  int resourceMicros = 0;
  int chapterCalls = 0;
  int chapterMicros = 0;

  @override
  Future<ChapterInput> chapter(
    int spine, {
    ChapterPriority priority = ChapterPriority.target,
  }) async {
    chapterCalls++;
    final sw = Stopwatch()..start();
    try {
      return await _inner.chapter(spine, priority: priority);
    } finally {
      chapterMicros += sw.elapsedMicroseconds;
    }
  }

  @override
  Future<Map<String, ImageSize?>> imageSizes(List<String> paths) async {
    imageSizesCalls++;
    imageSizesPaths += paths.length;
    final sw = Stopwatch()..start();
    try {
      return await _inner.imageSizes(paths);
    } finally {
      imageSizesMicros += sw.elapsedMicroseconds;
    }
  }

  @override
  Future<Uint8List?> resource(String path) async {
    resourceCalls++;
    final sw = Stopwatch()..start();
    try {
      final bytes = await _inner.resource(path);
      resourceBytes += bytes?.length ?? 0;
      return bytes;
    } finally {
      resourceMicros += sw.elapsedMicroseconds;
    }
  }

  @override
  Future<String?> digest(String path) => _inner.digest(path);

  @override
  Stream<ChapterReading> get readings => _inner.readings;

  @override
  Future<ChapterReading> reading(
    int spine, {
    ChapterPriority priority = ChapterPriority.background,
  }) => _inner.reading(spine, priority: priority);

  @override
  ChapterReading? peekReading(int spine) => _inner.peekReading(spine);

  @override
  Future<NoteFragment?> noteFragment(
    int spine,
    int callElement, {
    required bool callSuperscript,
    ChapterPriority priority = ChapterPriority.target,
  }) => _inner.noteFragment(
    spine,
    callElement,
    callSuperscript: callSuperscript,
    priority: priority,
  );

  @override
  void focus(Set<int> spines) => _inner.focus(spines);

  @override
  Future<ChapterSummary> summary(int spine) => _inner.summary(spine);

  @override
  Future<ChapterColors> colors(int spine, int styleEpoch) =>
      _inner.colors(spine, styleEpoch);

  @override
  Stream<(int, ChapterStats)> stats() => _inner.stats();

  @override
  Stream<ChapterSearchResult> search(String query, SearchOptions options) =>
      _inner.search(query, options);

  @override
  Stream<ChapterQuoteResult> matchQuotes(Map<int, List<QuoteQuery>> bySpine) =>
      _inner.matchQuotes(bySpine);

  @override
  Future<Set<String>> languages(int spine) => _inner.languages(spine);

  @override
  Future<int?> nodeOfId(int spine, String id) => _inner.nodeOfId(spine, id);

  @override
  Future<RestyleKind> restyle(
    ReaderPreferences preferences,
    StyleEnvironment environment,
  ) => _inner.restyle(preferences, environment);

  @override
  Stream<Diagnostic> get diagnostics => _inner.diagnostics;

  @override
  Future<void> dispose() => _inner.dispose();
}

Future<void> _pumpUntil(
  bool Function() done,
  FakeFrameDriver driver, {
  Duration timeout = const Duration(seconds: 90),
}) async {
  final sw = Stopwatch()..start();
  while (!done()) {
    if (sw.elapsed > timeout) {
      throw TimeoutException('benchmark timed out after ${sw.elapsed}');
    }
    await driver.pump();
    await pumpEventQueue(times: 2);
  }
}

Future<void> _pumpFuture(
  Future<void> future,
  FakeFrameDriver driver, {
  Duration timeout = const Duration(seconds: 90),
}) async {
  var done = false;
  final tracked = future.whenComplete(() => done = true);
  await _pumpUntil(() => done, driver, timeout: timeout);
  await tracked;
}

List<ImageItem> _imageItemsOf(ReaderEngine engine) {
  final key = engine.session?.currentPage;
  if (key == null) return const [];
  final snapshot = engine.pages?.snapshotOf(key);
  if (snapshot == null) return const [];
  return snapshot.content.items.whereType<ImageItem>().toList();
}

bool _pageImagesDecoded(ReaderEngine engine) {
  final images = engine.images;
  if (images == null) return false;
  for (final item in _imageItemsOf(engine)) {
    final size = pageImageSize(item, _dpr);
    if (size == null) continue;
    if (images.lookup(item.path, size.$1, size.$2) == null) return false;
  }
  return true;
}

Future<void> _waitForPageImages(
  ReaderEngine engine,
  FakeFrameDriver driver,
) async {
  await _pumpUntil(
    () =>
        engine.session?.currentPage != null &&
        engine.pages?.snapshotOf(engine.session!.currentPage!) != null &&
        _pageImagesDecoded(engine),
    driver,
  );
}

final class _RunResult {
  _RunResult({
    required this.openReadyMs,
    required this.firstImageMs,
    required this.turnMs,
    required this.reconfigureMs,
    required this.imageSizesCalls,
    required this.imageSizesPaths,
    required this.imageSizesMs,
    required this.resourceCalls,
    required this.resourceBytes,
    required this.resourceMs,
    required this.chapterCalls,
    required this.chapterMs,
    required this.imageCacheBytes,
    required this.pictureRecords,
  });

  final double openReadyMs;
  final double firstImageMs;
  final double turnMs;
  final double reconfigureMs;
  final int imageSizesCalls;
  final int imageSizesPaths;
  final double imageSizesMs;
  final int resourceCalls;
  final int resourceBytes;
  final double resourceMs;
  final int chapterCalls;
  final double chapterMs;
  final int imageCacheBytes;
  final int pictureRecords;
}

Future<_RunResult> _runReaderOnce(File file) async {
  final book = await EpubBook.open(file.path);
  final driver = FakeFrameDriver();
  late _CountingSource source;
  final controller = debugGalleyController(
    layout: const GalleyLayout(),
    preferences: ReaderPreferences.none,
    measurer: const FlutterTextMeasurer(),
    driver: driver,
    paintFactory: const FlutterPaintParagraphFactory(),
    hyphenators: _syncHyphenators,
    sourceFactory: (book, preferences, environment) async {
      final inner = await IsolateChapterSource.spawn(
        book,
        preferences: preferences,
        environment: environment,
      );
      return source = _CountingSource(inner);
    },
  );
  final engine = readerEngineOf(controller);
  engine.attachViewport(_viewportWidth, _viewportHeight, _dpr);
  try {
    final sw = Stopwatch()..start();
    await _pumpFuture(controller.open(book), driver);
    final openReadyMs = sw.elapsedMicroseconds / 1000;
    await _waitForPageImages(engine, driver);
    final firstImageMs = sw.elapsedMicroseconds / 1000;

    // Paint the current page once so the Picture cache records it with the
    // decoded illustration.
    final key = engine.session!.currentPage!;
    final snapshot = engine.pages!.snapshotOf(key)!;
    engine.pictures!.pictureFor(snapshot, engine.paintContext);

    // Turn to the next page (the next chapter's illustration page).
    final turnSw = Stopwatch()..start();
    await _pumpFuture(controller.next(), driver);
    await _waitForPageImages(engine, driver);
    final turnMs = turnSw.elapsedMicroseconds / 1000;

    // Change the margins: the image box changes size, so the decoded image
    // must be requested at a new size and the chapter re-laid out.
    final generation = engine.session!.currentPage!.generation;
    final reconfigureSw = Stopwatch()..start();
    controller.layout = const GalleyLayout(margins: PageInsets.all(40));
    await _pumpUntil(
      () =>
          controller.value.status is ReaderReady &&
          engine.session?.currentPage != null &&
          engine.session!.currentPage!.generation > generation,
      driver,
    );
    await _waitForPageImages(engine, driver);
    final reconfigureMs = reconfigureSw.elapsedMicroseconds / 1000;

    return _RunResult(
      openReadyMs: openReadyMs,
      firstImageMs: firstImageMs,
      turnMs: turnMs,
      reconfigureMs: reconfigureMs,
      imageSizesCalls: source.imageSizesCalls,
      imageSizesPaths: source.imageSizesPaths,
      imageSizesMs: source.imageSizesMicros / 1000,
      resourceCalls: source.resourceCalls,
      resourceBytes: source.resourceBytes,
      resourceMs: source.resourceMicros / 1000,
      chapterCalls: source.chapterCalls,
      chapterMs: source.chapterMicros / 1000,
      imageCacheBytes: engine.images?.bytes ?? 0,
      pictureRecords: engine.pictures?.recordCount ?? 0,
    );
  } finally {
    controller.dispose();
    await pumpEventQueue(times: 5);
    await book.close();
  }
}

double _median(List<double> values) {
  final sorted = [...values]..sort();
  final mid = sorted.length ~/ 2;
  return sorted.length.isOdd
      ? sorted[mid]
      : (sorted[mid - 1] + sorted[mid]) / 2;
}

int _medianInt(List<int> values) => _median([
  for (final v in values) v.toDouble(),
]).round();

Future<void> _benchmarkReader(
  String name,
  Uint8List epubBytes, {
  int warmups = 2,
  int runs = 5,
}) async {
  final dir = await Directory.systemTemp.createTemp('galley_bench_$name');
  final file = File('${dir.path}/book.epub');
  await file.writeAsBytes(epubBytes, flush: true);
  try {
    for (var i = 0; i < warmups; i++) {
      await _runReaderOnce(file);
    }
    final results = <_RunResult>[];
    for (var i = 0; i < runs; i++) {
      results.add(await _runReaderOnce(file));
    }
    final open = _median([for (final r in results) r.openReadyMs]);
    final first = _median([for (final r in results) r.firstImageMs]);
    final turn = _median([for (final r in results) r.turnMs]);
    final reconf = _median([for (final r in results) r.reconfigureMs]);
    final sizesMs = _median([for (final r in results) r.imageSizesMs]);
    final resMs = _median([for (final r in results) r.resourceMs]);
    final resBytes = _medianInt([for (final r in results) r.resourceBytes]);
    final sizesCalls = _medianInt([for (final r in results) r.imageSizesCalls]);
    final sizesPaths = _medianInt([for (final r in results) r.imageSizesPaths]);
    final resCalls = _medianInt([for (final r in results) r.resourceCalls]);
    final chapterMs = _median([for (final r in results) r.chapterMs]);
    final cacheBytes = _medianInt([for (final r in results) r.imageCacheBytes]);
    final records = _medianInt([for (final r in results) r.pictureRecords]);
    // ignore: avoid_print
    print(
      'BENCH reader/$name '
      'openReadyMs=${open.toStringAsFixed(1)} '
      'firstImageMs=${first.toStringAsFixed(1)} '
      'turnMs=${turn.toStringAsFixed(1)} '
      'reconfigureMs=${reconf.toStringAsFixed(1)} '
      'imageSizesCalls=$sizesCalls '
      'imageSizesPaths=$sizesPaths '
      'imageSizesMs=${sizesMs.toStringAsFixed(1)} '
      'resourceCalls=$resCalls '
      'resourceBytes=$resBytes '
      'resourceMs=${resMs.toStringAsFixed(1)} '
      'chapterMs=${chapterMs.toStringAsFixed(1)} '
      'imageCacheBytes=$cacheBytes '
      'pictureRecords=$records',
    );
  } finally {
    for (var attempt = 0; attempt < 20; attempt++) {
      try {
        await dir.delete(recursive: true);
        break;
      } on PathAccessException {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
  }
}

Future<void> _benchmarkHeaderReads(Uint8List epubBytes) async {
  final source = CountingByteSource(MemoryByteSource(epubBytes));
  final book = await EpubBook.fromSource(source);
  final pipeline = await ChapterPipeline.start(
    book,
    preferences: ReaderPreferences.none,
    environment: kLayoutTestEnvironment,
    sink: const NullDiagnosticSink(),
  );
  try {
    final paths = [
      for (var i = 0; i < 4; i++) 'OEBPS/images/img_0_$i.png',
    ];
    // Warm the book metadata/OPF reads out of the measurement.
    await pipeline.imageSizes(const []);
    final beforeBytes = source.bytesRead;
    final beforeReads = source.reads;
    final sw = Stopwatch()..start();
    final sizes = await pipeline.imageSizes(paths);
    final micros = sw.elapsedMicroseconds;
    final bytes = source.bytesRead - beforeBytes;
    final reads = source.reads - beforeReads;
    // ignore: avoid_print
    print(
      'BENCH header/imageSizes '
      'paths=${paths.length} '
      'resolved=${sizes.values.where((s) => s != null).length} '
      'bytesRead=$bytes '
      'reads=$reads '
      'ms=${(micros / 1000).toStringAsFixed(1)}',
    );
  } finally {
    await pipeline.close();
    await book.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'PER-67 image EPUB benchmark',
    () async {
      final image = _makePng(_imageWidth, _imageHeight);
      // ignore: avoid_print
      print(
        'BENCH setup image=${_imageWidth}x$_imageHeight '
        'pngBytes=${image.length}',
      );

      final multiImage = _buildBook(
        imageBytes: image,
        chapters: 1,
        imagesPerChapter: 4,
      );
      await _benchmarkHeaderReads(multiImage);

      final textOnly = _buildBook(
        imageBytes: image,
        chapters: _chapters,
        imagesPerChapter: 0,
        text: true,
      );
      await _benchmarkReader('text-only', textOnly);

      final illustrated = _buildBook(
        imageBytes: image,
        chapters: _chapters,
        imagesPerChapter: _imagesPerChapter,
      );
      await _benchmarkReader('illustrated-deflated', illustrated);

      final illustratedStored = _buildBook(
        imageBytes: image,
        chapters: _chapters,
        imagesPerChapter: _imagesPerChapter,
        deflateImages: false,
      );
      await _benchmarkReader('illustrated-stored', illustratedStored);

      final multiChapter = _buildBook(
        imageBytes: image,
        chapters: 2,
        imagesPerChapter: 4,
      );
      await _benchmarkReader('multi-image-chapter', multiChapter);
    },
    timeout: const Timeout(Duration(minutes: 10)),
  );
}
