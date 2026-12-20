import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'google_drive_auth.dart';

/// A Drive REST call that returned a non-success status.
class DriveApiException implements Exception {
  const DriveApiException(this.message, [this.statusCode]);

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// One file or folder in Google Drive.
class DriveRemoteFile {
  const DriveRemoteFile({
    required this.id,
    required this.name,
    required this.isFolder,
    this.size,
    this.modifiedTime,
    this.md5Checksum,
  });

  final String id;
  final String name;
  final bool isFolder;
  final int? size;
  final String? modifiedTime;
  final String? md5Checksum;

  factory DriveRemoteFile.fromJson(Map<String, dynamic> json) {
    final sizeRaw = json['size'];
    return DriveRemoteFile(
      id: json['id'] as String,
      name: (json['name'] as String?) ?? '',
      isFolder: json['mimeType'] == GoogleDriveApi.folderMime,
      size: sizeRaw is num
          ? sizeRaw.toInt()
          : int.tryParse(sizeRaw?.toString() ?? ''),
      modifiedTime: json['modifiedTime'] as String?,
      md5Checksum: json['md5Checksum'] as String?,
    );
  }
}

/// Drive operations used by the sync engine, so tests can substitute a fake.
abstract class DriveApi {
  Future<String> ensureFolder(String path);

  Future<Map<String, DriveRemoteFile>> listTree(String rootPath);

  Future<String> downloadTextById(String id);

  Future<void> downloadFileById(String id, File destination);

  Future<void> deleteFile(String id);

  Future<DriveRemoteFile> uploadFile({
    required File file,
    required String remotePath,
    String? existingId,
  });

  void close();
}

/// Minimal Google Drive v3 client for the `drive.file` scope.
///
/// Drive addresses files by id. This client keeps a path-to-id cache for the
/// current session and talks to the REST API directly from the device.
class GoogleDriveApi implements DriveApi {
  GoogleDriveApi(this.auth) {
    _http.connectionTimeout = const Duration(seconds: 20);
  }

  static const folderMime = 'application/vnd.google-apps.folder';
  static const _apiBase = 'https://www.googleapis.com/drive/v3';
  static const _uploadBase = 'https://www.googleapis.com/upload/drive/v3';
  static const _multipartLimit = 4 * 1024 * 1024;
  static const _fields = 'id,name,mimeType,size,modifiedTime,md5Checksum';

  final GoogleDriveAuth auth;
  final HttpClient _http = HttpClient();
  final Map<String, String> _idCache = {};

  @override
  void close() {
    _http.close(force: true);
  }

  Future<HttpClientResponse> _send(
    String method,
    Uri uri, {
    Map<String, String>? query,
    Map<String, String>? headers,
    List<int>? bytes,
    File? file,
  }) async {
    final target = query == null || query.isEmpty
        ? uri
        : uri.replace(queryParameters: {...uri.queryParameters, ...query});
    var refreshed = false;
    for (var attempt = 0; ; attempt++) {
      final token = await auth.accessToken(forceRefresh: refreshed);
      final request = await _http.openUrl(method, target);
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      headers?.forEach(request.headers.set);
      request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      if (bytes != null) {
        request.contentLength = bytes.length;
        request.add(bytes);
      } else if (file != null) {
        request.contentLength = await file.length();
        await request.addStream(file.openRead());
      }
      final response = await request.close();
      if (response.statusCode == HttpStatus.unauthorized && !refreshed) {
        refreshed = true;
        await response.drain<void>();
        continue;
      }
      final retryableMethod = method != 'POST';
      if (retryableMethod &&
          (response.statusCode == HttpStatus.tooManyRequests ||
              response.statusCode >= 500) &&
          attempt < 4) {
        await response.drain<void>();
        final retryAfter = int.tryParse(
          response.headers.value(HttpHeaders.retryAfterHeader) ?? '',
        );
        final delay = retryAfter != null
            ? Duration(seconds: retryAfter.clamp(0, 60))
            : Duration(milliseconds: 500 * (1 << attempt));
        await Future<void>.delayed(delay);
        continue;
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final body = await utf8.decoder.bind(response).join();
        throw DriveApiException(
          'Google Drive request failed (${response.statusCode}): $body',
          response.statusCode,
        );
      }
      return response;
    }
  }

