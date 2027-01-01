import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Default base URL for an OpenAI-compatible Chat Completions endpoint.
const String soundtrackDefaultEndpoint = 'https://api.openai.com/v1';

/// Default model used when no other model is configured.
const String soundtrackDefaultModel = 'gpt-4o-mini';

/// Default music volume multiplier, from 0.1 to 1.0.
const double soundtrackDefaultVolume = 0.55;

/// A bundled instrumental loop the chapter planner can choose from.
class SoundtrackTrack {
  const SoundtrackTrack({
    required this.id,
    required this.title,
    required this.mood,
    required this.description,
    required this.assetPath,
  });

  /// Stable identifier sent to the model and stored in plans.
  final String id;

  /// Reader-facing title.
  final String title;

  /// Short mood label.
  final String mood;

  /// One-line description of when the track fits.
  final String description;

  /// Path relative to Flutter's `assets/` prefix (the `AudioCache` prefix).
  final String assetPath;

  /// Full pubspec asset key.
  String get assetKey => 'assets/$assetPath';

  String get promptLine => '- $id | $title | $mood | $description';
}

/// The music bundled with the app. Every track is an original synthesized loop.
const List<SoundtrackTrack> soundtrackTracks = [
  SoundtrackTrack(
    id: 'fog-over-the-moors',
    title: 'Fog over the Moors',
    mood: 'Eerie · ominous',
    description: 'Low drones, distant bells, and cold wind for dread, secrets, and strange places.',
    assetPath: 'audio/fog_over_the_moors.mp3',
  ),
  SoundtrackTrack(
    id: 'lantern-in-the-rain',
    title: 'Lantern in the Rain',
    mood: 'Tender · melancholy',
    description: 'Soft felt piano over gentle rain for quiet grief, intimacy, and goodbyes.',
    assetPath: 'audio/lantern_in_the_rain.mp3',
  ),
  SoundtrackTrack(
    id: 'the-long-road',
    title: 'The Long Road',
    mood: 'Wondrous · adventurous',
    description: 'Warm strings, a steady pulse, and a rising melody for journeys, discovery, and resolve.',
    assetPath: 'audio/the_long_road.mp3',
  ),
  SoundtrackTrack(
    id: 'paper-moons',
    title: 'Paper Moons',
    mood: 'Whimsical · playful',
    description: 'Pizzicato plucks and twinkling bells for comic, absurd, or light-hearted scenes.',
    assetPath: 'audio/paper_moons.mp3',
  ),
  SoundtrackTrack(
    id: 'embers-and-ash',
    title: 'Embers and Ash',
    mood: 'Tense · dangerous',
    description: 'A driving low pulse and dark string swells for confrontations, chases, and peril.',
    assetPath: 'audio/embers_and_ash.mp3',
  ),
  SoundtrackTrack(
    id: 'still-water',
    title: 'Still Water',
    mood: 'Reflective · peaceful',
    description: 'Slow pads and soft glassy harmonics for calm reflection and afterglow.',
    assetPath: 'audio/still_water.mp3',
  ),
];

/// Finds a bundled track by its [id], or `null` when it is unknown.
SoundtrackTrack? soundtrackTrackById(String id) {
  for (final track in soundtrackTracks) {
    if (track.id == id) return track;
  }
  return null;
}

/// Whether [value] is an absolute HTTP(S) URL with a host.
bool isValidSoundtrackEndpoint(String value) {
  final uri = Uri.tryParse(value.trim());
  return uri != null &&
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host.isNotEmpty;
}

/// Settings for the optional AI-cued reading soundtrack.
///
/// The API key is stored locally in the settings table. It is deliberately
/// omitted from backup snapshots.
class SoundtrackSettings {
  const SoundtrackSettings({
    this.enabled = false,
    this.endpoint = soundtrackDefaultEndpoint,
    this.model = soundtrackDefaultModel,
    this.apiKey = '',
    this.volume = soundtrackDefaultVolume,
  });

  /// Off by default: the feature never plans or plays unless explicitly on.
  final bool enabled;

  /// OpenAI-compatible API base URL or full `/chat/completions` URL.
  final String endpoint;

  /// Model name sent to the endpoint.
  final String model;

  /// Secret API key. Empty until the reader adds one.
  final String apiKey;

  /// Overall music volume, 0.1–1.0.
  final double volume;

  bool get hasEndpoint => isValidSoundtrackEndpoint(endpoint);

  bool get hasConnection =>
      hasEndpoint && model.trim().isNotEmpty && apiKey.trim().isNotEmpty;

  /// Whether the reader turned the feature on and supplied valid connection
  /// details. Planning and playback only happen when this is true.
  bool get isActive => enabled && hasConnection;

