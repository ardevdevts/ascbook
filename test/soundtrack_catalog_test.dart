import 'dart:convert';
import 'dart:io';

import 'package:ascbook/features/soundtrack/soundtrack_catalog.dart';
import 'package:ascbook/features/soundtrack/soundtrack_models.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _trackJson({
  String id = 'test-track',
  String license = 'CC0 1.0',
  String? downloadUrl,
  String? fileName,
  String? sha256,
  int sizeBytes = 1024,
  double loopSeconds = 38,
  int energy = 3,
  int warmth = 3,
  double defaultVolume = 0.5,
  Object? traits = const ['eerie', 'calm'],
}) => {
  'id': id,
  'title': 'Test Track',
  'composer': 'Test Composer',
  'year': '1900',
  'performer': 'Test Performer',
  'mood': 'Eerie · ominous',
  'moodGroup': 'eerie',
  'kind': 'classical',
  'description': 'A test description.',
  'traits': traits,
  'instrumentation': 'piano',
  'useFor': 'testing',
  'avoidFor': 'production',
  'energy': energy,
  'warmth': warmth,
  'defaultVolume': defaultVolume,
  'cueReason': 'A test reason.',
  'sourceName': 'Wikimedia Commons',
  'sourceUrl': 'https://commons.wikimedia.org/wiki/File:Test.ogg',
  'license': license,
  'licenseUrl': 'https://creativecommons.org/publicdomain/zero/1.0/',
  'attribution': 'Test attribution.',
  'downloadUrl':
      downloadUrl ?? 'https://github.com/ardevdevts/ascbook/releases/download/x/$id.mp3',
  'fileName': fileName ?? '$id.mp3',
  'sizeBytes': sizeBytes,
  'sha256': sha256 ?? 'a' * 64,
  'loopSeconds': loopSeconds,
};

final _validSha = List.filled(64, 'a').join();

String _manifest(List<Object?> tracks) =>
    jsonEncode({'version': 1, 'releaseTag': 'test-v1', 'tracks': tracks});

void main() {
  test('parses a valid manifest and marks tracks as downloadable catalog entries', () {
    final catalog = SoundtrackCatalog.parse(_manifest([_trackJson()]));
    expect(catalog.version, 1);
    expect(catalog.releaseTag, 'test-v1');
    expect(catalog.tracks, hasLength(1));
    final track = catalog.tracks.single;
    expect(track.id, 'test-track');
    expect(track.source, SoundtrackTrackSource.catalog);
    expect(track.moodGroup, 'eerie');
    expect(track.license, 'CC0 1.0');
    expect(track.attribution, 'Test attribution.');
    expect(track.downloadUrl, contains('releases/download'));
    expect(track.sizeBytes, 1024);
    expect(track.sha256, _validSha);
    expect(track.loopSeconds, 38);
    expect(track.isInstalled, isFalse);
    expect(track.canBePlanned, isFalse);
  });

  test('rejects malformed roots and unsupported manifest versions', () {
    expect(() => SoundtrackCatalog.parse('not json'), throwsFormatException);
    expect(() => SoundtrackCatalog.parse('[]'), throwsFormatException);
    expect(
      () => SoundtrackCatalog.parse(jsonEncode({'version': 2, 'tracks': []})),
      throwsFormatException,
    );
    expect(
      () => SoundtrackCatalog.parse(jsonEncode({'version': 1})),
      throwsFormatException,
    );
  });

  test('skips entries with disallowed licenses or invalid download metadata', () {
    final catalog = SoundtrackCatalog.parse(
      _manifest([
        _trackJson(id: 'good-track'),
        _trackJson(id: 'bad-license', license: 'CC BY-SA 4.0'),
        _trackJson(id: 'nc-license', license: 'CC BY-NC 4.0'),
        _trackJson(id: 'bad-sha', sha256: 'not-a-sha'),
        _trackJson(id: 'bad-name', fileName: '../escape.mp3'),
        _trackJson(id: 'bad-size', sizeBytes: 0),
        _trackJson(id: 'bad-loop', loopSeconds: 5),
        _trackJson(id: 'bad-mood', license: 'CC0 1.0')..['moodGroup'] = 'unknown',
        _trackJson(id: 'bad-url', downloadUrl: 'http://example.com/a.mp3'),
        _trackJson(id: 'bad-traits', traits: <String>[]),
        _trackJson(id: 'good-track'),
        _trackJson(id: 'second-good', license: 'CC BY 4.0'),
      ]),
    );
    expect(catalog.tracks.map((track) => track.id), ['good-track', 'second-good']);
  });

  test('license allowlist accepts public domain, CC0, and CC BY only', () {
    expect(isAllowedSoundtrackLicense('Public domain (Musopen)'), isTrue);
    expect(isAllowedSoundtrackLicense('CC0 1.0'), isTrue);
    expect(isAllowedSoundtrackLicense('CC BY 3.0'), isTrue);
    expect(isAllowedSoundtrackLicense('CC BY 3.0 US'), isTrue);
    expect(isAllowedSoundtrackLicense('CC BY 4.0'), isTrue);
    expect(isAllowedSoundtrackLicense('CC BY-SA 3.0'), isFalse);
    expect(isAllowedSoundtrackLicense('CC BY-NC 4.0'), isFalse);
    expect(isAllowedSoundtrackLicense('CC BY-ND 4.0'), isFalse);
    expect(isAllowedSoundtrackLicense('All rights reserved'), isFalse);
    expect(isAllowedSoundtrackLicense(''), isFalse);
  });

  test('the bundled catalog manifest parses and contains the built test track', () {
    final source = File('assets/soundtrack/catalog.json').readAsStringSync();
    final catalog = SoundtrackCatalog.parse(source);
    expect(catalog.tracks, isNotEmpty);
    final track = catalog.tracks.firstWhere((t) => t.id == 'km-horroriffic');
    expect(track.title, 'Horroriffic');
    expect(track.license, 'CC0 1.0');
    expect(track.sha256, hasLength(64));
    expect(track.sizeBytes, greaterThan(0));
    expect(track.downloadUrl, startsWith('https://'));
    expect(track.attribution, contains('CC0'));
  });

  test('catalog metadata carries the full set of curated moods in the spec', () {
    expect(soundtrackMoodGroups.map((group) => group.id), [
      'eerie',
      'tender',
      'wondrous',
      'whimsical',
      'tense',
      'reflective',
    ]);
    expect(soundtrackMoodLabel('eerie'), 'Eerie · ominous');
    expect(soundtrackMoodLabel('unknown'), 'unknown');
  });
}
