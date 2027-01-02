import 'package:ascbook/core/db/app_database.dart';
import 'package:ascbook/features/library/book_record.dart';
import 'package:ascbook/features/library/library_repository.dart';
import 'package:ascbook/features/soundtrack/soundtrack_models.dart';
import 'package:flutter_test/flutter_test.dart';

BookRecord _book() => BookRecord(
  id: 'book-1',
  title: 'The Indexed Book',
  authors: const ['Jane Doe'],
  format: BookFormat.epub,
  fileRelativePath: 'library/book-1.epub',
  originalFileName: 'book.epub',
  fileSizeBytes: 1234,
  sha256: 'hash-book-1',
  addedAt: DateTime(2027, 1, 1),
  wordCount: 50000,
);

void _registerKnownTrack(LibraryRepository repo, String id) {
  repo.saveSoundtrackDownload(
    DownloadedSoundtrackRecord(
      trackId: id,
      fileRelativePath: '.ascbook/soundtracks/catalog/$id.mp3',
      sha256: 'sha-$id',
      sizeBytes: 10,
      includeInPlans: true,
      installedAt: 1,
    ),
  );
}

StoredSoundtrackPlan _storedPlan({int updatedAt = 1700}) =>
    StoredSoundtrackPlan(
      plan: const ChapterSoundtrackPlan(
        spineIndex: 2,
        chapterTitle: 'The Cellar',
        fingerprint: 'fingerprint-2',
        chapterLength: 5000,
        cues: [
          SoundtrackCue(
            startPassage: 4,
            endPassage: 6,
            trackId: 'catalog-one',
            volume: 0.42,
            reason: 'The tension is closing in.',
            startOffset: 900,
            endOffset: 1400,
          ),
        ],
      ),
      provider: 'jev',
      model: 'jev-1.13-free',
      updatedAt: updatedAt,
    );

