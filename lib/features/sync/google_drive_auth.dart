import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

/// Failure while signing in to Google Drive or refreshing a token.
class GoogleDriveAuthException implements Exception {
  const GoogleDriveAuthException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The sign-in or token request could not reach Google.
class GoogleDriveOfflineException extends GoogleDriveAuthException {
  const GoogleDriveOfflineException([super.message = 'No network connection.']);
}

/// Tokens and client credentials for one Google Drive connection.
class GoogleDriveTokens {
  const GoogleDriveTokens({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    required this.clientId,
    this.clientSecret = '',
  });

  final String accessToken;
  final String refreshToken;
  final int expiresAt;
  final String clientId;
  final String clientSecret;

  Map<String, Object?> toJson() => {
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    'expiresAt': expiresAt,
    'clientId': clientId,
    'clientSecret': clientSecret,
  };

  static GoogleDriveTokens? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final access = raw['accessToken'];
    final refresh = raw['refreshToken'];
    final expires = raw['expiresAt'];
    final clientId = raw['clientId'];
    if (access is! String ||
        refresh is! String ||
        expires is! num ||
        clientId is! String) {
      return null;
    }
    return GoogleDriveTokens(
      accessToken: access,
      refreshToken: refresh,
      expiresAt: expires.toInt(),
      clientId: clientId,
      clientSecret: raw['clientSecret'] is String
          ? raw['clientSecret'] as String
          : '',
    );
  }
}

/// Google OAuth 2.0 with PKCE and a loopback redirect, without a server.
///
/// The refresh token stays in the app's support folder on this device. Each
/// access token is refreshed directly against Google's token endpoint.
class GoogleDriveAuth {
  GoogleDriveAuth({String? clientId, String? clientSecret})
    : defaultClientId =
          clientId ?? const String.fromEnvironment('GOOGLE_DRIVE_CLIENT_ID'),
      defaultClientSecret =
          clientSecret ??
          const String.fromEnvironment('GOOGLE_DRIVE_CLIENT_SECRET');

  static const scope = 'https://www.googleapis.com/auth/drive.file';
  static const _authEndpoint = 'https://accounts.google.com/o/oauth2/v2/auth';
  static const _tokenEndpoint = 'https://oauth2.googleapis.com/token';
  static const _aboutEndpoint =
      'https://www.googleapis.com/drive/v3/about?fields=user(emailAddress,displayName)';

  final String defaultClientId;
  final String defaultClientSecret;

  Future<File> _tokenFile() async {
    final directory = await getApplicationSupportDirectory();
    final folder = Directory(p.join(directory.path, 'ascbook'));
    await folder.create(recursive: true);
    return File(p.join(folder.path, 'google_drive_token.json'));
  }

  Future<GoogleDriveTokens?> loadTokens() async {
    final file = await _tokenFile();
    if (!await file.exists()) return null;
    try {
      return GoogleDriveTokens.fromJson(jsonDecode(await file.readAsString()));
    } on Object {
      return null;
    }
  }

  Future<void> _saveTokens(GoogleDriveTokens tokens) async {
    final file = await _tokenFile();
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(jsonEncode(tokens.toJson()), flush: true);
    if (!Platform.isWindows) {
      try {
        await Process.run('chmod', ['600', temp.path]);
      } on Object {
        // Best effort only; the file still lives in the app support folder.
      }
    }
    if (await file.exists()) await file.delete();
    await temp.rename(file.path);
  }