  SoundtrackSettings copyWith({
    bool? enabled,
    String? endpoint,
    String? model,
    String? apiKey,
    double? volume,
  }) => SoundtrackSettings(
    enabled: enabled ?? this.enabled,
    endpoint: endpoint ?? this.endpoint,
    model: model ?? this.model,
    apiKey: apiKey ?? this.apiKey,
    volume: volume ?? this.volume,
  );

  /// Local persistence form; includes the API key.
  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'endpoint': endpoint,
    'model': model,
    'apiKey': apiKey,
    'volume': volume,
  };

  /// Backup snapshot form; the API key stays on this device.
  Map<String, Object?> toBackupJson() => {
    'enabled': enabled,
    'endpoint': endpoint,
    'model': model,
    'volume': volume,
  };

  /// Reads local settings, tolerating missing or malformed fields.
  factory SoundtrackSettings.fromJson(Map<String, dynamic> json) {
    final rawVolume = json['volume'];
    final volume = rawVolume is num && rawVolume.isFinite
        ? rawVolume.toDouble().clamp(0.1, 1.0)
        : soundtrackDefaultVolume;
    String text(String key, String fallback) {
      final value = json[key];
      return value is String ? value.trim() : fallback;
    }

    return SoundtrackSettings(
      enabled: json['enabled'] == true,
      endpoint: text('endpoint', soundtrackDefaultEndpoint),
      model: text('model', soundtrackDefaultModel),
      apiKey: text('apiKey', ''),
      volume: volume,
    );
  }

  /// Restores the portable fields while keeping [apiKey] from this device.
  factory SoundtrackSettings.fromBackupJson(
    Map<String, dynamic> json, {
    required String apiKey,
  }) {
    final restored = SoundtrackSettings.fromJson({...json, 'apiKey': apiKey});
    return restored;
  }
}

/// One numbered excerpt of a chapter sent to the planner.
class SoundtrackPassage {
  const SoundtrackPassage({
    required this.number,
    required this.text,
    required this.startOffset,
    required this.endOffset,
  });

  /// 1-based number shown to the model inside `[n]` markers.
  final int number;

  /// Trimmed excerpt text.
  final String text;

  /// Inclusive start offset in the chapter's reading text (UTF-16 units).
  final int startOffset;

  /// Exclusive end offset in the chapter's reading text (UTF-16 units).
  final int endOffset;
}

const int _soundtrackMaxPassages = 60;
const int _soundtrackMaxPassageChars = 600;

/// Splits chapter reading text into numbered, offset-preserving passages for
/// the planner. Long chapters are sampled evenly across their full length so
/// cues can still land near the end without exceeding the prompt budget.
List<SoundtrackPassage> buildSoundtrackPassages(
  String chapterText, {
  int maxPassages = _soundtrackMaxPassages,
  int maxPassageChars = _soundtrackMaxPassageChars,
}) {
  if (chapterText.trim().isEmpty || maxPassages <= 0 || maxPassageChars <= 0) {
    return const [];
  }
  final blocks = <({int start, int end})>[];
  final length = chapterText.length;
  var index = 0;
  while (index < length) {
    while (index < length && _isLineBreak(chapterText.codeUnitAt(index))) {
      index++;
    }
    final lineStart = index;
    while (index < length && !_isLineBreak(chapterText.codeUnitAt(index))) {
      index++;
    }
    var start = lineStart;
    var end = index;
    while (start < end && _isSpace(chapterText.codeUnitAt(start))) {
      start++;
    }
    while (end > start && _isSpace(chapterText.codeUnitAt(end - 1))) {
      end--;
    }
    if (end > start) blocks.add((start: start, end: end));
  }

  final chunks = <({int start, int end})>[];
  for (final block in blocks) {
    _splitBlock(chapterText, block.start, block.end, maxPassageChars, chunks);
  }
  if (chunks.isEmpty) return const [];

  final selected = <({int start, int end})>[];
  if (chunks.length <= maxPassages) {
    selected.addAll(chunks);
  } else if (maxPassages == 1) {
    selected.add(chunks[chunks.length ~/ 2]);
  } else {
    for (var i = 0; i < maxPassages; i++) {
      final source = (i * (chunks.length - 1) / (maxPassages - 1)).round();
      selected.add(chunks[source]);
    }
  }
  return [
    for (var i = 0; i < selected.length; i++)
      SoundtrackPassage(
        number: i + 1,
        text: chapterText.substring(selected[i].start, selected[i].end),
        startOffset: selected[i].start,
        endOffset: selected[i].end,
      ),
  ];
}

