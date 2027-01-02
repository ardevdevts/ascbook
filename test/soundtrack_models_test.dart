import 'dart:convert';
import 'dart:io';

import 'package:ascbook/features/soundtrack/soundtrack_models.dart';
import 'package:flutter_test/flutter_test.dart';

String _chapterText(int paragraphs) => List.generate(
  paragraphs,
  (i) => 'Paragraph ${i + 1}. ${'Lorem ipsum dolor sit amet. ' * 4}',
).join('\n');

SoundtrackTrack _testTrack(
  String id,
  String title, {
  double loopSeconds = 95,
  double defaultVolume = 0.55,
  String cueReason = 'A fitting moment.',
}) => SoundtrackTrack(
  id: id,
  title: title,
  composer: 'Test Composer',
  year: '1900',
  performer: 'Test Performer',
  mood: 'Eerie · ominous',
  moodGroup: 'eerie',
  description: 'A test track.',
  traits: const ['eerie', 'slow'],
  instrumentation: 'solo piano',
  useFor: 'testing',
  avoidFor: 'nothing',
  energy: 2,
  warmth: 2,
  defaultVolume: defaultVolume,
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
  _testTrack(
    'danse-macabre',
    'Danse Macabre',
    defaultVolume: 0.5,
    cueReason: 'A macabre dance.',
  ),
  _testTrack('gymnopedie-no-1', 'Gymnopédie No. 1'),
  _testTrack('morning-mood', 'Morning Mood'),
  _testTrack(
    'sugar-plum-fairy',
    'Dance of the Sugar Plum Fairy',
    cueReason: 'A playful moment.',
  ),
  _testTrack('mountain-king', 'In the Hall of the Mountain King'),
  _testTrack('canon-in-d', 'Canon in D'),
];

SoundtrackTrack _testTrackById(String id) =>
    _testCatalog.firstWhere((track) => track.id == id);

