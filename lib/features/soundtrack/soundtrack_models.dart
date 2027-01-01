import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Free Jev System One endpoint served through OpenCode Zen.
const String soundtrackJevEndpoint =
    'https://opencode.ai/inference/systemone/v1/systemone';

/// Free Jev test model. It works without an API key while OpenCode offers it.
const String soundtrackJevModel = 'jev-1.13-free';

/// Direct TypeSafe endpoint for paid Jev models; useful as a custom override.
const String soundtrackTypeSafeEndpoint =
    'https://api.typesafe.ai/v1/systemone';

/// Default base URL for an OpenAI-compatible Chat Completions endpoint.
const String soundtrackOpenAiEndpoint = 'https://api.openai.com/v1';

/// Default model for the OpenAI-compatible provider.
const String soundtrackOpenAiModel = 'gpt-4o-mini';

/// Fresh installs default to the keyless Jev test option.
const String soundtrackDefaultEndpoint = soundtrackJevEndpoint;
const String soundtrackDefaultModel = soundtrackJevModel;

/// Default music volume multiplier, from 0.1 to 1.0.
const double soundtrackDefaultVolume = 0.55;

/// Jev's standard list price per million input tokens (output is free).
const double soundtrackJevInputUsdPerMillionTokens = 0.042;

/// Rough English/JSON token estimate used for pre-index cost estimates.
const double soundtrackApproxCharsPerToken = 4.0;

/// Whether [model] on [endpoint] is expected to be free on OpenCode Zen.
bool isSoundtrackFreeJevRoute(String endpoint, String model) {
  final host = Uri.tryParse(endpoint.trim())?.host.toLowerCase() ?? '';
  return (host == 'opencode.ai' || host.endsWith('.opencode.ai')) &&
      model.trim().endsWith('-free');
}

/// Which decision backend plans the chapter's music cues.
enum SoundtrackDecisionProvider {
  /// TypeSafe Jev System One through OpenCode Zen (keyless free test model).
  jev,

  /// Any server exposing OpenAI-style Chat Completions.
  openAiCompatible,
}

/// Where a soundtrack track comes from.
enum SoundtrackTrackSource { bundled, catalog, custom }

/// One curated mood group used to browse the catalog and tag custom tracks.
class SoundtrackMoodGroup {
  const SoundtrackMoodGroup(this.id, this.label);

  final String id;
  final String label;
}

const List<SoundtrackMoodGroup> soundtrackMoodGroups = [
  SoundtrackMoodGroup('eerie', 'Eerie · ominous'),
  SoundtrackMoodGroup('tender', 'Tender · melancholy'),
  SoundtrackMoodGroup('wondrous', 'Wondrous · hopeful'),
  SoundtrackMoodGroup('whimsical', 'Whimsical · playful'),
  SoundtrackMoodGroup('tense', 'Tense · dangerous'),
  SoundtrackMoodGroup('reflective', 'Reflective · peaceful'),
];

String soundtrackMoodLabel(String id) {
  for (final group in soundtrackMoodGroups) {
    if (group.id == id) return group.label;
  }
  return id;
}

/// A bundled, downloadable, or user-imported instrumental track the planner
/// can choose. Audio itself is never sent to the planner; only this metadata
/// is included in prompts.
class SoundtrackTrack {
  const SoundtrackTrack({
    required this.id,
    required this.title,
    required this.composer,
    required this.year,
    required this.performer,
    required this.mood,
    required this.description,
    required this.traits,
    required this.instrumentation,
    required this.useFor,
    required this.avoidFor,
    required this.energy,
    required this.warmth,
    required this.defaultVolume,
    required this.cueReason,
    required this.sourceName,
    required this.sourceUrl,
    required this.license,
    this.assetPath = '',
    this.source = SoundtrackTrackSource.bundled,
    this.moodGroup = '',
    this.attribution = '',
    this.licenseUrl = '',
    this.downloadUrl = '',
    this.fileName = '',
    this.sha256 = '',
    this.sizeBytes = 0,
    this.loopSeconds = 0,
    this.localPath,
    this.includeInPlans = true,
    this.originalFileName = '',
  });

  /// Stable identifier sent to the model and stored in plans.
  final String id;

  /// Title of the public work.
  final String title;

  /// Composer of the public-domain composition.
  final String composer;

  /// Year or period of the composition, for the model's context.
  final String year;

  /// Performer or ensemble of the bundled recording.
  final String performer;

  /// Short mood label shown to readers.
  final String mood;

  /// One-line description of the musical character and when it fits.
  final String description;

  /// Structured mood and texture tags for selection.
  final List<String> traits;

  /// Main instruments or voices.
  final String instrumentation;

  /// Scene kinds this piece suits.
  final String useFor;

  /// Scene kinds this piece should not be used for.
  final String avoidFor;

  /// Energy from 1 (still) to 5 (driving).
  final int energy;

  /// Warmth from 1 (dark/cold) to 5 (warm/consoling).
  final int warmth;

  /// Per-cue volume used when the planner does not choose one.
  final double defaultVolume;

  /// Short deterministic reason used with decision models that return typed
  /// answers rather than free text.
  final String cueReason;

  /// Human-readable source collection shown in settings and docs.
  final String sourceName;

  /// Public page where the recording and its license are documented.
  final String sourceUrl;

  /// License of the recording (the composition itself is public domain).
  final String license;

  /// Path relative to Flutter's `assets/` prefix (the `AudioCache` prefix).
  /// Empty for catalog and custom tracks, whose audio lives on disk.
  final String assetPath;