void _splitBlock(
  String text,
  int start,
  int end,
  int maxChars,
  List<({int start, int end})> out,
) {
  var cursor = start;
  while (end - cursor > maxChars) {
    final limit = cursor + maxChars;
    final floor = cursor + maxChars ~/ 2;
    var cut = -1;
    for (var i = limit; i > floor; i--) {
      final unit = text.codeUnitAt(i - 1);
      if ((unit == 0x2E || unit == 0x21 || unit == 0x3F || unit == 0x2026) &&
          i < end &&
          _isSpace(text.codeUnitAt(i))) {
        cut = i;
        break;
      }
    }
    if (cut < 0) {
      for (var i = limit; i > floor; i--) {
        if (_isSpace(text.codeUnitAt(i - 1))) {
          cut = i - 1;
          break;
        }
      }
    }
    if (cut <= cursor) cut = limit;
    // Never split a UTF-16 surrogate pair.
    if (cut > cursor &&
        cut < end &&
        _isHighSurrogate(text.codeUnitAt(cut - 1)) &&
        _isLowSurrogate(text.codeUnitAt(cut))) {
      cut--;
    }
    final piece = _trimmedRange(text, cursor, cut);
    if (piece != null) out.add(piece);
    cursor = cut;
    while (cursor < end && _isSpace(text.codeUnitAt(cursor))) {
      cursor++;
    }
  }
  final tail = _trimmedRange(text, cursor, end);
  if (tail != null) out.add(tail);
}

({int start, int end})? _trimmedRange(String text, int start, int end) {
  var a = start;
  var b = end;
  while (a < b && _isSpace(text.codeUnitAt(a))) {
    a++;
  }
  while (b > a && _isSpace(text.codeUnitAt(b - 1))) {
    b--;
  }
  return b > a ? (start: a, end: b) : null;
}

bool _isLineBreak(int unit) => unit == 0x0A || unit == 0x0D;

bool _isSpace(int unit) =>
    unit == 0x20 || unit == 0x09 || unit == 0x0B || unit == 0x0C;

bool _isHighSurrogate(int unit) => unit >= 0xD800 && unit <= 0xDBFF;

bool _isLowSurrogate(int unit) => unit >= 0xDC00 && unit <= 0xDFFF;

/// Stable fingerprint of the chapter text, used to reuse a cached plan only
/// while the content is unchanged.
String soundtrackFingerprint(String chapterText) =>
    sha1.convert(utf8.encode(chapterText)).toString();

/// A planned stretch of music, tied to passage numbers and chapter offsets.
class SoundtrackCue {
  const SoundtrackCue({
    required this.startPassage,
    required this.endPassage,
    required this.trackId,
    required this.volume,
    required this.reason,
    required this.startOffset,
    required this.endOffset,
  });

  /// First passage number (1-based, inclusive).
  final int startPassage;

  /// Last passage number (1-based, inclusive).
  final int endPassage;

  final String trackId;

  /// Per-cue volume, 0.2–0.8.
  final double volume;

  /// Short reader-facing reason for the cue.
  final String reason;

  /// Start character offset in the chapter's reading text.
  final int startOffset;

  /// End character offset in the chapter's reading text (exclusive).
  final int endOffset;

  SoundtrackTrack get track =>
      soundtrackTrackById(trackId) ?? soundtrackTracks.first;
}

/// The complete soundtrack plan for one EPUB spine item.
class ChapterSoundtrackPlan {
  const ChapterSoundtrackPlan({
    required this.spineIndex,
    required this.chapterTitle,
    required this.fingerprint,
    required this.chapterLength,
    required this.cues,
  });

  final int spineIndex;
  final String chapterTitle;
  final String fingerprint;
  final int chapterLength;
  final List<SoundtrackCue> cues;

  bool get isEmpty => cues.isEmpty;
}

/// Maximum cues accepted from one model response.
const int soundtrackMaxCues = 3;

/// Largest share of a chapter a single cue may cover.
const double soundtrackMaxCueFraction = 0.35;

/// Largest share of a chapter all cues together may cover.
const double soundtrackMaxCoverageFraction = 0.45;