void main() {
  group('bundled music', () {
    test('ships no bundled tracks or audio assets', () {
      expect(soundtrackTracks, isEmpty);
      expect(soundtrackTrackById('danse-macabre'), isNull);
      expect(soundtrackTrackById('missing'), isNull);
      expect(Directory('assets/audio').existsSync(), isFalse);
    });

    test('describes loop length in planner metadata', () {
      final track = _testTrack('length-track', 'Length Track', loopSeconds: 140);
      expect(track.loopLengthLabel, '140-second loop');
      expect(track.promptBlock, contains('length: 140-second loop'));
      expect(track.jevCriterion, contains('Length 140s loop.'));

      final unknown = _testTrack(
        'unknown-length',
        'Unknown Length',
        loopSeconds: 0,
      );
      expect(unknown.loopLengthLabel, isNull);
      expect(unknown.promptBlock, contains('length: unknown'));
      expect(unknown.jevCriterion, contains('Length unknown.'));
    });
  });

  group('SoundtrackSettings', () {
    test('defaults to the keyless Jev test model but stays off', () {
      const defaults = SoundtrackSettings();
      expect(defaults.provider, SoundtrackDecisionProvider.jev);
      expect(defaults.enabled, isFalse);
      expect(defaults.backgroundMusic, isFalse);
      expect(defaults.isActive, isFalse);
      expect(defaults.hasConnection, isTrue);
      expect(defaults.endpoint, soundtrackJevEndpoint);
      expect(defaults.model, soundtrackJevModel);
      expect(defaults.apiKey, isEmpty);
      expect(defaults.volume, soundtrackDefaultVolume);

      const enabled = SoundtrackSettings(enabled: true);
      expect(enabled.hasConnection, isTrue);
      expect(enabled.isActive, isTrue);

      const openAiNoKey = SoundtrackSettings(
        provider: SoundtrackDecisionProvider.openAiCompatible,
        enabled: true,
      );
      expect(openAiNoKey.hasOpenAiConnection, isFalse);
      expect(openAiNoKey.isActive, isFalse);

      const openAiKey = SoundtrackSettings(
        provider: SoundtrackDecisionProvider.openAiCompatible,
        enabled: true,
        apiKey: 'sk-test',
      );
      expect(openAiKey.hasOpenAiConnection, isTrue);
      expect(openAiKey.isActive, isTrue);

      expect(
        const SoundtrackSettings(enabled: true, endpoint: 'not a url').isActive,
        isFalse,
      );
      expect(
        const SoundtrackSettings(enabled: true, model: '  ').isActive,
        isFalse,
      );
    });

    test('local JSON round trip keeps provider and key; backup omits key', () {
      const settings = SoundtrackSettings(
        provider: SoundtrackDecisionProvider.openAiCompatible,
        enabled: true,
        backgroundMusic: true,
        endpoint: 'http://localhost:11434/v1/',
        model: 'local-model',
        apiKey: 'sk-secret',
        volume: 0.35,
      );
      final local = SoundtrackSettings.fromJson(
        jsonDecode(jsonEncode(settings.toJson())) as Map<String, dynamic>,
      );
      expect(local.provider, SoundtrackDecisionProvider.openAiCompatible);
      expect(local.enabled, isTrue);
      expect(local.backgroundMusic, isTrue);
      expect(local.endpoint, 'http://localhost:11434/v1/');
      expect(local.model, 'local-model');
      expect(local.apiKey, 'sk-secret');
      expect(local.volume, closeTo(0.35, 1e-9));

      final backup = settings.toBackupJson();
      expect(backup.containsKey('apiKey'), isFalse);
      expect(backup['provider'], 'openAiCompatible');
      expect(backup['backgroundMusic'], isTrue);
      final restored = SoundtrackSettings.fromBackupJson({
        ...backup,
        'apiKey': 'sk-from-backup-must-be-ignored',
      }, apiKey: 'sk-this-device');
      expect(restored.provider, SoundtrackDecisionProvider.openAiCompatible);
      expect(restored.enabled, isTrue);
      expect(restored.backgroundMusic, isTrue);
      expect(restored.endpoint, 'http://localhost:11434/v1/');
      expect(restored.model, 'local-model');
      expect(restored.volume, closeTo(0.35, 1e-9));
      expect(restored.apiKey, 'sk-this-device');

      final withoutBackground = SoundtrackSettings.fromJson({
        ...settings.toJson(),
      }..remove('backgroundMusic'));
      expect(withoutBackground.backgroundMusic, isFalse);

      final jevLocal = SoundtrackSettings.fromJson(
        jsonDecode(jsonEncode(const SoundtrackSettings().toJson()))
            as Map<String, dynamic>,
      );
      expect(jevLocal.provider, SoundtrackDecisionProvider.jev);
      expect(jevLocal.backgroundMusic, isFalse);
      expect(jevLocal.endpoint, soundtrackJevEndpoint);
      expect(jevLocal.model, soundtrackJevModel);
    });

    test('legacy settings without a provider stay OpenAI-compatible', () {
      final legacy = SoundtrackSettings.fromJson({
        'enabled': true,
        'endpoint': 'http://localhost:11434/v1',
        'model': 'old-model',
        'apiKey': 'sk-old',
      });
      expect(legacy.provider, SoundtrackDecisionProvider.openAiCompatible);
      expect(legacy.endpoint, 'http://localhost:11434/v1');
      expect(legacy.model, 'old-model');
      expect(legacy.apiKey, 'sk-old');

      final noFields = SoundtrackSettings.fromJson({});
      expect(noFields.provider, SoundtrackDecisionProvider.openAiCompatible);
      expect(noFields.endpoint, soundtrackOpenAiEndpoint);
      expect(noFields.model, soundtrackOpenAiModel);
    });

    test('malformed fields fall back and volume is clamped', () {
      final parsed = SoundtrackSettings.fromJson({
        'provider': 'jev',
        'enabled': 'yes',
        'endpoint': 42,
        'model': null,
        'apiKey': false,
        'volume': 5,
      });
      expect(parsed.provider, SoundtrackDecisionProvider.jev);
      expect(parsed.enabled, isFalse);
      expect(parsed.endpoint, soundtrackJevEndpoint);
      expect(parsed.model, soundtrackJevModel);
      expect(parsed.apiKey, '');
      expect(parsed.volume, 1.0);
      expect(SoundtrackSettings.fromJson({'volume': 0}).volume, 0.1);
      expect(
        SoundtrackSettings.fromJson({'volume': 'loud'}).volume,
        soundtrackDefaultVolume,
      );
    });
  });

  group('chapter passages', () {
    test('number paragraphs and keep exact offsets into the chapter text', () {
      const chapter = '  First line.  \r\n\r\nSecond line.\n   \nThird line.';
      final passages = buildSoundtrackPassages(chapter);
      expect(passages.map((p) => p.number), [1, 2, 3]);
      expect(passages.map((p) => p.text), [
        'First line.',
        'Second line.',
        'Third line.',
      ]);
      for (final passage in passages) {
        expect(
          chapter.substring(passage.startOffset, passage.endOffset),
          passage.text,
        );
      }
      expect(buildSoundtrackPassages('  \n\n '), isEmpty);
    });

    test('splits long paragraphs near sentences and never splits a pair', () {
      final sentence = 'The road went on. ';
      final chapter = List.filled(80, sentence).join();
      final passages = buildSoundtrackPassages(chapter, maxPassageChars: 120);
      expect(passages.length, greaterThan(2));
      for (final passage in passages) {
        expect(passage.text.length, lessThanOrEqualTo(120));
        expect(
          chapter.substring(passage.startOffset, passage.endOffset).trim(),
          passage.text,
        );
      }
      expect(passages.last.endOffset, chapter.trimRight().length);
    });

    test(
      'samples long chapters evenly across the whole chapter and budget',
      () {
        final paragraphs = List.generate(
          150,
          (i) => 'Paragraph ${i + 1}: ${'word ' * 30}',
        );
        final chapter = paragraphs.join('\n');
        final passages = buildSoundtrackPassages(chapter);
        expect(passages.length, 60);
        expect(passages.map((p) => p.number), List.generate(60, (i) => i + 1));
        expect(passages.first.text, startsWith('Paragraph 1:'));
        expect(passages.last.text, startsWith('Paragraph 150:'));
        final total = passages.fold<int>(0, (sum, p) => sum + p.text.length);
        expect(total, lessThanOrEqualTo(soundtrackPassageBudgetChars));
        for (final passage in passages) {
          expect(passage.text.length, lessThanOrEqualTo(600));
          expect(
            chapter.substring(passage.startOffset, passage.endOffset),
            passage.text,
          );
        }
      },
    );

    test('groups passages into fixed-size scenes', () {
      final passages = buildSoundtrackPassages(_chapterText(10));
      final scenes = buildSoundtrackScenes(passages);
      expect(scenes.length, 4);
      expect(scenes.map((s) => s.id), [1, 2, 3, 4]);
      expect(scenes.map((s) => s.passages.length), [3, 3, 3, 1]);
      expect(scenes[0].startPassage, 1);
      expect(scenes[0].endPassage, 3);
      expect(scenes[3].startPassage, 10);
      expect(scenes[3].startOffset, passages[9].startOffset);
      expect(scenes[3].endOffset, passages[9].endOffset);
      expect(buildSoundtrackScenes(const []), isEmpty);
    });
  });

  group('OpenAI-style plan parsing', () {
    late String chapter;
    late List<SoundtrackPassage> passages;

    setUp(() {
      chapter = _chapterText(10);
      passages = buildSoundtrackPassages(chapter);
      expect(passages.length, 10);
    });

    List<SoundtrackCue> parse(Object json) => parseSoundtrackCues(
      json is String ? json : jsonEncode(json),
      passages: passages,
      chapterLength: chapter.length,
      catalog: _testCatalog,
    );

    test('accepts fenced JSON and maps passages to chapter offsets', () {
      final cues = parse(
        '```json\n${jsonEncode({
          'cues': [
            {'start': 4, 'end': 5, 'track': 'gymnopedie-no-1', 'volume': 0.48, 'reason': '  A quiet\nfarewell. '},
            {'start': 8, 'end': 9, 'track': 'morning-mood', 'volume': 0.4, 'reason': 'They set out.'},
          ],
        })}\n```',
      );
      expect(cues.length, 2);
      expect(cues.first.trackId, 'gymnopedie-no-1');
      expect(cues.first.startPassage, 4);
      expect(cues.first.endPassage, 5);
      expect(cues.first.startOffset, passages[3].startOffset);
      expect(cues.first.endOffset, passages[4].endOffset);
      expect(cues.first.volume, closeTo(0.48, 1e-9));
      expect(cues.first.reason, 'A quiet farewell.');
      expect(cues.last.trackId, 'morning-mood');
    });

    test('tolerates surrounding prose and empty plans', () {
      expect(parse('{"cues": []}'), isEmpty);
      final cues = parse(
        'Here is the plan: {"cues":[{"start":2,"end":3,"track":"sugar-plum-fairy"}]} thanks!',
      );
      expect(cues.single.trackId, 'sugar-plum-fairy');
      expect(cues.single.volume, closeTo(0.55, 1e-9));
      expect(cues.single.reason, isEmpty);
    });

    test(
      'allows the model to choose more than three cues when coverage fits',
      () {
        final cues = parse({
          'cues': [
            {'start': 1, 'end': 1, 'track': 'canon-in-d'},
            {'start': 3, 'end': 3, 'track': 'gymnopedie-no-1'},
            {'start': 5, 'end': 5, 'track': 'morning-mood'},
            {'start': 7, 'end': 7, 'track': 'sugar-plum-fairy'},
          ],
        });
        expect(cues, hasLength(4));
      },
    );

    test('drops unknown tracks, out-of-range fields, overlaps, and over-coverage cues', () {
      final cues = parse({
        'cues': [
          {'start': 1, 'end': 2, 'track': 'not-a-track'},
          {'start': 11, 'end': 12, 'track': 'canon-in-d'},
          {'start': 2, 'end': 3, 'track': 'Canon in D', 'volume': 9},
          {'start': 3, 'end': 4, 'track': 'mountain-king'},
          {'start': 5, 'end': 9, 'track': 'danse-macabre'},
          {'start': 7, 'end': 8, 'track': 'gymnopedie-no-1'},
          {'start': 9, 'end': 10, 'track': 'morning-mood'},
          {'start': 10, 'end': 10, 'track': 'sugar-plum-fairy'},
        ],
      });
      // Passage 5-9 covers half the chapter (>35% single-cue cap), and adding
      // the final cues would exceed the 45% total coverage cap.
      expect(cues.map((cue) => cue.trackId).toList(), [
        'canon-in-d',
        'gymnopedie-no-1',
      ]);
      expect(cues.first.volume, 0.8);
    });

    test('enforces the total coverage cap so music stays sparse', () {
      final cues = parse({
        'cues': [
          {'start': 1, 'end': 3, 'track': 'canon-in-d'},
          {'start': 4, 'end': 6, 'track': 'sugar-plum-fairy'},
          {'start': 7, 'end': 9, 'track': 'morning-mood'},
        ],
      });
      final covered = cues.fold<int>(
        0,
        (sum, cue) => sum + (cue.endOffset - cue.startOffset),
      );
      expect(covered, lessThanOrEqualTo(chapter.length * 0.45));
      expect(cues.length, lessThanOrEqualTo(1));
    });

    test('rejects malformed or structurally wrong responses', () {
      expect(() => parse('not json'), throwsFormatException);
      expect(() => parse({'plan': []}), throwsFormatException);
      expect(() => parse({'cues': 'none'}), throwsFormatException);
    });

    test('drops every cue when no track catalog is supplied', () {
      final cues = parseSoundtrackCues(
        jsonEncode({
          'cues': [
            {'start': 1, 'end': 2, 'track': 'gymnopedie-no-1'},
          ],
        }),
        passages: passages,
        chapterLength: chapter.length,
        catalog: const [],
      );
      expect(cues, isEmpty);
    });
  });

  group('Jev System One answer parsing', () {
    test('picks the highest-confidence non-adjacent scenes without a fixed cue cap', () {
      final chapter = _chapterText(30);
      final passages = buildSoundtrackPassages(chapter);
      final scenes = buildSoundtrackScenes(passages);
      expect(scenes.length, 10);

      final cues = parseJevCues(
        {
          'model': 'jev-1.13-free',
          'answers': {
            'scene_1': {'type': 'choice', 'choice': 'none', 'confidence': 0.99},
            'scene_2': {
              'type': 'choice',
              'choice': 'sugar-plum-fairy',
              'confidence': 0.9,
            },
            'scene_4': {
              'type': 'choice',
              'choice': 'mountain-king',
              'confidence': 0.7,
            },
            'scene_5': {
              'type': 'choice',
              'choice': 'canon-in-d',
              'confidence': 0.6,
            },
            'scene_7': {
              'type': 'choice',
              'choice': 'gymnopedie-no-1',
              'confidence': 0.5,
            },
            'scene_9': {
              'type': 'choice',
              'choice': 'danse-macabre',
              'confidence': 0.3,
            },
            'scene_10': {
              'type': 'choice',
              'choice': 'danse-macabre',
              'confidence': 0.65,
            },
          },
        },
        passages: passages,
        scenes: scenes,
        chapterLength: chapter.length,
        catalog: _testCatalog,
      );

      // Scene 2 beats adjacent scene 1; scene 4 beats adjacent scene 5;
      // scenes 7 and 10 are the third and fourth accepted cues; scene 9 is
      // below the confidence floor.
      expect(cues.map((cue) => cue.trackId).toList(), [
        'sugar-plum-fairy',
        'mountain-king',
        'gymnopedie-no-1',
        'danse-macabre',
      ]);
      expect(cues.map((cue) => cue.startPassage).toList(), [4, 10, 19, 28]);
      expect(cues.map((cue) => cue.endPassage).toList(), [6, 12, 21, 30]);
      expect(
        cues.first.reason,
        _testTrackById('sugar-plum-fairy').cueReason,
      );
      expect(
        cues.first.volume,
        _testTrackById('sugar-plum-fairy').defaultVolume,
      );
      expect(cues.first.startOffset, passages[3].startOffset);
      expect(cues.first.endOffset, passages[5].endOffset);
    });

    test('enforces total coverage and ignores none, unknown, and malformed answers', () {
      final chapter = _chapterText(15);
      final passages = buildSoundtrackPassages(chapter);
      final scenes = buildSoundtrackScenes(passages);
      expect(scenes.length, 5);
      final cues = parseJevCues(
        {
          'answers': {
            'scene_1': {
              'type': 'choice',
              'choice': 'canon-in-d',
              'confidence': 0.9,
            },
            'scene_2': {'type': 'choice', 'choice': 'none', 'confidence': 1},
            'scene_3': {
              'type': 'choice',
              'choice': 'gymnopedie-no-1',
              'confidence': 0.8,
            },
            // Higher confidence than adjacent scene 3; two chosen scenes fit
            // under the cap, while adding a third would exceed it.
            'scene_4': {
              'type': 'choice',
              'choice': 'morning-mood',
              'confidence': 0.85,
            },
            'scene_5': {
              'type': 'choice',
              'choice': 'not-a-track',
              'confidence': 0.95,
            },
          },
        },
        passages: passages,
        scenes: scenes,
        chapterLength: chapter.length,
        catalog: _testCatalog,
      );
      // Three 3-passage scenes would cover 60%; only two fit under 45%, and
      // scene 4 beats adjacent scene 3 on confidence.
      expect(cues.map((cue) => cue.trackId).toList(), [
        'canon-in-d',
        'morning-mood',
      ]);

      expect(
        parseJevCues(
          '{"answers":{}}',
          passages: passages,
          scenes: scenes,
          chapterLength: chapter.length,
          catalog: _testCatalog,
        ),
        isEmpty,
      );
      expect(
        () => parseJevCues(
          '{"nope":true}',
          passages: passages,
          scenes: scenes,
          chapterLength: chapter.length,
          catalog: _testCatalog,
        ),
        throwsFormatException,
      );
    });
  });

  group('endpoint handling', () {
    test('appends /chat/completions to base URLs and keeps full URLs', () {
      expect(
        soundtrackChatCompletionsUri('https://api.openai.com/v1').toString(),
        'https://api.openai.com/v1/chat/completions',
      );
      expect(
        soundtrackChatCompletionsUri('https://openrouter.ai/api/v1/')
            .toString(),
        'https://openrouter.ai/api/v1/chat/completions',
      );
      expect(
        soundtrackChatCompletionsUri(
          'http://localhost:11434/v1/chat/completions',
        ).toString(),
        'http://localhost:11434/v1/chat/completions',
      );
      expect(
        () => soundtrackChatCompletionsUri('ftp://example.com'),
        throwsFormatException,
      );
    });

    test('fingerprint changes with content', () {
      expect(soundtrackFingerprint('one'), soundtrackFingerprint('one'));
      expect(soundtrackFingerprint('one'), isNot(soundtrackFingerprint('two')));
    });
  });
}
