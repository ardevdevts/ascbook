import 'package:uuid/uuid.dart';

import '../../core/db/app_database.dart';
import 'metadata_rules.dart';

/// Field provenance values from docs/03-library-and-metadata.md.
abstract final class MetadataSource {
  static const file = 'file';
  static const derived = 'derived';
  static const reader = 'reader';
  static const service = 'service';
}

/// Writes metadata fields with provenance and locks.
///
/// Reader values always win and lock the field. File and derived values never
/// overwrite a locked field. Precedence is per field.
class MetadataService {
  MetadataService(this._db);

  final AppDatabase _db;

  static const Map<String, String> _columnTypes = {
    'title': 'text',
    'subtitle': 'text',
    'sortTitle': 'text',
    'originalTitle': 'text',
    'language': 'text',
    'originalLanguage': 'text',
    'editionStatement': 'text',
    'credits': 'text',
    'publisher': 'text',
    'imprint': 'text',
    'publishDate': 'text',
    'publishDatePrecision': 'text',
    'editionDate': 'text',
    'publishPlace': 'text',
    'rights': 'text',
    'pageCountPrint': 'int',
    'wordCount': 'int',
    'pageCountFile': 'int',
    'audience': 'text',
    'ageRange': 'text',
    'gradeLevel': 'text',
    'seriesId': 'text',
    'seriesIndex': 'real',
    'seriesIndexDisplay': 'text',
    'seriesTotal': 'int',
    'seriesSource': 'text',
    'workId': 'text',
    'description': 'text',
    'rating': 'int',
    'review': 'text',
    'chapterCount': 'int',
    'fixedLayout': 'bool',
    'pageProgression': 'text',
    'textDirection': 'text',
    'coverPath': 'text',
    'coverSource': 'text',
    'coverUpdatedAt': 'int',
  };

  static final Map<String, String> _columnNames = {
    for (final key in _columnTypes.keys) key: _snakeCase(key),
  };

  static String _snakeCase(String name) => name.replaceAllMapped(
    RegExp(r'[A-Z]'),
    (m) => '_${m.group(0)!.toLowerCase()}',
  );

  static const _uuid = Uuid();

  static int _now() => DateTime.now().toUtc().millisecondsSinceEpoch;

  String _findOrCreateSeries(String name) {
    final existing = _db.raw.select(
      'SELECT id FROM series WHERE lower(name) = lower(?) LIMIT 1',
      [name],
    );
    if (existing.isNotEmpty) return existing.first['id'] as String;
    final id = _uuid.v4();
    _db.raw.execute('INSERT INTO series(id, name, sort_name) VALUES (?,?,?)', [
      id,
      name,
      sortTitle(name),
    ]);
    return id;
  }

  Object? _toDb(String field, Object? value) {
    final type = _columnTypes[field];
    if (value == null) return null;
    return switch (type) {
      'bool' => (value as bool) ? 1 : 0,
      'int' =>
        value is DateTime
            ? value.toUtc().millisecondsSinceEpoch
            : (value as num).toInt(),
      'text' => value is DateTime ? value.toUtc().toIso8601String() : '$value',
      _ => value,
    };
  }

  Map<String, String> provenance(String bookId) {
    final rows = _db.raw.select(
      'SELECT field, source FROM metadata_provenance WHERE book_id = ?',
      [bookId],
    );
    return {
      for (final row in rows) row['field'] as String: row['source'] as String,
    };
  }

  Set<String> lockedFields(String bookId) {
    final rows = _db.raw.select(
      'SELECT field FROM metadata_locks WHERE book_id = ?',
      [bookId],
    );
    return {for (final row in rows) row['field'] as String};
  }

  /// Reader edit: writes the value, records `reader`, and locks the field.
  void setReaderField(String bookId, String field, Object? value) {
    final column = field == 'seriesName' ? 'series_id' : _columnNames[field];
    if (column == null) {
      throw ArgumentError.value(field, 'field', 'Unknown metadata field');
    }
    final now = _now();
    _db.transaction(() {
      final Object? dbValue;
      if (field == 'seriesName') {
        final name = cleanText(value as String?);
        dbValue = name == null ? null : _findOrCreateSeries(name);
      } else if (field == 'language') {
        dbValue = normalizeLanguage(value as String?);
      } else if (field == 'sortTitle' && value is String) {
        dbValue = sortTitle(value);
      } else {
        dbValue = _toDb(field, value);
      }
      _db.raw.execute(
        'UPDATE books SET $column = ?, metadata_updated_at = ? WHERE id = ?',
        [dbValue, now, bookId],
      );
      _recordProvenance(bookId, field, MetadataSource.reader, now);
      _db.raw.execute(
        'INSERT OR IGNORE INTO metadata_locks(book_id, field) VALUES (?, ?)',
        [bookId, field],
      );
      if (field == 'title' || field == 'language') {
        _rebuildSortTitle(bookId, now);
      }
    });
  }

