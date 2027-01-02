import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import 'soundtrack_catalog.dart';
import 'soundtrack_download.dart';
import 'soundtrack_models.dart';

/// Audio formats accepted when importing the reader's own music.
const List<String> soundtrackCustomAudioExtensions = [
  '.mp3',
  '.m4a',
  '.aac',
  '.wav',
  '.ogg',
  '.opus',
  '.flac',
];

/// One failed custom import.
class SoundtrackImportFailure {
  const SoundtrackImportFailure({required this.path, required this.error});

  final String path;
  final String error;
}

/// Summary of importing one or more custom audio files.
class SoundtrackImportResult {
  const SoundtrackImportResult({
    required this.imported,
    required this.duplicates,
    required this.failed,
  });

  final List<SoundtrackTrack> imported;

  /// Existing tracks skipped because their SHA-256 was already in the library.
  final List<SoundtrackTrack> duplicates;
  final List<SoundtrackImportFailure> failed;

  bool get hasChanges => imported.isNotEmpty;
}

/// Unified service over downloaded catalog and custom local tracks, plus any
/// legacy bundled tracks supplied by callers.
///
/// The planner only ever receives metadata from [plannableTracks]. Audio files
/// stay under `<library root>/.ascbook/soundtracks/` and are never uploaded,
/// bundled, or written into backups.
class SoundtrackLibrary extends ChangeNotifier {
  SoundtrackLibrary({
    required this.store,
    required Directory rootDirectory,
    SoundtrackCatalog catalog = const SoundtrackCatalog.empty(),
    List<SoundtrackTrack> bundledTracks = soundtrackTracks,
    SoundtrackDownloadManager? downloadManager,
    DateTime Function()? now,
  }) : _rootDirectory = rootDirectory,
       _catalog = catalog,
       _bundledTracks = List.unmodifiable(bundledTracks),
       _downloadManager =
           downloadManager ??
           SoundtrackDownloadManager(rootDirectory: rootDirectory),
       _now = now ?? DateTime.now,
       _catalogLoaded = catalog.tracks.isNotEmpty || catalog.releaseTag.isNotEmpty {
    _reload();
  }

  /// Loads the catalog manifest packaged with the app and creates a library
  /// service.
  static Future<SoundtrackLibrary> load({
    required SoundtrackTrackStore store,
    required Directory rootDirectory,
    List<SoundtrackTrack> bundledTracks = soundtrackTracks,
    SoundtrackCatalog? catalog,
    SoundtrackDownloadManager? downloadManager,
  }) async {
    var resolved = catalog;
    if (resolved == null) {
      try {
        resolved = await SoundtrackCatalog.loadBundled();
      } on Object {
        resolved = null;
      }
    }
    final library = SoundtrackLibrary(
      store: store,
      rootDirectory: rootDirectory,
      catalog: resolved ?? const SoundtrackCatalog.empty(),
      bundledTracks: bundledTracks,
      downloadManager: downloadManager,
    );
    if (resolved != null) {
      library._catalogLoaded = true;
    }
    library._reload();
    await library.cleanPartialDownloads();
    return library;
  }

  /// Bundled-only fallback used when no repository is available.
  factory SoundtrackLibrary.bundledOnly({
    List<SoundtrackTrack> bundledTracks = soundtrackTracks,
  }) => SoundtrackLibrary(
    store: InMemorySoundtrackTrackStore(),
    rootDirectory: Directory.systemTemp,
    catalog: const SoundtrackCatalog.empty(),
    bundledTracks: bundledTracks,
  );

  final SoundtrackTrackStore store;
  final Directory _rootDirectory;
  final List<SoundtrackTrack> _bundledTracks;
  final SoundtrackDownloadManager _downloadManager;
  final DateTime Function() _now;
  static const _uuid = Uuid();

  SoundtrackCatalog _catalog;
  bool _catalogLoaded;
  Map<String, SoundtrackTrack> _catalogById = {};
  Map<String, DownloadedSoundtrackRecord> _downloadRecords = {};
  Map<String, CustomSoundtrackRecord> _customRecords = {};
  List<SoundtrackTrack> _installedCatalogTracks = [];
  List<SoundtrackTrack> _customTracks = [];

  final Map<String, Future<void>> _inFlightDownloads = {};
  final Map<String, double> _downloadProgress = {};
  final Map<String, String> _downloadErrors = {};
  bool _disposed = false;

  Directory get rootDirectory => _rootDirectory;

