import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

/// SQLite storage for the library, metadata, reading state, and stats.
///
/// The schema is described in docs/02-architecture.md and
/// docs/03-library-and-metadata.md. Timestamps are Unix milliseconds in UTC.
/// Only [AppDatabase.open] creates a connection.
class AppDatabase {
  AppDatabase._(this.raw, this.file);

  final Database raw;
  final File file;

  int _transactionDepth = 0;

  static const int schemaVersion = 8;

  /// Opens (or creates) `<root>/.ascbook/library.db`.
  static AppDatabase open(Directory rootDirectory) {
    final dir = Directory(p.join(rootDirectory.path, '.ascbook'));
    dir.createSync(recursive: true);
    final file = File(p.join(dir.path, 'library.db'));
    final db = sqlite3.open(file.path);
    db.execute('PRAGMA foreign_keys = ON');
    db.execute('PRAGMA journal_mode = WAL');
    final instance = AppDatabase._(db, file);
    instance._migrate();
    return instance;
  }

  /// In-memory database, for tests.
  static AppDatabase inMemory() {
    final db = sqlite3.openInMemory();
    db.execute('PRAGMA foreign_keys = ON');
    final instance = AppDatabase._(db, File(':memory:'));
    instance._migrate();
    return instance;
  }

  void close() => raw.close();

  void _migrate() {
    final current = raw.select('PRAGMA user_version').first.values.first as int;
    if (current >= schemaVersion) return;
    raw.execute('BEGIN');
    try {
      if (current == 0) {
        for (final statement in _schema) {
          raw.execute(statement);
        }
      } else {
        if (current < 2) {
          raw.execute('ALTER TABLE books ADD COLUMN readest_md5 TEXT');
          raw.execute('CREATE INDEX books_readest_md5 ON books(readest_md5)');
          raw.execute('''
          CREATE TABLE reading_events (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE,
            page INTEGER NOT NULL DEFAULT 1,
            start_time INTEGER NOT NULL,
            duration INTEGER NOT NULL,
            total_pages INTEGER NOT NULL DEFAULT 0,
            speed_json TEXT,
            session_id TEXT,
            UNIQUE(book_id, page, start_time)
          )
          ''');
          raw.execute(
            'CREATE INDEX reading_events_book_time '
            'ON reading_events(book_id, start_time)',
          );
        }
        if (current < 3) {
          raw.execute('''
          CREATE TABLE book_notes (
            id TEXT PRIMARY KEY,
            book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE,
            type TEXT NOT NULL,
            book_hash TEXT,
            meta_hash TEXT,
            cfi TEXT NOT NULL DEFAULT '',
            xpointer0 TEXT,
            xpointer1 TEXT,
            page INTEGER,
            text TEXT,
            style TEXT,
            color TEXT,
            note TEXT NOT NULL DEFAULT '',
            is_global INTEGER NOT NULL DEFAULT 0,
            ink_json TEXT,
            crosspoint_json TEXT,
            position_json TEXT,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            deleted_at INTEGER,
            raw_json TEXT NOT NULL DEFAULT '{}'
          )
          ''');
          raw.execute(
            'CREATE INDEX book_notes_book_type '
            'ON book_notes(book_id, type)',
          );
          _migrateLegacyBookmarks();
        }
        if (current < 4) {
          raw.execute(
            'CREATE INDEX IF NOT EXISTS reading_events_start_time '
            'ON reading_events(start_time)',
          );
        }
      }
      if (current < 5) {
        _applySyncSchema();
      }
      if (current < 6) {
        _applyCloudBooksSchema();
      }
      if (current < 7) {
        _applySoundtrackSchema();
      }
      if (current < 8) {
        _applySoundtrackLibrarySchema();
      }
      // Future versions add numbered steps above schemaVersion here.
      raw.execute('PRAGMA user_version = $schemaVersion');
      raw.execute('COMMIT');
    } on Object {
      raw.execute('ROLLBACK');
      rethrow;
    }
  }

  static const _nowMs =
      "CAST((julianday('now') - 2440587.5) * 86400000 AS INTEGER)";

