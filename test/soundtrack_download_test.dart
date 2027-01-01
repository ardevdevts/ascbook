import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:ascbook/features/soundtrack/soundtrack_download.dart';
import 'package:ascbook/features/soundtrack/soundtrack_models.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

final _bytes = Uint8List.fromList(
  List.generate(8192, (index) => (index * 31 + 7) % 256),
);
final _sha = sha256.convert(_bytes).toString();

SoundtrackTrack _track({
  required String downloadUrl,
  String id = 'test-track',
  String? sha256,
  int? sizeBytes,
}) => SoundtrackTrack(
  id: id,
  title: 'Test Track',
  composer: 'Test Composer',
  year: '1900',
  performer: 'Test Performer',
  mood: 'Eerie · ominous',
  moodGroup: 'eerie',
  description: 'A test track.',
  traits: const ['eerie'],
  instrumentation: 'piano',
  useFor: 'tests',
  avoidFor: 'nothing',
  energy: 3,
  warmth: 2,
  defaultVolume: 0.5,
  cueReason: 'Test.',
  sourceName: 'Wikimedia Commons',
  sourceUrl: 'https://commons.wikimedia.org/wiki/File:Test.ogg',
  license: 'CC0 1.0',
  licenseUrl: 'https://creativecommons.org/publicdomain/zero/1.0/',
  attribution: 'Test attribution.',
  source: SoundtrackTrackSource.catalog,
  downloadUrl: downloadUrl,
  fileName: '$id.mp3',
  sha256: sha256 ?? _sha,
  sizeBytes: sizeBytes ?? _bytes.length,
  loopSeconds: 38,
);

Future<HttpServer> _serve(
  Future<void> Function(HttpRequest request) handler,
) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((request) {
    unawaited(handler(request).catchError((_) async {
      try {
        await request.response.close();
      } on Object {
        // The test may have closed the socket already.
      }
    }));
  });
  return server;
}

