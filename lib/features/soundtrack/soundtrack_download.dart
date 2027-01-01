import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'soundtrack_models.dart';

/// Error with a reader-facing message from a catalog download.
class SoundtrackDownloadException implements Exception {
  const SoundtrackDownloadException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Result of a verified, atomically installed catalog download.
class SoundtrackDownloadResult {
  const SoundtrackDownloadResult({
    required this.fileRelativePath,
    required this.sizeBytes,
    required this.sha256,
    required this.alreadyInstalled,
  });

  final String fileRelativePath;
  final int sizeBytes;
  final String sha256;

  /// True when a valid installed copy was already present.
  final bool alreadyInstalled;
}

/// Downloads catalog tracks to a temp file, verifies size and SHA-256, then
/// atomically moves the verified file into `.ascbook/soundtracks/`.
class SoundtrackDownloadManager {
  SoundtrackDownloadManager({
    required this.rootDirectory,
    this.httpClientFactory,
    this.maxAttempts = 2,
    this.retryDelay = const Duration(milliseconds: 500),
    this.timeout = const Duration(seconds: 60),
    this.allowInsecureHttp = false,
  });

  final Directory rootDirectory;
  final HttpClient Function()? httpClientFactory;
  final int maxAttempts;
  final Duration retryDelay;
  final Duration timeout;

  /// Allows plain HTTP download URLs for local tests. Production catalog
  /// downloads require HTTPS.
  final bool allowInsecureHttp;

  static const String soundtracksRelativeDir = '.ascbook/soundtracks';
  static const String catalogRelativeDir = '$soundtracksRelativeDir/catalog';
  static const String customRelativeDir = '$soundtracksRelativeDir/custom';
  static const String tempRelativeDir = '$soundtracksRelativeDir/tmp';

  Directory get tempDirectory =>
      Directory(p.join(rootDirectory.path, tempRelativeDir));