  void _applySyncSchema() {
    for (final statement in _syncSchema) {
      raw.execute(statement);
    }
    raw.execute('DROP TRIGGER IF EXISTS books_sync_insert');
    raw.execute('''
      CREATE TRIGGER books_sync_insert AFTER INSERT ON books BEGIN
        INSERT INTO sync_pending(kind, entity_id, changed_at)
        VALUES ('book', NEW.id, $_nowMs)
        ON CONFLICT(kind, entity_id) DO UPDATE
        SET changed_at = excluded.changed_at;
      END
    ''');
    raw.execute('DROP TRIGGER IF EXISTS books_sync_update');
    raw.execute('''
      CREATE TRIGGER books_sync_update AFTER UPDATE ON books BEGIN
        INSERT INTO sync_pending(kind, entity_id, changed_at)
        VALUES ('book', NEW.id, $_nowMs)
        ON CONFLICT(kind, entity_id) DO UPDATE
        SET changed_at = excluded.changed_at;
      END
    ''');
    raw.execute('DROP TRIGGER IF EXISTS books_sync_delete');
    raw.execute('''
      CREATE TRIGGER books_sync_delete AFTER DELETE ON books BEGIN
        INSERT INTO sync_pending(kind, entity_id, changed_at)
        VALUES ('book', OLD.id, $_nowMs)
        ON CONFLICT(kind, entity_id) DO UPDATE
        SET changed_at = excluded.changed_at;
      END
    ''');
    for (final table in _syncBookTables) {
      for (final event in const ['INSERT', 'UPDATE', 'DELETE']) {
        final ref = event == 'DELETE' ? 'OLD.book_id' : 'NEW.book_id';
        final name = '${table}_sync_${event.toLowerCase()}';
        raw.execute('DROP TRIGGER IF EXISTS $name');
        raw.execute('''
          CREATE TRIGGER $name AFTER $event ON $table BEGIN
            INSERT INTO sync_pending(kind, entity_id, changed_at)
            VALUES ('book', $ref, $_nowMs)
            ON CONFLICT(kind, entity_id) DO UPDATE
            SET changed_at = excluded.changed_at;
          END
        ''');
      }
    }
    raw.execute('DROP TRIGGER IF EXISTS tags_sync_update');
    raw.execute('''
      CREATE TRIGGER tags_sync_update AFTER UPDATE OF name ON tags BEGIN
        INSERT INTO sync_pending(kind, entity_id, changed_at)
        SELECT 'book', book_id, $_nowMs FROM book_tags WHERE tag_id = NEW.id
        ON CONFLICT(kind, entity_id) DO UPDATE
        SET changed_at = excluded.changed_at;
      END
    ''');
    raw.execute('DROP TRIGGER IF EXISTS tags_sync_delete');
    raw.execute('''
      CREATE TRIGGER tags_sync_delete BEFORE DELETE ON tags BEGIN
        INSERT INTO sync_pending(kind, entity_id, changed_at)
        SELECT 'book', book_id, $_nowMs FROM book_tags WHERE tag_id = OLD.id
        ON CONFLICT(kind, entity_id) DO UPDATE
        SET changed_at = excluded.changed_at;
      END
    ''');
    raw.execute('DROP TRIGGER IF EXISTS collections_sync_update');
    raw.execute('''
      CREATE TRIGGER collections_sync_update AFTER UPDATE OF name ON collections BEGIN
        INSERT INTO sync_pending(kind, entity_id, changed_at)
        SELECT 'book', book_id, $_nowMs FROM collection_books
        WHERE collection_id = NEW.id
        ON CONFLICT(kind, entity_id) DO UPDATE
        SET changed_at = excluded.changed_at;
      END
    ''');
    raw.execute('DROP TRIGGER IF EXISTS collections_sync_delete');
    raw.execute('''
      CREATE TRIGGER collections_sync_delete BEFORE DELETE ON collections BEGIN
        INSERT INTO sync_pending(kind, entity_id, changed_at)
        SELECT 'book', book_id, $_nowMs FROM collection_books
        WHERE collection_id = OLD.id
        ON CONFLICT(kind, entity_id) DO UPDATE
        SET changed_at = excluded.changed_at;
      END
    ''');
  }

  void _applyCloudBooksSchema() {
    raw.execute('''
      CREATE TABLE IF NOT EXISTS sync_cloud_books (
        book_id TEXT PRIMARY KEY REFERENCES books(id) ON DELETE CASCADE
      )
    ''');
  }

