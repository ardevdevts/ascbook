import 'dart:convert';
import 'dart:io';

import 'package:ascbook/core/db/app_database.dart';
import 'package:ascbook/features/annotations/book_note.dart';
import 'package:ascbook/features/library/book_record.dart';
import 'package:ascbook/features/library/library_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('v2 bookmarks migrate into book_notes', () async {
    final root = await Directory.systemTemp.createTemp(
      'ascbook_note_migration',
    );
    addTearDown(() => root.delete(recursive: true));
    final file = File(p.join(root.path, '.ascbook', 'library.db'));
    await file.parent.create(recursive: true);

    final old = sqlite3.open(file.path);
    old.execute('CREATE TABLE books (id TEXT PRIMARY KEY)');
    old.execute('''
      CREATE TABLE bookmarks (
        id TEXT PRIMARY KEY,
        book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE,
        position_json TEXT NOT NULL,
        label TEXT,
        created_at INTEGER NOT NULL
      )
    ''');
    old.execute("INSERT INTO books(id) VALUES ('book-1')");
    old.execute(
      'INSERT INTO bookmarks(id, book_id, position_json, label, created_at) '
      "VALUES ('bm-1', 'book-1', ?, 'Here', 3000)",
      [
        jsonEncode({'cfi': 'epubcfi(/6/4)'}),
      ],
    );
    for (final statement in const [
      'CREATE TABLE reading_events (id INTEGER PRIMARY KEY, book_id TEXT NOT NULL, start_time INTEGER NOT NULL)',
      'CREATE TABLE reading_state (book_id TEXT NOT NULL)',
      'CREATE TABLE book_tags (book_id TEXT NOT NULL, tag_id TEXT NOT NULL)',
      'CREATE TABLE collection_books (collection_id TEXT NOT NULL, book_id TEXT NOT NULL)',
      'CREATE TABLE book_authors (book_id TEXT NOT NULL)',
      'CREATE TABLE identifiers (book_id TEXT NOT NULL)',
      'CREATE TABLE book_subjects (book_id TEXT NOT NULL)',
      'CREATE TABLE metadata_provenance (book_id TEXT NOT NULL)',
      'CREATE TABLE metadata_locks (book_id TEXT NOT NULL)',
      'CREATE TABLE book_settings (book_id TEXT NOT NULL)',
      'CREATE TABLE tags (id TEXT PRIMARY KEY, name TEXT)',
      'CREATE TABLE collections (id TEXT PRIMARY KEY, name TEXT)',
    ]) {
      old.execute(statement);
    }
    old.execute('PRAGMA user_version = 2');
    old.close();

    final db = AppDatabase.open(root);
    addTearDown(db.close);

    expect(
      db.raw.select('PRAGMA user_version').first.values.first,
      AppDatabase.schemaVersion,
    );
    final notes = db.raw.select('SELECT * FROM book_notes');
    expect(notes, hasLength(1));
    expect(notes.first['id'], 'bm-1');
    expect(notes.first['type'], 'bookmark');
    expect(notes.first['cfi'], 'epubcfi(/6/4)');
    expect(notes.first['note'], 'Here');
    expect(
      db.raw.select("SELECT name FROM sqlite_master WHERE name = 'bookmarks'"),
      isEmpty,
    );
  });

  test('note merge keeps the newest version and replace clears old notes', () {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final repository = LibraryRepository(db);
    repository.insertBook(
      BookRecord(
        id: 'book-1',
        title: 'Book',
        authors: const [],
        format: BookFormat.epub,
        fileRelativePath: 'library/book-1.epub',
        originalFileName: 'book.epub',
        fileSizeBytes: 1,
        sha256: 'hash',
        addedAt: DateTime(2026),
      ),
    );

    BookNote note(String id, int updated, String text) => BookNote(
      id: id,
      type: BookNoteType.annotation.value,
      cfi: 'epubcfi(/6/2)',
      text: text,
      note: text,
      createdAt: 100,
      updatedAt: updated,
    );

    repository.saveBookNotes('book-1', [
      note('a', 200, 'first'),
      note('b', 200, 'second'),
    ]);
    repository.saveBookNotes('book-1', [note('a', 100, 'stale')]);
    expect(
      repository.bookNotes('book-1').singleWhere((n) => n.id == 'a').note,
      'first',
    );

    repository.saveBookNotes('book-1', [note('a', 300, 'newer')]);
    final merged = repository.bookNotes('book-1');
    expect(merged, hasLength(2));
    expect(merged.singleWhere((n) => n.id == 'a').note, 'newer');

    repository.saveBookNotes('book-1', [note('a', 300, 'only')], replace: true);
    final replaced = repository.bookNotes('book-1');
    expect(replaced, hasLength(1));
    expect(replaced.single.note, 'only');
  });
}
