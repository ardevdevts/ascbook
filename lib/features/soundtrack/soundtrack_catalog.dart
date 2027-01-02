import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import 'soundtrack_models.dart';

/// Asset path of the downloadable catalog manifest packaged with the app.
const String soundtrackCatalogAsset = 'assets/soundtrack/catalog.json';

/// Whether [license] is a recording license the catalog may redistribute:
/// public domain, CC0, or CC BY. Share-alike, non-commercial, and
/// no-derivatives licenses are rejected.
bool isAllowedSoundtrackLicense(String license) {
  final normalized = license.trim().toUpperCase();
  if (normalized.isEmpty) return false;
  for (final disallowed in const [
    'BY-SA',
    'BY-NC',
    'BY-ND',
    'SHAREALIKE',
    'NONCOMMERCIAL',
    'NO DERIVATIVES',
    'NODERIVATIVES',
  ]) {
    if (normalized.contains(disallowed)) return false;
  }
  return normalized.startsWith('PUBLIC DOMAIN') ||
      normalized.startsWith('CC0') ||
      normalized.startsWith('CC BY');
}

/// Parsed downloadable soundtrack catalog manifest.
class SoundtrackCatalog {
  const SoundtrackCatalog({
    required this.version,
    required this.releaseTag,
    required this.tracks,
  });

  const SoundtrackCatalog.empty()
    : version = 1,
      releaseTag = '',
      tracks = const [];

  final int version;
  final String releaseTag;

  /// Catalog entries with download metadata. None are installed yet; the
  /// library service resolves installed paths from the registry.
  final List<SoundtrackTrack> tracks;

  bool get isEmpty => tracks.isEmpty;

  /// Loads the manifest packaged with the app.
  static Future<SoundtrackCatalog> loadBundled() async {
    final source = await rootBundle.loadString(soundtrackCatalogAsset);
    return parse(source);
  }

  /// Parses a catalog manifest. Throws [FormatException] for a malformed root
  /// or unsupported version; individual malformed or disallowed tracks are
  /// skipped so one bad entry cannot break the whole catalog.
  static SoundtrackCatalog parse(String source) {
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException {
      throw const FormatException('The soundtrack catalog is not valid JSON.');
    }
    if (decoded is! Map) {
      throw const FormatException('The soundtrack catalog must be an object.');
    }
    final version = decoded['version'];
    if (version is! num || version.toInt() != 1) {
      throw const FormatException(
        'Unsupported soundtrack catalog version.',
      );
    }
    final rawTracks = decoded['tracks'];
    if (rawTracks is! List) {
      throw const FormatException('The soundtrack catalog has no tracks list.');
    }
    final releaseTag = decoded['releaseTag'];
    final tracks = <SoundtrackTrack>[];
    final seenIds = <String>{};
    for (final raw in rawTracks) {
      final track = parseCatalogTrack(raw);
      if (track == null || !seenIds.add(track.id)) continue;
      tracks.add(track);
    }
    return SoundtrackCatalog(
      version: 1,
      releaseTag: releaseTag is String ? releaseTag.trim() : '',
      tracks: List.unmodifiable(tracks),
    );
  }
}

/// Parses one manifest track, returning `null` when required metadata,
/// license, or download details are missing or invalid.
SoundtrackTrack? parseCatalogTrack(Object? raw) {
  if (raw is! Map) return null;
  String text(String key) {
    final value = raw[key];
    return value is String ? value.trim() : '';
  }

  bool validText(String key) => text(key).isNotEmpty;

  for (final key in const [
    'id',
    'title',
    'composer',
    'year',
    'performer',
    'mood',
    'moodGroup',
    'description',
    'instrumentation',
    'useFor',
    'avoidFor',
    'cueReason',
    'sourceName',
    'sourceUrl',
    'license',
    'licenseUrl',
    'attribution',
    'downloadUrl',
    'fileName',
    'sha256',
  ]) {
    if (!validText(key)) return null;
  }
  final id = text('id');
  if (!RegExp(r'^[a-z0-9][a-z0-9-]{1,63}$').hasMatch(id)) return null;
  final moodGroup = text('moodGroup');
  if (!soundtrackMoodGroups.any((group) => group.id == moodGroup)) return null;
  final license = text('license');
  if (!isAllowedSoundtrackLicense(license)) return null;
  final sourceUrl = Uri.tryParse(text('sourceUrl'));
  if (sourceUrl == null ||
      (sourceUrl.scheme != 'http' && sourceUrl.scheme != 'https') ||
      sourceUrl.host.isEmpty) {
    return null;
  }
  final licenseUrl = Uri.tryParse(text('licenseUrl'));
  if (licenseUrl == null ||
      (licenseUrl.scheme != 'http' && licenseUrl.scheme != 'https') ||
      licenseUrl.host.isEmpty) {
    return null;
  }
  final downloadUrl = Uri.tryParse(text('downloadUrl'));
  if (downloadUrl == null ||
      downloadUrl.scheme != 'https' ||
      downloadUrl.host.isEmpty) {
    return null;
  }
  final fileName = text('fileName');
  if (fileName.contains('/') ||
      fileName.contains('\\') ||
      fileName.contains('..') ||
      !fileName.toLowerCase().endsWith('.mp3')) {
    return null;
  }
  final sha256 = text('sha256').toLowerCase();
  if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(sha256)) return null;
  final sizeBytes = (raw['sizeBytes'] as num?)?.toInt() ?? 0;
  if (sizeBytes <= 0) return null;
  final loopSeconds = (raw['loopSeconds'] as num?)?.toDouble() ?? 0;
  if (!loopSeconds.isFinite || loopSeconds < 30 || loopSeconds > 300) {
    return null;
  }
  final energy = (raw['energy'] as num?)?.toInt() ?? 0;
  final warmth = (raw['warmth'] as num?)?.toInt() ?? 0;
  if (energy < 1 || energy > 5 || warmth < 1 || warmth > 5) return null;
  final rawVolume = raw['defaultVolume'];
  final defaultVolume = rawVolume is num && rawVolume.isFinite
      ? rawVolume.toDouble()
      : 0.0;
  if (defaultVolume < 0.1 || defaultVolume > 0.8) return null;
  final rawTraits = raw['traits'];
  if (rawTraits is! List) return null;
  final traits = <String>[
    for (final trait in rawTraits)
      if (trait is String && trait.trim().isNotEmpty) trait.trim(),
  ];
  if (traits.isEmpty) return null;

  return SoundtrackTrack(
    id: id,
    title: text('title'),
    composer: text('composer'),
    year: text('year'),
    performer: text('performer'),
    mood: text('mood'),
    description: text('description'),
    traits: List.unmodifiable(traits),
    instrumentation: text('instrumentation'),
    useFor: text('useFor'),
    avoidFor: text('avoidFor'),
    energy: energy,
    warmth: warmth,
    defaultVolume: defaultVolume,
    cueReason: text('cueReason'),
    sourceName: text('sourceName'),
    sourceUrl: text('sourceUrl'),
    license: license,
    source: SoundtrackTrackSource.catalog,
    moodGroup: moodGroup,
    attribution: text('attribution'),
    licenseUrl: text('licenseUrl'),
    downloadUrl: text('downloadUrl'),
    fileName: fileName,
    sha256: sha256,
    sizeBytes: sizeBytes,
    loopSeconds: loopSeconds,
    includeInPlans: true,
  );
}