void main() {
  test('schema includes the soundtrack_plans table', () {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final columns = db.raw
        .select('PRAGMA table_info(soundtrack_plans)')
        .map((row) => row['name'])
        .toList();
    expect(
      columns,
      containsAll([
        'book_id',
        'spine_index',
        'fingerprint',
        'chapter_title',
        'chapter_length',
        'cues_json',
        'provider',
        'model',
        'updated_at',
      ]),
    );
  });

  test('plans persist per book and chapter, update in place, and round trip snapshots', () {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final repo = LibraryRepository(db);
    repo.insertBook(_book());
    _registerKnownTrack(repo, 'catalog-one');

    repo.saveSoundtrackPlan('book-1', _storedPlan());
    final loaded = repo.loadSoundtrackPlans('book-1');
    expect(loaded.keys, [2]);
    final plan = loaded[2]!.plan;
    expect(plan.chapterTitle, 'The Cellar');
    expect(plan.fingerprint, 'fingerprint-2');
    expect(plan.chapterLength, 5000);
    expect(plan.cues.single.trackId, 'catalog-one');
    expect(plan.cues.single.startOffset, 900);
    expect(plan.cues.single.endOffset, 1400);
    expect(plan.cues.single.volume, closeTo(0.42, 1e-9));
    expect(loaded[2]!.provider, 'jev');
    expect(loaded[2]!.model, 'jev-1.13-free');
    expect(loaded[2]!.updatedAt, 1700);

    // Upsert replaces the same (book, spine) row rather than duplicating it.
    repo.saveSoundtrackPlan(
      'book-1',
      StoredSoundtrackPlan(
        plan: ChapterSoundtrackPlan(
          spineIndex: 2,
          chapterTitle: 'The Cellar',
          fingerprint: 'fingerprint-2b',
          chapterLength: 5000,
          cues: const [],
        ),
        provider: 'openAiCompatible',
        model: 'local-model',
        updatedAt: 2000,
      ),
    );
    final updated = repo.loadSoundtrackPlans('book-1');
    expect(updated.length, 1);
    expect(updated[2]!.plan.fingerprint, 'fingerprint-2b');
    expect(updated[2]!.plan.cues, isEmpty);
    expect(updated[2]!.provider, 'openAiCompatible');
    expect(updated[2]!.updatedAt, 2000);

    // Plans travel in the portable backup snapshot.
    repo.saveSoundtrackPlan('book-1', _storedPlan(updatedAt: 2500));
    final snapshot = repo.backupBookSnapshots().single;
    final portable = snapshot['soundtrackPlans'] as List<dynamic>;
    expect(portable, hasLength(1));
    expect((portable.single as Map)['spine'], 2);

    final restoredDb = AppDatabase.inMemory();
    addTearDown(restoredDb.close);
    final restoredRepo = LibraryRepository(restoredDb);
    _registerKnownTrack(restoredRepo, 'catalog-one');
    restoredRepo.restoreBackupSnapshot(
      bookId: 'book-1',
      snapshot: snapshot,
      filePath: 'library/book-1.epub',
      replaceMetadata: true,
    );
    final restored = restoredRepo.loadSoundtrackPlans('book-1');
    expect(restored.keys, [2]);
    expect(restored[2]!.plan.fingerprint, 'fingerprint-2');
    expect(restored[2]!.plan.cues.single.trackId, 'catalog-one');
    expect(restored[2]!.updatedAt, 2500);
  });

  test('corrupt rows and removed tracks are ignored when loading plans', () {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final repo = LibraryRepository(db);
    repo.insertBook(_book());
    _registerKnownTrack(repo, 'catalog-one');
    db.raw.execute(
      'INSERT INTO soundtrack_plans(book_id, spine_index, fingerprint, '
      'chapter_title, chapter_length, cues_json, provider, model, updated_at) '
      'VALUES (?,?,?,?,?,?,?,?,?)',
      [
        'book-1',
        0,
        'fp-0',
        'Bad row',
        100,
        'not json',
        'jev',
        'jev-1.13-free',
        1,
      ],
    );
    db.raw.execute(
      'INSERT INTO soundtrack_plans(book_id, spine_index, fingerprint, '
      'chapter_title, chapter_length, cues_json, provider, model, updated_at) '
      'VALUES (?,?,?,?,?,?,?,?,?)',
      [
        'book-1',
        1,
        'fp-1',
        'Mixed row',
        100,
        '[{"start":1,"end":1,"track":"removed-track","startOffset":0,'
            '"endOffset":50,"volume":0.5,"reason":""},'
            '{"start":1,"end":1,"track":"danse-macabre","startOffset":0,'
            '"endOffset":50,"volume":0.5,"reason":"legacy bundled"},'
            '{"start":1,"end":1,"track":"catalog-one","startOffset":0,'
            '"endOffset":50,"volume":0.5,"reason":"kept"}]',
        'jev',
        'jev-1.13-free',
        1,
      ],
    );
    final loaded = repo.loadSoundtrackPlans('book-1');
    expect(loaded.keys, [1]);
    expect(loaded[1]!.plan.cues.single.trackId, 'catalog-one');
    expect(loaded[1]!.plan.cues.single.reason, 'kept');
  });

  test('deleting every book clears plans and hard delete cascades', () {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final repo = LibraryRepository(db);
    repo.insertBook(_book());
    repo.saveSoundtrackPlan('book-1', _storedPlan());
    repo.deleteAllBooks();
    expect(repo.loadSoundtrackPlans('book-1'), isEmpty);

    repo.insertBook(_book());
    repo.saveSoundtrackPlan('book-1', _storedPlan());
    expect(repo.loadSoundtrackPlans('book-1'), isNotEmpty);
    repo.hardDeleteBook('book-1');
    expect(repo.loadSoundtrackPlans('book-1'), isEmpty);
    expect(
      db.raw.select('SELECT COUNT(*) AS n FROM soundtrack_plans').first['n'],
      0,
    );
  });
}