  /// Where this track comes from.
  final SoundtrackTrackSource source;

  /// Mood group slug (`eerie`, `tender`, `wondrous`, `whimsical`, `tense`,
  /// `reflective`).
  final String moodGroup;

  /// Full attribution notice shown in-app and stored in the catalog manifest.
  final String attribution;

  /// Public license page for the recording.
  final String licenseUrl;

  /// Immutable HTTPS URL for a downloadable catalog track.
  final String downloadUrl;

  /// Catalog release asset file name.
  final String fileName;

  /// Expected SHA-256 of the downloaded catalog file.
  final String sha256;

  /// Expected byte size of the downloaded catalog file.
  final int sizeBytes;

  /// Loop length in seconds for a downloadable catalog track.
  final double loopSeconds;

  /// Absolute path of an installed catalog or custom audio file.
  final String? localPath;

  /// Whether the planner may choose this track.
  final bool includeInPlans;

  /// Original device file name for an imported custom track.
  final String originalFileName;

  bool get isBundled => source == SoundtrackTrackSource.bundled;
  bool get isCatalog => source == SoundtrackTrackSource.catalog;
  bool get isCustom => source == SoundtrackTrackSource.custom;

  /// Whether the audio is present on this device.
  bool get isInstalled =>
      (isBundled && assetPath.isNotEmpty) ||
      (localPath != null && localPath!.isNotEmpty);

  /// Custom tracks need enough metadata for the planner to make a sane choice.
  bool get hasUsefulMetadata {
    if (!isCustom) return true;
    return customSoundtrackMetadataIssues(
      title: title,
      moodGroup: moodGroup,
      traits: traits,
      energy: energy,
      warmth: warmth,
      defaultVolume: defaultVolume,
    ).isEmpty;
  }

  /// Whether this track may be sent to a planner as a catalog option.
  bool get canBePlanned => switch (source) {
    SoundtrackTrackSource.bundled => isInstalled,
    SoundtrackTrackSource.catalog => isInstalled && includeInPlans,
    SoundtrackTrackSource.custom =>
      isInstalled && includeInPlans && hasUsefulMetadata,
  };

  /// Audio source used for playback: an asset path for bundled tracks or an
  /// absolute file path for installed catalog/custom tracks.
  String get playbackPath =>
      assetPath.isNotEmpty ? assetPath : (localPath ?? '');

  /// Full pubspec asset key.
  String get assetKey => 'assets/$assetPath';

  /// Rich catalog block supplied to both planners.
  String get promptBlock {
    final composerText = [composer.trim(), year.trim()].where((v) => v.isNotEmpty).join(' ');
    final kindText = switch (source) {
      SoundtrackTrackSource.bundled =>
        'a famous public-domain instrumental work',
      SoundtrackTrackSource.catalog =>
        'a curated public recording of a public-domain or freely licensed instrumental work',
      SoundtrackTrackSource.custom =>
        'a user-provided instrumental track (metadata only; audio stays on the device)',
    };
    final buffer = StringBuffer()
      ..writeln('- id: $id')
      ..writeln('  title: $title');
    if (composerText.isNotEmpty) {
      buffer.writeln('  composer: $composerText, $kindText');
    } else {
      buffer.writeln('  artist: $performer, $kindText');
    }
    if (performer.trim().isNotEmpty) {
      buffer.writeln('  recording: $performer');
    }
    buffer
      ..writeln('  mood: $mood (energy $energy/5, warmth $warmth/5)')
      ..writeln('  traits: ${traits.join(', ')}');
    if (instrumentation.trim().isNotEmpty) {
      buffer.writeln('  instrumentation: $instrumentation');
    }
    if (description.trim().isNotEmpty) {
      buffer.writeln('  description: $description');
    }
    buffer
      ..writeln('  use for: $useFor')
      ..writeln('  avoid for: $avoidFor')
      ..writeln('  default volume: $defaultVolume');
    return buffer.toString().trimRight();
  }

  /// Compact criterion description for a Jev choice question. The full
  /// use/avoid guidance stays in the shared `state.track_catalog`.
  String get jevCriterion =>
      '$title — $mood. Traits: ${traits.take(6).join(', ')}. '
      'Energy $energy/5, warmth $warmth/5.';

  SoundtrackTrack copyWith({
    String? id,
    String? title,
    String? composer,
    String? year,
    String? performer,
    String? mood,
    String? moodGroup,
    String? description,
    List<String>? traits,
    String? instrumentation,
    String? useFor,
    String? avoidFor,
    int? energy,
    int? warmth,
    double? defaultVolume,
    String? cueReason,
    String? sourceName,
    String? sourceUrl,
    String? license,
    String? licenseUrl,
    String? attribution,
    String? assetPath,
    SoundtrackTrackSource? source,
    String? downloadUrl,
    String? fileName,
    String? sha256,
    int? sizeBytes,
    double? loopSeconds,
    String? localPath,
    bool? includeInPlans,
    String? originalFileName,
  }) => SoundtrackTrack(
    id: id ?? this.id,
    title: title ?? this.title,
    composer: composer ?? this.composer,
    year: year ?? this.year,
    performer: performer ?? this.performer,
    mood: mood ?? this.mood,
    description: description ?? this.description,
    traits: traits ?? this.traits,
    instrumentation: instrumentation ?? this.instrumentation,
    useFor: useFor ?? this.useFor,
    avoidFor: avoidFor ?? this.avoidFor,
    energy: energy ?? this.energy,
    warmth: warmth ?? this.warmth,
    defaultVolume: defaultVolume ?? this.defaultVolume,
    cueReason: cueReason ?? this.cueReason,
    sourceName: sourceName ?? this.sourceName,
    sourceUrl: sourceUrl ?? this.sourceUrl,
    license: license ?? this.license,
    assetPath: assetPath ?? this.assetPath,
    source: source ?? this.source,
    moodGroup: moodGroup ?? this.moodGroup,
    attribution: attribution ?? this.attribution,
    licenseUrl: licenseUrl ?? this.licenseUrl,
    downloadUrl: downloadUrl ?? this.downloadUrl,
    fileName: fileName ?? this.fileName,
    sha256: sha256 ?? this.sha256,
    sizeBytes: sizeBytes ?? this.sizeBytes,
    loopSeconds: loopSeconds ?? this.loopSeconds,
    localPath: localPath ?? this.localPath,
    includeInPlans: includeInPlans ?? this.includeInPlans,
    originalFileName: originalFileName ?? this.originalFileName,
  );
}

