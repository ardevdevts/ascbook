import 'dart:io';
import 'dart:typed_data';

import 'package:ascbook/core/db/app_database.dart';
import 'package:ascbook/features/library/book_record.dart';
import 'package:ascbook/features/library/library_repository.dart';
import 'package:ascbook/features/soundtrack/soundtrack_catalog.dart';
import 'package:ascbook/features/soundtrack/soundtrack_library.dart';
import 'package:ascbook/features/soundtrack/soundtrack_models.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

const _sha =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

SoundtrackTrack _catalogTrack(
  String id, {
  String moodGroup = 'eerie',
  int sizeBytes = 1024,
  String sha256 = _sha,
  String fileName = '',
}) => SoundtrackTrack(
  id: id,
  title: 'Catalog $id',
  composer: 'Test Composer',
  year: '1900',
  performer: 'Test Performer',
  mood: soundtrackMoodLabel(moodGroup),
  moodGroup: moodGroup,
  description: 'A catalog test track.',
  traits: const ['eerie', 'slow'],
  instrumentation: 'piano',
  useFor: 'testing',
  avoidFor: 'nothing',
  energy: 3,
  warmth: 2,
  defaultVolume: 0.5,
  cueReason: 'Test cue.',
  sourceName: 'Wikimedia Commons',
  sourceUrl: 'https://commons.wikimedia.org/wiki/File:Test.ogg',
  license: 'CC0 1.0',
  licenseUrl: 'https://creativecommons.org/publicdomain/zero/1.0/',
  attribution: 'Test attribution.',
  source: SoundtrackTrackSource.catalog,
  downloadUrl: 'https://example.com/$id.mp3',
  fileName: fileName.isEmpty ? '$id.mp3' : fileName,
  sha256: sha256,
  sizeBytes: sizeBytes,
  loopSeconds: 95,
);

SoundtrackCatalog _catalog(List<SoundtrackTrack> tracks) => SoundtrackCatalog(
  version: 1,
  releaseTag: 'test-v1',
  tracks: tracks,
);

BookRecord _book() => BookRecord(
  id: 'book-1',
  title: 'A Test Book',
  authors: const ['Jane Doe'],
  format: BookFormat.epub,
  fileRelativePath: 'library/book-1.epub',
  originalFileName: 'book.epub',
  fileSizeBytes: 100,
  sha256: 'book-sha',
  addedAt: DateTime(2027, 1, 1),
);

