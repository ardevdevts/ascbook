import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ascbook/features/soundtrack/soundtrack_client.dart';
import 'package:ascbook/features/soundtrack/soundtrack_models.dart';
import 'package:flutter_test/flutter_test.dart';

const _settings = SoundtrackSettings(
  provider: SoundtrackDecisionProvider.openAiCompatible,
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

SoundtrackTrack _catalogTrack(
  String id,
  String title, {
  String mood = 'Eerie · ominous',
  double loopSeconds = 95,
  String cueReason = 'A fitting moment.',
}) => SoundtrackTrack(
  id: id,
  title: title,
  composer: 'Test Composer',
  year: '1900',
  performer: 'Test Performer',
  mood: mood,
  moodGroup: 'eerie',
  description: 'A test catalog track.',
  traits: const ['eerie', 'slow'],
  instrumentation: 'solo piano',
  useFor: 'testing',
  avoidFor: 'nothing',
  energy: 2,
  warmth: 2,
  defaultVolume: 0.55,
  cueReason: cueReason,
  sourceName: 'ccMixter',
  sourceUrl: 'https://example.com/$id',
  license: 'CC BY 3.0',
  licenseUrl: 'https://creativecommons.org/licenses/by/3.0/',
  attribution: 'Test attribution.',
  source: SoundtrackTrackSource.catalog,
  downloadUrl: 'https://example.com/$id.mp3',
  fileName: '$id.mp3',
  sha256: List.filled(64, 'a').join(),
  sizeBytes: 1024,
  loopSeconds: loopSeconds,
  localPath: '/tmp/$id.mp3',
);

final _testCatalog = [
  _catalogTrack(
    'danse-macabre',
    'Danse Macabre',
    cueReason: 'A macabre dance.',
  ),
  _catalogTrack(
    'mountain-king',
    'In the Hall of the Mountain King',
    mood: 'Tense · dangerous',
    cueReason: 'The tension is closing in.',
  ),
];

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
                'content': '```json\n{"cues":[{"start":5,"end":6,"track":"danse-macabre","volume":0.45,"reason":"The hall of mirrors turns sinister."}]}\n```',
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
      catalog: _testCatalog,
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
      messages.first['content'],
      contains('Choose as many or as few cues as the chapter genuinely needs'),
    );
    expect(
      messages.first['content'],
      contains('Match the loop length to the cue duration'),
    );
    expect(
      messages.last['content'],
      contains('Chapter 3: The Hall of Mirrors'),
    );
    expect(messages.last['content'], contains('[4] She tried the handle.'));
    expect(messages.last['content'], contains('[5] The door opened'));
    expect(messages.last['content'], contains('id: danse-macabre'));
    expect(messages.last['content'], contains('length: 95-second loop'));
    expect(messages.last['content'], contains('<chapter>'));
    expect(cues, hasLength(1));
    expect(cues.single.trackId, 'danse-macabre');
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
            )
            .having((error) => error.isTransient, 'isTransient', isFalse),
      ),
    );
  });

  test('classifies transient errors and preserves reader-facing messages', () {
    expect(
      const SoundtrackClientException('rate', statusCode: 429).isTransient,
      isTrue,
    );
    expect(
      const SoundtrackClientException('overload', statusCode: 529).isTransient,
      isTrue,
    );
    expect(
      const SoundtrackClientException('server', statusCode: 503).isTransient,
      isTrue,
    );
    expect(
      const SoundtrackClientException('timeout', retryable: true).isTransient,
      isTrue,
    );
    expect(
      const SoundtrackClientException('The endpoint did not answer in time.')
          .isTransient,
      isTrue,
    );
    expect(
      const SoundtrackClientException(
        'Could not reach the endpoint. Check the URL and your connection.',
      ).isTransient,
      isTrue,
    );
    expect(
      const SoundtrackClientException('bad key', statusCode: 401).isTransient,
      isFalse,
    );
    expect(
      const SoundtrackClientException(
        'bad request',
        statusCode: 400,
      ).isTransient,
      isFalse,
    );
    expect(
      const SoundtrackClientException('unusable plan').isTransient,
      isFalse,
    );
    expect(isTransientSoundtrackError(TimeoutException('slow')), isTrue);
    expect(isTransientSoundtrackError(const SocketException('reset')), isTrue);
  });

  test(
    'marks 5xx responses retryable while keeping the reader-facing message',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        await request.drain<void>();
        request.response.statusCode = HttpStatus.serviceUnavailable;
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({
            'error': {'message': 'The service is temporarily unavailable.'},
          }),
        );
        await request.response.close();
      });
      final client = OpenAiSoundtrackClient(
        retryBaseDelay: const Duration(milliseconds: 1),
      );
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
              .having((error) => error.statusCode, 'statusCode', 503)
              .having((error) => error.isTransient, 'isTransient', isTrue)
              .having(
                (error) => error.message,
                'message',
                contains('The endpoint returned HTTP 503.'),
              )
              .having(
                (error) => error.message,
                'message',
                contains('The service is temporarily unavailable.'),
              ),
        ),
      );
    },
  );

  test('maps request timeouts to retryable reader-facing errors', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      try {
        await request.drain<void>();
        await Future<void>.delayed(const Duration(milliseconds: 200));
        request.response.headers.contentType = ContentType.json;
        request.response.write('{"choices":[]}');
        await request.response.close();
      } on Object {
        // The client timed out and closed the connection first.
      }
    });
    final client = OpenAiSoundtrackClient(
      timeout: const Duration(milliseconds: 50),
      maxAttempts: 2,
      retryBaseDelay: const Duration(milliseconds: 1),
    );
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
            .having((error) => error.isTransient, 'isTransient', isTrue)
            .having(
              (error) => error.message,
              'message',
              'The endpoint did not answer in time.',
            ),
      ),
    );
  });

  test('maps network failures to retryable reader-facing errors', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final port = server.port;
    await server.close(force: true);
    final client = OpenAiSoundtrackClient(
      maxAttempts: 2,
      retryBaseDelay: const Duration(milliseconds: 1),
    );
    addTearDown(client.close);

    await expectLater(
      client.planChapter(
        settings: _settings.copyWith(endpoint: 'http://127.0.0.1:$port/v1'),
        bookTitle: 'Book',
        chapterNumber: 1,
        chapterTitle: 'One',
        chapterText: _chapter,
      ),
      throwsA(
        isA<SoundtrackClientException>()
            .having((error) => error.isTransient, 'isTransient', isTrue)
            .having(
              (error) => error.message,
              'message',
              'Could not reach the endpoint. Check the URL and your connection.',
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

  test(
    'retries transient HTTP failures and returns the recovered plan',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      var requests = 0;
      server.listen((request) async {
        await request.drain<void>();
        requests++;
        request.response.headers.contentType = ContentType.json;
        if (requests == 1) {
          request.response.statusCode = HttpStatus.serviceUnavailable;
          request.response.write(
            jsonEncode({
              'error': {'message': 'Try again shortly.'},
            }),
          );
        } else {
          request.response.write(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'content': '{"cues":[{"start":5,"end":6,"track":"danse-macabre","volume":0.45,"reason":"The hall of mirrors turns sinister."}]}',
                  },
                },
              ],
            }),
          );
        }
        await request.response.close();
      });
      final client = OpenAiSoundtrackClient(
        retryBaseDelay: const Duration(milliseconds: 1),
      );
      addTearDown(client.close);

      final cues = await client.planChapter(
        settings: _settings.copyWith(
          endpoint: 'http://127.0.0.1:${server.port}/v1',
        ),
        bookTitle: 'The Clock',
        chapterNumber: 3,
        chapterTitle: 'The Hall of Mirrors',
        chapterText: _chapter,
        catalog: _testCatalog,
      );

      expect(requests, 2);
      expect(cues, hasLength(1));
      expect(cues.single.trackId, 'danse-macabre');
    },
  );

  test('retries a request after a timeout', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    var requests = 0;
    server.listen((request) async {
      await request.drain<void>();
      requests++;
      if (requests == 1) {
        await Future<void>.delayed(const Duration(milliseconds: 120));
      }
      try {
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({
            'choices': [
              {
                'message': {'content': '{"cues":[]}'},
              },
            ],
          }),
        );
        await request.response.close();
      } on Object {
        // The client timed out and closed the first connection.
      }
    });
    final client = OpenAiSoundtrackClient(
      timeout: const Duration(milliseconds: 30),
      retryBaseDelay: const Duration(milliseconds: 1),
    );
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

    expect(requests, 2);
    expect(cues, isEmpty);
  });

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

  test('Jev System One plans with the keyless free model by default', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    Map<String, dynamic>? receivedBody;
    String? auth;
    String? path;
    server.listen((request) async {
      path = request.uri.path;
      auth = request.headers.value(HttpHeaders.authorizationHeader);
      final raw = await utf8.decoder.bind(request).join();
      receivedBody = jsonDecode(raw) as Map<String, dynamic>;
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'model': 'jev-1.13-free',
          'answers': {
            'scene_2': {
              'type': 'choice',
              'choice': 'mountain-king',
              'confidence': 0.82,
              'probabilities': {'mountain-king': 0.82, 'none': 0.18},
            },
            'scene_4': {'type': 'choice', 'choice': 'none', 'confidence': 0.95},
          },
          'usage': {'input_tokens': 900, 'output_tokens': 20, 'cost': 0},
        }),
      );
      await request.response.close();
    });

    final client = JevSoundtrackClient();
    addTearDown(client.close);
    final cues = await client.planChapter(
      settings: const SoundtrackSettings(
        enabled: true,
        endpoint: 'http://127.0.0.1:1/v1/systemone',
        model: 'jev-1.13-free',
      ).copyWith(endpoint: 'http://127.0.0.1:${server.port}/v1/systemone'),
      bookTitle: 'The Clock',
      chapterNumber: 3,
      chapterTitle: 'The Hall of Mirrors',
      chapterText: _chapter,
      catalog: _testCatalog,
    );

    expect(path, '/v1/systemone');
    expect(auth, isNull, reason: 'the free Jev test route is keyless');
    expect(receivedBody!['model'], 'jev-1.13-free');
    final state = receivedBody!['state'] as Map<String, dynamic>;
    expect(state['book_title'], 'The Clock');
    expect(state['chapter'], {'number': 3, 'title': 'The Hall of Mirrors'});
    expect(state['note'], contains('length_seconds'));
    expect((state['track_catalog'] as List).length, 2);
    final firstCatalogEntry =
        (state['track_catalog'] as List).first as Map<String, dynamic>;
    expect(firstCatalogEntry['id'], 'danse-macabre');
    expect(firstCatalogEntry['length_seconds'], 95);
    expect((state['passages'] as List).length, 10);
    expect((state['scenes'] as List).length, 4);
    expect(state['scenes'][1], {
      'scene': 2,
      'passages': [4, 6],
    });

    final questions = receivedBody!['questions'] as Map<String, dynamic>;
    expect(questions.keys, ['scene_1', 'scene_2', 'scene_3', 'scene_4']);
    final scene2 = questions['scene_2'] as Map<String, dynamic>;
    expect(scene2['type'], 'choice');
    expect(scene2['instructions'], contains('scene_2'));
    expect(scene2['instructions'], contains('length_seconds'));
    expect(scene2['instructions'], contains('seconds of reading'));
    expect(scene2['instructions'], contains('loop restarts'));
    final criteria = scene2['criteria'] as Map<String, dynamic>;
    expect(criteria.keys.toSet(), {
      for (final track in _testCatalog) track.id,
      'none',
    });
    expect(
      criteria['mountain-king'],
      contains('In the Hall of the Mountain King'),
    );
    expect(criteria['mountain-king'], contains('Length 95s loop.'));

    expect(cues, hasLength(1));
    expect(cues.single.trackId, 'mountain-king');
    expect(cues.single.startPassage, 4);
    expect(cues.single.endPassage, 6);
    expect(cues.single.reason, 'The tension is closing in.');
    expect(cues.single.startOffset, _chapter.indexOf('She tried the handle.'));
  });

  test('Jev sends an API key only when one is configured', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    String? auth;
    server.listen((request) async {
      auth = request.headers.value(HttpHeaders.authorizationHeader);
      await request.drain<void>();
      request.response.headers.contentType = ContentType.json;
      request.response.write('{"answers":{}}');
      await request.response.close();
    });
    final client = JevSoundtrackClient();
    addTearDown(client.close);
    final cues = await client.planChapter(
      settings: SoundtrackSettings(
        enabled: true,
        endpoint: 'http://127.0.0.1:${server.port}/v1/systemone',
        model: 'jev-1.14',
        apiKey: 'oc-test-key',
      ),
      bookTitle: 'Book',
      chapterNumber: 1,
      chapterTitle: 'One',
      chapterText: _chapter,
    );
    expect(auth, 'Bearer oc-test-key');
    expect(cues, isEmpty);
  });

  test(
    'Jev explains how to recover when a keyless request is refused',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        await request.drain<void>();
        request.response.statusCode = HttpStatus.unauthorized;
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          '{"error":{"type":"authentication_error","message":"Invalid credential"}}',
        );
        await request.response.close();
      });
      final client = JevSoundtrackClient();
      addTearDown(client.close);
      await expectLater(
        client.planChapter(
          settings: SoundtrackSettings(
            enabled: true,
            endpoint: 'http://127.0.0.1:${server.port}/v1/systemone',
            model: 'jev-1.13-free',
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
                contains('Add an OpenCode API key'),
              ),
        ),
      );
    },
  );
}
