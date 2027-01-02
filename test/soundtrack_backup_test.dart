import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:ascbook/features/backup/backup_service.dart';
import 'package:ascbook/features/library/book_record.dart';
import 'package:ascbook/features/library/library_store.dart';
import 'package:ascbook/features/settings/app_settings.dart';
import 'package:ascbook/features/soundtrack/soundtrack_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

BookRecord _book() => BookRecord(
  id: 'book-1',
  title: 'Backup Book',
  authors: const ['Jane Doe'],
  format: BookFormat.epub,
  fileRelativePath: 'library/book-1.epub',
  originalFileName: 'book.epub',
  fileSizeBytes: 10,
  sha256: 'book-sha',
  addedAt: DateTime(2026, 12, 1),
);

StoredSoundtrackPlan _plan({
  required int spine,
  required String trackId,
}) => StoredSoundtrackPlan(
  plan: ChapterSoundtrackPlan(
    spineIndex: spine,
    chapterTitle: 'Chapter ${spine + 1}',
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
  model: 'jev-1.13-free',
  updatedAt: 100,
);

Future<({Directory root, LibraryStore store, AppSettingsController settings})>
_openLibrary(String prefix) async {
  final root = await Directory.systemTemp.createTemp(prefix);
  final store = LibraryStore(root);
  await store.load();
  final settings = AppSettingsController();
  await settings.load(store.repository!);
  return (root: root, store: store, settings: settings);
}

Future<void> _close(
  ({Directory root, LibraryStore store, AppSettingsController settings})
  library,
) async {
  library.store.close();
  await library.root.delete(recursive: true);
}

void main() {
  test(
    'backup keeps plans but never soundtrack audio, and restore drops plans for missing tracks',
    () async {
      final source = await _openLibrary('ascbook_soundtrack_backup_src');
      addTearDown(() => _close(source));
      final repository = source.store.repository!;
      repository.insertBook(_book());
      final libraryDir = Directory(p.join(source.root.path, 'library'))
        ..createSync(recursive: true);
      await File(
        p.join(libraryDir.path, 'book-1.epub'),
      ).writeAsString('epub bytes');

      const catalogId = 'catalog-one';
      const secondCatalogId = 'catalog-two';
      const customId = 'custom-one';
      const customBytes = [4, 5, 6];
      const catalogBytes = [1, 2, 3];

      final customFile = File(
        p.join(
          source.root.path,
          '.ascbook/soundtracks/custom/custom-one.mp3',
        ),
      )..createSync(recursive: true);
      await customFile.writeAsBytes(customBytes);
      final catalogFile = File(
        p.join(
          source.root.path,
          '.ascbook/soundtracks/catalog/catalog-one.mp3',
        ),
      )..createSync(recursive: true);
      await catalogFile.writeAsBytes(catalogBytes);
      final secondCatalogFile = File(
        p.join(
          source.root.path,
          '.ascbook/soundtracks/catalog/catalog-two.mp3',
        ),
      )..createSync(recursive: true);
      await secondCatalogFile.writeAsBytes(catalogBytes);

      repository.saveSoundtrackCustomTrack(
        const CustomSoundtrackRecord(
          id: customId,
          fileRelativePath: '.ascbook/soundtracks/custom/custom-one.mp3',
          sha256: 'custom-sha',
          sizeBytes: 3,
          originalFileName: 'custom-one.mp3',
          title: 'Custom One',
          composer: '',
          mood: 'Eerie · ominous',
          moodGroup: 'eerie',
          traits: ['eerie'],
          description: '',
          energy: 3,
          warmth: 3,
          useFor: '',
          avoidFor: '',
          defaultVolume: 0.5,
          includeInPlans: true,
          createdAt: 1,
          updatedAt: 1,
        ),
      );
      repository.saveSoundtrackDownload(
        const DownloadedSoundtrackRecord(
          trackId: catalogId,
          fileRelativePath: '.ascbook/soundtracks/catalog/catalog-one.mp3',
          sha256: 'catalog-sha',
          sizeBytes: 3,
          includeInPlans: true,
          installedAt: 1,
        ),
      );
      repository.saveSoundtrackDownload(
        const DownloadedSoundtrackRecord(
          trackId: secondCatalogId,
          fileRelativePath: '.ascbook/soundtracks/catalog/catalog-two.mp3',
          sha256: 'catalog-sha',
          sizeBytes: 3,
          includeInPlans: true,
          installedAt: 1,
        ),
      );
      repository.saveSoundtrackPlan(
        'book-1',
        _plan(spine: 0, trackId: secondCatalogId),
      );
      repository.saveSoundtrackPlan(
        'book-1',
        _plan(spine: 1, trackId: customId),
      );
      repository.saveSoundtrackPlan(
        'book-1',
        _plan(spine: 2, trackId: catalogId),
      );
      source.settings
        ..setSoundtrackApiKey('sk-local-secret')
        ..setSoundtrackEnabled(true);

      final summary = await BackupService(
        rootDirectory: source.root,
        repository: repository,
        settings: source.settings,
      ).createBackup();

      final archive = ZipDecoder().decodeBytes(
        await File(summary.path).readAsBytes(),
      );
      final names = {for (final entry in archive) entry.name};
      expect(
        names.where(
          (name) =>
              name.contains('soundtracks') ||
              name.endsWith('.mp3') ||
              name.endsWith('.wav'),
        ),
        isEmpty,
      );
      final libraryJson =
          jsonDecode(
                utf8.decode(
                  archive.findFile(BackupFiles.library)!.content as List<int>,
                ),
              )
              as List<dynamic>;
      final snapshot =
          (libraryJson.single as Map)['ascbook'] as Map<String, dynamic>;
      final backedUpPlans = snapshot['soundtrackPlans'] as List<dynamic>;
      expect(backedUpPlans, hasLength(3));
      final settingsJson =
          jsonDecode(
                utf8.decode(
                  archive.findFile(BackupFiles.settings)!.content as List<int>,
                ),
              )
              as Map<String, dynamic>;
      expect(settingsJson['soundtrack'], isA<Map<String, dynamic>>());
      expect(
        (settingsJson['soundtrack'] as Map).containsKey('apiKey'),
        isFalse,
      );

      final target = await _openLibrary('ascbook_soundtrack_backup_dst');
      addTearDown(() => _close(target));
      final targetRepo = target.store.repository!;
      // The catalog track is installed on the target; the custom track is not.
      final targetCatalogFile = File(
        p.join(
          target.root.path,
          '.ascbook/soundtracks/catalog/catalog-one.mp3',
        ),
      )..createSync(recursive: true);
      await targetCatalogFile.writeAsBytes(catalogBytes);
      final targetSecondCatalogFile = File(
        p.join(
          target.root.path,
          '.ascbook/soundtracks/catalog/catalog-two.mp3',
        ),
      )..createSync(recursive: true);
      await targetSecondCatalogFile.writeAsBytes(catalogBytes);
      targetRepo.saveSoundtrackDownload(
        const DownloadedSoundtrackRecord(
          trackId: catalogId,
          fileRelativePath: '.ascbook/soundtracks/catalog/catalog-one.mp3',
          sha256: 'catalog-sha',
          sizeBytes: 3,
          includeInPlans: true,
          installedAt: 1,
        ),
      );
      targetRepo.saveSoundtrackDownload(
        const DownloadedSoundtrackRecord(
          trackId: secondCatalogId,
          fileRelativePath: '.ascbook/soundtracks/catalog/catalog-two.mp3',
          sha256: 'catalog-sha',
          sizeBytes: 3,
          includeInPlans: true,
          installedAt: 1,
        ),
      );

      final result = await BackupService(
        rootDirectory: target.root,
        repository: targetRepo,
        settings: target.settings,
      ).restoreBackup(File(summary.path));
      expect(result.booksAdded, 1);
      expect(targetRepo.loadBooks().single.id, 'book-1');
      final restoredPlans = targetRepo.loadSoundtrackPlans('book-1');
      expect(restoredPlans.keys.toSet(), {0, 2});
      expect(restoredPlans[0]!.plan.cues.single.trackId, secondCatalogId);
      expect(restoredPlans[2]!.plan.cues.single.trackId, catalogId);
      expect(restoredPlans.containsKey(1), isFalse);
      expect(
        File(
          p.join(
            target.root.path,
            '.ascbook/soundtracks/custom/custom-one.mp3',
          ),
        ).existsSync(),
        isFalse,
      );
      expect(
        File(
          p.join(
            target.root.path,
            '.ascbook/soundtracks/catalog/catalog-one.mp3',
          ),
        ).existsSync(),
        isTrue,
      );
      expect(targetSecondCatalogFile.existsSync(), isTrue);
    },
  );
}