  Future<String> _sendText(
    String method,
    Uri uri, {
    Map<String, String>? query,
    Map<String, String>? headers,
    List<int>? bytes,
  }) async {
    final response = await _send(
      method,
      uri,
      query: query,
      headers: headers,
      bytes: bytes,
    );
    return utf8.decoder.bind(response).join();
  }

  String _escapeQuery(String value) =>
      value.replaceAll('\\', '\\\\').replaceAll("'", r"\'");

  Future<String?> _findChildId(String name, String parentId) async {
    final text = await _sendText(
      'GET',
      Uri.parse('$_apiBase/files'),
      query: {
        'q':
            "name = '${_escapeQuery(name)}' and '$parentId' in parents "
            'and trashed = false',
        'fields': 'files(id,name)',
      },
    );
    final decoded = jsonDecode(text) as Map<String, dynamic>;
    final files = decoded['files'];
    if (files is! List || files.isEmpty) return null;
    final ids = [
      for (final file in files)
        if (file is Map && file['id'] is String) file['id'] as String,
    ]..sort();
    return ids.isEmpty ? null : ids.first;
  }

  Future<List<DriveRemoteFile>> _listChildren(String folderId) async {
    final files = <DriveRemoteFile>[];
    String? pageToken;
    do {
      final text = await _sendText(
        'GET',
        Uri.parse('$_apiBase/files'),
        query: {
          'q': "'$folderId' in parents and trashed = false",
          'fields': 'nextPageToken,files($_fields)',
          'pageSize': '1000',
          'pageToken': ?pageToken,
        },
      );
      final decoded = jsonDecode(text) as Map<String, dynamic>;
      final raw = decoded['files'];
      if (raw is List) {
        for (final item in raw) {
          if (item is Map) {
            files.add(DriveRemoteFile.fromJson(item.cast<String, dynamic>()));
          }
        }
      }
      pageToken = decoded['nextPageToken'] as String?;
    } while (pageToken != null && pageToken.isNotEmpty);
    return files;
  }

  /// Finds a folder by absolute path, or returns null when any part is absent.
  Future<String?> resolveFolder(String path) async {
    final segments = path.split('/').where((s) => s.isNotEmpty).toList();
    var parent = 'root';
    var prefix = '';
    for (final segment in segments) {
      prefix = '$prefix/$segment';
      final cached = _idCache[prefix];
      if (cached != null) {
        parent = cached;
        continue;
      }
      final id = await _findChildId(segment, parent);
      if (id == null) return null;
      _idCache[prefix] = id;
      parent = id;
    }
    return parent;
  }

  /// Creates missing folders along [path] and returns the deepest folder id.
  @override
  Future<String> ensureFolder(String path) async {
    final segments = path.split('/').where((s) => s.isNotEmpty).toList();
    var parent = 'root';
    var prefix = '';
    for (final segment in segments) {
      prefix = '$prefix/$segment';
      final cached = _idCache[prefix];
      if (cached != null) {
        parent = cached;
        continue;
      }
      var id = await _findChildId(segment, parent);
      if (id == null) {
        final body = jsonEncode({
          'name': segment,
          'mimeType': folderMime,
          'parents': [parent],
        });
        final text = await _sendText(
          'POST',
          Uri.parse('$_apiBase/files'),
          query: {'fields': 'id'},
          headers: {'Content-Type': 'application/json; charset=UTF-8'},
          bytes: utf8.encode(body),
        );
        final decoded = jsonDecode(text) as Map<String, dynamic>;
        id = decoded['id'] as String;
      }
      _idCache[prefix] = id;
      parent = id;
    }
    return parent;
  }

  /// Lists every file below [rootPath] keyed by its path relative to the root.
  ///
  /// Returns an empty map when the root folder does not exist yet.
  @override
  Future<Map<String, DriveRemoteFile>> listTree(String rootPath) async {
    final folderId = await resolveFolder(rootPath);
    if (folderId == null) return {};
    final result = <String, DriveRemoteFile>{};
    Future<void> walk(String id, String prefix) async {
      for (final child in await _listChildren(id)) {
        final relative = prefix.isEmpty ? child.name : '$prefix/${child.name}';
        if (child.isFolder) {
          await walk(child.id, relative);
        } else {
          result[relative] = child;
        }
      }
    }

    await walk(folderId, '');
    return result;
  }

