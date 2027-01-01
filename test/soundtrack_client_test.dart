import 'dart:convert';
import 'dart:io';

import 'package:ascbook/features/soundtrack/soundtrack_client.dart';
import 'package:ascbook/features/soundtrack/soundtrack_models.dart';
import 'package:flutter_test/flutter_test.dart';

const _settings = SoundtrackSettings(
  enabled: true,
  endpoint: 'http://127.0.0.1:1/v1',
  model: 'test-model',
  apiKey: 'sk-test-key',
  volume: 0.5,
);

const _chapter = '''The lantern swung above the door.
Mara knocked twice and waited.
No one answered.
She tried the handle.
The door opened into a hall of mirrors.
Somewhere below, a bell began to ring.
She followed the sound down the stairs.
The dark pressed close on every side.
At the bottom she found the old clock.
It was ticking backwards.
''';

void main() {
  test('sends a chat completion request and parses the JSON plan', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    Map<String, dynamic>? receivedBody;
    String? auth;
    String? path;
    String? contentType;
    server.listen((request) async {
      path = request.uri.path;
      auth = request.headers.value(HttpHeaders.authorizationHeader);
      contentType = request.headers.contentType?.mimeType;
      final raw = await utf8.decoder.bind(request).join();
      receivedBody = jsonDecode(raw) as Map<String, dynamic>;
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'choices': [
            {
              'message': {
                'role': 'assistant',
                'content': '```json\n{"cues":[{"start":5,"end":6,"track":"fog-over-the-moors","volume":0.45,"reason":"The hall of mirrors turns sinister."}]}\n```',
              },
            },
          ],
        }),
      );
      await request.response.close();
    });

    final client = OpenAiSoundtrackClient();
    addTearDown(client.close);
    final cues = await client.planChapter(
      settings: _settings.copyWith(
        endpoint: 'http://127.0.0.1:${server.port}/v1',
      ),
      bookTitle: 'The Clock',
      chapterNumber: 3,
      chapterTitle: 'The Hall of Mirrors',
      chapterText: _chapter,
    );

    expect(path, '/v1/chat/completions');
    expect(auth, 'Bearer sk-test-key');
    expect(contentType, 'application/json');
    expect(receivedBody!['model'], 'test-model');
    expect(receivedBody!['response_format'], {'type': 'json_object'});
    final messages = receivedBody!['messages'] as List<dynamic>;
    expect(messages.length, 2);
    expect(messages.first['role'], 'system');
    expect(
      messages.last['content'],
      contains('Chapter 3: The Hall of Mirrors'),
    );
    expect(messages.last['content'], contains('[4] She tried the handle.'));
    expect(messages.last['content'], contains('[5] The door opened'));
    expect(messages.last['content'], contains('fog-over-the-moors'));
    expect(messages.last['content'], contains('<chapter>'));
    expect(cues, hasLength(1));
    expect(cues.single.trackId, 'fog-over-the-moors');
    expect(cues.single.startOffset, _chapter.indexOf('The door opened'));
    expect(cues.single.reason, 'The hall of mirrors turns sinister.');
  });

  test('maps HTTP errors to reader-facing client exceptions', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      await request.drain<void>();
      request.response.statusCode = HttpStatus.unauthorized;
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'error': {'message': 'Incorrect API key provided.'},
        }),
      );
      await request.response.close();
    });
    final client = OpenAiSoundtrackClient();
    addTearDown(client.close);

    await expectLater(
      client.planChapter(
        settings: _settings.copyWith(
          endpoint: 'http://127.0.0.1:${server.port}/v1',
        ),
        bookTitle: 'Book',
        chapterNumber: 1,
        chapterTitle: 'One',
        chapterText: _chapter,
      ),
      throwsA(
        isA<SoundtrackClientException>()
            .having((error) => error.statusCode, 'statusCode', 401)
            .having(
              (error) => error.message,
              'message',
              contains('rejected the API key (401)'),
            )
            .having(
              (error) => error.message,
              'message',
              contains('Incorrect API key provided.'),
            ),
      ),
    );
  });

  test(
    'retries once without response_format when an endpoint rejects it',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final payloads = <Map<String, dynamic>>[];
      server.listen((request) async {
        final raw = await utf8.decoder.bind(request).join();
        final payload = jsonDecode(raw) as Map<String, dynamic>;
        payloads.add(payload);
        request.response.headers.contentType = ContentType.json;
        if (payload.containsKey('response_format')) {
          request.response.statusCode = HttpStatus.badRequest;
          request.response.write(
            jsonEncode({
              'error': {'message': 'response_format is not supported'},
            }),
          );
        } else {
          request.response.write(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': '{"cues":[]}'},
                },
              ],
            }),
          );
        }
        await request.response.close();
      });
      final client = OpenAiSoundtrackClient();
      addTearDown(client.close);

      final cues = await client.planChapter(
        settings: _settings.copyWith(
          endpoint: 'http://127.0.0.1:${server.port}/v1',
        ),
        bookTitle: 'Book',
        chapterNumber: 1,
        chapterTitle: 'One',
        chapterText: _chapter,
      );
      expect(cues, isEmpty);
      expect(payloads, hasLength(2));
      expect(payloads.first.containsKey('response_format'), isTrue);
      expect(payloads.last.containsKey('response_format'), isFalse);
    },
  );

  test('rejects broken endpoint configuration before any request', () async {
    final client = OpenAiSoundtrackClient();
    addTearDown(client.close);
    await expectLater(
      client.planChapter(
        settings: _settings.copyWith(endpoint: 'ftp://example.com'),
        bookTitle: 'Book',
        chapterNumber: 1,
        chapterTitle: 'One',
        chapterText: _chapter,
      ),
      throwsA(isA<SoundtrackClientException>()),
    );
    await expectLater(
      client.planChapter(
        settings: _settings.copyWith(apiKey: ''),
        bookTitle: 'Book',
        chapterNumber: 1,
        chapterTitle: 'One',
        chapterText: _chapter,
      ),
      throwsA(isA<SoundtrackClientException>()),
    );
  });

  test('fails clearly when the endpoint returns unusable content', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      await request.drain<void>();
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'choices': [
            {
              'message': {'content': 'I would rather not answer in JSON.'},
            },
          ],
        }),
      );
      await request.response.close();
    });
    final client = OpenAiSoundtrackClient();
    addTearDown(client.close);

    await expectLater(
      client.planChapter(
        settings: _settings.copyWith(
          endpoint: 'http://127.0.0.1:${server.port}/v1',
        ),
        bookTitle: 'Book',
        chapterNumber: 1,
        chapterTitle: 'One',
        chapterText: _chapter,
      ),
      throwsA(
        isA<SoundtrackClientException>().having(
          (error) => error.message,
          'message',
          contains('unusable plan'),
        ),
      ),
    );
  });
}