  SoundtrackCatalog get catalog => _catalog;

  bool get catalogLoaded => _catalogLoaded;

  List<SoundtrackTrack> get bundledTracks => _bundledTracks;

  List<SoundtrackTrack> get catalogTracks => _catalog.tracks;

  List<SoundtrackTrack> get installedCatalogTracks =>
      List.unmodifiable(_installedCatalogTracks);

  List<SoundtrackTrack> get customTracks => List.unmodifiable(_customTracks);

  /// Every installed or imported track available for playback and display.
  List<SoundtrackTrack> get allTracks => List.unmodifiable([
    ..._bundledTracks,
    ..._installedCatalogTracks,
    ..._customTracks,
  ]);

  /// Tracks the planner may include: legacy bundled tracks (if any), installed
  /// and enabled catalog tracks, and custom tracks enabled with useful metadata.
  List<SoundtrackTrack> get plannableTracks => List.unmodifiable([
    for (final track in _bundledTracks)
      if (track.canBePlanned && isTrackFileAvailable(track)) track,
    for (final track in _installedCatalogTracks)
      if (track.canBePlanned && isTrackFileAvailable(track)) track,
    for (final track in _customTracks)
      if (track.canBePlanned && isTrackFileAvailable(track)) track,
  ]);

  int get installedCatalogCount =>
      _catalog.tracks.where((track) => isCatalogInstalled(track.id)).length;

  int get customTrackCount => _customTracks.length;

  /// Total bytes of installed downloaded and custom audio files.
  int get storedBytes {
    var total = 0;
    for (final record in _downloadRecords.values) {
      if (!isCatalogInstalled(record.trackId)) continue;
      total += record.sizeBytes;
    }
    for (final record in _customRecords.values) {
      final file = File(p.join(_rootDirectory.path, record.fileRelativePath));
      try {
        if (file.existsSync()) total += file.lengthSync();
      } on Object {
        total += record.sizeBytes;
      }
    }
    return total;
  }

  /// Finds a playable/displayable track by id.
  SoundtrackTrack? trackById(String id) {
    for (final track in _bundledTracks) {
      if (track.id == id) return track;
    }
    for (final track in _installedCatalogTracks) {
      if (track.id == id) return track;
    }
    for (final track in _customTracks) {
      if (track.id == id) return track;
    }
    return null;
  }

  /// Finds a catalog manifest entry by id, installed or not.
  SoundtrackTrack? catalogTrackById(String id) => _catalogById[id];

  /// Finds an imported custom track by id.
  SoundtrackTrack? customTrackById(String id) {
    for (final track in _customTracks) {
      if (track.id == id) return track;
    }
    return null;
  }

  /// Whether the track's audio file/asset is present on this device.
  bool isTrackFileAvailable(SoundtrackTrack track) {
    if (track.isBundled) return track.assetPath.isNotEmpty;
    final path = track.localPath;
    if (path == null || path.isEmpty) return false;
    try {
      return File(path).existsSync();
    } on Object {
      return false;
    }
  }

  bool isCatalogInstalled(String trackId) {
    final record = _downloadRecords[trackId];
    if (record == null) return false;
    final path = p.join(_rootDirectory.path, record.fileRelativePath);
    try {
      return File(path).existsSync();
    } on Object {
      return false;
    }
  }

  DownloadedSoundtrackRecord? downloadRecordFor(String trackId) =>
      _downloadRecords[trackId];

  bool isDownloading(String trackId) => _inFlightDownloads.containsKey(trackId);

  double? downloadProgressFor(String trackId) => _downloadProgress[trackId];

  String? downloadErrorFor(String trackId) => _downloadErrors[trackId];

  /// Loads or replaces the catalog manifest (bundled by default).
  Future<void> loadCatalog({SoundtrackCatalog? catalog}) async {
    SoundtrackCatalog next;
    if (catalog != null) {
      next = catalog;
    } else {
      try {
        next = await SoundtrackCatalog.loadBundled();
      } on Object {
        return;
      }
    }
    if (_disposed) return;
    _catalog = next;
    _catalogLoaded = true;
    _reload();
    notifyListeners();
  }

  /// Removes stale `.part` files left by an interrupted download.
  Future<void> cleanPartialDownloads() async {
    await _downloadManager.cleanPartialDownloads();
  }

