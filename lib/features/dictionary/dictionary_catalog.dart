import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../../l10n/strings.dart';

class DictionaryCatalogEntry {
  const DictionaryCatalogEntry({
    required this.catalogId,
    required this.id,
    required this.providerId,
    required this.providerName,
    required this.version,
    required this.downloadUrl,
    required this.downloadSize,
    required this.checksumAlgorithm,
    required this.checksum,
    required this.archiveExtension,
    required this.licenseName,
    required this.licenseUrl,
    this.headwords,
    this.releaseDate,
    this.sourceUrl,
    this.attributionNote,
    this.description,
  });

  final String catalogId;
  final String id;
  final String providerId;
  final String providerName;
  final String version;
  final int? headwords;
  final DateTime? releaseDate;
  final Uri downloadUrl;
  final int downloadSize;
  final String checksumAlgorithm;
  final String checksum;
  final String archiveExtension;
  final String licenseName;
  final Uri licenseUrl;
  final Uri? sourceUrl;
  final String? attributionNote;
  final String? description;

  static DictionaryCatalogEntry? fromFreeDictJson(Object? value) {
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
    if (!_isVersion(version) || releases is! List) return null;

    final release = releases.whereType<Map<String, dynamic>>().firstWhere(
      (candidate) => candidate['platform'] == 'stardict',
      orElse: () => const {},
    );
    final download = Uri.tryParse('${release['URL']}');
    final size = int.tryParse('${release['size']}');
    final checksum = release['checksum'];
    final headwords = int.tryParse('$headwordsValue');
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

    final sourceUrl = _safeSourceUrl(source);
    return DictionaryCatalogEntry(
      catalogId: 'freedict:$id',
      id: id,
      providerId: 'freedict',
      providerName: AppStrings.dictionaryCatalogFreeDict,
      version: version,
      headwords: headwords,
      releaseDate: releaseDate is String
          ? DateTime.tryParse(releaseDate)
          : null,
      downloadUrl: download,
      downloadSize: size,
      checksumAlgorithm: 'sha512',
      checksum: checksum.toLowerCase(),
      archiveExtension: '.tar.xz',
      licenseName: AppStrings.dictionaryLicenseVaries,
      licenseUrl: Uri.parse(DictionaryCatalogClient.freeDictLicenseUrl),
      sourceUrl: sourceUrl,
    );
  }