StoredSoundtrackPlan _plan(String trackId, {int spine = 0}) =>
    StoredSoundtrackPlan(
      plan: ChapterSoundtrackPlan(
        spineIndex: spine,
        chapterTitle: 'Chapter',
        fingerprint: 'fp-$spine',
        chapterLength: 1000,
        cues: [
          SoundtrackCue(
            startPassage: 1,
            endPassage: 1,
            trackId: trackId,
            volume: 0.5,
            reason: 'Test.',
            startOffset: 0,
            endOffset: 100,
          ),
        ],
      ),
      provider: 'jev',
      model: 'test-model',
      updatedAt: 100,
    );

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('ascbook_library_test');
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('ships no bundled tracks by default', () {
    final library = SoundtrackLibrary.bundledOnly();
    addTearDown(library.dispose);
    expect(library.bundledTracks, isEmpty);
    expect(library.allTracks, isEmpty);
    expect(library.plannableTracks, isEmpty);
    expect(library.trackById('danse-macabre'), isNull);
  });

  test(
    'imports custom audio into app storage, dedupes by SHA-256, and survives source deletion',
    () async {
      final store = InMemorySoundtrackTrackStore();
      final library = SoundtrackLibrary(
        store: store,
        rootDirectory: root,
        catalog: const SoundtrackCatalog.empty(),
      );
      addTearDown(library.dispose);

      final sourceDir = await Directory.systemTemp.createTemp(
        'ascbook_import_sources',
      );
      addTearDown(() => sourceDir.delete(recursive: true));
      final song = File(p.join(sourceDir.path, 'My Song.mp3'));
      final copy = File(p.join(sourceDir.path, 'copy.mp3'));
      final other = File(p.join(sourceDir.path, 'Waltz.wav'));
      final unsupported = File(p.join(sourceDir.path, 'notes.txt'));
      final bytesA = Uint8List.fromList([1, 2, 3, 4, 5]);
      final bytesB = Uint8List.fromList([9, 8, 7, 6]);
      await song.writeAsBytes(bytesA);
      await copy.writeAsBytes(bytesA);
      await other.writeAsBytes(bytesB);
      await unsupported.writeAsString('not audio');

      final progress = <int>[];
      final result = await library.importCustomFiles(
        [
          song.path,
          copy.path,
          other.path,
          unsupported.path,
          p.join(sourceDir.path, 'missing.mp3'),
        ],
        onProgress: (current, total) => progress.add(current),
      );
      expect(result.imported, hasLength(2));
      expect(result.duplicates, hasLength(1));
      expect(result.failed, hasLength(2));
      expect(progress, [1, 2, 3, 4, 5]);

      final first = result.imported.first;
      final second = result.imported.last;
      expect(first.title, 'My Song');
      expect(first.composer, isEmpty);
      expect(first.moodGroup, isEmpty);
      expect(first.traits, isEmpty);
      expect(first.includeInPlans, isFalse);
      expect(first.hasUsefulMetadata, isFalse);
      expect(first.source, SoundtrackTrackSource.custom);
      expect(first.localPath, isNotNull);
      expect(
        p.relative(first.localPath!, from: root.path),
        startsWith('.ascbook/soundtracks/custom/'),
      );
      expect(first.localPath, endsWith('.mp3'));
      expect(second.localPath, endsWith('.wav'));
      expect(await File(first.localPath!).readAsBytes(), bytesA);
      expect(await File(second.localPath!).readAsBytes(), bytesB);
      expect(library.customTracks, hasLength(2));
      expect(store.loadSoundtrackCustomTracks(), hasLength(2));
      expect(
        store.loadSoundtrackCustomTracks().first.sha256,
        sha256.convert(bytesA).toString(),
      );

      // Original files can move or be deleted after import.
      await song.delete();
      await other.delete();
      expect(await File(first.localPath!).exists(), isTrue);
      expect(await File(second.localPath!).exists(), isTrue);

      // Re-importing the same bytes is a duplicate, not a second copy.
      final duplicate = await library.importCustomFiles([copy.path]);
      expect(duplicate.imported, isEmpty);
      expect(duplicate.duplicates.single.id, first.id);
      expect(library.customTracks, hasLength(2));
    },
  );

  test(
    'custom metadata validation gates AI planning and invalid edits disable inclusion',
    () async {
      final store = InMemorySoundtrackTrackStore();
      final library = SoundtrackLibrary(
        store: store,
        rootDirectory: root,
        catalog: const SoundtrackCatalog.empty(),
      );
      addTearDown(library.dispose);
      final source = File(p.join(root.path, 'source.mp3'));
      await source.writeAsBytes([4, 4, 4, 4]);
      final imported = await library.importCustomFiles([source.path]);
      final track = imported.imported.single;

      expect(library.plannableTracks.map((t) => t.id), isNot(contains(track.id)));
      expect(library.metadataIssuesFor(track), isNotEmpty);

      final valid = await library.updateCustomTrack(
        id: track.id,
        title: '  Night Walk  ',
        composer: '  Me  ',
        moodGroup: 'eerie',
        traits: [' eerie ', 'slow', 'eerie', ''],
        description: '  Quiet and strange.  ',
        energy: 9,
        warmth: -2,
        useFor: '  night scenes ',
        avoidFor: ' comedy ',
        defaultVolume: 2,
        includeInPlans: true,
      );
      expect(valid, isNotNull);
      expect(valid!.title, 'Night Walk');
      expect(valid.composer, 'Me');
      expect(valid.moodGroup, 'eerie');
      expect(valid.mood, 'Eerie · ominous');
      expect(valid.traits, ['eerie', 'slow']);
      expect(valid.description, 'Quiet and strange.');
      expect(valid.energy, 5);
      expect(valid.warmth, 1);
      expect(valid.defaultVolume, closeTo(0.8, 1e-9));
      expect(valid.includeInPlans, isTrue);
      expect(valid.hasUsefulMetadata, isTrue);
      expect(
        library.plannableTracks.map((t) => t.id),
        contains(track.id),
      );
      final prompt = valid.promptBlock;
      expect(prompt, contains('Night Walk'));
      expect(prompt, contains('metadata only'));
      expect(prompt, isNot(contains(root.path)));

      // Clearing traits makes the metadata incomplete and forces inclusion off.
      final invalid = await library.updateCustomTrack(
        id: track.id,
        traits: const [],
        includeInPlans: true,
      );
      expect(invalid!.hasUsefulMetadata, isFalse);
      expect(invalid.includeInPlans, isFalse);
      expect(
        library.plannableTracks.map((t) => t.id),
        isNot(contains(track.id)),
      );
      expect(library.metadataIssuesFor(invalid), contains('Add at least one trait.'));

      final noMood = await library.updateCustomTrack(
        id: track.id,
        moodGroup: 'not-a-mood',
      );
      expect(noMood!.moodGroup, isEmpty);
      expect(noMood.includeInPlans, isFalse);
    },
  );

  test(
    'installed catalog tracks are plannable only while installed and enabled',
    () async {
      final store = InMemorySoundtrackTrackStore();
      final trackA = _catalogTrack('track-a', sizeBytes: 4);
      final trackB = _catalogTrack('track-b', moodGroup: 'tense', sizeBytes: 4);
      final library = SoundtrackLibrary(
        store: store,
        rootDirectory: root,
        catalog: _catalog([trackA, trackB]),
      );
      addTearDown(library.dispose);

      final fileA = File(
        p.join(root.path, '.ascbook/soundtracks/catalog/track-a.mp3'),
      );
      await fileA.parent.create(recursive: true);
      await fileA.writeAsBytes([1, 2, 3, 4]);
      store.saveSoundtrackDownload(
        DownloadedSoundtrackRecord(
          trackId: trackA.id,
          fileRelativePath: '.ascbook/soundtracks/catalog/track-a.mp3',
          sha256: trackA.sha256,
          sizeBytes: 4,
          includeInPlans: true,
          installedAt: 10,
        ),
      );
      final loaded = SoundtrackLibrary(
        store: store,
        rootDirectory: root,
        catalog: _catalog([trackA, trackB]),
      );
      addTearDown(loaded.dispose);

      expect(loaded.isCatalogInstalled(trackA.id), isTrue);
      expect(loaded.isCatalogInstalled(trackB.id), isFalse);
      expect(loaded.installedCatalogCount, 1);
      expect(loaded.storedBytes, 4);
      expect(loaded.trackById(trackA.id)!.localPath, fileA.path);
      expect(loaded.trackById(trackB.id), isNull);
      expect(loaded.catalogTrackById(trackB.id), isNotNull);
      expect(
        loaded.plannableTracks.map((t) => t.id),
        contains(trackA.id),
      );
      expect(
        loaded.plannableTracks.map((t) => t.id),
        isNot(contains(trackB.id)),
      );

      loaded.setCatalogTrackEnabled(trackA.id, false);
      expect(
        loaded.plannableTracks.map((t) => t.id),
        isNot(contains(trackA.id)),
      );
      loaded.setCatalogTrackEnabled(trackA.id, true);
      expect(
        loaded.plannableTracks.map((t) => t.id),
        contains(trackA.id),
      );

      var notifications = 0;
      loaded.addListener(() => notifications++);
      await loaded.removeCatalogTrack(trackA.id);
      expect(notifications, greaterThan(0));
      expect(loaded.isCatalogInstalled(trackA.id), isFalse);
      expect(loaded.trackById(trackA.id), isNull);
      expect(await fileA.exists(), isFalse);
      expect(store.loadSoundtrackDownloads(), isEmpty);
      expect(
        loaded.plannableTracks.map((t) => t.id),
        isNot(contains(trackA.id)),
      );
    },
  );

  test(
    'removing downloaded or custom tracks invalidates only plans that reference them',
    () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final repository = LibraryRepository(db);
      repository.insertBook(_book());

      final keepTrack = _catalogTrack('catalog-keep', sizeBytes: 3);
      final catalogTrack = _catalogTrack('catalog-track', sizeBytes: 3);
      final catalog = _catalog([keepTrack, catalogTrack]);
      for (final track in [keepTrack, catalogTrack]) {
        final relativePath =
            '.ascbook/soundtracks/catalog/${track.fileName}';
        final file = File(p.join(root.path, relativePath));
        await file.parent.create(recursive: true);
        await file.writeAsBytes([1, 2, 3]);
        repository.saveSoundtrackDownload(
          DownloadedSoundtrackRecord(
            trackId: track.id,
            fileRelativePath: relativePath,
            sha256: track.sha256,
            sizeBytes: 3,
            includeInPlans: true,
            installedAt: 10,
          ),
        );
      }
      final library = SoundtrackLibrary(
        store: repository,
        rootDirectory: root,
        catalog: catalog,
      );
      addTearDown(library.dispose);

      final source = File(p.join(root.path, 'custom.mp3'));
      await source.writeAsBytes([7, 7, 7]);
      final imported = await library.importCustomFiles([source.path]);
      final customTrack = imported.imported.single;
      repository.saveSoundtrackPlan('book-1', _plan(keepTrack.id, spine: 0));
      repository.saveSoundtrackPlan('book-1', _plan(customTrack.id, spine: 1));
      repository.saveSoundtrackPlan('book-1', _plan(catalogTrack.id, spine: 2));

      await library.removeCustomTrack(customTrack.id);
      expect(
        repository.loadSoundtrackPlans('book-1').keys.toSet(),
        {0, 2},
      );
      expect(await File(customTrack.localPath!).exists(), isFalse);
      expect(repository.loadSoundtrackCustomTracks(), isEmpty);

      await library.removeCatalogTrack(catalogTrack.id);
      expect(repository.loadSoundtrackPlans('book-1').keys.toSet(), {0});
      expect(
        repository.loadSoundtrackDownloads().map((record) => record.trackId),
        [keepTrack.id],
      );
    },
  );

  test('missing custom files are excluded and their plans are invalidated on load', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final repository = LibraryRepository(db);
    repository.insertBook(_book());
    final library = SoundtrackLibrary(
      store: repository,
      rootDirectory: root,
      catalog: const SoundtrackCatalog.empty(),
    );
    addTearDown(library.dispose);
    final source = File(p.join(root.path, 'song.mp3'));
    await source.writeAsBytes([5, 5, 5]);
    final imported = await library.importCustomFiles([source.path]);
    final track = imported.imported.single;
    repository.saveSoundtrackPlan('book-1', _plan(track.id));

    await File(track.localPath!).delete();
    final reloaded = SoundtrackLibrary(
      store: repository,
      rootDirectory: root,
      catalog: const SoundtrackCatalog.empty(),
    );
    addTearDown(reloaded.dispose);
    expect(reloaded.isTrackFileAvailable(track), isFalse);
    expect(
      reloaded.plannableTracks.map((t) => t.id),
      isNot(contains(track.id)),
    );
    expect(repository.loadSoundtrackPlans('book-1'), isEmpty);
  });

  test('cleans partial downloads through the library service', () async {
    final store = InMemorySoundtrackTrackStore();
    final library = SoundtrackLibrary(
      store: store,
      rootDirectory: root,
      catalog: const SoundtrackCatalog.empty(),
    );
    addTearDown(library.dispose);
    final tempDir = Directory(
      p.join(root.path, '.ascbook/soundtracks/tmp'),
    );
    await tempDir.create(recursive: true);
    final partial = File(p.join(tempDir.path, 'stale.part'));
    await partial.writeAsString('partial');
    await library.cleanPartialDownloads();
    expect(await partial.exists(), isFalse);
  });

  test('re-importing bytes that match an installed download is a duplicate', () async {
    final store = InMemorySoundtrackTrackStore();
    final bytes = Uint8List.fromList([8, 8, 8, 8]);
    final hash = sha256.convert(bytes).toString();
    final catalogTrack = _catalogTrack(
      'downloaded-track',
      sizeBytes: bytes.length,
      sha256: hash,
    );
    final library = SoundtrackLibrary(
      store: store,
      rootDirectory: root,
      catalog: _catalog([catalogTrack]),
    );
    addTearDown(library.dispose);
    final file = File(
      p.join(root.path, '.ascbook/soundtracks/catalog/downloaded-track.mp3'),
    );
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes);
    store.saveSoundtrackDownload(
      DownloadedSoundtrackRecord(
        trackId: catalogTrack.id,
        fileRelativePath: '.ascbook/soundtracks/catalog/downloaded-track.mp3',
        sha256: hash,
        sizeBytes: bytes.length,
        includeInPlans: true,
        installedAt: 1,
      ),
    );
    final reloaded = SoundtrackLibrary(
      store: store,
      rootDirectory: root,
      catalog: _catalog([catalogTrack]),
    );
    addTearDown(reloaded.dispose);
    final source = File(p.join(root.path, 'same.mp3'));
    await source.writeAsBytes(bytes);
    final result = await reloaded.importCustomFiles([source.path]);
    expect(result.imported, isEmpty);
    expect(result.duplicates.single.id, catalogTrack.id);
  });

  test('catalog parser marks tracks uninstalled until a registry row exists', () {
    final track = parseCatalogTrack({
      'id': 'parsed-track',
      'title': 'Parsed',
      'composer': 'Composer',
      'year': '1900',
      'performer': 'Performer',
      'mood': 'Eerie · ominous',
      'moodGroup': 'eerie',
      'description': 'Description',
      'traits': ['eerie'],
      'instrumentation': 'organ',
      'useFor': 'use',
      'avoidFor': 'avoid',
      'energy': 3,
      'warmth': 1,
      'defaultVolume': 0.5,
      'cueReason': 'Reason.',
      'sourceName': 'Wikimedia Commons',
      'sourceUrl': 'https://commons.wikimedia.org/wiki/File:Test.ogg',
      'license': 'CC BY 4.0',
      'licenseUrl': 'https://creativecommons.org/licenses/by/4.0/',
      'attribution': 'Attribution.',
      'downloadUrl': 'https://github.com/example/releases/download/v1/parsed-track.mp3',
      'fileName': 'parsed-track.mp3',
      'sizeBytes': 100,
      'sha256': _sha,
      'loopSeconds': 195,
    });
    expect(track, isNotNull);
    expect(track!.isInstalled, isFalse);
    expect(track.canBePlanned, isFalse);
    expect(track.loopSeconds, 195);
  });
}