  /// Records that the reader set [field], without writing a column.
  ///
  /// Used for value sets stored in their own tables, such as authors.
  void markReaderField(String bookId, String field) {
    final now = _now();
    _recordProvenance(bookId, field, MetadataSource.reader, now);
    _db.raw.execute(
      'INSERT OR IGNORE INTO metadata_locks(book_id, field) VALUES (?, ?)',
      [bookId, field],
    );
  }

  void unlockField(String bookId, String field) {
    _db.transaction(() {
      _db.raw.execute(
        'DELETE FROM metadata_locks WHERE book_id = ? AND field = ?',
        [bookId, field],
      );
      // Without the lock, automatic sources may update the field again.
      _db.raw.execute(
        'UPDATE metadata_provenance SET source = ? '
        'WHERE book_id = ? AND field = ? AND source = ?',
        [MetadataSource.derived, bookId, field, MetadataSource.reader],
      );
    });
  }

  /// Unlocks every reader-set field for one book.
  void unlockAllFields(String bookId) {
    _db.transaction(() {
      _db.raw.execute('DELETE FROM metadata_locks WHERE book_id = ?', [bookId]);
      _db.raw.execute(
        'UPDATE metadata_provenance SET source = ? '
        'WHERE book_id = ? AND source = ?',
        [MetadataSource.derived, bookId, MetadataSource.reader],
      );
    });
  }

  /// File metadata on import or file replacement. Skips locked/reader fields.
  void setFileFields(
    String bookId,
    Map<String, Object?> fields, {
    bool replace = false,
  }) {
    final locked = lockedFields(bookId);
    final now = _now();
    final updates = <String>[];
    final values = <Object?>[];
    final provenanceWrites = <MapEntry<String, String>>[];
    for (final entry in fields.entries) {
      final field = entry.key;
      final column = _columnNames[field];
      if (column == null) continue;
      if (locked.contains(field)) continue;
      if (entry.value == null && !replace) continue;
      updates.add('$column = ?');
      values.add(_toDb(field, entry.value));
      provenanceWrites.add(MapEntry(field, MetadataSource.file));
    }
    if (updates.isEmpty) return;
    _db.transaction(() {
      _db.raw.execute(
        'UPDATE books SET ${updates.join(', ')}, metadata_updated_at = ? '
        'WHERE id = ?',
        [...values, now, bookId],
      );
      for (final p in provenanceWrites) {
        _recordProvenance(bookId, p.key, p.value, now);
      }
      _rebuildSortTitle(bookId, now);
    });
  }

  /// Derived values fill gaps only: never replace reader or file values.
  void setDerivedFields(String bookId, Map<String, Object?> fields) {
    final locked = lockedFields(bookId);
    final current = provenance(bookId);
    final now = _now();
    final updates = <String>[];
    final values = <Object?>[];
    final provenanceWrites = <String>[];
    for (final entry in fields.entries) {
      final field = entry.key;
      final column = _columnNames[field];
      if (column == null || entry.value == null) continue;
      if (locked.contains(field)) continue;
      final source = current[field];
      if (source == MetadataSource.reader || source == MetadataSource.file) {
        continue;
      }
      updates.add('$column = COALESCE($column, ?)');
      values.add(_toDb(field, entry.value));
      provenanceWrites.add(field);
    }
    if (updates.isEmpty) return;
    _db.transaction(() {
      _db.raw.execute(
        'UPDATE books SET ${updates.join(', ')}, metadata_updated_at = ? '
        'WHERE id = ?',
        [...values, now, bookId],
      );
      for (final field in provenanceWrites) {
        _recordProvenance(bookId, field, MetadataSource.derived, now);
      }
      _rebuildSortTitle(bookId, now);
    });
  }