  static DictionaryCatalogEntry? fromReaderDictRelease(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    final version = value['tag_name'];
    final published = value['published_at'];
    final assets = value['assets'];
    if (!_isVersion(version) || assets is! List) return null;
    final asset = assets.whereType<Map<String, dynamic>>().firstWhere(
      (candidate) => candidate['name'] == 'en-en.zip',
      orElse: () => const {},
    );
    final download = Uri.tryParse('${asset['browser_download_url']}');
    final size = asset['size'];
    final digest = asset['digest'];
    if (download == null ||
        download.scheme != 'https' ||
        download.host != 'github.com' ||
        !download.path.startsWith(
          '/DanielGregorini/koreader-dicts/releases/download/',
        ) ||
        !download.path.endsWith('/en-en.zip') ||
        size is! int ||
        size <= 0 ||
        size > DictionaryCatalogClient.maxDownloadBytes ||
        digest is! String ||
        !RegExp(r'^sha256:[a-fA-F0-9]{64}$').hasMatch(digest)) {
      return null;
    }

    return DictionaryCatalogEntry(
      catalogId: 'reader-dict:en-en',
      id: 'en-en',
      providerId: 'reader-dict',
      providerName: AppStrings.dictionaryCatalogReaderDict,
      version: version,
      headwords: null,
      releaseDate: published is String ? DateTime.tryParse(published) : null,
      downloadUrl: download,
      downloadSize: size,
      checksumAlgorithm: 'sha256',
      checksum: digest.substring('sha256:'.length).toLowerCase(),
      archiveExtension: '.zip',
      licenseName: AppStrings.dictionaryLicenseCcBySa4,
      licenseUrl: Uri.parse('https://creativecommons.org/licenses/by-sa/4.0/'),
      sourceUrl: Uri.parse(
        'https://danielgregorini.github.io/koreader-dicts/en/en-en/',
      ),
      attributionNote: AppStrings.dictionaryEnglishAttribution,
      description: AppStrings.dictionaryEnglishDescription,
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

  static const freeDictCatalogUrl =
      'https://freedict.org/freedict-database.json';
  static const readerDictReleaseUrl =
      'https://api.github.com/repos/DanielGregorini/koreader-dicts/releases/latest';
  static const freeDictLicenseUrl =
      'https://freedict.org/documentation/#licencing-and-reuse';
  static const maxDownloadBytes = 1 << 30;
  static const _maxCatalogBytes = 20 * 1024 * 1024;
  static const _requestTimeout = Duration(seconds: 60);

  final HttpClient _httpClient;
  HttpClientRequest? _activeRequest;
  bool _cancelled = false;
  String? _warning;

  String? get warning => _warning;

  Future<List<DictionaryCatalogEntry>> load() async {
    _warning = null;
    final entries = <DictionaryCatalogEntry>[];
    final failures = <String>[];
    try {
      final decoded = await _getJson(Uri.parse(freeDictCatalogUrl));
      if (decoded is! List) {
        throw const DictionaryCatalogException(
          AppStrings.dictionaryCatalogBadFormat,
        );
      }
      for (final item in decoded) {
        final entry = DictionaryCatalogEntry.fromFreeDictJson(item);
        if (entry != null) entries.add(entry);
      }
    } on Object catch (error) {
      failures.add('${AppStrings.dictionaryCatalogFreeDict}: $error');
    }

    try {
      final decoded = await _getJson(Uri.parse(readerDictReleaseUrl));
      final entry = DictionaryCatalogEntry.fromReaderDictRelease(decoded);
      if (entry == null) {
        throw const DictionaryCatalogException(
          AppStrings.dictionaryCatalogEntryInvalid,
        );
      }
      entries.add(entry);
    } on Object catch (error) {
      failures.add('${AppStrings.dictionaryCatalogReaderDict}: $error');
    }

    if (failures.isNotEmpty) {
      _warning = AppStrings.dictionaryCatalogPartialWarning(failures.join(' '));
    }
    if (entries.isEmpty) {
      throw DictionaryCatalogException(
        _warning ?? AppStrings.dictionaryCatalogNoDownloads,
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
      '${destination.path}${Platform.pathSeparator}'
      '${DateTime.now().microsecondsSinceEpoch}'
      '${entry.archiveExtension}.part',
    );
    try {
      final response = await _openDownload(entry);
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw DictionaryCatalogException(
          AppStrings.dictionaryDownloadHttpError(
            entry.providerName,
            response.statusCode,
          ),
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
      final digest = entry.checksumAlgorithm == 'sha256'
          ? await sha256.bind(file.openRead()).first
          : await sha512.bind(file.openRead()).first;
      if (_cancelled) throw const DictionaryDownloadCancelled();
      if (digest.toString() != entry.checksum) {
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

  Future<dynamic> _getJson(Uri uri) async {
    final request = await _httpClient.getUrl(uri).timeout(_requestTimeout);
    request.followRedirects = false;
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    request.headers.set(
      HttpHeaders.userAgentHeader,
      'Mestiora dictionary catalog',
    );
    final response = await request.close().timeout(_requestTimeout);
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      throw DictionaryCatalogException(
        AppStrings.dictionaryCatalogHttpError(uri.host, response.statusCode),
      );
    }
    if (response.contentLength > _maxCatalogBytes) {
      await response.drain<void>();
      throw const DictionaryCatalogException(
        AppStrings.dictionaryCatalogTooLarge,
      );
    }
    var received = 0;
    final parts = <String>[];
    final sink = utf8.decoder.startChunkedConversion(
      StringConversionSink.withCallback((part) => parts.add(part)),
    );
    try {
      await for (final chunk in response.timeout(_requestTimeout)) {
        received += chunk.length;
        if (received > _maxCatalogBytes) {
          throw const DictionaryCatalogException(
            AppStrings.dictionaryCatalogTooLarge,
          );
        }
        sink.add(chunk);
      }
      sink.close();
    } on FormatException {
      throw const DictionaryCatalogException(
        AppStrings.dictionaryCatalogBadFormat,
      );
    }
    try {
      return jsonDecode(parts.join());
    } on FormatException {
      throw const DictionaryCatalogException(
        AppStrings.dictionaryCatalogBadFormat,
      );
    }
  }

  Future<HttpClientResponse> _openDownload(DictionaryCatalogEntry entry) async {
    var uri = entry.downloadUrl;
    for (var redirects = 0; redirects <= 5; redirects++) {
      _validateDownloadUri(entry, uri);
      final request = await _httpClient.getUrl(uri).timeout(_requestTimeout);
      _activeRequest = request;
      request.followRedirects = false;
      request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      if (_cancelled) request.abort(const HttpException('Download cancelled.'));
      final response = await request.close().timeout(_requestTimeout);
      if (!_isRedirect(response.statusCode)) return response;
      final location = response.headers.value(HttpHeaders.locationHeader);
      await response.drain<void>();
      if (entry.providerId != 'reader-dict' || location == null) {
        throw DictionaryCatalogException(
          AppStrings.dictionaryDownloadHttpError(
            entry.providerName,
            response.statusCode,
          ),
        );
      }
      uri = uri.resolve(location);
    }
    throw const DictionaryCatalogException(
      AppStrings.dictionaryDownloadRedirectLimit,
    );
  }

  void _validateEntry(DictionaryCatalogEntry entry) {
    if (entry.downloadSize <= 0 ||
        entry.downloadSize > maxDownloadBytes ||
        !_isVersion(entry.version) ||
        (entry.checksumAlgorithm == 'sha512' &&
            !RegExp(r'^[a-f0-9]{128}$').hasMatch(entry.checksum)) ||
        (entry.checksumAlgorithm == 'sha256' &&
            !RegExp(r'^[a-f0-9]{64}$').hasMatch(entry.checksum))) {
      throw const DictionaryCatalogException(
        AppStrings.dictionaryCatalogEntryInvalid,
      );
    }
    _validateDownloadUri(entry, entry.downloadUrl);
  }

  void _validateDownloadUri(DictionaryCatalogEntry entry, Uri uri) {
    final isHttps = uri.scheme == 'https' && uri.userInfo.isEmpty;
    final isFreeDict =
        entry.providerId == 'freedict' &&
        uri.host == 'download.freedict.org' &&
        uri.path.endsWith('.stardict.tar.xz');
    final isReaderDict =
        entry.providerId == 'reader-dict' &&
        (uri.host == 'github.com' ||
            uri.host.endsWith('.githubusercontent.com')) &&
        (uri.host != 'github.com' ||
            (uri.path.startsWith(
                  '/DanielGregorini/koreader-dicts/releases/download/',
                ) &&
                uri.path.endsWith('/en-en.zip')));
    if (!isHttps || (!isFreeDict && !isReaderDict)) {
      throw const DictionaryCatalogException(
        AppStrings.dictionaryCatalogEntryInvalid,
      );
    }
  }

  bool _isRedirect(int status) =>
      status == HttpStatus.movedPermanently ||
      status == HttpStatus.found ||
      status == HttpStatus.seeOther ||
      status == HttpStatus.temporaryRedirect ||
      status == HttpStatus.permanentRedirect;

  Future<void> _deleteFile(File file) async {
    if (await file.exists()) await file.delete();
  }
}

Uri? _safeSourceUrl(Object? value) {
  if (value is! String) return null;
  final uri = Uri.tryParse(value);
  if (uri == null ||
      uri.host.isEmpty ||
      (uri.scheme != 'https' && uri.scheme != 'http')) {
    return null;
  }
  return uri;
}

bool _isVersion(Object? value) =>
    value is String &&
    value.isNotEmpty &&
    value.length <= 32 &&
    RegExp(r'^[a-zA-Z0-9._+-]+$').hasMatch(value);
