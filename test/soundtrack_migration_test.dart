import 'dart:io';

import 'package:ascbook/core/db/app_database.dart';
import 'package:ascbook/features/library/book_record.dart';
import 'package:ascbook/features/library/library_repository.dart';
import 'package:ascbook/features/soundtrack/soundtrack_models.dart';
import 'package:flutter_test/flutter_test.dart';

BookRecord _book() => BookRecord(
  id: 'book-1',
  title: 'Migration Book',
  authors: const ['Jane Doe'],
  format: BookFormat.epub,
  fileRelativePath: 'library/book-1.epub',
  originalFileName: 'book.epub',
  fileSizeBytes: 10,
  sha256: 'book-sha',
  addedAt: DateTime(2026, 12, 1),
);

void main() {
  test('v7 database migrates to v8 with the music registry tables', () async {
    final root = await Directory.systemTemp.createTemp(
      'ascbook_soundtrack_migration',
    );
    addTearDown(() => root.delete(recursive: true));

    var db = AppDatabase.open(root);
    final repo = LibraryRepository(db);
    repo.insertBook(_book());
    final plan = StoredSoundtrackPlan(
      plan: const ChapterSoundtrackPlan(
        spineIndex: 0,
        chapterTitle: 'Chapter 1',
        fingerprint: 'fp',
        chapterLength: 1000,
        cues: [],
      ),
      provider: 'jev',
      model: 'jev-1.13-free',
      updatedAt: 100,
    );
    repo.saveSoundtrackPlan('book-1', plan);

    // Simulate a v7 database: plans exist, but the v8 registry tables do not.
    db.raw.execute('DROP TABLE soundtrack_downloads');
    db.raw.execute('DROP TABLE soundtrack_custom_tracks');
    db.raw.execute('PRAGMA user_version = 7');
    db.close();

    db = AppDatabase.open(root);
    addTearDown(db.close);
    expect(
      db.raw.select('PRAGMA user_version').first.values.first,
      AppDatabase.schemaVersion,
    );
    expect(AppDatabase.schemaVersion, 8);
    final tables = {
      for (final row in db.raw.select(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      ))
        row['name'] as String,
    };
    expect(
      tables,
      containsAll(['soundtrack_plans', 'soundtrack_downloads', 'soundtrack_custom_tracks']),
    );
    final indexes = {
      for (final row in db.raw.select(
        "SELECT name FROM sqlite_master WHERE type = 'index'",
      ))
        row['name'] as String,
    };
    expect(indexes, contains('soundtrack_custom_tracks_sha256'));

    final migrated = LibraryRepository(db);
    expect(migrated.loadBooks().single.id, 'book-1');
    expect(migrated.loadSoundtrackPlans('book-1')[0]!.plan.fingerprint, 'fp');

    migrated.saveSoundtrackDownload(
      const DownloadedSoundtrackRecord(
        trackId: 'catalog-one',
        fileRelativePath: '.ascbook/soundtracks/catalog/catalog-one.mp3',
        sha256: 'catalog-sha',
        sizeBytes: 10,
        includeInPlans: true,
        installedAt: 1,
      ),
    );
    migrated.saveSoundtrackCustomTrack(
      const CustomSoundtrackRecord(
        id: 'custom-one',
        fileRelativePath: '.ascbook/soundtracks/custom/custom-one.mp3',
        sha256: 'custom-sha',
        sizeBytes: 10,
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
        includeInPlans: false,
        createdAt: 1,
        updatedAt: 1,
      ),
    );
    expect(migrated.loadSoundtrackDownloads().single.trackId, 'catalog-one');
    expect(migrated.loadSoundtrackCustomTracks().single.id, 'custom-one');
    expect(
      migrated.knownSoundtrackTrackIds(),
      {'catalog-one', 'custom-one'},
    );
    expect(
      migrated.knownSoundtrackTrackIds(),
      isNot(contains('danse-macabre')),
    );
  });
}