/// Parses the model's JSON answer into validated, non-overlapping cues.
///
/// Malformed JSON or a missing `cues` list throws [FormatException]. Invalid
/// individual cues (unknown tracks, out-of-range passages, or cues that would
/// make music cover too much of the chapter) are dropped.
List<SoundtrackCue> parseSoundtrackCues(
  String content, {
  required List<SoundtrackPassage> passages,
  required int chapterLength,
}) {
  final decoded = _decodePlannerJson(content);
  final rawCues = switch (decoded) {
    {'cues': final List<dynamic> cues} => cues,
    final List<dynamic> cues => cues,
    _ => throw const FormatException('Expected a JSON object with "cues".'),
  };
  if (passages.isEmpty || chapterLength <= 0) return const [];

  final candidates = <SoundtrackCue>[];
  for (final raw in rawCues) {
    if (raw is! Map) continue;
    final track = _trackFor(raw['track'] ?? raw['trackId'] ?? raw['track_id']);
    if (track == null) continue;
    final startRaw = raw['start'] ?? raw['startPassage'] ?? raw['from'];
    final endRaw = raw['end'] ?? raw['endPassage'] ?? raw['to'];
    if (startRaw is! num || endRaw is! num) continue;
    var start = startRaw.round();
    var end = endRaw.round();
    if (start > end) (start, end) = (end, start);
    if (start < 1 || start > passages.length) continue;
    end = end.clamp(start, passages.length);
    final startOffset = passages[start - 1].startOffset;
    final endOffset = passages[end - 1].endOffset;
    final span = endOffset - startOffset;
    if (span <= 0 || span > chapterLength * soundtrackMaxCueFraction) {
      continue;
    }
    final rawVolume = raw['volume'];
    final volume = rawVolume is num && rawVolume.isFinite
        ? rawVolume.toDouble().clamp(0.2, 0.8)
        : 0.55;
    final rawReason = raw['reason'];
    final reason = rawReason is String ? _collapseWhitespace(rawReason) : '';
    candidates.add(
      SoundtrackCue(
        startPassage: start,
        endPassage: end,
        trackId: track.id,
        volume: volume,
        reason: reason.length > 120 ? reason.substring(0, 120).trim() : reason,
        startOffset: startOffset,
        endOffset: endOffset,
      ),
    );
  }
  candidates.sort((a, b) => a.startOffset.compareTo(b.startOffset));

  final accepted = <SoundtrackCue>[];
  var covered = 0;
  for (final cue in candidates) {
    if (accepted.length >= soundtrackMaxCues) break;
    if (accepted.isNotEmpty && cue.startOffset < accepted.last.endOffset) {
      continue;
    }
    final span = cue.endOffset - cue.startOffset;
    if (covered + span > chapterLength * soundtrackMaxCoverageFraction) {
      continue;
    }
    accepted.add(cue);
    covered += span;
  }
  return accepted;
}

SoundtrackTrack? _trackFor(Object? raw) {
  if (raw is! String) return null;
  final value = raw.trim().toLowerCase();
  for (final track in soundtrackTracks) {
    if (track.id == value || track.title.toLowerCase() == value) return track;
  }
  return null;
}

String _collapseWhitespace(String value) =>
    value.trim().replaceAll(RegExp(r'\s+'), ' ');

Object? _decodePlannerJson(String content) {
  var text = content.trim();
  if (text.startsWith('```')) {
    text = text.replaceFirst(RegExp(r'^```[a-zA-Z0-9_-]*\s*'), '');
    text = text.replaceFirst(RegExp(r'\s*```$'), '');
  }
  try {
    return jsonDecode(text);
  } on FormatException {
    final start = text.indexOf('{');
    final end = text.lastIndexOf('}');
    if (start >= 0 && end > start) {
      try {
        return jsonDecode(text.substring(start, end + 1));
      } on FormatException {
        // Fall through to the common error below.
      }
    }
    final listStart = text.indexOf('[');
    final listEnd = text.lastIndexOf(']');
    if (listStart >= 0 && listEnd > listStart) {
      try {
        return jsonDecode(text.substring(listStart, listEnd + 1));
      } on FormatException {
        // Fall through to the common error below.
      }
    }
    throw const FormatException('The response was not valid JSON.');
  }
}

/// Builds the Chat Completions base URL, appending `/chat/completions` unless
/// the configured endpoint already points at it.
Uri soundtrackChatCompletionsUri(String endpoint) {
  final trimmed = endpoint.trim();
  final uri = Uri.tryParse(trimmed);
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty) {
    throw const FormatException('Enter a valid http(s) endpoint URL.');
  }
  final path = uri.path.replaceFirst(RegExp(r'/+$'), '');
  if (path.endsWith('/chat/completions')) return uri;
  return uri.replace(path: '$path/chat/completions');
}

/// Maximum characters sent to the planner across all passages.
int get soundtrackPassageBudgetChars =>
    _soundtrackMaxPassages * _soundtrackMaxPassageChars;

/// Clamps a cue volume multiplier.
double clampSoundtrackVolume(double value) =>
    value.isFinite ? value.clamp(0.1, 1.0) : soundtrackDefaultVolume;
