import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../l10n/strings.dart';

class DictionaryCatalogEntry {
  const DictionaryCatalogEntry({
    required this.id,
    required this.version,
    required this.headwords,
    required this.releaseDate,
    required this.downloadUrl,
    required this.downloadSize,
    required this.sha512,
    this.sourceUrl,
  });

  final String id;
  final String version;
  final int headwords;
  final DateTime? releaseDate;
  final Uri downloadUrl;
  final int downloadSize;
  final String sha512;
  final Uri? sourceUrl;

  static DictionaryCatalogEntry? fromJson(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    final id = value['name'];
    final version = value['edition'];
    final releaseDate = value['date'];
    final headwordsValue = value['headwords'];
    final source = value['sourceURL'];
    final releases = value['releases'];
    if (id is! String || !RegExp(r'^[a-z]{3}-[a-z]{3}$').hasMatch(id)) {
      return null;
    }
    if (version is! String ||
        version.isEmpty ||
        version.length > 32 ||
        !RegExp(r'^[a-zA-Z0-9._+-]+$').hasMatch(version)) {
      return null;
    }
    final date = releaseDate is String ? DateTime.tryParse(releaseDate) : null;
    final headwords = int.tryParse('$headwordsValue');
    if (headwords == null || headwords < 0 || releases is! List) return null;

    final release = releases
        .cast<Object?>()
        .whereType<Map<String, dynamic>>()
        .firstWhere(
          (candidate) => candidate['platform'] == 'stardict',
          orElse: () => const {},
        );
    final download = Uri.tryParse('${release['URL']}');
    final size = int.tryParse('${release['size']}');
    final checksum = release['checksum'];
    if (download == null ||
        download.scheme != 'https' ||
        download.host != 'download.freedict.org' ||
        !download.path.endsWith('.stardict.tar.xz') ||
        size == null ||
        size <= 0 ||
        size > DictionaryCatalogClient.maxDownloadBytes ||
        checksum is! String ||
        !RegExp(r'^[a-fA-F0-9]{128}$').hasMatch(checksum)) {
      return null;
    }

    final sourceUrl = source is String ? Uri.tryParse(source) : null;
    return DictionaryCatalogEntry(
      id: id,
      version: version,
      headwords: headwords,
      releaseDate: date,
      downloadUrl: download,
      downloadSize: size,
      sha512: checksum.toLowerCase(),
      sourceUrl:
          sourceUrl != null &&
              (sourceUrl.scheme == 'https' || sourceUrl.scheme == 'http')
          ? sourceUrl
          : null,
    );
  }
}

class DictionaryCatalogException implements Exception {
  const DictionaryCatalogException(this.message);

  final String message;

  @override
  String toString() => message;
}

class DictionaryDownloadCancelled implements Exception {
  const DictionaryDownloadCancelled();
}

class DictionaryCatalogClient {
  DictionaryCatalogClient({HttpClient? httpClient})
    : _httpClient = httpClient ?? HttpClient() {
    _httpClient.connectionTimeout = const Duration(seconds: 20);
  }

  static const catalogUrl = 'https://freedict.org/freedict-database.json';
  static const licenseUrl =
      'https://freedict.org/documentation/#licencing-and-reuse';
  static const maxDownloadBytes = 1 << 30;
  static const _maxCatalogBytes = 20 * 1024 * 1024;
  static const _requestTimeout = Duration(seconds: 60);

  final HttpClient _httpClient;
  HttpClientRequest? _activeRequest;
  bool _cancelled = false;

  Future<List<DictionaryCatalogEntry>> load() async {
    final uri = Uri.parse(catalogUrl);
    final request = await _httpClient.getUrl(uri).timeout(_requestTimeout);
    request.followRedirects = false;
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    final response = await request.close().timeout(_requestTimeout);
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      throw DictionaryCatalogException(
        AppStrings.dictionaryCatalogHttpError(response.statusCode),
      );
    }
    if (response.contentLength > _maxCatalogBytes) {
      await response.drain<void>();
      throw const DictionaryCatalogException(
        AppStrings.dictionaryCatalogTooLarge,
      );
    }
    final bytes = BytesBuilder(copy: false);
    var received = 0;
    await for (final chunk in response.timeout(_requestTimeout)) {
      received += chunk.length;
      if (received > _maxCatalogBytes) {
        throw const DictionaryCatalogException(
          AppStrings.dictionaryCatalogTooLarge,
        );
      }
      bytes.add(chunk);
    }