  Future<void> disconnect() async {
    final tokens = await loadTokens();
    if (tokens != null && tokens.refreshToken.isNotEmpty) {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 20);
      try {
        final request = await client
            .postUrl(Uri.parse('https://oauth2.googleapis.com/revoke'))
            .timeout(const Duration(seconds: 30));
        request.headers.contentType = ContentType(
          'application',
          'x-www-form-urlencoded',
        );
        final body = utf8.encode(
          'token=${Uri.encodeQueryComponent(tokens.refreshToken)}',
        );
        request.contentLength = body.length;
        request.add(body);
        final response = await request.close().timeout(
          const Duration(seconds: 30),
        );
        await response.drain<void>();
      } on Object {
        // Local sign-out still succeeds when Google cannot be reached.
      } finally {
        client.close(force: true);
      }
    }
    final file = await _tokenFile();
    if (await file.exists()) await file.delete();
  }

  /// Runs the browser sign-in and stores the tokens. Returns the account label.
  Future<String?> connect({
    required String clientId,
    String clientSecret = '',
  }) async {
    final id = clientId.trim();
    if (id.isEmpty) {
      throw const GoogleDriveAuthException(
        'Enter a Google OAuth client ID first.',
      );
    }
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final redirectUri = 'http://127.0.0.1:${server.port}/oauth2callback';
    final verifier = _randomString(64);
    final challenge = base64Url
        .encode(sha256.convert(utf8.encode(verifier)).bytes)
        .replaceAll('=', '');
    final state = _randomString(24);
    final authUri = Uri.parse(_authEndpoint).replace(
      queryParameters: {
        'client_id': id,
        'redirect_uri': redirectUri,
        'response_type': 'code',
        'scope': scope,
        'state': state,
        'code_challenge': challenge,
        'code_challenge_method': 'S256',
        'access_type': 'offline',
        'prompt': 'consent',
      },
    );
    final completer = Completer<String>();
    final subscription = server.listen((request) async {
      if (request.uri.path != '/oauth2callback') {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
      }
      final params = request.uri.queryParameters;
      final error = params['error'];
      final code = params['code'];
      if (error != null) {
        await _respond(
          request,
          'Sign-in failed: $error. You can close this tab.',
        );
        if (!completer.isCompleted) {
          completer.completeError(
            GoogleDriveAuthException('Google sign-in was cancelled: $error'),
          );
        }
        return;
      }
      if (params['state'] != state || code == null || code.isEmpty) {
        await _respond(request, 'Sign-in failed: invalid response.');
        return;
      }
      await _respond(
        request,
        'Google Drive is connected. You can close this tab and return to Mestiora.',
      );
      if (!completer.isCompleted) completer.complete(code);
    });
    try {
      final launched = await launchUrl(
        authUri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        throw const GoogleDriveAuthException(
          'Could not open the browser for Google sign-in.',
        );
      }
      final code = await completer.future.timeout(
        const Duration(minutes: 5),
        onTimeout: () => throw const GoogleDriveAuthException(
          'Google sign-in timed out. Try again.',
        ),
      );
      final tokens = await _exchangeCode(
        clientId: id,
        clientSecret: clientSecret.trim(),
        code: code,
        verifier: verifier,
        redirectUri: redirectUri,
      );
      await _saveTokens(tokens);
      return await _fetchAccountLabel(tokens.accessToken);
    } finally {
      await subscription.cancel();
      await server.close(force: true);
    }
  }

  Future<void> _respond(HttpRequest request, String message) async {
    final safe = const HtmlEscape().convert(message);
    request.response.headers.contentType = ContentType.html;
    request.response.write(
      '<!doctype html><html><head><meta charset="utf-8">'
      '<title>Mestiora</title></head><body style="font-family:sans-serif;'
      'padding:32px"><p>$safe</p></body></html>',
    );
    await request.response.close();
  }

  Future<GoogleDriveTokens> _exchangeCode({
    required String clientId,
    required String clientSecret,
    required String code,
    required String verifier,
    required String redirectUri,
  }) async {
    final body = {
      'client_id': clientId,
      if (clientSecret.isNotEmpty) 'client_secret': clientSecret,
      'code': code,
      'code_verifier': verifier,
      'grant_type': 'authorization_code',
      'redirect_uri': redirectUri,
    };
    final json = await _tokenRequest(body);
    final access = json['access_token'];
    final refresh = json['refresh_token'];
    final expiresIn = json['expires_in'];
    if (access is! String || refresh is! String || expiresIn is! num) {
      throw const GoogleDriveAuthException(
        'Google did not return a refresh token. Remove the app from your Google account permissions and connect again.',
      );
    }
    return GoogleDriveTokens(
      accessToken: access,
      refreshToken: refresh,
      expiresAt:
          DateTime.now().millisecondsSinceEpoch + expiresIn.toInt() * 1000,
      clientId: clientId,
      clientSecret: clientSecret,
    );
  }

  /// Returns a valid access token, refreshing it when it is near expiry.
  Future<String> accessToken({bool forceRefresh = false}) async {
    final tokens = await loadTokens();
    if (tokens == null) {
      throw const GoogleDriveAuthException('Google Drive is not connected.');
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!forceRefresh && now < tokens.expiresAt - 60000) {
      return tokens.accessToken;
    }
    if (tokens.refreshToken.isEmpty) {
      throw const GoogleDriveAuthException(
        'Google Drive session expired. Connect again.',
      );
    }
    final json = await _tokenRequest({
      'client_id': tokens.clientId,
      if (tokens.clientSecret.isNotEmpty) 'client_secret': tokens.clientSecret,
      'refresh_token': tokens.refreshToken,
      'grant_type': 'refresh_token',
    });
    final access = json['access_token'];
    final expiresIn = json['expires_in'];
    if (access is! String || expiresIn is! num) {
      throw const GoogleDriveAuthException(
        'Could not refresh the Google Drive session. Connect again.',
      );
    }
    await _saveTokens(
      GoogleDriveTokens(
        accessToken: access,
        refreshToken: tokens.refreshToken,
        expiresAt:
            DateTime.now().millisecondsSinceEpoch + expiresIn.toInt() * 1000,
        clientId: tokens.clientId,
        clientSecret: tokens.clientSecret,
      ),
    );
    return access;
  }

  Future<Map<String, dynamic>> _tokenRequest(Map<String, String> fields) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final request = await client
          .postUrl(Uri.parse(_tokenEndpoint))
          .timeout(const Duration(seconds: 30));
      request.headers.contentType = ContentType(
        'application',
        'x-www-form-urlencoded',
      );
      final body = utf8.encode(
        fields.entries
            .map(
              (entry) =>
                  '${Uri.encodeQueryComponent(entry.key)}='
                  '${Uri.encodeQueryComponent(entry.value)}',
            )
            .join('&'),
      );
      request.contentLength = body.length;
      request.add(body);
      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      final text = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 30));
      final decoded = text.isEmpty ? null : jsonDecode(text);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final error = decoded is Map
            ? decoded['error_description'] ?? decoded['error']
            : text;
        throw GoogleDriveAuthException('Google token request failed: $error');
      }
      if (decoded is! Map) {
        throw const GoogleDriveAuthException(
          'Google token request returned no data.',
        );
      }
      return decoded.cast<String, dynamic>();
    } on GoogleDriveAuthException {
      rethrow;
    } on SocketException {
      throw const GoogleDriveOfflineException();
    } on HttpException {
      throw const GoogleDriveOfflineException();
    } on HandshakeException {
      throw const GoogleDriveOfflineException();
    } on TimeoutException {
      throw const GoogleDriveOfflineException('The connection timed out.');
    } finally {
      client.close(force: true);
    }
  }

  Future<String?> _fetchAccountLabel(String accessToken) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final request = await client
          .getUrl(Uri.parse(_aboutEndpoint))
          .timeout(const Duration(seconds: 30));
      request.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer $accessToken',
      );
      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      final text = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      final decoded = jsonDecode(text);
      if (decoded is! Map) return null;
      final user = decoded['user'];
      if (user is! Map) return null;
      final email = user['emailAddress'];
      final name = user['displayName'];
      if (email is String && email.isNotEmpty) return email;
      if (name is String && name.isNotEmpty) return name;
      return null;
    } on Object {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  String _randomString(int length) {
    const alphabet =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    final random = Random.secure();
    return List.generate(
      length,
      (_) => alphabet[random.nextInt(alphabet.length)],
    ).join();
  }
}