  void _applySoundtrackSchema() {
    raw.execute('''
      CREATE TABLE IF NOT EXISTS soundtrack_plans (
        book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE,
        spine_index INTEGER NOT NULL,
        fingerprint TEXT NOT NULL,
        chapter_title TEXT NOT NULL,
        chapter_length INTEGER NOT NULL,
        cues_json TEXT NOT NULL,
        provider TEXT NOT NULL,
        model TEXT NOT NULL,
        updated_at INTEGER NOT NULL,
        PRIMARY KEY (book_id, spine_index)
      )
    ''');
  }

  void _applySoundtrackLibrarySchema() {
    raw.execute('''
      CREATE TABLE IF NOT EXISTS soundtrack_downloads (
        track_id TEXT PRIMARY KEY,
        file_relative_path TEXT NOT NULL,
        sha256 TEXT NOT NULL,
        size_bytes INTEGER NOT NULL,
        enabled INTEGER NOT NULL DEFAULT 1,
        installed_at INTEGER NOT NULL
      )
    ''');
    raw.execute('''
      CREATE TABLE IF NOT EXISTS soundtrack_custom_tracks (
        id TEXT PRIMARY KEY,
        file_relative_path TEXT NOT NULL,
        sha256 TEXT NOT NULL,
        size_bytes INTEGER NOT NULL,
        original_file_name TEXT NOT NULL DEFAULT '',
        title TEXT NOT NULL,
        composer TEXT NOT NULL DEFAULT '',
        mood TEXT NOT NULL DEFAULT '',
        mood_group TEXT NOT NULL DEFAULT '',
        traits_json TEXT NOT NULL DEFAULT '[]',
        description TEXT NOT NULL DEFAULT '',
        energy INTEGER NOT NULL DEFAULT 3,
        warmth INTEGER NOT NULL DEFAULT 3,
        use_for TEXT NOT NULL DEFAULT '',
        avoid_for TEXT NOT NULL DEFAULT '',
        default_volume REAL NOT NULL DEFAULT 0.55,
        include_in_plans INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
    raw.execute('''
      CREATE UNIQUE INDEX IF NOT EXISTS soundtrack_custom_tracks_sha256
      ON soundtrack_custom_tracks(sha256)
    ''');
  }

  /// Moves v1 bookmarks into the unified Readest-style note table.
  void _migrateLegacyBookmarks() {
    final rows = raw.select(
      'SELECT id, book_id, position_json, label, created_at FROM bookmarks',
    );
    for (final row in rows) {
      String cfi = '';
      final position = row['position_json'] as String?;
      if (position != null) {
        try {
          cfi = (jsonDecode(position) as Map)['cfi']?.toString() ?? '';
        } on Object {
          // Keep the row even when its old position cannot be decoded.
        }
      }
      final time = (row['created_at'] as num?)?.toInt() ?? 0;
      raw.execute(
        'INSERT OR IGNORE INTO book_notes('
        'id, book_id, type, cfi, note, position_json, '
        'created_at, updated_at, raw_json) VALUES (?,?,?,?,?,?,?,?,?)',
        [
          row['id'],
          row['book_id'],
          'bookmark',
          cfi,
          row['label'] ?? '',
          position,
          time,
          time,
          '{}',
        ],
      );
    }
    raw.execute('DROP TABLE bookmarks');
  }

  /// Runs [action] in one transaction.
  ///
  /// Nested calls use SQLite savepoints, so a restore can wrap several
  /// repository operations atomically.
  T transaction<T>(T Function() action) {
    final nested = _transactionDepth > 0;
    final savepoint = nested ? 'ascbook_sp_$_transactionDepth' : null;
    raw.execute(nested ? 'SAVEPOINT $savepoint' : 'BEGIN');
    _transactionDepth++;
    try {
      final result = action();
      _transactionDepth--;
      raw.execute(nested ? 'RELEASE SAVEPOINT $savepoint' : 'COMMIT');
      return result;
    } on Object {
      _transactionDepth--;
      if (nested) {
        raw.execute('ROLLBACK TO SAVEPOINT $savepoint');
        raw.execute('RELEASE SAVEPOINT $savepoint');
      } else {
        raw.execute('ROLLBACK');
      }
      rethrow;
    }
  }
}

const List<String> _syncBookTables = [
  'reading_state',
  'book_notes',
  'book_tags',
  'collection_books',
  'book_authors',
  'identifiers',
  'book_subjects',
  'metadata_provenance',
  'metadata_locks',
  'book_settings',
  'reading_events',
];

const List<String> _syncSchema = [
  '''
  CREATE TABLE IF NOT EXISTS sync_meta (
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL
  )
  ''',
  '''
  CREATE TABLE IF NOT EXISTS sync_pending (
    kind TEXT NOT NULL,
    entity_id TEXT NOT NULL,
    changed_at INTEGER NOT NULL,
    PRIMARY KEY (kind, entity_id)
  )
  ''',
  '''
  CREATE TABLE IF NOT EXISTS sync_clocks (
    kind TEXT NOT NULL,
    entity_id TEXT NOT NULL,
    clock_ms INTEGER NOT NULL,
    clock_counter INTEGER NOT NULL,
    device_id TEXT NOT NULL,
    PRIMARY KEY (kind, entity_id)
  )
  ''',
  '''
  CREATE TABLE IF NOT EXISTS sync_outbox (
    seq INTEGER PRIMARY KEY AUTOINCREMENT,
    entity_kind TEXT NOT NULL,
    entity_id TEXT NOT NULL,
    clock_ms INTEGER NOT NULL,
    clock_counter INTEGER NOT NULL,
    device_id TEXT NOT NULL,
    payload_json TEXT NOT NULL,
    uploaded INTEGER NOT NULL DEFAULT 0
  )
  ''',
  'CREATE INDEX IF NOT EXISTS sync_outbox_uploaded '
      'ON sync_outbox(uploaded, seq)',
  '''
  CREATE TABLE IF NOT EXISTS sync_peers (
    peer_id TEXT PRIMARY KEY,
    snapshot_seq INTEGER NOT NULL DEFAULT 0,
    applied_seq INTEGER NOT NULL DEFAULT 0
  )
  ''',
  '''
  CREATE TABLE IF NOT EXISTS sync_emitted_events (
    event_key TEXT PRIMARY KEY
  )
  ''',
];

const List<String> _schema = [
  '''
  CREATE TABLE books (
    id TEXT PRIMARY KEY,
    fingerprint TEXT NOT NULL,
    readest_md5 TEXT,
    format TEXT NOT NULL,
    file_name TEXT NOT NULL,
    file_path TEXT NOT NULL,
    file_size INTEGER NOT NULL,
    file_modified_at INTEGER,
    added_at INTEGER NOT NULL,
    source_path TEXT,
    drm TEXT NOT NULL DEFAULT 'none',
    encryption TEXT NOT NULL DEFAULT 'none',
    readable INTEGER NOT NULL DEFAULT 1,
    unreadable_reason TEXT,
    title TEXT NOT NULL,
    subtitle TEXT,
    sort_title TEXT NOT NULL,
    original_title TEXT,
    language TEXT NOT NULL DEFAULT 'und',
    original_language TEXT,
    edition_statement TEXT,
    credits TEXT,
    publisher TEXT,
    imprint TEXT,
    publish_date TEXT,
    publish_date_precision TEXT,
    edition_date TEXT,
    publish_place TEXT,
    rights TEXT,
    page_count_print INTEGER,
    word_count INTEGER,
    page_count_file INTEGER,
    audience TEXT NOT NULL DEFAULT 'unknown',
    age_range TEXT,
    grade_level TEXT,
    series_id TEXT REFERENCES series(id),
    series_index REAL,
    series_index_display TEXT,
    series_total INTEGER,
    series_source TEXT NOT NULL DEFAULT 'derived',
    work_id TEXT,
    edition_id TEXT,
    description TEXT,
    rating INTEGER,
    review TEXT,
    chapter_count INTEGER,
    fixed_layout INTEGER NOT NULL DEFAULT 0,
    page_progression TEXT NOT NULL DEFAULT 'ltr',
    text_direction TEXT NOT NULL DEFAULT 'ltr',
    embedded_fonts_json TEXT,
    accessibility_json TEXT,
    parse_warnings_json TEXT,
    cover_path TEXT,
    cover_source TEXT NOT NULL DEFAULT 'placeholder',
    cover_updated_at INTEGER,
    metadata_updated_at INTEGER NOT NULL,
    schema_version INTEGER NOT NULL DEFAULT 1,
    external_ids_json TEXT,
    narrator TEXT,
    audio_length INTEGER,
    highlights_json TEXT,
    notes_json TEXT,
    citations_json TEXT,
    custom_fields_json TEXT,
    related_works_json TEXT,
    last_read_at INTEGER,
    progress_percent REAL NOT NULL DEFAULT 0,
    deleted_at INTEGER
  )
  ''',
  'CREATE INDEX books_fingerprint ON books(fingerprint)',
  'CREATE INDEX books_readest_md5 ON books(readest_md5)',
  'CREATE INDEX books_recent ON books(deleted_at, last_read_at DESC)',
  'CREATE INDEX books_sort_title ON books(sort_title)',
  '''
  CREATE TABLE authors (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    sort_name TEXT NOT NULL
  )
  ''',
  'CREATE INDEX authors_name ON authors(name)',
  '''
  CREATE TABLE book_authors (
    book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    author_id TEXT NOT NULL REFERENCES authors(id),
    role TEXT NOT NULL DEFAULT 'author',
    position INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (book_id, author_id, role)
  )
  ''',
  'CREATE INDEX book_authors_author ON book_authors(author_id)',
  '''
  CREATE TABLE identifiers (
    book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    scheme TEXT NOT NULL,
    value TEXT NOT NULL,
    normalized TEXT NOT NULL,
    is_valid INTEGER,
    PRIMARY KEY (book_id, scheme, normalized)
  )
  ''',
  '''
  CREATE TABLE series (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    sort_name TEXT NOT NULL
  )
  ''',
  '''
  CREATE TABLE tags (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL
  )
  ''',
  '''
  CREATE TABLE book_tags (
    book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    tag_id TEXT NOT NULL REFERENCES tags(id) ON DELETE CASCADE,
    PRIMARY KEY (book_id, tag_id)
  )
  ''',
  'CREATE INDEX book_tags_tag ON book_tags(tag_id)',
  '''
  CREATE TABLE collections (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    position INTEGER NOT NULL DEFAULT 0
  )
  ''',
  '''
  CREATE TABLE collection_books (
    collection_id TEXT NOT NULL REFERENCES collections(id) ON DELETE CASCADE,
    book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    position INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (collection_id, book_id)
  )
  ''',
  '''
  CREATE TABLE book_subjects (
    book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    value TEXT NOT NULL,
    PRIMARY KEY (book_id, value)
  )
  ''',
  '''
  CREATE TABLE metadata_provenance (
    book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    field TEXT NOT NULL,
    source TEXT NOT NULL,
    confidence REAL,
    updated_at INTEGER NOT NULL,
    PRIMARY KEY (book_id, field)
  )
  ''',
  '''
  CREATE TABLE metadata_locks (
    book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    field TEXT NOT NULL,
    PRIMARY KEY (book_id, field)
  )
  ''',
  '''
  CREATE TABLE reading_state (
    book_id TEXT PRIMARY KEY REFERENCES books(id) ON DELETE CASCADE,
    position_json TEXT,
    resume_json TEXT,
    progress REAL NOT NULL DEFAULT 0,
    furthest_json TEXT,
    accounted_json TEXT,
    status TEXT NOT NULL DEFAULT 'unread',
    started_at INTEGER,
    finished_at INTEGER,
    abandoned_at INTEGER,
    last_read_at INTEGER
  )
  ''',
  '''
  CREATE TABLE read_throughs (
    id TEXT PRIMARY KEY,
    book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    ordinal INTEGER NOT NULL,
    started_at INTEGER,
    finished_at INTEGER,
    furthest_percent REAL NOT NULL DEFAULT 0
  )
  ''',
  '''
  CREATE TABLE book_notes (
    id TEXT PRIMARY KEY,
    book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    type TEXT NOT NULL,
    book_hash TEXT,
    meta_hash TEXT,
    cfi TEXT NOT NULL DEFAULT '',
    xpointer0 TEXT,
    xpointer1 TEXT,
    page INTEGER,
    text TEXT,
    style TEXT,
    color TEXT,
    note TEXT NOT NULL DEFAULT '',
    is_global INTEGER NOT NULL DEFAULT 0,
    ink_json TEXT,
    crosspoint_json TEXT,
    position_json TEXT,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    deleted_at INTEGER,
    raw_json TEXT NOT NULL DEFAULT '{}'
  )
  ''',
  'CREATE INDEX book_notes_book_type ON book_notes(book_id, type)',
  '''
  CREATE TABLE sessions (
    id TEXT PRIMARY KEY,
    book_id TEXT NOT NULL REFERENCES books(id),
    read_through_id TEXT NOT NULL REFERENCES read_throughs(id),
    started_at_utc INTEGER NOT NULL,
    ended_at_utc INTEGER,
    end_reason TEXT NOT NULL,
    active_seconds INTEGER NOT NULL,
    start_position TEXT,
    end_position TEXT,
    furthest_position TEXT,
    pages_read INTEGER NOT NULL DEFAULT 0,
    words_read INTEGER,
    jumps INTEGER NOT NULL DEFAULT 0,
    device TEXT,
    intervals_json TEXT,
    checkpoint_at_utc INTEGER,
    recovered INTEGER NOT NULL DEFAULT 0
  )
  ''',
  'CREATE INDEX sessions_book_time ON sessions(book_id, started_at_utc)',
  '''
  CREATE TABLE session_days (
    session_id TEXT NOT NULL REFERENCES sessions(id) ON DELETE CASCADE,
    date TEXT NOT NULL,
    active_seconds INTEGER NOT NULL,
    pages_read INTEGER NOT NULL DEFAULT 0,
    words_read INTEGER,
    PRIMARY KEY (session_id, date)
  )
  ''',
  'CREATE INDEX session_days_date ON session_days(date)',
  '''
  CREATE TABLE reading_days (
    date TEXT PRIMARY KEY,
    active_seconds INTEGER NOT NULL,
    pages_read INTEGER NOT NULL DEFAULT 0,
    words_read INTEGER,
    goal_kind TEXT NOT NULL,
    goal_value INTEGER NOT NULL,
    goal_met INTEGER NOT NULL DEFAULT 0
  )
  ''',
  '''
  CREATE TABLE book_stats (
    book_id TEXT PRIMARY KEY REFERENCES books(id) ON DELETE CASCADE,
    total_active_seconds INTEGER NOT NULL DEFAULT 0,
    session_count INTEGER NOT NULL DEFAULT 0,
    first_session_at INTEGER,
    last_session_at INTEGER,
    pages_read INTEGER NOT NULL DEFAULT 0,
    words_read INTEGER,
    pace_value REAL,
    pace_unit TEXT,
    estimated_finish_at INTEGER,
    finish_count INTEGER NOT NULL DEFAULT 0
  )
  ''',
  '''
  CREATE TABLE settings (
    key TEXT PRIMARY KEY,
    value_json TEXT NOT NULL
  )
  ''',
  '''
  CREATE TABLE book_settings (
    book_id TEXT PRIMARY KEY REFERENCES books(id) ON DELETE CASCADE,
    override_json TEXT NOT NULL,
    updated_at INTEGER NOT NULL
  )
  ''',
  '''
  CREATE TABLE soundtrack_plans (
    book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    spine_index INTEGER NOT NULL,
    fingerprint TEXT NOT NULL,
    chapter_title TEXT NOT NULL,
    chapter_length INTEGER NOT NULL,
    cues_json TEXT NOT NULL,
    provider TEXT NOT NULL,
    model TEXT NOT NULL,
    updated_at INTEGER NOT NULL,
    PRIMARY KEY (book_id, spine_index)
  )
  ''',
  '''
  CREATE TABLE book_search (
    book_id TEXT PRIMARY KEY REFERENCES books(id) ON DELETE CASCADE,
    text TEXT NOT NULL
  )
  ''',
  '''
  CREATE TABLE reading_events (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE,
    page INTEGER NOT NULL DEFAULT 1,
    start_time INTEGER NOT NULL,
    duration INTEGER NOT NULL,
    total_pages INTEGER NOT NULL DEFAULT 0,
    speed_json TEXT,
    session_id TEXT,
    UNIQUE(book_id, page, start_time)
  )
  ''',
  'CREATE INDEX reading_events_book_time ON reading_events(book_id, start_time)',
];