    final decoded = jsonDecode(utf8.decode(bytes.takeBytes()));
    if (decoded is! List) {
      throw const DictionaryCatalogException(
        AppStrings.dictionaryCatalogBadFormat,
      );
    }
    final entries = <DictionaryCatalogEntry>[];
    for (final item in decoded) {
      final entry = DictionaryCatalogEntry.fromJson(item);
      if (entry != null) entries.add(entry);
    }
    if (entries.isEmpty) {
      throw const DictionaryCatalogException(
        AppStrings.dictionaryCatalogNoDownloads,
      );
    }
    entries.sort((a, b) => a.id.compareTo(b.id));
    return entries;
  }

  Future<File> download(
    DictionaryCatalogEntry entry, {
    required Directory destination,
    required void Function(int received, int total) onProgress,
  }) async {
    if (_activeRequest != null) {
      throw StateError('A dictionary download is already in progress.');
    }
    _validateEntry(entry);
    _cancelled = false;
    await destination.create(recursive: true);
    final file = File(
      '${destination.path}${Platform.pathSeparator}${DateTime.now().microsecondsSinceEpoch}.tar.xz.part',
    );
    try {
      final request = await _httpClient
          .getUrl(entry.downloadUrl)
          .timeout(_requestTimeout);
      _activeRequest = request;
      request.followRedirects = false;
      request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      if (_cancelled) request.abort(const HttpException('Download cancelled.'));
      final response = await request.close().timeout(_requestTimeout);
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw DictionaryCatalogException(
          AppStrings.dictionaryDownloadHttpError(response.statusCode),
        );
      }
      if (response.contentLength >= 0 &&
          response.contentLength != entry.downloadSize) {
        await response.drain<void>();
        throw const DictionaryCatalogException(
          AppStrings.dictionaryDownloadSizeMismatch,
        );
      }

      var received = 0;
      final output = file.openWrite();
      try {
        await for (final chunk in response.timeout(_requestTimeout)) {
          if (_cancelled) throw const DictionaryDownloadCancelled();
          received += chunk.length;
          if (received > entry.downloadSize || received > maxDownloadBytes) {
            throw const DictionaryCatalogException(
              AppStrings.dictionaryDownloadExceededSize,
            );
          }
          output.add(chunk);
          onProgress(received, entry.downloadSize);
        }
      } finally {
        await output.close();
      }
      if (_cancelled) throw const DictionaryDownloadCancelled();
      if (received != entry.downloadSize) {
        throw const DictionaryCatalogException(
          AppStrings.dictionaryDownloadIncomplete,
        );
      }
      final digest = await sha512.bind(file.openRead()).first;
      if (_cancelled) throw const DictionaryDownloadCancelled();
      if (digest.toString() != entry.sha512) {
        throw const DictionaryCatalogException(
          AppStrings.dictionaryDownloadChecksumFailed,
        );
      }
      return await file.rename(file.path.substring(0, file.path.length - 5));
    } on Object {
      await _deleteFile(file);
      if (_cancelled) throw const DictionaryDownloadCancelled();
      rethrow;
    } finally {
      _activeRequest = null;
      _cancelled = false;
    }
  }

  void cancelDownload() {
    _cancelled = true;
    _activeRequest?.abort(const HttpException('Download cancelled.'));
  }

  Future<void> close() async {
    cancelDownload();
    _httpClient.close(force: true);
  }

  void _validateEntry(DictionaryCatalogEntry entry) {
    if (!RegExp(r'^[a-z]{3}-[a-z]{3}$').hasMatch(entry.id) ||
        entry.downloadUrl.scheme != 'https' ||
        entry.downloadUrl.host != 'download.freedict.org' ||
        !entry.downloadUrl.path.endsWith('.stardict.tar.xz') ||
        entry.downloadSize <= 0 ||
        entry.downloadSize > maxDownloadBytes ||
        !RegExp(r'^[a-f0-9]{128}$').hasMatch(entry.sha512)) {
      throw const DictionaryCatalogException(
        AppStrings.dictionaryCatalogEntryInvalid,
      );
    }
  }

  Future<void> _deleteFile(File file) async {
    if (await file.exists()) await file.delete();
  }
}