  /// Removes leftover partial downloads from a previous run.
  Future<void> cleanPartialDownloads() async {
    final directory = tempDirectory;
    if (!await directory.exists()) return;
    try {
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is File) {
          try {
            await entity.delete();
          } on Object {
            // A locked leftover file does not block future downloads.
          }
        }
      }
    } on Object {
      // Ignore an unreadable temp directory.
    }
  }

  /// Downloads [track] into [fileRelativePath] under the library root.
  ///
  /// If a valid file already exists at the destination it is reused without a
  /// network request. Otherwise the response is written to a `.part` file in
  /// the temp folder, verified against [SoundtrackTrack.sizeBytes] and
  /// [SoundtrackTrack.sha256], and only then moved into place atomically.
  Future<SoundtrackDownloadResult> downloadTrack(
    SoundtrackTrack track, {
    required String fileRelativePath,
    void Function(double progress)? onProgress,
  }) async {
    final expectedSha = track.sha256.toLowerCase();
    final expectedSize = track.sizeBytes;
    final uri = Uri.tryParse(track.downloadUrl.trim());
    final schemeAllowed =
        uri != null &&
        (uri.scheme == 'https' ||
            (allowInsecureHttp && uri.scheme == 'http'));
    if (!schemeAllowed || uri.host.isEmpty) {
      throw const SoundtrackDownloadException(
        'This track does not have a valid HTTPS download URL.',
      );
    }
    if (expectedSize <= 0 ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(expectedSha)) {
      throw const SoundtrackDownloadException(
        'This track is missing its size or checksum.',
      );
    }
    final normalizedRelative = fileRelativePath.replaceAll('\\', '/');
    if (normalizedRelative.startsWith('/') ||
        normalizedRelative.contains('..') ||
        !normalizedRelative.startsWith('$catalogRelativeDir/')) {
      throw const SoundtrackDownloadException(
        'The download destination is not valid.',
      );
    }
    final destination = File(p.join(rootDirectory.path, normalizedRelative));
    await destination.parent.create(recursive: true);

    if (await destination.exists()) {
      final existingSize = await destination.length();
      if (existingSize == expectedSize &&
          await _sha256OfFile(destination) == expectedSha) {
        onProgress?.call(1);
        return SoundtrackDownloadResult(
          fileRelativePath: normalizedRelative,
          sizeBytes: existingSize,
          sha256: expectedSha,
          alreadyInstalled: true,
        );
      }
      try {
        await destination.delete();
      } on Object {
        // A rename below will replace it or fail with a readable error.
      }
    }

    await tempDirectory.create(recursive: true);
    final tempFile = File(
      p.join(
        tempDirectory.path,
        '${track.id}-${DateTime.now().microsecondsSinceEpoch}.part',
      ),
    );

    Object? lastError;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      try {
        await _downloadOnce(
          uri,
          tempFile,
          expectedSize: expectedSize,
          expectedSha: expectedSha,
          onProgress: onProgress,
        );
        await _atomicMove(tempFile, destination);
        return SoundtrackDownloadResult(
          fileRelativePath: normalizedRelative,
          sizeBytes: expectedSize,
          sha256: expectedSha,
          alreadyInstalled: false,
        );
      } on Object catch (error) {
        lastError = error;
        await _deleteQuietly(tempFile);
        if (attempt + 1 >= maxAttempts) break;
        if (retryDelay > Duration.zero) {
          await Future<void>.delayed(retryDelay);
        }
      }
    }
    if (lastError is SoundtrackDownloadException) throw lastError;
    throw const SoundtrackDownloadException(
      'Could not download this track. Check your connection and try again.',
    );
  }

  Future<void> _downloadOnce(
    Uri uri,
    File tempFile, {
    required int expectedSize,
    required String expectedSha,
    void Function(double progress)? onProgress,
  }) async {
    final client = httpClientFactory?.call() ?? HttpClient();
    client.connectionTimeout ??= const Duration(seconds: 15);
    IOSink? sink;
    try {
      final request = await client.getUrl(uri).timeout(timeout);
      request.headers.set(HttpHeaders.acceptHeader, '*/*');
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'Mestiora/0.1 (reading soundtrack catalog)',
      );
      final response = await request.close().timeout(timeout);
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>().catchError((_) {});
        throw SoundtrackDownloadException(
          'The download server returned HTTP ${response.statusCode}.',
        );
      }
      sink = tempFile.openWrite();
      var received = 0;
      var lastReported = -1;
      await for (final chunk in response.timeout(timeout)) {
        received += chunk.length;
        sink.add(chunk);
        final percent = ((received / expectedSize) * 100)
            .clamp(0, 100)
            .floor();
        if (percent != lastReported) {
          lastReported = percent;
          onProgress?.call((received / expectedSize).clamp(0.0, 1.0));
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;

      final actualSize = await tempFile.length();
      if (actualSize != expectedSize) {
        throw SoundtrackDownloadException(
          'The downloaded file size did not match (expected $expectedSize bytes, got $actualSize).',
        );
      }
      final actualSha = await _sha256OfFile(tempFile);
      if (actualSha != expectedSha) {
        throw const SoundtrackDownloadException(
          'The downloaded file failed its checksum check.',
        );
      }
      onProgress?.call(1);
    } on SoundtrackDownloadException {
      rethrow;
    } on TimeoutException {
      throw const SoundtrackDownloadException('The download timed out.');
    } on SocketException {
      throw const SoundtrackDownloadException(
        'Could not reach the download server. Check your connection.',
      );
    } on HandshakeException {
      throw const SoundtrackDownloadException(
        'Could not establish a secure connection to the download server.',
      );
    } on HttpException {
      throw const SoundtrackDownloadException(
        'The download request failed.',
      );
    } on Object catch (error) {
      throw SoundtrackDownloadException('Could not download the track: $error');
    } finally {
      if (sink != null) {
        try {
          await sink.close();
        } on Object {
          // The partial file is deleted by the caller.
        }
      }
      client.close(force: true);
    }
  }

  Future<void> _atomicMove(File tempFile, File destination) async {
    try {
      await tempFile.rename(destination.path);
    } on FileSystemException {
      if (await destination.exists()) {
        await destination.delete();
      }
      await tempFile.rename(destination.path);
    }
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on Object {
      // Leftover temp files are cleaned on the next start.
    }
  }
}

Future<String> _sha256OfFile(File file) async =>
    (await sha256.bind(file.openRead()).first).toString();