  void _reload() {
    _catalogById = {
      for (final track in _catalog.tracks) track.id: track,
    };
    final downloads = <String, DownloadedSoundtrackRecord>{};
    for (final record in store.loadSoundtrackDownloads()) {
      final catalogTrack = _catalogById[record.trackId];
      final path = p.join(_rootDirectory.path, record.fileRelativePath);
      var exists = false;
      try {
        exists = File(path).existsSync();
      } on Object {
        exists = false;
      }
      if (_catalogLoaded && (catalogTrack == null || !exists)) {
        store.deleteSoundtrackPlansUsingTrack(record.trackId);
        store.deleteSoundtrackDownload(record.trackId);
        if (catalogTrack == null && exists) {
          try {
            File(path).deleteSync();
          } on Object {
            // A leftover orphan file does not block loading.
          }
        }
        continue;
      }
      downloads[record.trackId] = record;
    }
    _downloadRecords = downloads;
    final custom = <String, CustomSoundtrackRecord>{};
    for (final record in store.loadSoundtrackCustomTracks()) {
      custom[record.id] = record;
      final path = p.join(_rootDirectory.path, record.fileRelativePath);
      var exists = false;
      try {
        exists = File(path).existsSync();
      } on Object {
        exists = false;
      }
      if (!exists) {
        store.deleteSoundtrackPlansUsingTrack(record.id);
      }
    }
    _customRecords = custom;
    _rebuildTrackLists();
  }

  void _rebuildTrackLists() {
    final installed = <SoundtrackTrack>[];
    for (final catalogTrack in _catalog.tracks) {
      final record = _downloadRecords[catalogTrack.id];
      if (record == null) continue;
      installed.add(
        catalogTrack.copyWith(
          localPath: p.join(_rootDirectory.path, record.fileRelativePath),
          includeInPlans: record.includeInPlans,
          sizeBytes: record.sizeBytes,
          sha256: record.sha256,
        ),
      );
    }
    _installedCatalogTracks = installed;
    _customTracks = [
      for (final record in _customRecords.values) _customTrackFromRecord(record),
    ];
  }

  SoundtrackTrack _customTrackFromRecord(CustomSoundtrackRecord record) {
    final title = record.title.trim().isNotEmpty
        ? record.title.trim()
        : record.originalFileName.trim().isNotEmpty
        ? p.basenameWithoutExtension(record.originalFileName)
        : 'Untitled track';
    final mood = record.mood.trim().isNotEmpty
        ? record.mood.trim()
        : record.moodGroup.trim().isNotEmpty
        ? soundtrackMoodLabel(record.moodGroup)
        : '';
    final composer = record.composer.trim();
    return SoundtrackTrack(
      id: record.id,
      title: title,
      composer: composer,
      year: '',
      performer: composer.isNotEmpty ? composer : 'Custom recording',
      mood: mood,
      moodGroup: record.moodGroup,
      description: record.description,
      traits: record.traits,
      instrumentation: '',
      useFor: record.useFor,
      avoidFor: record.avoidFor,
      energy: record.energy,
      warmth: record.warmth,
      defaultVolume: record.defaultVolume,
      cueReason: 'A custom track matched this moment.',
      sourceName: 'My music',
      sourceUrl: '',
      license: 'Personal use (local file)',
      attribution:
          'Imported from your device. Stored locally; never uploaded or included in backups.',
      source: SoundtrackTrackSource.custom,
      localPath: p.join(_rootDirectory.path, record.fileRelativePath),
      includeInPlans: record.includeInPlans,
      originalFileName: record.originalFileName,
      sizeBytes: record.sizeBytes,
      sha256: record.sha256,
    );
  }

  /// Downloads and installs one catalog track. Concurrent calls for the same
  /// track share one download, and a valid installed copy is reused.
  Future<void> downloadCatalogTrack(
    String trackId, {
    void Function(double progress)? onProgress,
  }) {
    final inFlight = _inFlightDownloads[trackId];
    if (inFlight != null) return inFlight;
    final track = _catalogById[trackId];
    if (track == null) {
      return Future.error(
        const SoundtrackDownloadException(
          'This track is not in the soundtrack catalog.',
        ),
      );
    }
    if (isCatalogInstalled(trackId)) {
      onProgress?.call(1);
      return Future.value();
    }
    final future = _runCatalogDownload(track, onProgress);
    _inFlightDownloads[trackId] = future;
    _downloadProgress[trackId] = 0;
    _downloadErrors.remove(trackId);
    notifyListeners();
    return future;
  }

