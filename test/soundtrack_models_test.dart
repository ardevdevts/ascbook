import 'dart:convert';
import 'dart:io';

import 'package:ascbook/features/soundtrack/soundtrack_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('bundled music', () {
    test('catalog is non-empty, unique, and every asset exists', () {
      expect(soundtrackTracks.length, 6);
      final ids = soundtrackTracks.map((track) => track.id).toSet();
      expect(ids.length, soundtrackTracks.length);
      for (final track in soundtrackTracks) {
        expect(soundtrackTrackById(track.id), same(track));
        expect(
          File(track.assetKey).existsSync(),
          isTrue,
          reason: '${track.assetKey} should be bundled',
        );
        final bytes = File(track.assetKey).readAsBytesSync();
        expect(bytes.length, greaterThan(100 * 1024));
      }
      expect(soundtrackTrackById('missing'), isNull);
    });
  });

  group('SoundtrackSettings', () {
    test('is off by default and requires a complete connection', () {
      const defaults = SoundtrackSettings();
      expect(defaults.enabled, isFalse);
      expect(defaults.isActive, isFalse);
      expect(defaults.hasConnection, isFalse);
      expect(defaults.endpoint, soundtrackDefaultEndpoint);
      expect(defaults.model, soundtrackDefaultModel);
      expect(defaults.volume, soundtrackDefaultVolume);

      const connected = SoundtrackSettings(enabled: true, apiKey: 'sk-test');
      expect(connected.hasConnection, isTrue);
      expect(connected.isActive, isTrue);
      expect(
        const SoundtrackSettings(
          enabled: true,
          apiKey: 'sk-test',
          endpoint: 'not a url',
        ).isActive,
        isFalse,
      );
      expect(
        const SoundtrackSettings(
          enabled: true,
          apiKey: 'sk-test',
          model: '  ',
        ).isActive,
        isFalse,
      );
      expect(
        const SoundtrackSettings(enabled: false, apiKey: 'sk-test').isActive,
        isFalse,
      );
    });

    test('local JSON round trip keeps the key; backup JSON leaves it out', () {
      const settings = SoundtrackSettings(
        enabled: true,
        endpoint: 'http://localhost:11434/v1/',
        model: 'local-model',
        apiKey: 'sk-secret',
        volume: 0.35,
      );
      final local = SoundtrackSettings.fromJson(
        jsonDecode(jsonEncode(settings.toJson())) as Map<String, dynamic>,
      );
      expect(local.enabled, isTrue);
      expect(local.endpoint, 'http://localhost:11434/v1/');
      expect(local.model, 'local-model');
      expect(local.apiKey, 'sk-secret');
      expect(local.volume, closeTo(0.35, 1e-9));

      final backup = settings.toBackupJson();
      expect(backup.containsKey('apiKey'), isFalse);
      final restored = SoundtrackSettings.fromBackupJson({
        ...backup,
        'apiKey': 'sk-from-backup-must-be-ignored',
      }, apiKey: 'sk-this-device');
      expect(restored.enabled, isTrue);
      expect(restored.endpoint, 'http://localhost:11434/v1/');
      expect(restored.model, 'local-model');
      expect(restored.volume, closeTo(0.35, 1e-9));
      expect(restored.apiKey, 'sk-this-device');
    });

    test('malformed fields fall back and volume is clamped', () {
      final parsed = SoundtrackSettings.fromJson({
        'enabled': 'yes',
        'endpoint': 42,
        'model': null,
        'apiKey': false,
        'volume': 5,
      });
      expect(parsed.enabled, isFalse);
      expect(parsed.endpoint, soundtrackDefaultEndpoint);
      expect(parsed.model, soundtrackDefaultModel);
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
  });

  group('plan parsing', () {
    late String chapter;
    late List<SoundtrackPassage> passages;

    setUp(() {
      // Ten paragraphs of ~100 characters each.
      chapter = List.generate(
        10,
        (i) => 'Paragraph ${i + 1}. ${'Lorem ipsum dolor sit amet. ' * 4}',
      ).join('\n');
      passages = buildSoundtrackPassages(chapter);
      expect(passages.length, 10);
    });

    List<SoundtrackCue> parse(Object json) => parseSoundtrackCues(
      json is String ? json : jsonEncode(json),
      passages: passages,
      chapterLength: chapter.length,
    );

    test('accepts fenced JSON and maps passages to chapter offsets', () {
      final cues = parse(
        '```json\n${jsonEncode({
          'cues': [
            {'start': 4, 'end': 5, 'track': 'lantern-in-the-rain', 'volume': 0.48, 'reason': '  A quiet\nfarewell. '},
            {'start': 8, 'end': 9, 'track': 'the-long-road', 'volume': 0.4, 'reason': 'They set out.'},
          ],
        })}\n```',
      );
      expect(cues.length, 2);
      expect(cues.first.trackId, 'lantern-in-the-rain');
      expect(cues.first.startPassage, 4);
      expect(cues.first.endPassage, 5);
      expect(cues.first.startOffset, passages[3].startOffset);
      expect(cues.first.endOffset, passages[4].endOffset);
      expect(cues.first.volume, closeTo(0.48, 1e-9));
      expect(cues.first.reason, 'A quiet farewell.');
      expect(cues.last.trackId, 'the-long-road');
    });

    test('tolerates surrounding prose and empty plans', () {
      expect(parse('{"cues": []}'), isEmpty);
      final cues = parse(
        'Here is the plan: {"cues":[{"start":2,"end":3,"track":"paper-moons"}]} thanks!',
      );
      expect(cues.single.trackId, 'paper-moons');
      expect(cues.single.volume, closeTo(0.55, 1e-9));
      expect(cues.single.reason, isEmpty);
    });

    test(
      'drops unknown tracks, out-of-range fields, overlaps, and extra cues',
      () {
        final cues = parse({
          'cues': [
            {'start': 1, 'end': 2, 'track': 'not-a-track'},
            {'start': 11, 'end': 12, 'track': 'still-water'},
            {'start': 2, 'end': 3, 'track': 'Still Water', 'volume': 9},
            {'start': 3, 'end': 4, 'track': 'embers-and-ash'},
            {'start': 5, 'end': 9, 'track': 'fog-over-the-moors'},
            {'start': 7, 'end': 8, 'track': 'lantern-in-the-rain'},
            {'start': 9, 'end': 10, 'track': 'the-long-road'},
            {'start': 10, 'end': 10, 'track': 'paper-moons'},
          ],
        });
        // Passage 5-9 covers half the chapter (>35% single-cue cap), and adding
        // the final cues would exceed the 45% total coverage cap.
        expect(cues.map((cue) => cue.trackId).toList(), [
          'still-water',
          'lantern-in-the-rain',
        ]);
        expect(cues.first.volume, 0.8);
      },
    );

    test('enforces the total coverage cap so music stays sparse', () {
      final cues = parse({
        'cues': [
          {'start': 1, 'end': 3, 'track': 'still-water'},
          {'start': 4, 'end': 6, 'track': 'paper-moons'},
          {'start': 7, 'end': 9, 'track': 'the-long-road'},
        ],
      });
      // Three 3-passage cues would cover 90%; only those staying under 45%
      // of the chapter are kept.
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