/// Metadata problems that keep a custom track out of AI plans.
List<String> customSoundtrackMetadataIssues({
  required String title,
  required String moodGroup,
  required List<String> traits,
  required int energy,
  required int warmth,
  required double defaultVolume,
}) {
  final issues = <String>[];
  if (title.trim().isEmpty) issues.add('Add a title.');
  if (moodGroup.trim().isEmpty) issues.add('Choose a mood group.');
  if (!traits.any((trait) => trait.trim().isNotEmpty)) {
    issues.add('Add at least one trait.');
  }
  if (energy < 1 || energy > 5) issues.add('Energy must be between 1 and 5.');
  if (warmth < 1 || warmth > 5) issues.add('Warmth must be between 1 and 5.');
  if (!defaultVolume.isFinite || defaultVolume < 0.1 || defaultVolume > 0.8) {
    issues.add('Default volume must be between 10% and 80%.');
  }
  return issues;
}

/// Six famous public-domain instrumental works in public recordings.
///
/// Fresh metadata is sent to both planners, but the works and recordings are
/// publicly available, so a model can also draw on what it knows about them.
const List<SoundtrackTrack> soundtrackTracks = [
  SoundtrackTrack(
    id: 'danse-macabre',
    loopSeconds: 36,
    moodGroup: 'eerie',
    title: 'Danse Macabre, Op. 40',
    composer: 'Camille Saint-Saëns',
    year: '1874',
    performer: 'Philadelphia Symphony Orchestra, Leopold Stokowski (1925)',
    mood: 'Eerie · ominous',
    description: 'A sly midnight waltz that grows from solo violin to full orchestra: uncanny, mischievous, and macabre without being a jump scare.',
    traits: [
      'eerie',
      'ominous',
      'macabre',
      'supernatural',
      'suspenseful',
      'mischievous',
      'orchestral',
      'waltz',
    ],
    instrumentation: 'orchestra, solo violin, xylophone, harp',
    useFor: 'haunted places, strange discoveries, supernatural hints, gothic dread, a sly or mischievous turn',
    avoidFor: 'tender romance, calm domestic scenes, comic relief, or action already at peak intensity',
    energy: 3,
    warmth: 1,
    defaultVolume: 0.46,
    cueReason: 'A sly, macabre turn in the scene.',
    sourceName: 'Wikimedia Commons',
    sourceUrl: 'https://commons.wikimedia.org/wiki/File:PhiladelphiaSymphonyOrchestra-DanseMacabre.ogg',
    license: 'Public domain (1925 recording)',
    assetPath: 'audio/danse_macabre.mp3',
  ),
  SoundtrackTrack(
    id: 'gymnopedie-no-1',
    loopSeconds: 38,
    moodGroup: 'tender',
    title: 'Gymnopédie No. 1',
    composer: 'Erik Satie',
    year: '1888',
    performer: 'Teknopazzo',
    mood: 'Tender · melancholy',
    description: 'Slow, unhurried piano chords: wistful, intimate, and gently sad, with plenty of room to think.',
    traits: [
      'tender',
      'melancholy',
      'wistful',
      'quiet',
      'intimate',
      'solo piano',
      'slow',
      'sparse',
    ],
    instrumentation: 'solo piano',
    useFor: 'goodbyes, memories, loneliness, gentle intimacy, quiet grief, and the aftermath of an emotional beat',
    avoidFor: 'danger, action, triumph, whimsy, or scenes that need momentum',
    energy: 1,
    warmth: 4,
    defaultVolume: 0.58,
    cueReason: 'A quiet, tender beat.',
    sourceName: 'Wikimedia Commons',
    sourceUrl: 'https://commons.wikimedia.org/wiki/File:Gymnopedie_No._1..ogg',
    license: 'CC0 1.0',
    assetPath: 'audio/gymnopedie_no_1.mp3',
  ),
  SoundtrackTrack(
    id: 'morning-mood',
    loopSeconds: 38,
    moodGroup: 'wondrous',
    title: 'Morning Mood (Peer Gynt Suite No. 1, Op. 46)',
    composer: 'Edvard Grieg',
    year: '1875',
    performer: 'Musopen Symphony Orchestra',
    mood: 'Wondrous · hopeful',
    description: 'A sunlit flute melody over swaying strings: fresh, open, and quietly optimistic.',
    traits: [
      'wondrous',
      'hopeful',
      'fresh',
      'pastoral',
      'lyrical',
      'orchestral',
      'flute',
      'strings',
    ],
    instrumentation: 'orchestra, flute, strings, horns',
    useFor: 'new beginnings, dawn, travel, recovery, wide landscapes, and quiet hope after difficulty',
    avoidFor: 'danger, grief, irony, darkness, or fast action',
    energy: 2,
    warmth: 4,
    defaultVolume: 0.55,
    cueReason: 'A bright, wondering moment.',
    sourceName: 'Wikimedia Commons',
    sourceUrl: 'https://commons.wikimedia.org/wiki/File:Musopen_-_Morning.ogg',
    license: 'Public domain (Musopen)',
    assetPath: 'audio/morning_mood.mp3',
  ),
  SoundtrackTrack(
    id: 'sugar-plum-fairy',
    loopSeconds: 36,
    moodGroup: 'whimsical',
    title: 'Dance of the Sugar Plum Fairy (The Nutcracker)',
    composer: 'Pyotr Ilyich Tchaikovsky',
    year: '1892',
    performer: 'Kevin MacLeod',
    mood: 'Whimsical · magical',
    description: 'Celesta sparkles over a tiptoeing bass: delicate, strange, playful, and a little magical.',
    traits: [
      'whimsical',
      'magical',
      'playful',
      'delicate',
      'mysterious',
      'celesta',
      'tiptoe',
      'winter',
    ],
    instrumentation: 'celesta, orchestra, low strings',
    useFor: 'comic timing, fairy-tale wonder, odd little discoveries, clever schemes, toys, and seasonal scenes',
    avoidFor: 'realistic danger, raw grief, intense romance, or serious confrontation',
    energy: 2,
    warmth: 3,
    defaultVolume: 0.52,
    cueReason: 'A mischievous, magical spark.',
    sourceName: 'Wikimedia Commons',
    sourceUrl: 'https://commons.wikimedia.org/wiki/File:Dance_of_the_Sugar_Plum_Fairy_(ISRC_USUAN1100625).mp3',
    license: 'CC BY 3.0 (Kevin MacLeod, incompetech.com)',
    assetPath: 'audio/sugar_plum_fairy.mp3',
  ),
  SoundtrackTrack(
    id: 'mountain-king',
    loopSeconds: 36,
    moodGroup: 'tense',
    title: 'In the Hall of the Mountain King (Peer Gynt Suite No. 1, Op. 46)',
    composer: 'Edvard Grieg',
    year: '1875',
    performer: 'Musopen Symphony Orchestra',
    mood: 'Tense · dangerous',
    description: 'A creeping pizzicato theme that accelerates into a full-orchestra chase: suspense, pursuit, and impending trouble.',
    traits: [
      'tense',
      'dangerous',
      'suspenseful',
      'pursuit',
      'accelerating',
      'orchestral',
      'pizzicato',
      'dramatic',
    ],
    instrumentation: 'orchestra, pizzicato strings, brass, percussion',
    useFor: 'chases, confrontations, creeping dread, a trap closing, escalating peril, and determined pursuit',
    avoidFor: 'calm reflection, romance, comedy, or gentle wonder',
    energy: 4,
    warmth: 1,
    defaultVolume: 0.42,
    cueReason: 'The tension is closing in.',
    sourceName: 'Wikimedia Commons',
    sourceUrl: 'https://commons.wikimedia.org/wiki/File:Grieg_-_Peer_Gynt_Suite_No._1,_Op._46_-_IV._In_the_Hall_of_the_Mountain_King_(Musopen_Symphony).flac',
    license: 'Public domain (Musopen)',
    assetPath: 'audio/mountain_king.mp3',
  ),
  SoundtrackTrack(
    id: 'canon-in-d',
    loopSeconds: 38,
    moodGroup: 'reflective',
    title: 'Canon in D',
    composer: 'Johann Pachelbel',
    year: 'c. 1680',
    performer: 'The United States Air Force Band, Strolling Strings',
    mood: 'Reflective · peaceful',
    description: 'Warm strings unfold over a repeating bass: steady, consoling, and clear-eyed, like a calm horizon.',
    traits: [
      'reflective',
      'peaceful',
      'warm',
      'consoling',
      'steady',
      'strings',
      'lyrical',
      'classical',
    ],
    instrumentation: 'string ensemble, continuo',
    useFor: 'quiet afterglow, safety, gentle resolution, reflection, companionship, and a calm pause between events',
    avoidFor: 'danger, tension, raw grief, or fast adventure',
    energy: 2,
    warmth: 5,
    defaultVolume: 0.55,
    cueReason: 'A calm, reflective pause.',
    sourceName: 'Wikimedia Commons',
    sourceUrl: 'https://commons.wikimedia.org/wiki/File:Canon_(2004)_-_Strolling_Strings_-_United_States_Air_Force_Band.mp3',
    license: 'Public domain (U.S. Air Force Band)',
    assetPath: 'audio/canon_in_d.mp3',
  ),
];