  void _rebuildSortTitle(String bookId, int now) {
    final rows = _db.raw.select(
      'SELECT title, language FROM books WHERE id = ?',
      [bookId],
    );
    if (rows.isEmpty) return;
    final row = rows.first;
    final locked = lockedFields(bookId);
    if (locked.contains('sortTitle')) return;
    final key = sortTitle(
      row['title'] as String,
      language: row['language'] as String? ?? 'und',
    );
    _db.raw.execute(
      'UPDATE books SET sort_title = ?, metadata_updated_at = ? WHERE id = ?',
      [key, now, bookId],
    );
  }

  void _recordProvenance(String bookId, String field, String source, int now) {
    _db.raw.execute(
      'INSERT INTO metadata_provenance(book_id, field, source, confidence, '
      'updated_at) VALUES (?, ?, ?, NULL, ?) '
      'ON CONFLICT(book_id, field) DO UPDATE SET source = excluded.source, '
      'updated_at = excluded.updated_at',
      [bookId, field, source, now],
    );
  }

  /// Refreshes file-derived fields after replacing a file, keeping reader
  /// edits and reading state.
  void refreshFromFile(String bookId, Map<String, Object?> fields) {
    setFileFields(bookId, fields, replace: true);
  }

  /// Renames an author across every book (FR-MET-10).
  void renameAuthor(String authorId, String newName) {
    final name = cleanText(newName);
    if (name == null) return;
    _db.transaction(() {
      _db.raw.execute(
        'UPDATE authors SET name = ?, sort_name = ? WHERE id = ?',
        [name, authorSortName(name), authorId],
      );
      _rebuildSearchRowsForAuthor(authorId);
    });
  }

  /// Merges [sourceId] into [targetId] across every book, then removes source.
  void mergeAuthors(String sourceId, String targetId) {
    if (sourceId == targetId) return;
    _db.transaction(() {
      _db.raw.execute(
        'INSERT OR IGNORE INTO book_authors(book_id, author_id, role, position) '
        'SELECT book_id, ?, role, position FROM book_authors '
        'WHERE author_id = ?',
        [targetId, sourceId],
      );
      _db.raw.execute('DELETE FROM book_authors WHERE author_id = ?', [
        sourceId,
      ]);
      _db.raw.execute('DELETE FROM authors WHERE id = ?', [sourceId]);
      _db.raw.execute('DELETE FROM book_search');
      _rebuildAllSearchRows();
    });
  }

  void _rebuildSearchRowsForAuthor(String authorId) {
    final rows = _db.raw.select(
      'SELECT book_id FROM book_authors WHERE author_id = ?',
      [authorId],
    );
    for (final row in rows) {
      rebuildSearchRow(row['book_id'] as String);
    }
  }

  void _rebuildAllSearchRows() {
    final rows = _db.raw.select(
      'SELECT id FROM books WHERE deleted_at IS NULL',
    );
    for (final row in rows) {
      rebuildSearchRow(row['id'] as String);
    }
  }

  /// Rebuilds the denormalized search text for one book.
  void rebuildSearchRow(String bookId) {
    final book = _db.raw.select(
      'SELECT title, subtitle, series_id FROM books WHERE id = ?',
      [bookId],
    );
    if (book.isEmpty) return;
    final row = book.first;
    final parts = <String>[
      row['title'] as String? ?? '',
      row['subtitle'] as String? ?? '',
    ];
    final authors = _db.raw.select(
      'SELECT a.name FROM authors a JOIN book_authors ba ON ba.author_id = a.id '
      'WHERE ba.book_id = ?',
      [bookId],
    );
    parts.addAll(authors.map((r) => r['name'] as String? ?? ''));
    final seriesId = row['series_id'] as String?;
    if (seriesId != null) {
      final series = _db.raw.select('SELECT name FROM series WHERE id = ?', [
        seriesId,
      ]);
      if (series.isNotEmpty) parts.add(series.first['name'] as String? ?? '');
    }
    final tags = _db.raw.select(
      'SELECT t.name FROM tags t JOIN book_tags bt ON bt.tag_id = t.id '
      'WHERE bt.book_id = ?',
      [bookId],
    );
    parts.addAll(tags.map((r) => r['name'] as String? ?? ''));
    final text = parts
        .join(' ')
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    _db.raw.execute(
      'INSERT INTO book_search(book_id, text) VALUES (?, ?) '
      'ON CONFLICT(book_id) DO UPDATE SET text = excluded.text',
      [bookId, text],
    );
  }
}