  Future<void> _runCatalogDownload(
    SoundtrackTrack track,
    void Function(double progress)? onProgress,
  ) async {
    try {
      final relative =
          '${SoundtrackDownloadManager.catalogRelativeDir}/${track.fileName}';
      final result = await _downloadManager.downloadTrack(
        track,
        fileRelativePath: relative,
        onProgress: (progress) {
          if (_disposed) return;
          _downloadProgress[track.id] = progress;
          onProgress?.call(progress);
          notifyListeners();
        },
      );
      final record = DownloadedSoundtrackRecord(
        trackId: track.id,
        fileRelativePath: result.fileRelativePath,
        sha256: result.sha256,
        sizeBytes: result.sizeBytes,
        includeInPlans: true,
        installedAt: _now().toUtc().millisecondsSinceEpoch,
      );
      try {
        store.saveSoundtrackDownload(record);
      } on Object {
        final installed = File(
          p.join(_rootDirectory.path, result.fileRelativePath),
        );
        try {
          if (installed.existsSync()) installed.deleteSync();
        } on Object {
          // Best-effort rollback of the audio file.
        }
        rethrow;
      }
      if (_disposed) return;
      _downloadRecords[track.id] = record;
      _rebuildTrackLists();
      _downloadErrors.remove(track.id);
    } on Object catch (error) {
      final message = error is SoundtrackDownloadException
          ? error.message
          : 'Could not download ${track.title}.';
      _downloadErrors[track.id] = message;
      if (error is SoundtrackDownloadException) rethrow;
      throw SoundtrackDownloadException(message);
    } finally {
      _inFlightDownloads.remove(track.id);
      _downloadProgress.remove(track.id);
      if (!_disposed) notifyListeners();
    }
  }

  /// Downloads several catalog tracks sequentially, skipping installed ones.
  /// Returns human-readable failures; one failed track does not stop the rest.
  Future<List<String>> downloadCatalogTracks(
    Iterable<String> trackIds, {
    void Function(int completed, int total)? onBatchProgress,
  }) async {
    final ids = <String>[];
    final seen = <String>{};
    for (final id in trackIds) {
      if (!seen.add(id)) continue;
      if (isCatalogInstalled(id)) continue;
      ids.add(id);
    }
    final failures = <String>[];
    for (var i = 0; i < ids.length; i++) {
      if (_disposed) break;
      final track = _catalogById[ids[i]];
      try {
        await downloadCatalogTrack(ids[i]);
      } on Object catch (error) {
        final message = error is SoundtrackDownloadException
            ? error.message
            : '$error';
        failures.add('${track?.title ?? ids[i]}: $message');
      }
      onBatchProgress?.call(i + 1, ids.length);
    }
    return failures;
  }

  Future<List<String>> downloadMoodPack(
    String moodGroup, {
    void Function(int completed, int total)? onBatchProgress,
  }) => downloadCatalogTracks(
    [
      for (final track in _catalog.tracks)
        if (track.moodGroup == moodGroup) track.id,
    ],
    onBatchProgress: onBatchProgress,
  );

  Future<List<String>> downloadAllCatalogTracks({
    void Function(int completed, int total)? onBatchProgress,
  }) => downloadCatalogTracks(
    [for (final track in _catalog.tracks) track.id],
    onBatchProgress: onBatchProgress,
  );

  void setCatalogTrackEnabled(String trackId, bool includeInPlans) {
    final record = _downloadRecords[trackId];
    if (record == null || record.includeInPlans == includeInPlans) return;
    final updated = record.copyWith(includeInPlans: includeInPlans);
    store.saveSoundtrackDownload(updated);
    _downloadRecords[trackId] = updated;
    _rebuildTrackLists();
    notifyListeners();
  }

  /// Deletes an installed catalog track, its registry row, and any stored
  /// plans that reference it.
  Future<void> removeCatalogTrack(String trackId) async {
    final record = _downloadRecords[trackId];
    store.deleteSoundtrackPlansUsingTrack(trackId);
    store.deleteSoundtrackDownload(trackId);
    _downloadRecords.remove(trackId);
    _downloadErrors.remove(trackId);
    if (record != null) {
      await _deleteRelative(record.fileRelativePath);
    }
    if (_disposed) return;
    _rebuildTrackLists();
    notifyListeners();
  }