/// Finds a bundled track by its [id], or `null` when it is unknown.
SoundtrackTrack? soundtrackTrackById(String id) => soundtrackTrackByIdIn(
  soundtrackTracks,
  id,
);

/// Finds a track by [id] in [tracks], or `null` when it is absent.
SoundtrackTrack? soundtrackTrackByIdIn(
  Iterable<SoundtrackTrack> tracks,
  String id,
) {
  for (final track in tracks) {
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
/// Fresh installs point at the keyless Jev test model. An API key is optional
/// there and required for the OpenAI-compatible provider. The key is stored
/// locally and deliberately omitted from backup snapshots.
class SoundtrackSettings {
  const SoundtrackSettings({
    this.provider = SoundtrackDecisionProvider.jev,
    this.enabled = false,
    this.endpoint = soundtrackDefaultEndpoint,
    this.model = soundtrackDefaultModel,
    this.apiKey = '',
    this.volume = soundtrackDefaultVolume,
  });

  static String defaultEndpointFor(SoundtrackDecisionProvider provider) =>
      switch (provider) {
        SoundtrackDecisionProvider.jev => soundtrackJevEndpoint,
        SoundtrackDecisionProvider.openAiCompatible => soundtrackOpenAiEndpoint,
      };

  static String defaultModelFor(SoundtrackDecisionProvider provider) =>
      switch (provider) {
        SoundtrackDecisionProvider.jev => soundtrackJevModel,
        SoundtrackDecisionProvider.openAiCompatible => soundtrackOpenAiModel,
      };

  /// Decision backend. Jev is the default test path.
  final SoundtrackDecisionProvider provider;

  /// Off by default: the feature never plans or plays unless explicitly on.
  final bool enabled;

  /// Jev System One URL, or an OpenAI-compatible base/chat-completions URL.
  final String endpoint;

  /// Model name sent to the endpoint.
  final String model;

  /// Optional for Jev; required for OpenAI-compatible. Omitted from backups.
  final String apiKey;

  /// Overall music volume, 0.1–1.0.
  final double volume;

  bool get hasEndpoint => isValidSoundtrackEndpoint(endpoint);

  bool get hasJevConnection => hasEndpoint && model.trim().isNotEmpty;

  bool get hasOpenAiConnection =>
      hasEndpoint && model.trim().isNotEmpty && apiKey.trim().isNotEmpty;

  bool get hasConnection => switch (provider) {
    SoundtrackDecisionProvider.jev => hasJevConnection,
    SoundtrackDecisionProvider.openAiCompatible => hasOpenAiConnection,
  };

  /// Whether the reader turned the feature on and supplied valid connection
  /// details. Planning and playback only happen when this is true.
  bool get isActive => enabled && hasConnection;

  SoundtrackSettings copyWith({
    SoundtrackDecisionProvider? provider,
    bool? enabled,
    String? endpoint,
    String? model,
    String? apiKey,
    double? volume,
  }) => SoundtrackSettings(
    provider: provider ?? this.provider,
    enabled: enabled ?? this.enabled,
    endpoint: endpoint ?? this.endpoint,
    model: model ?? this.model,
    apiKey: apiKey ?? this.apiKey,
    volume: volume ?? this.volume,
  );

  /// Local persistence form; includes the API key.
  Map<String, Object?> toJson() => {
    'provider': provider.name,
    'enabled': enabled,
    'endpoint': endpoint,
    'model': model,
    'apiKey': apiKey,
    'volume': volume,
  };

  /// Backup snapshot form; the API key stays on this device.
  Map<String, Object?> toBackupJson() => {
    'provider': provider.name,
    'enabled': enabled,
    'endpoint': endpoint,
    'model': model,
    'volume': volume,
  };

  /// Reads local settings, tolerating missing or malformed fields.
  ///
  /// Settings saved before provider selection existed are treated as
  /// OpenAI-compatible, because that is what those fields meant then.
  factory SoundtrackSettings.fromJson(Map<String, dynamic> json) {
    final rawVolume = json['volume'];
    final volume = rawVolume is num && rawVolume.isFinite
        ? rawVolume.toDouble().clamp(0.1, 1.0)
        : soundtrackDefaultVolume;
    final rawProvider = json['provider'];
    final provider = switch (rawProvider) {
      'jev' => SoundtrackDecisionProvider.jev,
      'openAiCompatible' => SoundtrackDecisionProvider.openAiCompatible,
      _ => SoundtrackDecisionProvider.openAiCompatible,
    };
    String text(String key, String fallback) {
      final value = json[key];
      return value is String ? value.trim() : fallback;
    }

    return SoundtrackSettings(
      provider: provider,
      enabled: json['enabled'] == true,
      endpoint: text('endpoint', defaultEndpointFor(provider)),
      model: text('model', defaultModelFor(provider)),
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

/// Passages grouped per scene for the Jev decision planner.
const int soundtrackScenePassages = 3;

/// A short consecutive group of passages judged as one decision by Jev.
class SoundtrackScene {
  const SoundtrackScene({required this.id, required this.passages});

  /// 1-based scene number; also the suffix of its `scene_N` question id.
  final int id;

  final List<SoundtrackPassage> passages;

  int get startPassage => passages.first.number;
  int get endPassage => passages.last.number;
  int get startOffset => passages.first.startOffset;
  int get endOffset => passages.last.endOffset;
}

/// Groups [passages] into non-overlapping scenes of about [size] passages.
List<SoundtrackScene> buildSoundtrackScenes(
  List<SoundtrackPassage> passages, {
  int size = soundtrackScenePassages,
}) {
  if (passages.isEmpty || size <= 0) return const [];
  return [
    for (var start = 0; start < passages.length; start += size)
      SoundtrackScene(
        id: start ~/ size + 1,
        passages: List.unmodifiable(
          passages.sublist(start, (start + size).clamp(0, passages.length)),
        ),
      ),
  ];
}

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

/// A chapter plan plus the provider metadata and save time stored with it.
class StoredSoundtrackPlan {
  const StoredSoundtrackPlan({
    required this.plan,
    required this.provider,
    required this.model,
    required this.updatedAt,
  });

  final ChapterSoundtrackPlan plan;
  final String provider;
  final String model;
  final int updatedAt;

  Map<String, Object?> toJson() => {
    'spine': plan.spineIndex,
    'title': plan.chapterTitle,
    'fingerprint': plan.fingerprint,
    'chapterLength': plan.chapterLength,
    'provider': provider,
    'model': model,
    'updatedAt': updatedAt,
    'cues': [
      for (final cue in plan.cues)
        {
          'start': cue.startPassage,
          'end': cue.endPassage,
          'track': cue.trackId,
          'volume': cue.volume,
          'reason': cue.reason,
          'startOffset': cue.startOffset,
          'endOffset': cue.endOffset,
        },
    ],
  };

  /// Reads a stored plan defensively. Returns `null` for corrupt rows.
  ///
  /// Cues that refer to a track not accepted by [isKnownTrack] (bundled
  /// tracks by default) are dropped. When [rejectUnknownTracks] is true, a
  /// plan containing any unknown track is rejected entirely so it can be
  /// re-planned later; restore uses this to handle tracks missing on a new
  /// device safely.
  static StoredSoundtrackPlan? fromJson(
    Object? raw, {
    bool Function(String trackId)? isKnownTrack,
    bool rejectUnknownTracks = false,
  }) {
    if (raw is! Map) return null;
    final known = isKnownTrack ?? (id) => soundtrackTrackById(id) != null;
    try {
      final spine = (raw['spine'] as num).toInt();
      final title = raw['title'];
      final fingerprint = raw['fingerprint'];
      final chapterLength = (raw['chapterLength'] as num).toInt();
      if (spine < 0 ||
          title is! String ||
          fingerprint is! String ||
          chapterLength < 0) {
        return null;
      }
      final cues = <SoundtrackCue>[];
      var missingTrack = false;
      final rawCues = raw['cues'];
      if (rawCues is List) {
        for (final entry in rawCues) {
          if (entry is! Map) continue;
          final trackId = entry['track'];
          if (trackId is! String || !known(trackId)) {
            missingTrack = true;
            continue;
          }
          final start = entry['start'];
          final end = entry['end'];
          final startOffset = entry['startOffset'];
          final endOffset = entry['endOffset'];
          if (start is! num ||
              end is! num ||
              startOffset is! num ||
              endOffset is! num) {
            continue;
          }
          final from = startOffset.toInt();
          final to = endOffset.toInt();
          if (from < 0 ||
              to <= from ||
              (chapterLength > 0 && to > chapterLength)) {
            continue;
          }
          final volume = entry['volume'];
          final reason = entry['reason'];
          cues.add(
            SoundtrackCue(
              startPassage: start.toInt().clamp(1, 1 << 30),
              endPassage: end.toInt().clamp(1, 1 << 30),
              trackId: trackId,
              volume: volume is num && volume.isFinite
                  ? volume.toDouble().clamp(0.2, 0.8)
                  : 0.55,
              reason: reason is String ? reason : '',
              startOffset: from,
              endOffset: to,
            ),
          );
        }
      }
      if (missingTrack && rejectUnknownTracks) return null;
      return StoredSoundtrackPlan(
        plan: ChapterSoundtrackPlan(
          spineIndex: spine,
          chapterTitle: title,
          fingerprint: fingerprint,
          chapterLength: chapterLength,
          cues: List.unmodifiable(cues),
        ),
        provider: raw['provider'] is String ? raw['provider'] as String : 'jev',
        model: raw['model'] is String ? raw['model'] as String : '',
        updatedAt: (raw['updatedAt'] as num?)?.toInt() ?? 0,
      );
    } on Object {
      return null;
    }
  }
}

/// Registry row for one installed downloadable catalog track.
class DownloadedSoundtrackRecord {
  const DownloadedSoundtrackRecord({
    required this.trackId,
    required this.fileRelativePath,
    required this.sha256,
    required this.sizeBytes,
    required this.includeInPlans,
    required this.installedAt,
  });

  final String trackId;

  /// Path relative to the library root, e.g.
  /// `.ascbook/soundtracks/catalog/bach-toccata-fugue.mp3`.
  final String fileRelativePath;
  final String sha256;
  final int sizeBytes;
  final bool includeInPlans;
  final int installedAt;

  DownloadedSoundtrackRecord copyWith({bool? includeInPlans}) =>
      DownloadedSoundtrackRecord(
        trackId: trackId,
        fileRelativePath: fileRelativePath,
        sha256: sha256,
        sizeBytes: sizeBytes,
        includeInPlans: includeInPlans ?? this.includeInPlans,
        installedAt: installedAt,
      );

  Map<String, Object?> toJson() => {
    'trackId': trackId,
    'fileRelativePath': fileRelativePath,
    'sha256': sha256,
    'sizeBytes': sizeBytes,
    'includeInPlans': includeInPlans,
    'installedAt': installedAt,
  };

  static DownloadedSoundtrackRecord? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final trackId = raw['trackId'];
    final fileRelativePath = raw['fileRelativePath'];
    final sha256 = raw['sha256'];
    if (trackId is! String ||
        trackId.isEmpty ||
        fileRelativePath is! String ||
        fileRelativePath.isEmpty ||
        sha256 is! String) {
      return null;
    }
    final sizeBytes = (raw['sizeBytes'] as num?)?.toInt() ?? 0;
    return DownloadedSoundtrackRecord(
      trackId: trackId,
      fileRelativePath: fileRelativePath,
      sha256: sha256,
      sizeBytes: sizeBytes < 0 ? 0 : sizeBytes,
      includeInPlans: raw['includeInPlans'] != false,
      installedAt: (raw['installedAt'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Registry row with editable metadata for one imported custom track.
class CustomSoundtrackRecord {
  const CustomSoundtrackRecord({
    required this.id,
    required this.fileRelativePath,
    required this.sha256,
    required this.sizeBytes,
    required this.originalFileName,
    required this.title,
    required this.composer,
    required this.mood,
    required this.moodGroup,
    required this.traits,
    required this.description,
    required this.energy,
    required this.warmth,
    required this.useFor,
    required this.avoidFor,
    required this.defaultVolume,
    required this.includeInPlans,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String fileRelativePath;
  final String sha256;
  final int sizeBytes;
  final String originalFileName;
  final String title;
  final String composer;
  final String mood;
  final String moodGroup;
  final List<String> traits;
  final String description;
  final int energy;
  final int warmth;
  final String useFor;
  final String avoidFor;
  final double defaultVolume;
  final bool includeInPlans;
  final int createdAt;
  final int updatedAt;

  CustomSoundtrackRecord copyWith({
    String? title,
    String? composer,
    String? mood,
    String? moodGroup,
    List<String>? traits,
    String? description,
    int? energy,
    int? warmth,
    String? useFor,
    String? avoidFor,
    double? defaultVolume,
    bool? includeInPlans,
    int? updatedAt,
  }) => CustomSoundtrackRecord(
    id: id,
    fileRelativePath: fileRelativePath,
    sha256: sha256,
    sizeBytes: sizeBytes,
    originalFileName: originalFileName,
    title: title ?? this.title,
    composer: composer ?? this.composer,
    mood: mood ?? this.mood,
    moodGroup: moodGroup ?? this.moodGroup,
    traits: traits ?? this.traits,
    description: description ?? this.description,
    energy: energy ?? this.energy,
    warmth: warmth ?? this.warmth,
    useFor: useFor ?? this.useFor,
    avoidFor: avoidFor ?? this.avoidFor,
    defaultVolume: defaultVolume ?? this.defaultVolume,
    includeInPlans: includeInPlans ?? this.includeInPlans,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'fileRelativePath': fileRelativePath,
    'sha256': sha256,
    'sizeBytes': sizeBytes,
    'originalFileName': originalFileName,
    'title': title,
    'composer': composer,
    'mood': mood,
    'moodGroup': moodGroup,
    'traits': traits,
    'description': description,
    'energy': energy,
    'warmth': warmth,
    'useFor': useFor,
    'avoidFor': avoidFor,
    'defaultVolume': defaultVolume,
    'includeInPlans': includeInPlans,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
  };

  static CustomSoundtrackRecord? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final fileRelativePath = raw['fileRelativePath'];
    if (id is! String ||
        id.isEmpty ||
        fileRelativePath is! String ||
        fileRelativePath.isEmpty) {
      return null;
    }
    String text(String key) => raw[key] is String ? raw[key] as String : '';
    final rawTraits = raw['traits'];
    final traits = <String>[
      if (rawTraits is List)
        for (final trait in rawTraits)
          if (trait is String && trait.trim().isNotEmpty) trait.trim(),
    ];
    final energy = ((raw['energy'] as num?)?.toInt() ?? 3).clamp(1, 5).toInt();
    final warmth = ((raw['warmth'] as num?)?.toInt() ?? 3).clamp(1, 5).toInt();
    final rawVolume = raw['defaultVolume'];
    final volume = rawVolume is num && rawVolume.isFinite
        ? rawVolume.toDouble().clamp(0.1, 0.8)
        : 0.55;
    return CustomSoundtrackRecord(
      id: id,
      fileRelativePath: fileRelativePath,
      sha256: text('sha256'),
      sizeBytes: ((raw['sizeBytes'] as num?)?.toInt() ?? 0).clamp(0, 1 << 62).toInt(),
      originalFileName: text('originalFileName'),
      title: text('title'),
      composer: text('composer'),
      mood: text('mood'),
      moodGroup: text('moodGroup'),
      traits: List.unmodifiable(traits),
      description: text('description'),
      energy: energy,
      warmth: warmth,
      useFor: text('useFor'),
      avoidFor: text('avoidFor'),
      defaultVolume: volume,
      includeInPlans: raw['includeInPlans'] == true,
      createdAt: (raw['createdAt'] as num?)?.toInt() ?? 0,
      updatedAt: (raw['updatedAt'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Storage boundary for downloaded and user-imported soundtrack tracks.
abstract interface class SoundtrackTrackStore {
  List<DownloadedSoundtrackRecord> loadSoundtrackDownloads();

  void saveSoundtrackDownload(DownloadedSoundtrackRecord record);

  void deleteSoundtrackDownload(String trackId);

  List<CustomSoundtrackRecord> loadSoundtrackCustomTracks();

  void saveSoundtrackCustomTrack(CustomSoundtrackRecord record);

  void deleteSoundtrackCustomTrack(String id);

  /// Removes stored chapter plans that reference [trackId] so those chapters
  /// are planned again without the removed track.
  void deleteSoundtrackPlansUsingTrack(String trackId);
}

/// Simple in-memory store used when no repository is available and in tests.
class InMemorySoundtrackTrackStore implements SoundtrackTrackStore {
  final Map<String, DownloadedSoundtrackRecord> _downloads = {};
  final Map<String, CustomSoundtrackRecord> _custom = {};
  final List<String> invalidatedTrackIds = [];

  @override
  List<DownloadedSoundtrackRecord> loadSoundtrackDownloads() =>
      List.unmodifiable(_downloads.values);

  @override
  void saveSoundtrackDownload(DownloadedSoundtrackRecord record) {
    _downloads[record.trackId] = record;
  }

  @override
  void deleteSoundtrackDownload(String trackId) {
    _downloads.remove(trackId);
  }

  @override
  List<CustomSoundtrackRecord> loadSoundtrackCustomTracks() =>
      List.unmodifiable(_custom.values);

  @override
  void saveSoundtrackCustomTrack(CustomSoundtrackRecord record) {
    _custom[record.id] = record;
  }

  @override
  void deleteSoundtrackCustomTrack(String id) {
    _custom.remove(id);
  }

  @override
  void deleteSoundtrackPlansUsingTrack(String trackId) {
    invalidatedTrackIds.add(trackId);
  }
}

/// Storage boundary for persisted chapter plans.
abstract interface class SoundtrackPlanStore {
  /// Reads every stored plan for [bookId], keyed by spine index.
  Map<int, StoredSoundtrackPlan> loadSoundtrackPlans(String bookId);

  /// Inserts or replaces one chapter plan for [bookId].
  void saveSoundtrackPlan(String bookId, StoredSoundtrackPlan plan);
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
  List<SoundtrackTrack>? catalog,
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
    final track = _trackFor(
      raw['track'] ?? raw['trackId'] ?? raw['track_id'],
      catalog ?? soundtrackTracks,
    );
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

/// Minimum Jev choice confidence accepted for a scene, so uncertain or
/// near-tied scenes stay silent.
const double soundtrackMinJevConfidence = 0.4;

/// Converts Jev System One `choice` answers into sparse, validated cues.
///
/// Each `scene_N` answer picks one track id or `none`. Candidates below
/// [minConfidence] are ignored. The highest-confidence scenes win, but two
/// adjacent scenes are never both chosen, which leaves natural silence between
/// cues. The same per-cue and total coverage limits as the text planner apply.
List<SoundtrackCue> parseJevCues(
  Object? decoded, {
  required List<SoundtrackPassage> passages,
  required List<SoundtrackScene> scenes,
  required int chapterLength,
  List<SoundtrackTrack>? catalog,
  double minConfidence = soundtrackMinJevConfidence,
}) {
  final root = decoded is String ? _decodePlannerJson(decoded) : decoded;
  if (root is! Map) {
    throw const FormatException('Expected a JSON object with "answers".');
  }
  final answers = root['answers'];
  if (answers is! Map) {
    throw const FormatException('The response did not include "answers".');
  }
  if (passages.isEmpty || scenes.isEmpty || chapterLength <= 0) {
    return const [];
  }

  final candidates =
      <({SoundtrackScene scene, SoundtrackTrack track, double confidence})>[];
  for (final scene in scenes) {
    final raw = answers['scene_${scene.id}'];
    if (raw is! Map) continue;
    final choice = raw['choice'];
    if (choice is! String) continue;
    final track = soundtrackTrackByIdIn(
      catalog ?? soundtrackTracks,
      choice.trim(),
    );
    if (track == null) continue;
    final rawConfidence = raw['confidence'];
    final confidence = rawConfidence is num && rawConfidence.isFinite
        ? rawConfidence.toDouble()
        : 0.0;
    if (confidence < minConfidence) continue;
    final span = scene.endOffset - scene.startOffset;
    if (span <= 0 || span > chapterLength * soundtrackMaxCueFraction) continue;
    candidates.add((scene: scene, track: track, confidence: confidence));
  }
  candidates.sort((a, b) {
    final byConfidence = b.confidence.compareTo(a.confidence);
    return byConfidence != 0 ? byConfidence : a.scene.id.compareTo(b.scene.id);
  });

  final chosen = <({SoundtrackScene scene, SoundtrackTrack track})>[];
  var covered = 0;
  for (final candidate in candidates) {
    if (chosen.length >= soundtrackMaxCues) break;
    if (chosen.any((item) => (item.scene.id - candidate.scene.id).abs() <= 1)) {
      continue;
    }
    final span = candidate.scene.endOffset - candidate.scene.startOffset;
    if (covered + span > chapterLength * soundtrackMaxCoverageFraction) {
      continue;
    }
    chosen.add((scene: candidate.scene, track: candidate.track));
    covered += span;
  }
  chosen.sort((a, b) => a.scene.id.compareTo(b.scene.id));
  return [
    for (final item in chosen)
      SoundtrackCue(
        startPassage: item.scene.startPassage,
        endPassage: item.scene.endPassage,
        trackId: item.track.id,
        volume: item.track.defaultVolume,
        reason: item.track.cueReason,
        startOffset: item.scene.startOffset,
        endOffset: item.scene.endOffset,
      ),
  ];
}

SoundtrackTrack? _trackFor(Object? raw, Iterable<SoundtrackTrack> catalog) {
  if (raw is! String) return null;
  final value = raw.trim().toLowerCase();
  for (final track in catalog) {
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