  @override
  Future<String> downloadTextById(String id) async {
    final response = await _send(
      'GET',
      Uri.parse('$_apiBase/files/$id'),
      query: {'alt': 'media'},
    );
    return utf8.decoder.bind(response).join();
  }

  @override
  Future<void> downloadFileById(String id, File destination) async {
    await destination.parent.create(recursive: true);
    final response = await _send(
      'GET',
      Uri.parse('$_apiBase/files/$id'),
      query: {'alt': 'media'},
    );
    final sink = destination.openWrite();
    try {
      await sink.addStream(response);
    } finally {
      await sink.close();
    }
  }

  @override
  Future<void> deleteFile(String id) async {
    await _sendText('DELETE', Uri.parse('$_apiBase/files/$id'));
  }

  /// Uploads a file to [remotePath], overwriting [existingId] when known.
  @override
  Future<DriveRemoteFile> uploadFile({
    required File file,
    required String remotePath,
    String? existingId,
  }) async {
    final segments = remotePath.split('/').where((s) => s.isNotEmpty).toList();
    if (segments.isEmpty) {
      throw const DriveApiException('Upload path is empty.');
    }
    final name = segments.removeLast();
    final parentPath = segments.isEmpty ? '/' : '/${segments.join('/')}';
    final parentId = await ensureFolder(parentPath);
    final size = await file.length();
    final existing = existingId ?? await _findChildId(name, parentId);
    final metadata = jsonEncode(
      existing == null
          ? {
              'name': name,
              'parents': [parentId],
            }
          : {'name': name},
    );
    if (size <= _multipartLimit) {
      const boundary = 'ascbook-drive-multipart-6f2c1d';
      final head = utf8.encode(
        '--$boundary\r\n'
        'Content-Type: application/json; charset=UTF-8\r\n\r\n'
        '$metadata\r\n'
        '--$boundary\r\n'
        'Content-Type: application/octet-stream\r\n\r\n',
      );
      final tail = utf8.encode('\r\n--$boundary--');
      final content = await file.readAsBytes();
      final builder = BytesBuilder(copy: false)
        ..add(head)
        ..add(content)
        ..add(tail);
      final uri = existing == null
          ? Uri.parse('$_uploadBase/files')
          : Uri.parse('$_uploadBase/files/$existing');
      final text = await _sendText(
        existing == null ? 'POST' : 'PATCH',
        uri,
        query: {'uploadType': 'multipart', 'fields': _fields},
        headers: {'Content-Type': 'multipart/related; boundary=$boundary'},
        bytes: builder.takeBytes(),
      );
      return DriveRemoteFile.fromJson(
        (jsonDecode(text) as Map).cast<String, dynamic>(),
      );
    }

    final initUri = existing == null
        ? Uri.parse('$_uploadBase/files')
        : Uri.parse('$_uploadBase/files/$existing');
    final init = await _send(
      existing == null ? 'POST' : 'PATCH',
      initUri,
      query: {'uploadType': 'resumable', 'fields': _fields},
      headers: {
        'Content-Type': 'application/json; charset=UTF-8',
        'X-Upload-Content-Type': 'application/octet-stream',
        'X-Upload-Content-Length': '$size',
      },
      bytes: utf8.encode(metadata),
    );
    final location = init.headers.value('location');
    await init.drain<void>();
    if (location == null || location.isEmpty) {
      throw const DriveApiException(
        'Google Drive did not return an upload session.',
      );
    }
    final put = await _http.openUrl('PUT', Uri.parse(location));
    put.headers.set(HttpHeaders.contentTypeHeader, 'application/octet-stream');
    put.contentLength = size;
    await put.addStream(file.openRead());
    final response = await put.close();
    final body = await utf8.decoder.bind(response).join();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw DriveApiException(
        'Google Drive upload failed (${response.statusCode}): $body',
        response.statusCode,
      );
    }
    return DriveRemoteFile.fromJson(
      (jsonDecode(body) as Map).cast<String, dynamic>(),
    );
  }
}