  /// Copies chosen audio files into app-managed storage, deduping by SHA-256.
  ///
  /// Imported tracks start with their file name as title, no mood/traits, and
  /// `includeInPlans` off so the reader can fill in metadata before AI plans
  /// use them.
  Future<SoundtrackImportResult> importCustomFiles(
    List<String> sourcePaths, {
    void Function(int current, int total)? onProgress,
  }) async {
    final imported = <SoundtrackTrack>[];
    final duplicates = <SoundtrackTrack>[];
    final failed = <SoundtrackImportFailure>[];
    final tempDir = Directory(
      p.join(_rootDirectory.path, SoundtrackDownloadManager.tempRelativeDir),
    );
    final customDir = Directory(
      p.join(_rootDirectory.path, SoundtrackDownloadManager.customRelativeDir),
    );
    await tempDir.create(recursive: true);
    await customDir.create(recursive: true);
    for (var i = 0; i < sourcePaths.length; i++) {
      if (_disposed) break;
      final sourcePath = sourcePaths[i];
      final extension = p.extension(sourcePath).toLowerCase();
      if (!soundtrackCustomAudioExtensions.contains(extension)) {
        failed.add(
          SoundtrackImportFailure(
            path: sourcePath,
            error: 'Unsupported audio format ($extension).',
          ),
        );
        onProgress?.call(i + 1, sourcePaths.length);
        continue;
      }
      final source = File(sourcePath);
      if (!await source.exists()) {
        failed.add(
          SoundtrackImportFailure(
            path: sourcePath,
            error: 'The file could not be found.',
          ),
        );
        onProgress?.call(i + 1, sourcePaths.length);
        continue;
      }
      final uuid = _uuid.v4();
      final temp = File(p.join(tempDir.path, '$uuid.part'));
      try {
        await source.copy(temp.path);
        final size = await temp.length();
        if (size <= 0) {
          await _deleteQuietly(temp);
          failed.add(
            SoundtrackImportFailure(
              path: sourcePath,
              error: 'The file is empty.',
            ),
          );
          onProgress?.call(i + 1, sourcePaths.length);
          continue;
        }
        final hash = await _sha256OfFile(temp);
        final existing = _existingTrackBySha(hash);
        if (existing != null) {
          await _deleteQuietly(temp);
          duplicates.add(existing);
          onProgress?.call(i + 1, sourcePaths.length);
          continue;
        }
        final relative =
            '${SoundtrackDownloadManager.customRelativeDir}/$uuid$extension';
        final destination = File(p.join(_rootDirectory.path, relative));
        await _atomicMove(temp, destination);
        final now = _now().toUtc().millisecondsSinceEpoch;
        final baseName = p.basenameWithoutExtension(sourcePath).trim();
        final record = CustomSoundtrackRecord(
          id: 'custom-$uuid',
          fileRelativePath: relative,
          sha256: hash,
          sizeBytes: size,
          originalFileName: p.basename(sourcePath),
          title: baseName.isEmpty ? 'Untitled track' : baseName,
          composer: '',
          mood: '',
          moodGroup: '',
          traits: const [],
          description: '',
          energy: 3,
          warmth: 3,
          useFor: '',
          avoidFor: '',
          defaultVolume: 0.55,
          includeInPlans: false,
          createdAt: now,
          updatedAt: now,
        );
        try {
          store.saveSoundtrackCustomTrack(record);
        } on Object {
          await _deleteQuietly(destination);
          rethrow;
        }
        _customRecords[record.id] = record;
        final track = _customTrackFromRecord(record);
        imported.add(track);
      } on Object catch (error) {
        await _deleteQuietly(temp);
        failed.add(
          SoundtrackImportFailure(
            path: sourcePath,
            error: 'Could not import this file: $error',
          ),
        );
      }
      onProgress?.call(i + 1, sourcePaths.length);
    }
    if (!_disposed && imported.isNotEmpty) {
      _rebuildTrackLists();
      notifyListeners();
    }
    return SoundtrackImportResult(
      imported: List.unmodifiable(imported),
      duplicates: List.unmodifiable(duplicates),
      failed: List.unmodifiable(failed),
    );
  }

  SoundtrackTrack? _existingTrackBySha(String sha256) {
    for (final record in _customRecords.values) {
      if (record.sha256 == sha256) return _customTrackFromRecord(record);
    }
    for (final record in _downloadRecords.values) {
      if (record.sha256 == sha256 && isCatalogInstalled(record.trackId)) {
        return trackById(record.trackId);
      }
    }
    return null;
  }

