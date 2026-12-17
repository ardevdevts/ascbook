import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../core/db/app_database.dart';
import '../metadata/book_metadata.dart';
import '../metadata/metadata_rules.dart';
import '../metadata/metadata_service.dart';
import 'book_record.dart';

/// SQLite-backed library and metadata persistence.
class LibraryRepository {
  LibraryRepository(this._db) : metadata = MetadataService(_db);

  final AppDatabase _db;
  final MetadataService metadata;

  static const _uuid = Uuid();

  int _now() => DateTime.now().toUtc().millisecondsSinceEpoch;

  int? _toMs(DateTime? value) => value?.toUtc().millisecondsSinceEpoch;

  DateTime? _fromMs(Object? value) {
    if (value == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(value as int, isUtc: true)
        .toLocal();
  }

  /// Inserts a newly imported book with authors, identifiers, subjects,
  /// provenance, reading state, and a search row in one transaction.
  void insertBook(BookRecord record, {ProbedBook? probed}) {
    final now = _now();
    final meta = probed?.metadata;
    final language = normalizeLanguage(record.language);
    final publishedYear = record.publishedYear;
    final publishDate = publishedYear == null ? null : '$publishedYear';
    final title = cleanText(record.title) ?? fallbackTitle(record.originalFileName);
    final authorNames = [
      for (final a in record.authors)
        if (cleanText(a) != null) cleanText(a)!,
    ];
    final seriesName = cleanText(record.seriesName) ??
        cleanText(meta?.seriesName);
    final seriesIndex = meta?.seriesIndex ?? double.tryParse(record.seriesPosition ?? '');
    final seriesDisplay = cleanText(record.seriesPosition);

    _db.transaction(() {
      String? seriesId;
      if (seriesName != null) {
        seriesId = _findOrCreateSeries(seriesName);
      }

      _db.raw.execute(
        'INSERT INTO books ('
        'id, fingerprint, format, file_name, file_path, file_size, added_at, '
        'drm, encryption, readable, title, subtitle, sort_title, '
        'original_title, language, publisher, publish_date, '
        'publish_date_precision, word_count, page_count_file, '
        'series_id, series_index, series_index_display, series_source, '
        'description, cover_path, cover_source, cover_updated_at, '
        'metadata_updated_at, last_read_at, progress_percent'
        ') VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)',
        [
          record.id,
          record.sha256,
          record.format.name,
          record.originalFileName,
          record.fileRelativePath,
          record.fileSizeBytes,
          _toMs(record.addedAt) ?? now,
          'none',
          'none',
          1,
          title,
          cleanText(record.subtitle),
          sortTitle(title, language: language),
          cleanText(meta?.originalTitle),
          language,
          cleanText(record.publisher),
          publishDate,
          publishedYear == null ? null : 'year',
          record.wordCount,
          record.pageCount,
          seriesId,
          seriesIndex,
          seriesDisplay,
          'file',
          cleanText(record.description),
          record.coverRelativePath,
          probed?.cover?.source ?? 'placeholder',
          record.coverRelativePath == null ? null : now,
          now,
          null,
          0.0,
        ],
      );

      for (var i = 0; i < authorNames.length; i++) {
        final authorId = _findOrCreateAuthor(authorNames[i]);
        _db.raw.execute(
          'INSERT OR IGNORE INTO book_authors(book_id, author_id, role, position) '
          'VALUES (?,?,?,?)',
          [record.id, authorId, 'author', i],
        );
      }

      final identifiers = <BookIdentifier>[
        ...?meta?.identifiers,
        if (record.isbn != null && normalizeIdentifier(record.isbn!).isNotEmpty)
          BookIdentifier(
            scheme: identifierScheme(null, record.isbn!),
            value: record.isbn!,
            normalized: normalizeIdentifier(record.isbn!),
          ),
      ];
      for (final identifier in identifiers) {
        _db.raw.execute(
          'INSERT OR IGNORE INTO identifiers(book_id, scheme, value, normalized, '
          'is_valid) VALUES (?,?,?,?,?)',
          [
            record.id,
            identifier.scheme,
            identifier.value,
            identifier.normalized,
            identifier.isValid == null ? null : (identifier.isValid! ? 1 : 0),
          ],
        );
      }

      for (final subject in meta?.subjects ?? const <String>[]) {
        _db.raw.execute(
          'INSERT OR IGNORE INTO book_subjects(book_id, value) VALUES (?,?)',
          [record.id, subject],
        );
      }

      final provenance = <String, String>{
        'title': 'file',
        if (cleanText(record.subtitle) != null) 'subtitle': 'file',
        if (authorNames.isNotEmpty) 'authors': 'file',
        if (cleanText(record.publisher) != null) 'publisher': 'file',
        if (record.language != null) 'language': 'file',
        if (publishDate != null) 'publishDate': 'file',
        if (cleanText(record.description) != null) 'description': 'file',
        if (seriesName != null) 'seriesName': 'file',
        if (identifiers.isNotEmpty) 'identifiers': 'file',
        if ((meta?.subjects ?? const []).isNotEmpty) 'subjects': 'file',
        if (record.wordCount != null) 'wordCount': 'derived',
        if (record.pageCount != null) 'pageCountFile': 'derived',
        if (record.coverRelativePath != null) 'cover': 'derived',
      };
      for (final entry in provenance.entries) {
        _db.raw.execute(
          'INSERT OR REPLACE INTO metadata_provenance(book_id, field, source, '
          'confidence, updated_at) VALUES (?,?,?,NULL,?)',
          [record.id, entry.key, entry.value, now],
        );
      }

      _db.raw.execute(
        'INSERT INTO reading_state(book_id, position_json, resume_json, '
        'progress, status, last_read_at) VALUES (?,?,?,?,?,?)',
        [
          record.id,
          record.positionJson == null ? null : jsonEncode(record.positionJson),
          record.positionJson == null ? null : jsonEncode(record.positionJson),
          record.progress.clamp(0.0, 1.0),
          record.progress > 0 ? 'reading' : 'unread',
          _toMs(record.lastOpenedAt),
        ],
      );

      metadata.rebuildSearchRow(record.id);
    });
  }

  String _findOrCreateAuthor(String name) {
    final existing = _db.raw.select(
      'SELECT id FROM authors WHERE lower(name) = lower(?) LIMIT 1',
      [name],
    );
    if (existing.isNotEmpty) return existing.first['id'] as String;
    final id = _uuid.v4();
    _db.raw.execute(
      'INSERT INTO authors(id, name, sort_name) VALUES (?,?,?)',
      [id, name, authorSortName(name)],
    );
    return id;
  }

  String _findOrCreateSeries(String name) {
    final existing = _db.raw.select(
      'SELECT id FROM series WHERE lower(name) = lower(?) LIMIT 1',
      [name],
    );
    if (existing.isNotEmpty) return existing.first['id'] as String;
    final id = _uuid.v4();
    _db.raw.execute(
      'INSERT INTO series(id, name, sort_name) VALUES (?,?,?)',
      [id, name, sortTitle(name)],
    );
    return id;
  }

  /// Active (not soft-deleted) books as the UI view model.
  List<BookRecord> loadBooks() {
    final rows = _db.raw.select(
      'SELECT b.*, r.position_json, r.progress AS state_progress, '
      's.name AS series_name '
      'FROM books b '
      'LEFT JOIN reading_state r ON r.book_id = b.id '
      'LEFT JOIN series s ON s.id = b.series_id '
      'WHERE b.deleted_at IS NULL '
      'ORDER BY b.added_at ASC',
    );
    final authorRows = _db.raw.select(
      'SELECT ba.book_id, a.name FROM book_authors ba '
      'JOIN authors a ON a.id = ba.author_id '
      'ORDER BY ba.position ASC',
    );
    final authorsByBook = <String, List<String>>{};
    for (final row in authorRows) {
      authorsByBook
          .putIfAbsent(row['book_id'] as String, () => [])
          .add(row['name'] as String);
    }
    final identifiers = _db.raw.select(
      'SELECT book_id, value FROM identifiers '
      'WHERE scheme IN (\'isbn13\', \'isbn10\') ORDER BY scheme = \'isbn13\' DESC',
    );
    final isbnByBook = <String, String>{};
    for (final row in identifiers) {
      isbnByBook.putIfAbsent(
        row['book_id'] as String,
        () => row['value'] as String,
      );
    }

    return [
      for (final row in rows)
        _recordFromRow(
          row,
          authors: authorsByBook[row['id'] as String] ?? const [],
          isbn: isbnByBook[row['id'] as String],
        ),
    ];
  }

  BookRecord _recordFromRow(
    dynamic row, {
    required List<String> authors,
    String? isbn,
  }) {
    final read = _db.raw.select(
      'SELECT position_json FROM reading_state WHERE book_id = ?',
      [row['id']],
    );
    Map<String, Object?>? position;
    final positionRaw = row['position_json'] as String? ??
        (read.isEmpty ? null : read.first['position_json'] as String?);
    if (positionRaw != null) {
      try {
        position = (jsonDecode(positionRaw) as Map<String, dynamic>)
            .cast<String, Object?>();
      } on Object {
        position = null;
      }
    }
    final publishDate = row['publish_date'] as String?;
    final year = publishDate == null
        ? null
        : int.tryParse(publishDate.split('-').first);
    final progress = (row['state_progress'] as num?)?.toDouble() ??
        (row['progress_percent'] as num?)?.toDouble() ??
        0;
    return BookRecord(
      id: row['id'] as String,
      title: row['title'] as String,
      subtitle: row['subtitle'] as String?,
      authors: authors,
      publisher: row['publisher'] as String?,
      language: row['language'] as String?,
      publishedYear: year,
      description: row['description'] as String?,
      seriesName: row['series_name'] as String?,
      seriesPosition: row['series_index_display'] as String?,
      isbn: isbn,
      format: BookFormatX.fromName(row['format'] as String? ?? 'epub'),
      fileRelativePath: row['file_path'] as String,
      coverRelativePath: row['cover_path'] as String?,
      originalFileName: row['file_name'] as String,
      fileSizeBytes: (row['file_size'] as num).toInt(),
      sha256: row['fingerprint'] as String,
      wordCount: row['word_count'] as int?,
      pageCount: row['page_count_file'] as int?,
      addedAt: _fromMs(row['added_at']) ?? DateTime.now(),
      lastOpenedAt: _fromMs(row['last_read_at']),
      progress: progress.clamp(0.0, 1.0).toDouble(),
      positionJson: position,
    );
  }

  /// Updates progress, position, and last-opened time for a book.
  void updateProgress(BookRecord record) {
    final now = _now();
    final opened = _toMs(record.lastOpenedAt) ?? now;
    final progress = record.progress.clamp(0.0, 1.0).toDouble();
    final position = record.positionJson == null
        ? null
        : jsonEncode(record.positionJson);
    _db.transaction(() {
      _db.raw.execute(
        'UPDATE books SET progress_percent = ?, last_read_at = ? WHERE id = ?',
        [progress, opened, record.id],
      );
      _db.raw.execute(
        'UPDATE reading_state SET progress = ?, position_json = ?, '
        'resume_json = ?, last_read_at = ?, '
        'status = CASE WHEN status = \'unread\' AND ? > 0 THEN \'reading\' '
        'ELSE status END WHERE book_id = ?',
        [progress, position, position, opened, progress, record.id],
      );
    });
  }

  bool containsFingerprint(String fingerprint) {
    if (fingerprint.isEmpty) return false;
    final rows = _db.raw.select(
      'SELECT 1 FROM books WHERE fingerprint = ? AND deleted_at IS NULL LIMIT 1',
      [fingerprint],
    );
    return rows.isNotEmpty;
  }

  /// Soft-deletes a book: the row and stats stay for a later re-import.
  void softDeleteBook(String bookId) {
    _db.transaction(() {
      _db.raw.execute(
        'UPDATE books SET deleted_at = ? WHERE id = ?',
        [_now(), bookId],
      );
      _db.raw.execute('DELETE FROM book_search WHERE book_id = ?', [bookId]);
    });
  }

  /// Removes the book and all its data (the "discard stats" choice).
  void hardDeleteBook(String bookId) {
    _db.raw.execute('DELETE FROM books WHERE id = ?', [bookId]);
  }

  /// Restores a soft-deleted book with the same fingerprint (re-import).
  String? restoreDeletedByFingerprint(String fingerprint) {
    final rows = _db.raw.select(
      'SELECT id FROM books WHERE fingerprint = ? AND deleted_at IS NOT NULL '
      'ORDER BY deleted_at DESC LIMIT 1',
      [fingerprint],
    );
    if (rows.isEmpty) return null;
    final id = rows.first['id'] as String;
    _db.raw.execute('UPDATE books SET deleted_at = NULL WHERE id = ?', [id]);
    metadata.rebuildSearchRow(id);
    return id;
  }

  // ---- Tags (FR-MET-12) ----

  List<({String id, String name, int count})> listTags() {
    final rows = _db.raw.select(
      'SELECT t.id, t.name, COUNT(bt.book_id) AS count FROM tags t '
      'LEFT JOIN book_tags bt ON bt.tag_id = t.id '
      'LEFT JOIN books b ON b.id = bt.book_id AND b.deleted_at IS NULL '
      'GROUP BY t.id ORDER BY t.name COLLATE NOCASE',
    );
    return [
      for (final row in rows)
        (
          id: row['id'] as String,
          name: row['name'] as String,
          count: (row['count'] as num).toInt(),
        ),
    ];
  }

  String createTag(String name) {
    final cleaned = cleanText(name);
    if (cleaned == null) throw ArgumentError.value(name, 'name');
    final existing = _db.raw.select(
      'SELECT id FROM tags WHERE lower(name) = lower(?) LIMIT 1',
      [cleaned],
    );
    if (existing.isNotEmpty) return existing.first['id'] as String;
    final id = _uuid.v4();
    _db.raw.execute('INSERT INTO tags(id, name) VALUES (?,?)', [id, cleaned]);
    return id;
  }

  void renameTag(String tagId, String newName) {
    final cleaned = cleanText(newName);
    if (cleaned == null) return;
    _db.transaction(() {
      _db.raw.execute('UPDATE tags SET name = ? WHERE id = ?', [
        cleaned,
        tagId,
      ]);
      _rebuildSearchForTag(tagId);
    });
  }

  /// Merges [sourceId] into [targetId], then deletes the source tag.
  void mergeTags(String sourceId, String targetId) {
    if (sourceId == targetId) return;
    _db.transaction(() {
      _db.raw.execute(
        'INSERT OR IGNORE INTO book_tags(book_id, tag_id) '
        'SELECT book_id, ? FROM book_tags WHERE tag_id = ?',
        [targetId, sourceId],
      );
      _db.raw.execute('DELETE FROM book_tags WHERE tag_id = ?', [sourceId]);
      _db.raw.execute('DELETE FROM tags WHERE id = ?', [sourceId]);
      _rebuildSearchForTag(targetId);
    });
  }

  void deleteTag(String tagId) {
    _db.transaction(() {
      _rebuildSearchForTag(tagId);
      _db.raw.execute('DELETE FROM tags WHERE id = ?', [tagId]);
    });
  }

  void _rebuildSearchForTag(String tagId) {
    final rows = _db.raw.select(
      'SELECT book_id FROM book_tags WHERE tag_id = ?',
      [tagId],
    );
    for (final row in rows) {
      metadata.rebuildSearchRow(row['book_id'] as String);
    }
  }

  void setBookTags(String bookId, Iterable<String> tagNames) {
    final ids = <String>{
      for (final name in tagNames)
        if (cleanText(name) != null) createTag(name),
    };
    _db.transaction(() {
      _db.raw.execute('DELETE FROM book_tags WHERE book_id = ?', [bookId]);
      for (final id in ids) {
        _db.raw.execute(
          'INSERT OR IGNORE INTO book_tags(book_id, tag_id) VALUES (?,?)',
          [bookId, id],
        );
      }
      metadata.rebuildSearchRow(bookId);
    });
  }

  // ---- Collections (FR-LIB-06) ----

  List<({String id, String name, int position})> listCollections() {
    final rows = _db.raw.select(
      'SELECT id, name, position FROM collections ORDER BY position ASC',
    );
    return [
      for (final row in rows)
        (
          id: row['id'] as String,
          name: row['name'] as String,
          position: (row['position'] as num).toInt(),
        ),
    ];
  }

  String createCollection(String name) {
    final cleaned = cleanText(name);
    if (cleaned == null) throw ArgumentError.value(name, 'name');
    final rows = _db.raw.select('SELECT COALESCE(MAX(position), -1) + 1 AS p FROM collections');
    final position = (rows.first['p'] as num).toInt();
    final id = _uuid.v4();
    _db.raw.execute(
      'INSERT INTO collections(id, name, position) VALUES (?,?,?)',
      [id, cleaned, position],
    );
    return id;
  }

  void renameCollection(String id, String newName) {
    final cleaned = cleanText(newName);
    if (cleaned == null) return;
    _db.raw.execute('UPDATE collections SET name = ? WHERE id = ?', [
      cleaned,
      id,
    ]);
  }

  void reorderCollections(List<String> idsInOrder) {
    _db.transaction(() {
      for (var i = 0; i < idsInOrder.length; i++) {
        _db.raw.execute(
          'UPDATE collections SET position = ? WHERE id = ?',
          [i, idsInOrder[i]],
        );
      }
    });
  }

  void deleteCollection(String id) {
    _db.raw.execute('DELETE FROM collections WHERE id = ?', [id]);
  }

  void addBookToCollection(String collectionId, String bookId) {
    final rows = _db.raw.select(
      'SELECT COALESCE(MAX(position), -1) + 1 AS p FROM collection_books '
      'WHERE collection_id = ?',
      [collectionId],
    );
    _db.raw.execute(
      'INSERT OR IGNORE INTO collection_books(collection_id, book_id, position) '
      'VALUES (?,?,?)',
      [collectionId, bookId, (rows.first['p'] as num).toInt()],
    );
  }

  void removeBookFromCollection(String collectionId, String bookId) {
    _db.raw.execute(
      'DELETE FROM collection_books WHERE collection_id = ? AND book_id = ?',
      [collectionId, bookId],
    );
  }

  // ---- Settings ----

  String? getSetting(String key) {
    final rows = _db.raw.select('SELECT value_json FROM settings WHERE key = ?', [key]);
    return rows.isEmpty ? null : rows.first['value_json'] as String;
  }

  void setSetting(String key, String valueJson) {
    _db.raw.execute(
      'INSERT INTO settings(key, value_json) VALUES (?,?) '
      'ON CONFLICT(key) DO UPDATE SET value_json = excluded.value_json',
      [key, valueJson],
    );
  }

  String? getBookSettings(String bookId) {
    final rows = _db.raw.select(
      'SELECT override_json FROM book_settings WHERE book_id = ?',
      [bookId],
    );
    return rows.isEmpty ? null : rows.first['override_json'] as String;
  }

  void setBookSettings(String bookId, Map<String, Object?> overrides) {
    _db.raw.execute(
      'INSERT INTO book_settings(book_id, override_json, updated_at) '
      'VALUES (?,?,?) ON CONFLICT(book_id) DO UPDATE SET '
      'override_json = excluded.override_json, updated_at = excluded.updated_at',
      [bookId, jsonEncode(overrides), _now()],
    );
  }

  // ---- Search (FR-LIB-04) ----

  List<String> searchBookIds(String query, {int limit = 100}) {
    final term = query.trim().toLowerCase();
    if (term.isEmpty) return const [];
    final rows = _db.raw.select(
      'SELECT s.book_id FROM book_search s '
      'JOIN books b ON b.id = s.book_id AND b.deleted_at IS NULL '
      'WHERE s.text LIKE ? LIMIT ?',
      ['%$term%', limit],
    );
    return [for (final row in rows) row['book_id'] as String];
  }
}