Future<void> _writeBytes(HttpRequest request, List<int> bytes) async {
  request.response.statusCode = HttpStatus.ok;
  request.response.headers.contentType = ContentType('audio', 'mpeg');
  request.response.contentLength = bytes.length;
  request.response.add(bytes);
  await request.response.close();
}

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('ascbook_download_test');
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test(
    'downloads to a temp file, verifies size and SHA-256, then atomically installs',
    () async {
      final firstHalfSent = Completer<void>();
      final releaseSecondHalf = Completer<void>();
      final server = await _serve((request) async {
        request.response.statusCode = HttpStatus.ok;
        request.response.headers.contentType = ContentType('audio', 'mpeg');
        request.response.contentLength = _bytes.length;
        request.response.add(_bytes.sublist(0, _bytes.length ~/ 2));
        await request.response.flush();
        if (!firstHalfSent.isCompleted) firstHalfSent.complete();
        await releaseSecondHalf.future;
        request.response.add(_bytes.sublist(_bytes.length ~/ 2));
        await request.response.close();
      });
      addTearDown(server.close);

      final manager = SoundtrackDownloadManager(
        rootDirectory: root,
        allowInsecureHttp: true,
        retryDelay: Duration.zero,
        timeout: const Duration(seconds: 5),
      );
      final destinationRelative = '.ascbook/soundtracks/catalog/test-track.mp3';
      final destination = File(p.join(root.path, destinationRelative));
      final progress = <double>[];
      final track = _track(
        downloadUrl: 'http://127.0.0.1:${server.port}/test-track.mp3',
      );

      final future = manager.downloadTrack(
        track,
        fileRelativePath: destinationRelative,
        onProgress: progress.add,
      );
      await firstHalfSent.future;
      // The final file must not exist while bytes are still streaming.
      expect(await destination.exists(), isFalse);
      final tempFiles = await manager.tempDirectory
          .list()
          .where((entity) => entity is File)
          .toList();
      expect(tempFiles, hasLength(1));
      expect(tempFiles.single.path, endsWith('.part'));

      releaseSecondHalf.complete();
      final result = await future;
      expect(result.alreadyInstalled, isFalse);
      expect(result.fileRelativePath, destinationRelative);
      expect(result.sizeBytes, _bytes.length);
      expect(result.sha256, _sha);
      expect(await destination.readAsBytes(), _bytes);
      expect(progress, isNotEmpty);
      expect(progress.last, 1);
      expect(progress.every((value) => value >= 0 && value <= 1), isTrue);
      final leftover = await manager.tempDirectory
          .list()
          .where((entity) => entity is File)
          .toList();
      expect(leftover, isEmpty);
    },
  );

  test('rejects a checksum mismatch and leaves no installed or temp file', () async {
    final server = await _serve((request) => _writeBytes(request, _bytes));
    addTearDown(server.close);
    final manager = SoundtrackDownloadManager(
      rootDirectory: root,
      allowInsecureHttp: true,
      retryDelay: Duration.zero,
    );
    final destinationRelative = '.ascbook/soundtracks/catalog/test-track.mp3';
    final track = _track(
      downloadUrl: 'http://127.0.0.1:${server.port}/test-track.mp3',
      sha256: List.filled(64, '0').join(),
    );
    await expectLater(
      manager.downloadTrack(track, fileRelativePath: destinationRelative),
      throwsA(
        isA<SoundtrackDownloadException>().having(
          (error) => error.message,
          'message',
          contains('checksum'),
        ),
      ),
    );
    expect(
      await File(p.join(root.path, destinationRelative)).exists(),
      isFalse,
    );
    if (await manager.tempDirectory.exists()) {
      expect(
        await manager.tempDirectory.list().where((e) => e is File).toList(),
        isEmpty,
      );
    }
  });

  test('rejects a size mismatch', () async {
    final server = await _serve((request) => _writeBytes(request, _bytes));
    addTearDown(server.close);
    final manager = SoundtrackDownloadManager(
      rootDirectory: root,
      allowInsecureHttp: true,
      retryDelay: Duration.zero,
    );
    final destinationRelative = '.ascbook/soundtracks/catalog/test-track.mp3';
    final track = _track(
      downloadUrl: 'http://127.0.0.1:${server.port}/test-track.mp3',
      sizeBytes: _bytes.length + 10,
    );
    await expectLater(
      manager.downloadTrack(track, fileRelativePath: destinationRelative),
      throwsA(
        isA<SoundtrackDownloadException>().having(
          (error) => error.message,
          'message',
          contains('size'),
        ),
      ),
    );
    expect(
      await File(p.join(root.path, destinationRelative)).exists(),
      isFalse,
    );
  });

  test('retries a failed request and succeeds on a later attempt', () async {
    var requests = 0;
    final server = await _serve((request) async {
      requests++;
      if (requests == 1) {
        request.response.statusCode = HttpStatus.internalServerError;
        await request.response.close();
        return;
      }
      await _writeBytes(request, _bytes);
    });
    addTearDown(server.close);
    final manager = SoundtrackDownloadManager(
      rootDirectory: root,
      allowInsecureHttp: true,
      maxAttempts: 2,
      retryDelay: Duration.zero,
    );
    final track = _track(
      downloadUrl: 'http://127.0.0.1:${server.port}/test-track.mp3',
    );
    final result = await manager.downloadTrack(
      track,
      fileRelativePath: '.ascbook/soundtracks/catalog/test-track.mp3',
    );
    expect(result.alreadyInstalled, isFalse);
    expect(requests, 2);
  });

  test('reuses a valid installed file and replaces a corrupt one', () async {
    var requests = 0;
    final server = await _serve((request) async {
      requests++;
      await _writeBytes(request, _bytes);
    });
    addTearDown(server.close);
    final manager = SoundtrackDownloadManager(
      rootDirectory: root,
      allowInsecureHttp: true,
      retryDelay: Duration.zero,
    );
    final destinationRelative = '.ascbook/soundtracks/catalog/test-track.mp3';
    final track = _track(
      downloadUrl: 'http://127.0.0.1:${server.port}/test-track.mp3',
    );
    await manager.downloadTrack(track, fileRelativePath: destinationRelative);
    expect(requests, 1);

    final duplicate = await manager.downloadTrack(
      track,
      fileRelativePath: destinationRelative,
    );
    expect(duplicate.alreadyInstalled, isTrue);
    expect(requests, 1);

    final destination = File(p.join(root.path, destinationRelative));
    await destination.writeAsBytes([1, 2, 3, 4]);
    final repaired = await manager.downloadTrack(
      track,
      fileRelativePath: destinationRelative,
    );
    expect(repaired.alreadyInstalled, isFalse);
    expect(requests, 2);
    expect(await destination.readAsBytes(), _bytes);
  });

  test('cleans leftover partial files from the temp directory', () async {
    final manager = SoundtrackDownloadManager(
      rootDirectory: root,
      allowInsecureHttp: true,
    );
    await manager.tempDirectory.create(recursive: true);
    final partial = File(p.join(manager.tempDirectory.path, 'old.part'));
    await partial.writeAsString('partial');
    await manager.cleanPartialDownloads();
    expect(await partial.exists(), isFalse);
  });

  test('requires HTTPS by default and rejects unsafe destinations', () async {
    final manager = SoundtrackDownloadManager(rootDirectory: root);
    final httpTrack = _track(downloadUrl: 'http://example.com/test-track.mp3');
    await expectLater(
      manager.downloadTrack(
        httpTrack,
        fileRelativePath: '.ascbook/soundtracks/catalog/test-track.mp3',
      ),
      throwsA(isA<SoundtrackDownloadException>()),
    );
    final secureTrack = _track(
      downloadUrl: 'https://example.com/test-track.mp3',
    );
    await expectLater(
      manager.downloadTrack(
        secureTrack,
        fileRelativePath: '.ascbook/soundtracks/../../escape.mp3',
      ),
      throwsA(isA<SoundtrackDownloadException>()),
    );
    await expectLater(
      manager.downloadTrack(
        secureTrack,
        fileRelativePath: 'library/escape.mp3',
      ),
      throwsA(isA<SoundtrackDownloadException>()),
    );
  });
}