  /// Editable metadata issues for a custom track.
  List<String> metadataIssuesFor(SoundtrackTrack track) =>
      customSoundtrackMetadataIssues(
        title: track.title,
        moodGroup: track.moodGroup,
        traits: track.traits,
        energy: track.energy,
        warmth: track.warmth,
        defaultVolume: track.defaultVolume,
      );

  /// Updates a custom track's metadata. Invalid metadata automatically turns
  /// `includeInPlans` off so the track cannot reach a planner.
  Future<SoundtrackTrack?> updateCustomTrack({
    required String id,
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
  }) async {
    final record = _customRecords[id];
    if (record == null) return null;
    final nextTitle = (title ?? record.title).trim();
    final nextComposer = (composer ?? record.composer).trim();
    final nextGroupRaw = (moodGroup ?? record.moodGroup).trim();
    final nextGroup = soundtrackMoodGroups.any(
      (group) => group.id == nextGroupRaw,
    )
        ? nextGroupRaw
        : '';
    var nextMood = (mood ?? record.mood).trim();
    if (nextMood.isEmpty && nextGroup.isNotEmpty) {
      nextMood = soundtrackMoodLabel(nextGroup);
    }
    final rawTraits = traits ?? record.traits;
    final nextTraits = <String>[];
    final seenTraits = <String>{};
    for (final raw in rawTraits) {
      final value = raw.trim();
      if (value.isEmpty) continue;
      if (!seenTraits.add(value.toLowerCase())) continue;
      nextTraits.add(value);
    }
    final nextDescription = (description ?? record.description).trim();
    final nextUseFor = (useFor ?? record.useFor).trim();
    final nextAvoidFor = (avoidFor ?? record.avoidFor).trim();
    final nextEnergy = (energy ?? record.energy).clamp(1, 5).toInt();
    final nextWarmth = (warmth ?? record.warmth).clamp(1, 5).toInt();
    final rawVolume = defaultVolume ?? record.defaultVolume;
    final nextVolume = rawVolume.isFinite
        ? rawVolume.clamp(0.1, 0.8).toDouble()
        : 0.55;
    var nextInclude = includeInPlans ?? record.includeInPlans;
    final issues = customSoundtrackMetadataIssues(
      title: nextTitle,
      moodGroup: nextGroup,
      traits: nextTraits,
      energy: nextEnergy,
      warmth: nextWarmth,
      defaultVolume: nextVolume,
    );
    if (issues.isNotEmpty) nextInclude = false;
    final updated = record.copyWith(
      title: nextTitle,
      composer: nextComposer,
      mood: nextMood,
      moodGroup: nextGroup,
      traits: List.unmodifiable(nextTraits),
      description: nextDescription,
      energy: nextEnergy,
      warmth: nextWarmth,
      useFor: nextUseFor,
      avoidFor: nextAvoidFor,
      defaultVolume: nextVolume,
      includeInPlans: nextInclude,
      updatedAt: _now().toUtc().millisecondsSinceEpoch,
    );
    store.saveSoundtrackCustomTrack(updated);
    _customRecords[id] = updated;
    _rebuildTrackLists();
    notifyListeners();
    return _customTrackFromRecord(updated);
  }

  /// Deletes a custom track's file, registry row, and plans referencing it.
  Future<void> removeCustomTrack(String id) async {
    final record = _customRecords[id];
    store.deleteSoundtrackPlansUsingTrack(id);
    store.deleteSoundtrackCustomTrack(id);
    _customRecords.remove(id);
    if (record != null) {
      await _deleteRelative(record.fileRelativePath);
    }
    if (_disposed) return;
    _rebuildTrackLists();
    notifyListeners();
  }

  Future<void> _deleteRelative(String relativePath) async {
    final normalized = relativePath.replaceAll('\\', '/');
    if (normalized.contains('..') ||
        !normalized.startsWith('${SoundtrackDownloadManager.soundtracksRelativeDir}/')) {
      return;
    }
    await _deleteQuietly(File(p.join(_rootDirectory.path, normalized)));
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on Object {
      // A leftover file does not block removal from the registry.
    }
  }

  Future<void> _atomicMove(File tempFile, File destination) async {
    try {
      await tempFile.rename(destination.path);
    } on FileSystemException {
      if (await destination.exists()) await destination.delete();
      await tempFile.rename(destination.path);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

Future<String> _sha256OfFile(File file) async =>
    (await sha256.bind(file.openRead()).first).toString();
