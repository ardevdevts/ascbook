import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../core/db/app_database.dart';
import '../annotations/book_note.dart';
import '../metadata/book_metadata.dart';
import '../metadata/metadata_rules.dart';
import '../metadata/metadata_service.dart';
import '../soundtrack/soundtrack_models.dart';
import '../stats/reading_stats.dart';
import '../stats/reading_stats_event.dart';
import 'book_details.dart';
import 'book_record.dart';
import 'reading_status.dart';

/// SQLite-backed library and metadata persistence.
class LibraryRepository implements SoundtrackPlanStore, SoundtrackTrackStore {
  LibraryRepository(this._db) : metadata = MetadataService(_db);

  final AppDatabase _db;
  final MetadataService metadata;

  AppDatabase get database => _db;

  static const _uuid = Uuid();

  int _now() => DateTime.now().toUtc().millisecondsSinceEpoch;

  int? _toMs(DateTime? value) => value?.toUtc().millisecondsSinceEpoch;

  DateTime? _fromMs(Object? value) {
    if (value == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(
      value as int,
      isUtc: true,
    ).toLocal();
  }

  /// Inserts a newly imported book with authors, identifiers, subjects,
  /// provenance, reading state, and a search row in one transaction.
  void insertBook(BookRecord record, {ProbedBook? probed}) {
    final now = _now();
    final meta = probed?.metadata;
    final language = normalizeLanguage(record.language);
    final publishedYear = record.publishedYear;
    final publishDate = publishedYear == null ? null : '$publishedYear';
    final title =
        cleanText(record.title) ?? fallbackTitle(record.originalFileName);
    final authorNames = [
      for (final a in record.authors)
        if (cleanText(a) != null) cleanText(a)!,
    ];
    final seriesName =
        cleanText(record.seriesName) ?? cleanText(meta?.seriesName);
    final seriesIndex =
        meta?.seriesIndex ?? double.tryParse(record.seriesPosition ?? '');
    final seriesDisplay = cleanText(record.seriesPosition);
    final progress = record.progress.clamp(0.0, 1.0).toDouble();
    final status = automaticStatusForProgress(progress, 'unread');
    final startedAt = status == 'reading' || status == 'finished' ? now : null;
    final finishedAt = status == 'finished' ? now : null;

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
          seriesName == null
              ? 'derived'
              : (cleanText(meta?.seriesName) != null ? 'file' : 'derived'),
          cleanText(record.description),
          record.coverRelativePath,
          probed?.cover?.source ?? 'placeholder',
          record.coverRelativePath == null ? null : now,
          now,
          _toMs(record.lastOpenedAt),
          progress,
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

      for (final name in meta?.collections ?? const <String>[]) {
        final collectionId = createCollection(name);
        _linkBookToCollection(collectionId, record.id);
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
        'progress, status, started_at, finished_at, last_read_at) '
        'VALUES (?,?,?,?,?,?,?,?)',
        [
          record.id,
          record.positionJson == null ? null : jsonEncode(record.positionJson),
          record.positionJson == null ? null : jsonEncode(record.positionJson),
          progress,
          status,
          startedAt,
          finishedAt,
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
    _db.raw.execute('INSERT INTO authors(id, name, sort_name) VALUES (?,?,?)', [
      id,
      name,
      authorSortName(name),
    ]);
    return id;
  }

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

  /// Active (not soft-deleted) books as the UI view model.
  List<BookRecord> loadBooks() {
    final rows = _db.raw.select(
      'SELECT b.id, b.title, b.subtitle, b.publisher, b.language, '
      'b.publish_date, b.description, b.series_index, b.series_index_display, '
      'b.format, b.file_path, b.cover_path, b.file_name, b.file_size, '
      'b.fingerprint, b.word_count, b.page_count_file, b.added_at, '
      'b.last_read_at, b.progress_percent, r.position_json, '
      'r.progress AS state_progress, r.status AS reading_status, '
      's.name AS series_name, '
      'CASE WHEN cb.book_id IS NOT NULL THEN 1 ELSE 0 END AS cloud_only '
      'FROM books b '
      'LEFT JOIN reading_state r ON r.book_id = b.id '
      'LEFT JOIN series s ON s.id = b.series_id '
      'LEFT JOIN sync_cloud_books cb ON cb.book_id = b.id '
      'WHERE b.deleted_at IS NULL '
      'ORDER BY b.added_at ASC',
    );
    final tagRows = _db.raw.select(
      'SELECT bt.book_id, t.name FROM book_tags bt '
      'JOIN tags t ON t.id = bt.tag_id '
      'ORDER BY t.name COLLATE NOCASE',
    );
    final tagsByBook = <String, List<String>>{};
    for (final row in tagRows) {
      tagsByBook
          .putIfAbsent(row['book_id'] as String, () => [])
          .add(row['name'] as String);
    }
    final collectionRows = _db.raw.select(
      'SELECT cb.book_id, cb.collection_id FROM collection_books cb '
      'JOIN books b ON b.id = cb.book_id AND b.deleted_at IS NULL',
    );
    final collectionsByBook = <String, List<String>>{};
    for (final row in collectionRows) {
      collectionsByBook
          .putIfAbsent(row['book_id'] as String, () => [])
          .add(row['collection_id'] as String);
    }
    final authorRows = _db.raw.select(
      'SELECT ba.book_id, a.name FROM book_authors ba '
      'JOIN authors a ON a.id = ba.author_id '
      "WHERE ba.role = 'author' "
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
          tags: tagsByBook[row['id'] as String] ?? const [],
          collectionIds: collectionsByBook[row['id'] as String] ?? const [],
        ),
    ];
  }

  BookRecord _recordFromRow(
    dynamic row, {
    required List<String> authors,
    String? isbn,
    List<String> tags = const [],
    List<String> collectionIds = const [],
  }) {
    Map<String, Object?>? position;
    final positionRaw = row['position_json'] as String?;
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
    final progress =
        (row['state_progress'] as num?)?.toDouble() ??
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
      seriesIndex: (row['series_index'] as num?)?.toDouble(),
      isbn: isbn,
      status: row['reading_status'] as String? ?? 'unread',
      tags: tags,
      collectionIds: collectionIds,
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
      cloudOnly: (row['cloud_only'] as num?)?.toInt() == 1,
    );
  }

  /// Updates progress, position, and last-opened time for a book.
  ///
  /// The status follows progress automatically: non-zero progress marks the
  /// book `reading`, full progress marks it `finished`, and zero progress
  /// leaves the current status unchanged. Returns the resulting status.
  String updateProgress(BookRecord record) {
    final now = _now();
    final opened = _toMs(record.lastOpenedAt) ?? now;
    final progress = record.progress.clamp(0.0, 1.0).toDouble();
    final position = record.positionJson == null
        ? null
        : jsonEncode(record.positionJson);
    late String status;
    _db.transaction(() {
      final rows = _db.raw.select(
        'SELECT status FROM reading_state WHERE book_id = ?',
        [record.id],
      );
      final currentStatus = rows.isEmpty
          ? 'unread'
          : rows.first['status'] as String? ?? 'unread';
      status = automaticStatusForProgress(progress, currentStatus);
      _db.raw.execute(
        'UPDATE books SET progress_percent = ?, last_read_at = ? WHERE id = ?',
        [progress, opened, record.id],
      );
      _db.raw.execute(
        'UPDATE reading_state SET progress = ?, position_json = ?, '
        'resume_json = ?, last_read_at = ?, status = ?, '
        'started_at = CASE WHEN ? IN (\'reading\', \'finished\') '
        'THEN COALESCE(started_at, ?) ELSE started_at END, '
        'finished_at = CASE WHEN ? = \'finished\' '
        'THEN COALESCE(finished_at, ?) '
        'WHEN ? = \'reading\' THEN NULL ELSE finished_at END, '
        'abandoned_at = CASE WHEN ? IN (\'reading\', \'finished\') '
        'THEN NULL ELSE abandoned_at END '
        'WHERE book_id = ?',
        [
          progress,
          position,
          position,
          opened,
          status,
          status,
          now,
          status,
          now,
          status,
          status,
          record.id,
        ],
      );
    });
    return status;
  }

  /// Sets the reading status of one book (`unread`, `reading`, `finished`,
  /// `abandoned`).
  void setReadingStatus(String bookId, String status) {
    if (!readingStatuses.contains(status)) return;
    final now = _now();
    switch (status) {
      case 'finished':
        _db.raw.execute(
          'UPDATE reading_state SET status = ?, '
          'started_at = COALESCE(started_at, ?), '
          'finished_at = COALESCE(finished_at, ?), abandoned_at = NULL '
          'WHERE book_id = ?',
          [status, now, now, bookId],
        );
      case 'reading':
        _db.transaction(() {
          _db.raw.execute(
            'UPDATE reading_state SET status = ?, '
            'started_at = COALESCE(started_at, ?), finished_at = NULL, '
            'abandoned_at = NULL, last_read_at = ? WHERE book_id = ?',
            [status, now, now, bookId],
          );
          _db.raw.execute('UPDATE books SET last_read_at = ? WHERE id = ?', [
            now,
            bookId,
          ]);
        });
      case 'unread':
        _db.raw.execute(
          'UPDATE reading_state SET status = ?, started_at = NULL, '
          'finished_at = NULL, abandoned_at = NULL WHERE book_id = ?',
          [status, bookId],
        );
      case 'abandoned':
        _db.raw.execute(
          'UPDATE reading_state SET status = ?, '
          'abandoned_at = COALESCE(abandoned_at, ?) WHERE book_id = ?',
          [status, now, bookId],
        );
    }
  }

  /// Marks `reading` books abandoned when they have gone [abandonedAfter]
  /// without reading. Returns the number of books whose status changed.
  int markAbandonedBooks({DateTime? now}) {
    final nowMs = _toMs(now ?? DateTime.now())!;
    final cutoff = nowMs - abandonedAfter.inMilliseconds;
    var changed = 0;
    _db.transaction(() {
      final rows = _db.raw.select(
        'SELECT r.book_id FROM reading_state r '
        'JOIN books b ON b.id = r.book_id AND b.deleted_at IS NULL '
        "WHERE r.status = 'reading' "
        'AND COALESCE(r.last_read_at, r.started_at) IS NOT NULL '
        'AND COALESCE(r.last_read_at, r.started_at) <= ?',
        [cutoff],
      );
      for (final row in rows) {
        _db.raw.execute(
          "UPDATE reading_state SET status = 'abandoned', "
          'abandoned_at = COALESCE(abandoned_at, ?) WHERE book_id = ?',
          [nowMs, row['book_id']],
        );
        changed++;
      }
    });
    return changed;
  }

  /// Counts shown in the delete-all-data confirmation (FR-DAT-03).
  ({int books, int sessions, int notes}) dataCounts() {
    int count(String sql) {
      final rows = _db.raw.select(sql);
      final value = rows.isEmpty ? null : rows.first.values.first;
      return (value as num?)?.toInt() ?? 0;
    }

    return (
      books: count('SELECT COUNT(*) FROM books'),
      sessions: count('SELECT COALESCE(SUM(session_count), 0) FROM book_stats'),
      notes: count('SELECT COUNT(*) FROM book_notes'),
    );
  }

  /// Ids of active books marked finished within a Unix-second range.
  Set<String> finishedBookIds({int? startTime, int? endTime}) {
    final clauses = ["r.status = 'finished'", 'r.finished_at IS NOT NULL'];
    final parameters = <Object?>[];
    if (startTime != null) {
      clauses.add('r.finished_at >= ?');
      parameters.add(startTime * 1000);
    }
    if (endTime != null) {
      clauses.add('r.finished_at < ?');
      parameters.add(endTime * 1000);
    }
    final rows = _db.raw.select(
      'SELECT r.book_id FROM reading_state r '
      'JOIN books b ON b.id = r.book_id AND b.deleted_at IS NULL '
      'WHERE ${clauses.join(' AND ')}',
      parameters,
    );
    return {for (final row in rows) row['book_id'] as String};
  }

  /// Distinct active books marked finished within a Unix-second range.
  int finishedBooksCount({int? startTime, int? endTime}) {
    final clauses = ["r.status = 'finished'", 'r.finished_at IS NOT NULL'];
    final parameters = <Object?>[];
    if (startTime != null) {
      clauses.add('r.finished_at >= ?');
      parameters.add(startTime * 1000);
    }
    if (endTime != null) {
      clauses.add('r.finished_at < ?');
      parameters.add(endTime * 1000);
    }
    final rows = _db.raw.select(
      'SELECT COUNT(*) AS count FROM reading_state r '
      'JOIN books b ON b.id = r.book_id AND b.deleted_at IS NULL '
      'WHERE ${clauses.join(' AND ')}',
      parameters,
    );
    return (rows.first['count'] as num).toInt();
  }

  /// Adds one author to a book, keeping the other authors and their roles.
  /// Returns false when the book already has that author (ignoring case).
  bool addAuthorToBook(String bookId, String name) {
    final cleaned = cleanText(name);
    if (cleaned == null) return false;
    final existing = _db.raw.select(
      'SELECT 1 FROM book_authors ba JOIN authors a ON a.id = ba.author_id '
      'WHERE ba.book_id = ? AND lower(a.name) = lower(?) LIMIT 1',
      [bookId, cleaned],
    );
    if (existing.isNotEmpty) return false;
    final authorId = _findOrCreateAuthor(cleaned);
    final rows = _db.raw.select(
      'SELECT COALESCE(MAX(position), -1) + 1 AS p FROM book_authors '
      'WHERE book_id = ?',
      [bookId],
    );
    _db.transaction(() {
      _db.raw.execute(
        'INSERT INTO book_authors(book_id, author_id, role, position) '
        'VALUES (?,?,?,?)',
        [bookId, authorId, 'author', (rows.first['p'] as num).toInt()],
      );
      metadata.markReaderField(bookId, 'authors');
      metadata.rebuildSearchRow(bookId);
    });
    return true;
  }

  /// Removes one author from a book by name (ignoring case).
  bool removeAuthorFromBook(String bookId, String name) {
    final rows = _db.raw.select(
      'SELECT ba.author_id FROM book_authors ba '
      'JOIN authors a ON a.id = ba.author_id '
      'WHERE ba.book_id = ? AND lower(a.name) = lower(?)',
      [bookId, name],
    );
    if (rows.isEmpty) return false;
    _db.transaction(() {
      for (final row in rows) {
        _db.raw.execute(
          'DELETE FROM book_authors WHERE book_id = ? AND author_id = ?',
          [bookId, row['author_id']],
        );
      }
      metadata.markReaderField(bookId, 'authors');
      metadata.rebuildSearchRow(bookId);
    });
    return true;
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
      _db.raw.execute('UPDATE books SET deleted_at = ? WHERE id = ?', [
        _now(),
        bookId,
      ]);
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

  /// Undoes a soft delete for one book.
  bool restoreBook(String bookId) {
    final rows = _db.raw.select(
      'SELECT id FROM books WHERE id = ? AND deleted_at IS NOT NULL',
      [bookId],
    );
    if (rows.isEmpty) return false;
    _db.raw.execute('UPDATE books SET deleted_at = NULL WHERE id = ?', [
      bookId,
    ]);
    metadata.rebuildSearchRow(bookId);
    return true;
  }

  // ---- Book details and reader metadata edits (FR-LIB-05, FR-MET-06) ----

  BookDetails? loadBookDetails(String bookId) {
    final rows = _db.raw.select(
      'SELECT b.*, s.name AS series_name, '
      'r.position_json, r.progress AS state_progress, '
      'r.status AS reading_status, r.started_at, r.finished_at, '
      'st.total_active_seconds, st.session_count, st.pages_read, '
      'st.first_session_at, st.last_session_at, st.finish_count, '
      'CASE WHEN cb.book_id IS NOT NULL THEN 1 ELSE 0 END AS cloud_only '
      'FROM books b '
      'LEFT JOIN series s ON s.id = b.series_id '
      'LEFT JOIN reading_state r ON r.book_id = b.id '
      'LEFT JOIN book_stats st ON st.book_id = b.id '
      'LEFT JOIN sync_cloud_books cb ON cb.book_id = b.id '
      'WHERE b.id = ?',
      [bookId],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;

    final authorRows = _db.raw.select(
      'SELECT a.id, a.name, a.sort_name, ba.role FROM book_authors ba '
      'JOIN authors a ON a.id = ba.author_id '
      'WHERE ba.book_id = ? ORDER BY ba.position ASC',
      [bookId],
    );
    final authors = [
      for (final a in authorRows)
        AuthorEntry(
          authorId: a['id'] as String,
          name: a['name'] as String,
          role: a['role'] as String? ?? 'author',
          sortName: a['sort_name'] as String?,
        ),
    ];

    final tagRows = _db.raw.select(
      'SELECT t.name FROM book_tags bt JOIN tags t ON t.id = bt.tag_id '
      'WHERE bt.book_id = ? ORDER BY t.name COLLATE NOCASE',
      [bookId],
    );
    final collectionRows = _db.raw.select(
      'SELECT c.id, c.name FROM collection_books cb '
      'JOIN collections c ON c.id = cb.collection_id '
      'WHERE cb.book_id = ? ORDER BY c.position ASC',
      [bookId],
    );
    final identifierRows = _db.raw.select(
      'SELECT scheme, value, is_valid FROM identifiers WHERE book_id = ? '
      "ORDER BY scheme IN ('isbn13','isbn10') DESC, scheme ASC",
      [bookId],
    );
    final subjectRows = _db.raw.select(
      'SELECT value FROM book_subjects WHERE book_id = ? ORDER BY value',
      [bookId],
    );
    final progress =
        (row['state_progress'] as num?)?.toDouble() ??
        (row['progress_percent'] as num?)?.toDouble() ??
        0;
    final publishDate = row['publish_date'] as String?;
    return BookDetails(
      id: row['id'] as String,
      title: row['title'] as String,
      subtitle: row['subtitle'] as String?,
      authors: authors,
      publisher: row['publisher'] as String?,
      language: row['language'] as String? ?? 'und',
      publishDate: publishDate,
      publishDatePrecision: row['publish_date_precision'] as String?,
      description: row['description'] as String?,
      seriesName: row['series_name'] as String?,
      seriesIndex: (row['series_index'] as num?)?.toDouble(),
      seriesIndexDisplay: row['series_index_display'] as String?,
      seriesTotal: (row['series_total'] as num?)?.toInt(),
      tags: [for (final t in tagRows) t['name'] as String],
      collections: [
        for (final c in collectionRows)
          CollectionRef(id: c['id'] as String, name: c['name'] as String),
      ],
      identifiers: [
        for (final i in identifierRows)
          IdentifierRef(
            scheme: i['scheme'] as String,
            value: i['value'] as String,
            isValid: i['is_valid'] == null ? null : (i['is_valid'] as int) == 1,
          ),
      ],
      subjects: [for (final s in subjectRows) s['value'] as String],
      provenance: metadata.provenance(bookId),
      locks: metadata.lockedFields(bookId),
      format: row['format'] as String? ?? 'epub',
      originalFileName: row['file_name'] as String,
      fileRelativePath: row['file_path'] as String,
      coverRelativePath: row['cover_path'] as String?,
      fileSizeBytes: (row['file_size'] as num).toInt(),
      addedAt: _fromMs(row['added_at']) ?? DateTime.now(),
      lastReadAt: _fromMs(row['last_read_at']),
      progress: progress.clamp(0.0, 1.0).toDouble(),
      status: row['reading_status'] as String? ?? 'unread',
      pageCount: (row['page_count_file'] as num?)?.toInt(),
      wordCount: (row['word_count'] as num?)?.toInt(),
      totalActiveSeconds: (row['total_active_seconds'] as num?)?.toInt(),
      sessionCount: (row['session_count'] as num?)?.toInt(),
      startedAt: _fromMs(row['started_at']),
      finishedAt: _fromMs(row['finished_at']),
      pagesRead: (row['pages_read'] as num?)?.toInt(),
      firstSessionAt: _fromMs(row['first_session_at']),
      lastSessionAt: _fromMs(row['last_session_at']),
      finishCount: (row['finish_count'] as num?)?.toInt(),
      cloudOnly: (row['cloud_only'] as num?)?.toInt() == 1,
    );
  }

  /// Saves reader edits to the core metadata fields (FR-MET-06).
  ///
  /// Only changed fields are written, and each becomes `reader` provenance and
  /// locked, so later automatic updates cannot overwrite the reader's edits.
  void saveReaderMetadata(String bookId, BookMetadataEdits edits) {
    final current = loadBookDetails(bookId);
    if (current == null) return;
    final title =
        cleanText(edits.title) ?? fallbackTitle(current.originalFileName);
    if (title != current.title) {
      metadata.setReaderField(bookId, 'title', title);
    }
    final subtitle = cleanText(edits.subtitle);
    if (subtitle != current.subtitle) {
      metadata.setReaderField(bookId, 'subtitle', subtitle);
    }
    final publisher = cleanText(edits.publisher);
    if (publisher != current.publisher) {
      metadata.setReaderField(bookId, 'publisher', publisher);
    }
    final language = normalizeLanguage(edits.language);
    if (language != normalizeLanguage(current.language)) {
      metadata.setReaderField(bookId, 'language', language);
    }
    final description = cleanText(edits.description);
    if (description != current.description) {
      metadata.setReaderField(bookId, 'description', description);
    }
    final date = cleanText(edits.publishDate);
    final precision = date == null ? null : edits.publishDatePrecision;
    if (date != current.publishDate ||
        precision != current.publishDatePrecision) {
      metadata.setReaderField(bookId, 'publishDate', date);
      metadata.setReaderField(bookId, 'publishDatePrecision', precision);
    }

    final seriesName = cleanText(edits.seriesName);
    final seriesIndex = edits.seriesIndex;
    final seriesDisplay = cleanText(edits.seriesIndexDisplay);
    final seriesTotal = edits.seriesTotal;
    var seriesChanged = false;
    if (seriesName != current.seriesName) {
      metadata.setReaderField(bookId, 'seriesName', seriesName);
      seriesChanged = true;
    }
    if (seriesIndex != current.seriesIndex) {
      metadata.setReaderField(bookId, 'seriesIndex', seriesIndex);
      seriesChanged = true;
    }
    if (seriesDisplay != current.seriesIndexDisplay) {
      metadata.setReaderField(bookId, 'seriesIndexDisplay', seriesDisplay);
      seriesChanged = true;
    }
    if (seriesTotal != current.seriesTotal) {
      metadata.setReaderField(bookId, 'seriesTotal', seriesTotal);
      seriesChanged = true;
    }
    if (seriesChanged) {
      metadata.setReaderField(bookId, 'seriesSource', 'reader');
    }

    final authorChanged = _authorsDiffer(current.authors, edits.authors);
    if (authorChanged) {
      _replaceBookAuthors(bookId, edits.authors);
    }

    final currentTags = current.tags.toSet();
    final nextTags = {
      for (final tag in edits.tags)
        if (cleanText(tag) != null) cleanText(tag)!,
    };
    if (currentTags.length != nextTags.length ||
        !currentTags.containsAll(nextTags)) {
      setBookTags(bookId, nextTags);
    }

    metadata.rebuildSearchRow(bookId);
  }

  bool _authorsDiffer(List<AuthorEntry> current, List<AuthorEntry> next) {
    final a = [
      for (final e in current) '${cleanText(e.name) ?? ''}\u0000${e.role}',
    ];
    final b = [
      for (final e in next)
        if (cleanText(e.name) != null) '${cleanText(e.name)}\u0000${e.role}',
    ];
    if (a.length != b.length) return true;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return true;
    }
    return false;
  }

  void _replaceBookAuthors(String bookId, List<AuthorEntry> authors) {
    _db.transaction(() {
      _db.raw.execute('DELETE FROM book_authors WHERE book_id = ?', [bookId]);
      var position = 0;
      for (final entry in authors) {
        final name = cleanText(entry.name);
        if (name == null) continue;
        final role = cleanText(entry.role) ?? 'author';
        final authorId = _findOrCreateAuthor(name);
        _db.raw.execute(
          'INSERT OR IGNORE INTO book_authors(book_id, author_id, role, position) '
          'VALUES (?,?,?,?)',
          [bookId, authorId, role, position++],
        );
      }
      metadata.markReaderField(bookId, 'authors');
    });
  }

  /// Authors with the number of active books each has (FR-MET-10).
  List<({String id, String name, String sortName, int count})> listAuthors() {
    final rows = _db.raw.select(
      'SELECT a.id, a.name, a.sort_name, COUNT(b.id) AS count FROM authors a '
      'LEFT JOIN book_authors ba ON ba.author_id = a.id '
      'LEFT JOIN books b ON b.id = ba.book_id AND b.deleted_at IS NULL '
      'GROUP BY a.id ORDER BY a.sort_name COLLATE NOCASE',
    );
    return [
      for (final row in rows)
        (
          id: row['id'] as String,
          name: row['name'] as String,
          sortName: row['sort_name'] as String,
          count: (row['count'] as num).toInt(),
        ),
    ];
  }

  /// Collection ids that contain [bookId].
  Set<String> collectionIdsForBook(String bookId) {
    final rows = _db.raw.select(
      'SELECT collection_id FROM collection_books WHERE book_id = ?',
      [bookId],
    );
    return {for (final row in rows) row['collection_id'] as String};
  }

  // ---- Tags (FR-MET-12) ----

  List<({String id, String name, int count})> listTags() {
    final rows = _db.raw.select(
      'SELECT t.id, t.name, COUNT(b.id) AS count FROM tags t '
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
    final existing = _db.raw.select(
      'SELECT id FROM collections WHERE lower(name) = lower(?) LIMIT 1',
      [cleaned],
    );
    if (existing.isNotEmpty) return existing.first['id'] as String;
    final rows = _db.raw.select(
      'SELECT COALESCE(MAX(position), -1) + 1 AS p FROM collections',
    );
    final position = (rows.first['p'] as num).toInt();
    final id = _uuid.v4();
    _db.raw.execute(
      'INSERT INTO collections(id, name, position) VALUES (?,?,?)',
      [id, cleaned, position],
    );
    return id;
  }

  /// Merges [sourceId] into [targetId], then deletes the source collection.
  void mergeCollections(String sourceId, String targetId) {
    if (sourceId == targetId) return;
    _db.transaction(() {
      _db.raw.execute(
        'INSERT OR IGNORE INTO collection_books(collection_id, book_id, position) '
        'SELECT ?, book_id, position FROM collection_books '
        'WHERE collection_id = ?',
        [targetId, sourceId],
      );
      _db.raw.execute('DELETE FROM collection_books WHERE collection_id = ?', [
        sourceId,
      ]);
      _db.raw.execute('DELETE FROM collections WHERE id = ?', [sourceId]);
    });
  }

  /// Links every detected collection name to [bookId], skipping existing ones.
  ///
  /// Returns the number of new links. Names match collections ignoring case.
  int attachDetectedCollections(String bookId, Iterable<String> names) {
    var added = 0;
    _db.transaction(() {
      for (final name in names) {
        if (cleanText(name) == null) continue;
        final collectionId = createCollection(name);
        final existing = _db.raw.select(
          'SELECT 1 FROM collection_books WHERE collection_id = ? AND book_id = ?',
          [collectionId, bookId],
        );
        if (existing.isNotEmpty) continue;
        _linkBookToCollection(collectionId, bookId);
        added++;
      }
    });
    return added;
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
        _db.raw.execute('UPDATE collections SET position = ? WHERE id = ?', [
          i,
          idsInOrder[i],
        ]);
      }
    });
  }

  void deleteCollection(String id) {
    _db.raw.execute('DELETE FROM collections WHERE id = ?', [id]);
  }

  void _linkBookToCollection(String collectionId, String bookId) {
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

  void addBookToCollection(String collectionId, String bookId) {
    _linkBookToCollection(collectionId, bookId);
  }

  void removeBookFromCollection(String collectionId, String bookId) {
    _db.raw.execute(
      'DELETE FROM collection_books WHERE collection_id = ? AND book_id = ?',
      [collectionId, bookId],
    );
  }

  // ---- Settings ----

  String? getSetting(String key) {
    final rows = _db.raw.select(
      'SELECT value_json FROM settings WHERE key = ?',
      [key],
    );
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

  void clearBookSettings(String bookId) {
    _db.raw.execute('DELETE FROM book_settings WHERE book_id = ?', [bookId]);
  }

  // ---- Reading soundtrack plans and music registry ----

  /// Track ids known to this device: installed catalog tracks and imported
  /// custom tracks. The legacy bundled list is empty in production builds.
  Set<String> knownSoundtrackTrackIds() {
    final ids = <String>{for (final track in soundtrackTracks) track.id};
    for (final row in _db.raw.select(
      'SELECT track_id FROM soundtrack_downloads',
    )) {
      final id = row['track_id'];
      if (id is String && id.isNotEmpty) ids.add(id);
    }
    for (final row in _db.raw.select('SELECT id FROM soundtrack_custom_tracks')) {
      final id = row['id'];
      if (id is String && id.isNotEmpty) ids.add(id);
    }
    return ids;
  }

  @override
  Map<int, StoredSoundtrackPlan> loadSoundtrackPlans(String bookId) {
    final known = knownSoundtrackTrackIds();
    final rows = _db.raw.select(
      'SELECT spine_index, fingerprint, chapter_title, chapter_length, '
      'cues_json, provider, model, updated_at FROM soundtrack_plans '
      'WHERE book_id = ? ORDER BY spine_index ASC',
      [bookId],
    );
    final plans = <int, StoredSoundtrackPlan>{};
    for (final row in rows) {
      Object? cues;
      try {
        cues = jsonDecode(row['cues_json'] as String? ?? '[]');
      } on Object {
        continue;
      }
      final stored = StoredSoundtrackPlan.fromJson({
        'spine': row['spine_index'],
        'fingerprint': row['fingerprint'],
        'title': row['chapter_title'],
        'chapterLength': row['chapter_length'],
        'cues': cues,
        'provider': row['provider'],
        'model': row['model'],
        'updatedAt': row['updated_at'],
      }, isKnownTrack: known.contains);
      if (stored != null) plans[stored.plan.spineIndex] = stored;
    }
    return plans;
  }

  @override
  void saveSoundtrackPlan(String bookId, StoredSoundtrackPlan stored) {
    final storedJson = stored.toJson();
    _db.raw.execute(
      'INSERT INTO soundtrack_plans(book_id, spine_index, fingerprint, '
      'chapter_title, chapter_length, cues_json, provider, model, updated_at) '
      'VALUES (?,?,?,?,?,?,?,?,?) '
      'ON CONFLICT(book_id, spine_index) DO UPDATE SET '
      'fingerprint = excluded.fingerprint, '
      'chapter_title = excluded.chapter_title, '
      'chapter_length = excluded.chapter_length, '
      'cues_json = excluded.cues_json, provider = excluded.provider, '
      'model = excluded.model, updated_at = excluded.updated_at',
      [
        bookId,
        stored.plan.spineIndex,
        stored.plan.fingerprint,
        stored.plan.chapterTitle,
        stored.plan.chapterLength,
        jsonEncode(storedJson['cues']),
        stored.provider,
        stored.model,
        stored.updatedAt,
      ],
    );
  }

  void deleteSoundtrackPlans(String bookId) {
    _db.raw.execute('DELETE FROM soundtrack_plans WHERE book_id = ?', [bookId]);
  }

  @override
  List<DownloadedSoundtrackRecord> loadSoundtrackDownloads() {
    final rows = _db.raw.select(
      'SELECT track_id, file_relative_path, sha256, size_bytes, enabled, '
      'installed_at FROM soundtrack_downloads ORDER BY installed_at ASC',
    );
    return [
      for (final row in rows)
        if (row['track_id'] is String && row['file_relative_path'] is String)
          DownloadedSoundtrackRecord(
            trackId: row['track_id'] as String,
            fileRelativePath: row['file_relative_path'] as String,
            sha256: row['sha256'] as String? ?? '',
            sizeBytes: (row['size_bytes'] as num?)?.toInt() ?? 0,
            includeInPlans: (row['enabled'] as num?)?.toInt() != 0,
            installedAt: (row['installed_at'] as num?)?.toInt() ?? 0,
          ),
    ];
  }

  @override
  void saveSoundtrackDownload(DownloadedSoundtrackRecord record) {
    _db.raw.execute(
      'INSERT INTO soundtrack_downloads(track_id, file_relative_path, sha256, '
      'size_bytes, enabled, installed_at) VALUES (?,?,?,?,?,?) '
      'ON CONFLICT(track_id) DO UPDATE SET '
      'file_relative_path = excluded.file_relative_path, '
      'sha256 = excluded.sha256, size_bytes = excluded.size_bytes, '
      'enabled = excluded.enabled, installed_at = excluded.installed_at',
      [
        record.trackId,
        record.fileRelativePath,
        record.sha256,
        record.sizeBytes,
        record.includeInPlans ? 1 : 0,
        record.installedAt,
      ],
    );
  }

  @override
  void deleteSoundtrackDownload(String trackId) {
    _db.raw.execute('DELETE FROM soundtrack_downloads WHERE track_id = ?', [
      trackId,
    ]);
  }

  @override
  List<CustomSoundtrackRecord> loadSoundtrackCustomTracks() {
    final rows = _db.raw.select(
      'SELECT id, file_relative_path, sha256, size_bytes, original_file_name, '
      'title, composer, mood, mood_group, traits_json, description, energy, '
      'warmth, use_for, avoid_for, default_volume, include_in_plans, '
      'created_at, updated_at FROM soundtrack_custom_tracks '
      'ORDER BY created_at ASC',
    );
    final records = <CustomSoundtrackRecord>[];
    for (final row in rows) {
      Object? traits;
      try {
        traits = jsonDecode(row['traits_json'] as String? ?? '[]');
      } on Object {
        traits = const <String>[];
      }
      final record = CustomSoundtrackRecord.fromJson({
        'id': row['id'],
        'fileRelativePath': row['file_relative_path'],
        'sha256': row['sha256'],
        'sizeBytes': row['size_bytes'],
        'originalFileName': row['original_file_name'],
        'title': row['title'],
        'composer': row['composer'],
        'mood': row['mood'],
        'moodGroup': row['mood_group'],
        'traits': traits,
        'description': row['description'],
        'energy': row['energy'],
        'warmth': row['warmth'],
        'useFor': row['use_for'],
        'avoidFor': row['avoid_for'],
        'defaultVolume': row['default_volume'],
        'includeInPlans': (row['include_in_plans'] as num?)?.toInt() == 1,
        'createdAt': row['created_at'],
        'updatedAt': row['updated_at'],
      });
      if (record != null) records.add(record);
    }
    return records;
  }

  @override
  void saveSoundtrackCustomTrack(CustomSoundtrackRecord record) {
    _db.raw.execute(
      'INSERT INTO soundtrack_custom_tracks(id, file_relative_path, sha256, '
      'size_bytes, original_file_name, title, composer, mood, mood_group, '
      'traits_json, description, energy, warmth, use_for, avoid_for, '
      'default_volume, include_in_plans, created_at, updated_at) '
      'VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?) '
      'ON CONFLICT(id) DO UPDATE SET '
      'file_relative_path = excluded.file_relative_path, '
      'sha256 = excluded.sha256, size_bytes = excluded.size_bytes, '
      'original_file_name = excluded.original_file_name, '
      'title = excluded.title, composer = excluded.composer, '
      'mood = excluded.mood, mood_group = excluded.mood_group, '
      'traits_json = excluded.traits_json, description = excluded.description, '
      'energy = excluded.energy, warmth = excluded.warmth, '
      'use_for = excluded.use_for, avoid_for = excluded.avoid_for, '
      'default_volume = excluded.default_volume, '
      'include_in_plans = excluded.include_in_plans, '
      'updated_at = excluded.updated_at',
      [
        record.id,
        record.fileRelativePath,
        record.sha256,
        record.sizeBytes,
        record.originalFileName,
        record.title,
        record.composer,
        record.mood,
        record.moodGroup,
        jsonEncode(record.traits),
        record.description,
        record.energy,
        record.warmth,
        record.useFor,
        record.avoidFor,
        record.defaultVolume,
        record.includeInPlans ? 1 : 0,
        record.createdAt,
        record.updatedAt,
      ],
    );
  }

  @override
  void deleteSoundtrackCustomTrack(String id) {
    _db.raw.execute('DELETE FROM soundtrack_custom_tracks WHERE id = ?', [id]);
  }

  @override
  void deleteSoundtrackPlansUsingTrack(String trackId) {
    final rows = _db.raw.select(
      'SELECT book_id, spine_index, cues_json FROM soundtrack_plans',
    );
    final toDelete = <({String bookId, int spine})>[];
    for (final row in rows) {
      final bookId = row['book_id'];
      final spine = row['spine_index'];
      if (bookId is! String || spine is! num) continue;
      try {
        final cues = jsonDecode(row['cues_json'] as String? ?? '[]');
        if (cues is List &&
            cues.any(
              (entry) => entry is Map && entry['track'] == trackId,
            )) {
          toDelete.add((bookId: bookId, spine: spine.toInt()));
        }
      } on Object {
        // Ignore corrupt cue JSON here; other paths drop it on load.
      }
    }
    if (toDelete.isEmpty) return;
    _db.transaction(() {
      for (final entry in toDelete) {
        _db.raw.execute(
          'DELETE FROM soundtrack_plans WHERE book_id = ? AND spine_index = ?',
          [entry.bookId, entry.spine],
        );
      }
    });
  }

  // ---- Reading statistics ----

  List<ReadingStatsEvent> readingEvents({
    String? bookId,
    int? startTime,
    int? endTime,
  }) {
    final clauses = <String>[];
    final parameters = <Object?>[];
    if (bookId != null) {
      clauses.add('e.book_id = ?');
      parameters.add(bookId);
    }
    if (endTime != null) {
      clauses.add('e.start_time < ?');
      parameters.add(endTime);
    }
    if (startTime != null) {
      clauses.add('(e.start_time + e.duration) > ?');
      parameters.add(startTime);
    }
    final where = clauses.isEmpty ? '' : 'WHERE ${clauses.join(' AND ')}';
    final rows = _db.raw.select(
      'SELECT e.book_id, b.title, e.start_time, e.duration, e.session_id, '
      'e.page, e.total_pages, b.format '
      'FROM reading_events e JOIN books b ON b.id = e.book_id '
      '$where ORDER BY e.start_time ASC',
      parameters,
    );
    return [
      for (final row in rows)
        ReadingStatsEvent(
          bookId: row['book_id'] as String,
          bookTitle: row['title'] as String,
          startTime: (row['start_time'] as num).toInt(),
          duration: (row['duration'] as num).toInt(),
          sessionId: row['session_id'] as String?,
          page: (row['page'] as num?)?.toInt() ?? 1,
          totalPages: (row['total_pages'] as num?)?.toInt() ?? 0,
          format: row['format'] as String? ?? 'epub',
        ),
    ];
  }

  /// Earliest stored reading event start time, or null when there are none.
  int? firstReadingEventTime() {
    final rows = _db.raw.select(
      'SELECT MIN(e.start_time) AS first FROM reading_events e '
      'JOIN books b ON b.id = e.book_id',
    );
    return (rows.first['first'] as num?)?.toInt();
  }

  /// Active seconds per local calendar day up to [endTime], split at midnight.
  ///
  /// Events that stay within one local day are summed in SQL; the few events
  /// that cross midnight or [endTime] are split in Dart.
  Map<DateTime, int> readingDayTotals({int? endTime}) {
    final totals = <DateTime, int>{};
    final sameDayRows = _db.raw.select(
      'SELECT date(e.start_time, \'unixepoch\', \'localtime\') AS day, '
      'SUM(e.duration) AS seconds '
      'FROM reading_events e '
      'JOIN books b ON b.id = e.book_id '
      'WHERE e.duration > 0 '
      '${endTime == null ? '' : 'AND e.start_time < ? '}'
      '${endTime == null ? '' : 'AND e.start_time + e.duration <= ? '}'
      'AND date(e.start_time, \'unixepoch\', \'localtime\') = '
      'date(e.start_time + e.duration, \'unixepoch\', \'localtime\') '
      'GROUP BY day',
      [
        if (endTime != null) ...[endTime, endTime],
      ],
    );
    for (final row in sameDayRows) {
      final day = row['day'] as String?;
      if (day == null) continue;
      final parts = day.split('-');
      totals[DateTime(
        int.parse(parts[0]),
        int.parse(parts[1]),
        int.parse(parts[2]),
      )] = (row['seconds'] as num)
          .toInt();
    }

    final specialRows = _db.raw.select(
      'SELECT e.start_time, e.duration FROM reading_events e '
      'JOIN books b ON b.id = e.book_id '
      'WHERE e.duration > 0 '
      '${endTime == null ? '' : 'AND e.start_time < ? '}'
      'AND (date(e.start_time, \'unixepoch\', \'localtime\') != '
      'date(e.start_time + e.duration, \'unixepoch\', \'localtime\') '
      '${endTime == null ? '' : 'OR e.start_time + e.duration > ? '})',
      [
        if (endTime != null) ...[endTime, endTime],
      ],
    );
    if (specialRows.isEmpty) return totals;
    final split = readingDailyTotals(
      [
        for (final row in specialRows)
          ReadingStatsEvent(
            bookId: '',
            bookTitle: '',
            startTime: (row['start_time'] as num).toInt(),
            duration: (row['duration'] as num).toInt(),
            sessionId: null,
          ),
      ],
      start: null,
      end: endTime == null
          ? DateTime(9999)
          : DateTime.fromMillisecondsSinceEpoch(endTime * 1000),
    );
    for (final entry in split.entries) {
      totals[entry.key] = (totals[entry.key] ?? 0) + entry.value;
    }
    return totals;
  }

  void setReadestMd5(String bookId, String md5) {
    _db.raw.execute('UPDATE books SET readest_md5 = ? WHERE id = ?', [
      md5,
      bookId,
    ]);
  }

  Map<String, String> readestMd5Map() {
    final rows = _db.raw.select(
      'SELECT id, readest_md5 FROM books '
      'WHERE readest_md5 IS NOT NULL AND deleted_at IS NULL',
    );
    return {
      for (final row in rows) row['id'] as String: row['readest_md5'] as String,
    };
  }

  /// Stores one Readest-compatible page event (times in Unix seconds).
  ///
  /// A repeated key keeps the longer duration, matching Readest's merge rule.
  void recordPageEvent({
    required String bookId,
    required int page,
    required int startTime,
    required int duration,
    required int totalPages,
    String? sessionId,
    String? speedJson,
  }) {
    if (duration <= 0) return;
    _insertPageEvent(
      bookId: bookId,
      page: page,
      startTime: startTime,
      duration: duration,
      totalPages: totalPages,
      sessionId: sessionId,
      speedJson: speedJson,
    );
    recomputeBookStats(bookId);
  }

  void _insertPageEvent({
    required String bookId,
    required int page,
    required int startTime,
    required int duration,
    required int totalPages,
    String? sessionId,
    String? speedJson,
  }) {
    _db.raw.execute(
      'INSERT INTO reading_events(book_id, page, start_time, duration, '
      'total_pages, speed_json, session_id) VALUES (?,?,?,?,?,?,?) '
      'ON CONFLICT(book_id, page, start_time) DO UPDATE SET '
      'duration = MAX(duration, excluded.duration), '
      'total_pages = CASE WHEN excluded.total_pages > 0 '
      'THEN excluded.total_pages ELSE total_pages END, '
      'speed_json = COALESCE(excluded.speed_json, speed_json), '
      'session_id = COALESCE(session_id, excluded.session_id)',
      [bookId, page, startTime, duration, totalPages, speedJson, sessionId],
    );
  }

  /// Rebuilds the cached per-book totals from page events.
  void recomputeBookStats(String bookId) {
    final rows = _db.raw.select(
      'SELECT COALESCE(SUM(duration), 0) AS seconds, '
      'COALESCE(COUNT(DISTINCT page), 0) AS pages, '
      'MIN(start_time) AS first_at, MAX(start_time + duration) AS last_at, '
      'COUNT(DISTINCT session_id) AS sessions '
      'FROM reading_events WHERE book_id = ?',
      [bookId],
    );
    final row = rows.first;
    final seconds = (row['seconds'] as num).toInt();
    if (seconds <= 0) {
      _db.raw.execute('DELETE FROM book_stats WHERE book_id = ?', [bookId]);
      return;
    }
    final first = row['first_at'] as int?;
    final last = row['last_at'] as int?;
    _db.raw.execute(
      'INSERT INTO book_stats(book_id, total_active_seconds, session_count, '
      'first_session_at, last_session_at, pages_read, finish_count) '
      'VALUES (?,?,?,?,?,?,0) '
      'ON CONFLICT(book_id) DO UPDATE SET '
      'total_active_seconds = excluded.total_active_seconds, '
      'session_count = excluded.session_count, '
      'first_session_at = excluded.first_session_at, '
      'last_session_at = excluded.last_session_at, '
      'pages_read = excluded.pages_read',
      [
        bookId,
        seconds,
        (row['sessions'] as num).toInt(),
        first == null ? null : first * 1000,
        last == null ? null : last * 1000,
        (row['pages'] as num).toInt(),
      ],
    );
  }

  /// Calls [onEvent] for every active book's page events, newest last.
  void forEachEventForExport(
    void Function(Map<String, Object?> event) onEvent,
  ) {
    final statement = _db.raw.prepare(
      'SELECT e.book_id, e.page, e.start_time, e.duration, e.total_pages '
      'FROM reading_events e '
      'JOIN books b ON b.id = e.book_id AND b.deleted_at IS NULL '
      'ORDER BY e.start_time ASC',
    );
    try {
      final cursor = statement.selectCursor();
      while (cursor.moveNext()) {
        final row = cursor.current;
        onEvent({
          'bookId': row['book_id'] as String,
          'page': (row['page'] as num).toInt(),
          'startTime': (row['start_time'] as num).toInt(),
          'duration': (row['duration'] as num).toInt(),
          'totalPages': (row['total_pages'] as num).toInt(),
        });
      }
    } finally {
      statement.close();
    }
  }

  /// Applies Readest's `statistics.json` data onto local books.
  ///
  /// [md5ToBookId] maps Readest book hashes to local book ids. Events are
  /// grouped into sessions with a 180-second gap rule. Books with `deletedAt`
  /// remove earlier events, as Readest does on a stats sync pull.
  int applyReadestStats({
    required List<Map<String, dynamic>> books,
    required List<Map<String, dynamic>> events,
    required Map<String, String> md5ToBookId,
  }) {
    var imported = 0;
    final touched = <String>{};
    _db.transaction(() {
      for (final book in books) {
        final md5 = book['bookMd5'] as String?;
        final deletedAt = book['deletedAt'];
        if (md5 == null || deletedAt is! num) continue;
        final bookId = md5ToBookId[md5];
        if (bookId == null) continue;
        _db.raw.execute(
          'DELETE FROM reading_events WHERE book_id = ? AND start_time < ?',
          [bookId, deletedAt.toInt()],
        );
        touched.add(bookId);
      }

      final grouped = <String, List<Map<String, dynamic>>>{};
      for (final event in events) {
        final md5 = event['bookMd5'] as String?;
        final bookId = md5 == null ? null : md5ToBookId[md5];
        if (bookId == null) continue;
        grouped.putIfAbsent(bookId, () => []).add(event);
      }

      const uuid = Uuid();
      for (final entry in grouped.entries) {
        final bookId = entry.key;
        final list = entry.value
          ..sort(
            (a, b) => ((a['startTime'] as num?)?.toInt() ?? 0).compareTo(
              (b['startTime'] as num?)?.toInt() ?? 0,
            ),
          );
        String? sessionId;
        var previousEnd = 0;
        for (final event in list) {
          final page = (event['page'] as num?)?.toInt() ?? 1;
          final start = (event['startTime'] as num?)?.toInt() ?? 0;
          final duration = (event['duration'] as num?)?.toInt() ?? 0;
          final totalPages = (event['totalPages'] as num?)?.toInt() ?? 0;
          if (page < 1 || start <= 0 || duration <= 0) continue;
          if (sessionId == null || start - previousEnd > 180) {
            sessionId = uuid.v4();
          }
          final speed = event['speed'];
          _insertPageEvent(
            bookId: bookId,
            page: page,
            startTime: start,
            duration: duration,
            totalPages: totalPages < 0 ? 0 : totalPages,
            sessionId: sessionId,
            speedJson: speed == null ? null : jsonEncode(speed),
          );
          final end = start + duration;
          if (end > previousEnd) previousEnd = end;
          imported++;
        }
        touched.add(bookId);
      }
      for (final bookId in touched) {
        recomputeBookStats(bookId);
      }
    });
    return imported;
  }

  // ---- Book notes (Readest-compatible) ----

  /// Active bookmarks, highlights, and notes for one book.
  List<BookNote> bookNotes(String bookId, {bool includeDeleted = false}) {
    final rows = _db.raw.select(
      'SELECT * FROM book_notes WHERE book_id = ? '
      'ORDER BY created_at ASC, id ASC',
      [bookId],
    );
    return [
      for (final row in rows)
        if (includeDeleted || row['deleted_at'] == null) _noteFromRow(row),
    ];
  }

  /// Merges notes by id: a local note wins when it has a newer `updatedAt`.
  /// [replace] clears the book's notes first, as a replace restore does.
  void saveBookNotes(
    String bookId,
    Iterable<BookNote> notes, {
    bool replace = false,
  }) {
    _db.transaction(() {
      if (replace) {
        _db.raw.execute('DELETE FROM book_notes WHERE book_id = ?', [bookId]);
        for (final note in notes) {
          _insertBookNote(bookId, note);
        }
        return;
      }
      for (final note in notes) {
        final rows = _db.raw.select(
          'SELECT updated_at FROM book_notes WHERE id = ?',
          [note.id],
        );
        if (rows.isNotEmpty &&
            ((rows.first['updated_at'] as num?)?.toInt() ?? 0) >
                note.updatedAt) {
          continue;
        }
        _insertBookNote(bookId, note);
      }
    });
  }

  void _insertBookNote(String bookId, BookNote note) {
    _db.raw.execute(
      'INSERT INTO book_notes(id, book_id, type, book_hash, meta_hash, cfi, '
      'xpointer0, xpointer1, page, text, style, color, note, is_global, '
      'ink_json, crosspoint_json, position_json, created_at, updated_at, '
      'deleted_at, raw_json) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?) '
      'ON CONFLICT(id) DO UPDATE SET '
      'book_id = excluded.book_id, type = excluded.type, '
      'book_hash = excluded.book_hash, meta_hash = excluded.meta_hash, '
      'cfi = excluded.cfi, xpointer0 = excluded.xpointer0, '
      'xpointer1 = excluded.xpointer1, page = excluded.page, '
      'text = excluded.text, style = excluded.style, color = excluded.color, '
      'note = excluded.note, is_global = excluded.is_global, '
      'ink_json = excluded.ink_json, crosspoint_json = excluded.crosspoint_json, '
      'position_json = excluded.position_json, created_at = excluded.created_at, '
      'updated_at = excluded.updated_at, deleted_at = excluded.deleted_at, '
      'raw_json = excluded.raw_json',
      [
        note.id,
        bookId,
        note.type,
        note.bookHash,
        note.metaHash,
        note.cfi,
        note.xpointer0,
        note.xpointer1,
        note.page,
        note.text,
        note.style,
        note.color,
        note.note,
        note.global ? 1 : 0,
        note.ink == null ? null : jsonEncode(note.ink),
        note.crosspoint == null ? null : jsonEncode(note.crosspoint),
        note.positionJson == null ? null : jsonEncode(note.positionJson),
        note.createdAt,
        note.updatedAt,
        note.deletedAt,
        jsonEncode(note.toJson()),
      ],
    );
  }

  BookNote _noteFromRow(dynamic row) {
    return BookNote(
      id: row['id'] as String,
      type: _stringOr(row['type'], BookNoteType.annotation.value),
      bookHash: row['book_hash'] as String?,
      metaHash: row['meta_hash'] as String?,
      cfi: _stringOr(row['cfi'], ''),
      xpointer0: row['xpointer0'] as String?,
      xpointer1: row['xpointer1'] as String?,
      page: (row['page'] as num?)?.toInt(),
      text: row['text'] as String?,
      style: row['style'] as String?,
      color: row['color'] as String?,
      note: _stringOr(row['note'], ''),
      global: (row['is_global'] as num?)?.toInt() == 1,
      ink: _decodeJsonValue(row['ink_json']),
      crosspoint: _decodeJsonValue(row['crosspoint_json']),
      positionJson: _asMap(_decodeJsonValue(row['position_json'])),
      createdAt: (row['created_at'] as num?)?.toInt() ?? 0,
      updatedAt: (row['updated_at'] as num?)?.toInt() ?? 0,
      deletedAt: (row['deleted_at'] as num?)?.toInt(),
      raw: _asMap(_decodeJsonValue(row['raw_json'])) ?? const {},
    );
  }

  // ---- Backup and restore ----

  /// Runs [action] in the database transaction; nested calls use savepoints.
  T transaction<T>(T Function() action) => _db.transaction(action);

  String? readestMd5ForBook(String bookId) {
    final rows = _db.raw.select('SELECT readest_md5 FROM books WHERE id = ?', [
      bookId,
    ]);
    if (rows.isEmpty) return null;
    return rows.first['readest_md5'] as String?;
  }

  /// Full snapshots of every active book for a backup archive.
  ///
  /// The shape is JSON-friendly. `library.json` in a backup is Readest-like
  /// on the surface; the complete AscBook record lives in its `ascbook` key.
  List<Map<String, Object?>> backupBookSnapshots() {
    final rows = _db.raw.select(
      'SELECT b.*, r.position_json, r.progress AS state_progress, '
      'r.status AS reading_status, r.started_at, r.finished_at, '
      'r.abandoned_at, r.last_read_at AS state_last_read_at, '
      's.name AS series_name '
      'FROM books b '
      'LEFT JOIN reading_state r ON r.book_id = b.id '
      'LEFT JOIN series s ON s.id = b.series_id '
      'WHERE b.deleted_at IS NULL ORDER BY b.added_at ASC',
    );
    final snapshots = <Map<String, Object?>>[];
    for (final row in rows) {
      final bookId = row['id'] as String;
      final authorRows = _db.raw.select(
        'SELECT a.name, ba.role, ba.position FROM book_authors ba '
        'JOIN authors a ON a.id = ba.author_id WHERE ba.book_id = ? '
        'ORDER BY ba.position ASC',
        [bookId],
      );
      final identifierRows = _db.raw.select(
        'SELECT scheme, value, normalized, is_valid FROM identifiers '
        'WHERE book_id = ?',
        [bookId],
      );
      final subjectRows = _db.raw.select(
        'SELECT value FROM book_subjects WHERE book_id = ? ORDER BY value',
        [bookId],
      );
      final tagRows = _db.raw.select(
        'SELECT t.name FROM book_tags bt JOIN tags t ON t.id = bt.tag_id '
        'WHERE bt.book_id = ? ORDER BY t.name COLLATE NOCASE',
        [bookId],
      );
      final collectionRows = _db.raw.select(
        'SELECT c.id, c.name FROM collection_books cb '
        'JOIN collections c ON c.id = cb.collection_id '
        'WHERE cb.book_id = ? ORDER BY c.position ASC',
        [bookId],
      );
      final notes = bookNotes(bookId);
      final lockRows = _db.raw.select(
        'SELECT field FROM metadata_locks WHERE book_id = ?',
        [bookId],
      );
      final bookSettings = _asMap(_decodeJsonValue(getBookSettings(bookId)));
      final progress =
          ((row['state_progress'] as num?)?.toDouble() ??
                  (row['progress_percent'] as num?)?.toDouble() ??
                  0)
              .clamp(0.0, 1.0)
              .toDouble();
      snapshots.add({
        'id': bookId,
        'fingerprint': row['fingerprint'] as String? ?? '',
        'readestMd5': row['readest_md5'] as String?,
        'format': row['format'] as String? ?? 'epub',
        'title': row['title'] as String? ?? '',
        'subtitle': row['subtitle'] as String?,
        'sortTitle': row['sort_title'] as String? ?? '',
        'originalTitle': row['original_title'] as String?,
        'authors': [
          for (final a in authorRows)
            {
              'name': a['name'] as String? ?? '',
              'role': a['role'] as String? ?? 'author',
              'position': (a['position'] as num?)?.toInt() ?? 0,
            },
        ],
        'seriesName': row['series_name'] as String?,
        'seriesIndex': (row['series_index'] as num?)?.toDouble(),
        'seriesIndexDisplay': row['series_index_display'] as String?,
        'seriesTotal': (row['series_total'] as num?)?.toInt(),
        'seriesSource': row['series_source'] as String? ?? 'derived',
        'publisher': row['publisher'] as String?,
        'language': row['language'] as String? ?? 'und',
        'publishDate': row['publish_date'] as String?,
        'publishDatePrecision': row['publish_date_precision'] as String?,
        'description': row['description'] as String?,
        'identifiers': [
          for (final i in identifierRows)
            {
              'scheme': i['scheme'] as String? ?? '',
              'value': i['value'] as String? ?? '',
              'normalized': i['normalized'] as String? ?? '',
              'isValid': i['is_valid'] == null
                  ? null
                  : (i['is_valid'] as num).toInt() == 1,
            },
        ],
        'subjects': [for (final s in subjectRows) s['value'] as String],
        'tags': [for (final t in tagRows) t['name'] as String],
        'collections': [
          for (final c in collectionRows)
            {'id': c['id'] as String, 'name': c['name'] as String},
        ],
        'fileName': row['file_name'] as String? ?? '',
        'filePath': row['file_path'] as String? ?? '',
        'fileSize': (row['file_size'] as num?)?.toInt() ?? 0,
        'coverPath': row['cover_path'] as String?,
        'coverSource': row['cover_source'] as String? ?? 'placeholder',
        'coverUpdatedAt': (row['cover_updated_at'] as num?)?.toInt(),
        'wordCount': (row['word_count'] as num?)?.toInt(),
        'pageCount': (row['page_count_file'] as num?)?.toInt(),
        'addedAt': (row['added_at'] as num?)?.toInt() ?? _now(),
        'metadataUpdatedAt':
            (row['metadata_updated_at'] as num?)?.toInt() ?? _now(),
        'lastReadAt':
            (row['state_last_read_at'] as num?)?.toInt() ??
            (row['last_read_at'] as num?)?.toInt(),
        'progress': progress,
        'status': row['reading_status'] as String? ?? 'unread',
        'positionJson': _decodeJsonValue(row['position_json']),
        'startedAt': (row['started_at'] as num?)?.toInt(),
        'finishedAt': (row['finished_at'] as num?)?.toInt(),
        'abandonedAt': (row['abandoned_at'] as num?)?.toInt(),
        'bookSettings': bookSettings,
        'soundtrackPlans': [
          for (final stored in loadSoundtrackPlans(bookId).values)
            stored.toJson(),
        ],
        'bookNotes': [for (final note in notes) note.toJson()],
        'bookmarks': [
          for (final note in notes.where((note) => note.isBookmark))
            {
              'id': note.id,
              'positionJson': note.positionJson,
              'rawPositionJson': note.positionJson == null
                  ? null
                  : jsonEncode(note.positionJson),
              'label': note.note,
              'createdAt': note.createdAt,
            },
        ],
        'provenance': metadata.provenance(bookId),
        'locks': [
          for (final lock in lockRows)
            if (lock['field'] is String) lock['field'] as String,
        ]..sort(),
      });
    }
    return snapshots;
  }

  /// All collections, for standalone collection restore.
  List<Map<String, Object?>> backupCollections() {
    final rows = _db.raw.select(
      'SELECT id, name, position FROM collections ORDER BY position ASC',
    );
    return [
      for (final row in rows)
        {
          'id': row['id'] as String,
          'name': row['name'] as String,
          'position': (row['position'] as num).toInt(),
        },
    ];
  }

  /// Resolves an existing book for a restore by fingerprint, Readest md5, or id.
  ///
  /// Active rows win over soft-deleted ones so a backup revives a tombstone
  /// only when no live copy exists.
  String? findRestorableBookId({
    String? fingerprint,
    String? readestMd5,
    String? id,
  }) {
    if (fingerprint != null && fingerprint.isNotEmpty) {
      final rows = _db.raw.select(
        'SELECT id FROM books WHERE fingerprint = ? '
        'ORDER BY deleted_at IS NOT NULL ASC LIMIT 1',
        [fingerprint],
      );
      if (rows.isNotEmpty) return rows.first['id'] as String;
    }
    if (readestMd5 != null && readestMd5.isNotEmpty) {
      final rows = _db.raw.select(
        'SELECT id FROM books WHERE readest_md5 = ? '
        'ORDER BY deleted_at IS NOT NULL ASC LIMIT 1',
        [readestMd5],
      );
      if (rows.isNotEmpty) return rows.first['id'] as String;
    }
    if (id != null && id.isNotEmpty) {
      final rows = _db.raw.select('SELECT id FROM books WHERE id = ?', [id]);
      if (rows.isNotEmpty) return rows.first['id'] as String;
    }
    return null;
  }

  /// Removes every book and its related metadata for a replace restore.
  ///
  /// Settings stay because the archive's `settings.json` is applied
  /// separately, so a settings-free backup does not reset the device.
  void deleteAllBooks() {
    _db.transaction(() {
      for (final table in const [
        'session_days',
        'sessions',
        'read_throughs',
        'reading_events',
        'book_stats',
        'book_search',
        'soundtrack_plans',
        'book_settings',
        'book_notes',
        'reading_state',
        'collection_books',
        'book_tags',
        'book_subjects',
        'metadata_locks',
        'metadata_provenance',
        'identifiers',
        'book_authors',
        'sync_cloud_books',
        'books',
        'collections',
        'tags',
        'series',
        'authors',
      ]) {
        _db.raw.execute('DELETE FROM $table');
      }
    });
  }

  /// Inserts or updates one book from a backup snapshot.
  ///
  /// The caller has already resolved [bookId] and placed the book file at
  /// [filePath] (relative to the library root). Metadata is replaced when the
  /// row is new, when [replaceMetadata] is set, or when the snapshot is at
  /// least as new as the local metadata. Reading state, progress, tags, and
  /// collections are always merged in. Returns `true` when the book was added.
  bool restoreBackupSnapshot({
    required String bookId,
    required Map<String, Object?> snapshot,
    required String filePath,
    String? coverPath,
    required bool replaceMetadata,
    bool? replaceNotes,
    bool preferNewerReading = false,
    bool? cloudOnly,
  }) {
    return _db.transaction(() {
      final now = _now();
      final existingRows = _db.raw.select(
        'SELECT metadata_updated_at FROM books WHERE id = ?',
        [bookId],
      );
      final exists = existingRows.isNotEmpty;
      final existingUpdated = exists
          ? (existingRows.first['metadata_updated_at'] as num?)?.toInt() ?? 0
          : 0;
      final snapshotUpdated = _intOr(snapshot['metadataUpdatedAt'], now);
      final useMetadata =
          !exists || replaceMetadata || snapshotUpdated >= existingUpdated;

      final fingerprint = _stringOr(snapshot['fingerprint'], '');
      final readestMd5 = _stringOrNull(snapshot['readestMd5']);
      final format = _stringOr(snapshot['format'], 'epub');
      final title = _stringOr(snapshot['title'], 'Untitled');
      final subtitle = _stringOrNull(snapshot['subtitle']);
      final language = _stringOr(snapshot['language'], 'und');
      final sort = _stringOr(
        snapshot['sortTitle'],
        sortTitle(title, language: language),
      );
      final originalTitle = _stringOrNull(snapshot['originalTitle']);
      final publisher = _stringOrNull(snapshot['publisher']);
      final publishDate = _stringOrNull(snapshot['publishDate']);
      final publishPrecision = _stringOrNull(snapshot['publishDatePrecision']);
      final description = _stringOrNull(snapshot['description']);
      final seriesName = _stringOrNull(snapshot['seriesName']);
      final seriesId = seriesName == null
          ? null
          : _findOrCreateSeries(seriesName);
      final seriesIndex = snapshot['seriesIndex'] is num
          ? (snapshot['seriesIndex'] as num).toDouble()
          : null;
      final seriesDisplay = _stringOrNull(snapshot['seriesIndexDisplay']);
      final seriesTotal = snapshot['seriesTotal'] is num
          ? (snapshot['seriesTotal'] as num).toInt()
          : null;
      final seriesSource = _stringOr(snapshot['seriesSource'], 'derived');
      final wordCount = snapshot['wordCount'] is num
          ? (snapshot['wordCount'] as num).toInt()
          : null;
      final pageCount = snapshot['pageCount'] is num
          ? (snapshot['pageCount'] as num).toInt()
          : null;
      final addedAt = _intOr(snapshot['addedAt'], now);
      final metadataUpdatedAt = snapshotUpdated;
      final fileName = _stringOr(snapshot['fileName'], p.basename(filePath));
      final fileSize = _intOr(snapshot['fileSize'], 0);
      final coverSource = _stringOr(
        snapshot['coverSource'],
        coverPath == null ? 'placeholder' : 'derived',
      );
      final coverUpdatedAt = snapshot['coverUpdatedAt'] is num
          ? (snapshot['coverUpdatedAt'] as num).toInt()
          : (coverPath == null ? null : now);
      final lastReadAt = snapshot['lastReadAt'] is num
          ? (snapshot['lastReadAt'] as num).toInt()
          : null;
      final progress = ((snapshot['progress'] as num?)?.toDouble() ?? 0)
          .clamp(0.0, 1.0)
          .toDouble();

      if (!exists) {
        _db.raw.execute(
          'INSERT INTO books ('
          'id, fingerprint, readest_md5, format, file_name, file_path, '
          'file_size, added_at, title, subtitle, sort_title, original_title, '
          'language, publisher, publish_date, publish_date_precision, '
          'series_id, series_index, series_index_display, series_total, '
          'series_source, description, word_count, page_count_file, '
          'cover_path, cover_source, cover_updated_at, metadata_updated_at, '
          'schema_version, progress_percent, last_read_at'
          ') VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,'
          '1,?,?)',
          [
            bookId,
            fingerprint.isEmpty ? 'backup-$bookId' : fingerprint,
            readestMd5,
            format,
            fileName,
            filePath,
            fileSize,
            addedAt,
            title,
            subtitle,
            sort,
            originalTitle,
            language,
            publisher,
            publishDate,
            publishPrecision,
            seriesId,
            seriesIndex,
            seriesDisplay,
            seriesTotal,
            seriesSource,
            description,
            wordCount,
            pageCount,
            coverPath,
            coverSource,
            coverUpdatedAt,
            metadataUpdatedAt,
            progress,
            lastReadAt,
          ],
        );
      } else if (useMetadata) {
        _db.raw.execute(
          'UPDATE books SET '
          "fingerprint = CASE WHEN ? = '' THEN fingerprint ELSE ? END, "
          'readest_md5 = COALESCE(?, readest_md5), format = ?, '
          'file_name = ?, file_path = ?, file_size = ?, title = ?, '
          'subtitle = ?, sort_title = ?, original_title = ?, language = ?, '
          'publisher = ?, publish_date = ?, publish_date_precision = ?, '
          'series_id = ?, series_index = ?, series_index_display = ?, '
          'series_total = ?, series_source = ?, description = ?, '
          'word_count = ?, page_count_file = ?, cover_path = ?, '
          'cover_source = ?, cover_updated_at = ?, metadata_updated_at = ?, '
          'added_at = MIN(added_at, ?), progress_percent = ?, '
          'last_read_at = ?, deleted_at = NULL WHERE id = ?',
          [
            fingerprint,
            fingerprint,
            readestMd5,
            format,
            fileName,
            filePath,
            fileSize,
            title,
            subtitle,
            sort,
            originalTitle,
            language,
            publisher,
            publishDate,
            publishPrecision,
            seriesId,
            seriesIndex,
            seriesDisplay,
            seriesTotal,
            seriesSource,
            description,
            wordCount,
            pageCount,
            coverPath,
            coverSource,
            coverUpdatedAt,
            metadataUpdatedAt,
            addedAt,
            progress,
            lastReadAt,
            bookId,
          ],
        );
      } else {
        _db.raw.execute(
          'UPDATE books SET '
          "fingerprint = CASE WHEN ? = '' THEN fingerprint ELSE ? END, "
          'readest_md5 = COALESCE(?, readest_md5), file_name = ?, '
          'file_path = ?, file_size = ?, cover_path = ?, cover_source = ?, '
          'cover_updated_at = ?, progress_percent = ?, last_read_at = ?, '
          'deleted_at = NULL WHERE id = ?',
          [
            fingerprint,
            fingerprint,
            readestMd5,
            fileName,
            filePath,
            fileSize,
            coverPath,
            coverSource,
            coverUpdatedAt,
            progress,
            lastReadAt,
            bookId,
          ],
        );
      }

      if (cloudOnly != null) {
        setBookCloudOnly(bookId, cloudOnly);
      }

      if (useMetadata) {
        _writeSnapshotMetadata(bookId, snapshot, now);
      }

      final tags = snapshot['tags'];
      if (tags is List) {
        if (useMetadata) {
          _db.raw.execute('DELETE FROM book_tags WHERE book_id = ?', [bookId]);
        }
        for (final tag in tags) {
          final name = cleanText(tag?.toString());
          if (name == null) continue;
          final tagId = createTag(name);
          _db.raw.execute(
            'INSERT OR IGNORE INTO book_tags(book_id, tag_id) VALUES (?,?)',
            [bookId, tagId],
          );
        }
      }

      final collections = snapshot['collections'];
      if (collections is List) {
        for (final entry in collections) {
          final map = _asMap(entry);
          if (map == null) continue;
          final name = cleanText(map['name']?.toString());
          if (name == null) continue;
          final collectionId = _findOrCreateCollection(name);
          final rows = _db.raw.select(
            'SELECT COALESCE(MAX(position), -1) + 1 AS p '
            'FROM collection_books WHERE collection_id = ?',
            [collectionId],
          );
          _db.raw.execute(
            'INSERT OR IGNORE INTO collection_books(collection_id, book_id, '
            'position) VALUES (?,?,?)',
            [collectionId, bookId, (rows.first['p'] as num).toInt()],
          );
        }
      }

      var applyReading = true;
      if (preferNewerReading && exists) {
        final localRows = _db.raw.select(
          'SELECT COALESCE(last_read_at, 0) AS at FROM reading_state '
          'WHERE book_id = ?',
          [bookId],
        );
        final localAt = localRows.isEmpty
            ? 0
            : (localRows.first['at'] as num).toInt();
        applyReading = (lastReadAt ?? 0) >= localAt;
      }
      if (applyReading) {
        final position = snapshot['positionJson'];
        final positionText = position == null ? null : jsonEncode(position);
        final status = _stringOr(snapshot['status'], 'unread');
        final startedAt = snapshot['startedAt'] is num
            ? (snapshot['startedAt'] as num).toInt()
            : null;
        final finishedAt = snapshot['finishedAt'] is num
            ? (snapshot['finishedAt'] as num).toInt()
            : null;
        final abandonedAt = snapshot['abandonedAt'] is num
            ? (snapshot['abandonedAt'] as num).toInt()
            : null;
        _db.raw.execute(
          'INSERT INTO reading_state(book_id, position_json, resume_json, '
          'progress, status, started_at, finished_at, abandoned_at, '
          'last_read_at) VALUES (?,?,?,?,?,?,?,?,?) '
          'ON CONFLICT(book_id) DO UPDATE SET '
          'position_json = excluded.position_json, '
          'resume_json = excluded.resume_json, progress = excluded.progress, '
          'status = excluded.status, started_at = excluded.started_at, '
          'finished_at = excluded.finished_at, '
          'abandoned_at = excluded.abandoned_at, '
          'last_read_at = excluded.last_read_at',
          [
            bookId,
            positionText,
            positionText,
            progress,
            status,
            startedAt,
            finishedAt,
            abandonedAt,
            lastReadAt,
          ],
        );
        _db.raw.execute(
          'UPDATE books SET progress_percent = ?, last_read_at = ? WHERE id = ?',
          [progress, lastReadAt, bookId],
        );
      }

      final bookSettings = _asMap(snapshot['bookSettings']);
      if (bookSettings != null) {
        _db.raw.execute(
          'INSERT INTO book_settings(book_id, override_json, updated_at) '
          'VALUES (?,?,?) ON CONFLICT(book_id) DO UPDATE SET '
          'override_json = excluded.override_json, '
          'updated_at = excluded.updated_at',
          [bookId, jsonEncode(bookSettings), now],
        );
      }

      final rawPlans = snapshot['soundtrackPlans'];
      if (rawPlans is List) {
        _db.raw.execute('DELETE FROM soundtrack_plans WHERE book_id = ?', [
          bookId,
        ]);
        final knownTracks = knownSoundtrackTrackIds();
        for (final entry in rawPlans) {
          final stored = StoredSoundtrackPlan.fromJson(
            entry,
            isKnownTrack: knownTracks.contains,
            rejectUnknownTracks: true,
          );
          if (stored != null) saveSoundtrackPlan(bookId, stored);
        }
      }

      final rawNotes = snapshot['bookNotes'];
      final notes = <BookNote>[];
      if (rawNotes is List) {
        for (final entry in rawNotes) {
          notes.add(BookNote.fromJson(entry, fallbackTime: now));
        }
      } else {
        // Backups written before note support only had bookmarks.
        final bookmarks = snapshot['bookmarks'];
        if (bookmarks is List) {
          for (final entry in bookmarks) {
            final map = _asMap(entry);
            if (map == null) continue;
            final position = _asMap(
              map['rawPositionJson'] is String
                  ? _decodeJsonValue(map['rawPositionJson'])
                  : map['positionJson'],
            );
            final created = _intOr(map['createdAt'], now);
            notes.add(
              BookNote(
                id: _stringOr(map['id'], _uuid.v4()),
                type: BookNoteType.bookmark.value,
                cfi: position?['cfi']?.toString() ?? '',
                note: _stringOr(map['label'], ''),
                positionJson: position,
                createdAt: created,
                updatedAt: created,
              ),
            );
          }
        }
      }
      if (notes.isNotEmpty || replaceMetadata) {
        saveBookNotes(bookId, notes, replace: replaceNotes ?? replaceMetadata);
      }

      metadata.rebuildSearchRow(bookId);
      return !exists;
    });
  }

  void _writeSnapshotMetadata(
    String bookId,
    Map<String, Object?> snapshot,
    int now,
  ) {
    _db.raw.execute('DELETE FROM book_authors WHERE book_id = ?', [bookId]);
    final authors = snapshot['authors'];
    if (authors is List) {
      var position = 0;
      for (final entry in authors) {
        final map = _asMap(entry);
        final name = cleanText(map?['name']?.toString());
        if (name == null) continue;
        final role = cleanText(map?['role']?.toString()) ?? 'author';
        final authorId = _findOrCreateAuthor(name);
        _db.raw.execute(
          'INSERT OR IGNORE INTO book_authors(book_id, author_id, role, '
          'position) VALUES (?,?,?,?)',
          [bookId, authorId, role, position++],
        );
      }
    }

    _db.raw.execute('DELETE FROM identifiers WHERE book_id = ?', [bookId]);
    final identifiers = snapshot['identifiers'];
    if (identifiers is List) {
      for (final entry in identifiers) {
        final map = _asMap(entry);
        if (map == null) continue;
        final scheme = _stringOr(map['scheme'], '');
        final value = _stringOr(map['value'], '');
        final normalized = _stringOr(
          map['normalized'],
          normalizeIdentifier(value),
        );
        if (scheme.isEmpty || normalized.isEmpty) continue;
        _db.raw.execute(
          'INSERT OR IGNORE INTO identifiers(book_id, scheme, value, '
          'normalized, is_valid) VALUES (?,?,?,?,?)',
          [
            bookId,
            scheme,
            value.isEmpty ? normalized : value,
            normalized,
            map['isValid'] is bool ? ((map['isValid'] as bool) ? 1 : 0) : null,
          ],
        );
      }
    }

    _db.raw.execute('DELETE FROM book_subjects WHERE book_id = ?', [bookId]);
    final subjects = snapshot['subjects'];
    if (subjects is List) {
      for (final subject in subjects) {
        final value = cleanText(subject?.toString());
        if (value == null) continue;
        _db.raw.execute(
          'INSERT OR IGNORE INTO book_subjects(book_id, value) VALUES (?,?)',
          [bookId, value],
        );
      }
    }

    _db.raw.execute('DELETE FROM metadata_provenance WHERE book_id = ?', [
      bookId,
    ]);
    final provenance = _asMap(snapshot['provenance']);
    if (provenance != null) {
      for (final entry in provenance.entries) {
        final source = entry.value?.toString();
        if (source == null || source.isEmpty) continue;
        _db.raw.execute(
          'INSERT OR REPLACE INTO metadata_provenance(book_id, field, source, '
          'confidence, updated_at) VALUES (?,?,?,NULL,?)',
          [bookId, entry.key, source, now],
        );
      }
    }

    _db.raw.execute('DELETE FROM metadata_locks WHERE book_id = ?', [bookId]);
    final locks = snapshot['locks'];
    if (locks is List) {
      for (final field in locks) {
        final name = field?.toString();
        if (name == null || name.isEmpty) continue;
        _db.raw.execute(
          'INSERT OR IGNORE INTO metadata_locks(book_id, field) VALUES (?,?)',
          [bookId, name],
        );
      }
    }
  }

  String _findOrCreateCollection(String name) {
    final existing = _db.raw.select(
      'SELECT id FROM collections WHERE lower(name) = lower(?) LIMIT 1',
      [name],
    );
    if (existing.isNotEmpty) return existing.first['id'] as String;
    final id = _uuid.v4();
    final rows = _db.raw.select(
      'SELECT COALESCE(MAX(position), -1) + 1 AS p FROM collections',
    );
    _db.raw.execute(
      'INSERT INTO collections(id, name, position) VALUES (?,?,?)',
      [id, name, (rows.first['p'] as num).toInt()],
    );
    return id;
  }

  Object? _decodeJsonValue(Object? raw) {
    if (raw is! String || raw.isEmpty) return null;
    try {
      return jsonDecode(raw);
    } on Object {
      return null;
    }
  }

  Map<String, Object?>? _asMap(Object? value) {
    if (value is Map<String, Object?>) return value;
    if (value is Map) {
      return {for (final entry in value.entries) '${entry.key}': entry.value};
    }
    return null;
  }

  String _stringOr(Object? value, String fallback) {
    if (value is String && value.isNotEmpty) return value;
    return fallback;
  }

  String? _stringOrNull(Object? value) {
    if (value is String && value.isNotEmpty) return value;
    return null;
  }

  int _intOr(Object? value, int fallback) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? fallback;
    return fallback;
  }

  // ---- Sync ----

  Map<String, Object?>? syncBookSnapshot(String bookId) {
    final snapshots = backupBookSnapshots();
    for (final snapshot in snapshots) {
      if (snapshot['id'] == bookId) return snapshot;
    }
    return null;
  }

  void clearSyncPendingForBook(String bookId) {
    _db.raw.execute(
      "DELETE FROM sync_pending WHERE kind = 'book' AND entity_id = ?",
      [bookId],
    );
  }

  void markSyncPendingForBook(String bookId) {
    _db.raw.execute(
      "INSERT INTO sync_pending(kind, entity_id, changed_at) "
      "VALUES ('book', ?, ?) "
      'ON CONFLICT(kind, entity_id) DO UPDATE '
      'SET changed_at = excluded.changed_at',
      [bookId, _now()],
    );
  }

  void applySyncBookSnapshot({
    required Map<String, Object?> snapshot,
    required String filePath,
    String? coverPath,
    bool cloudOnly = false,
  }) {
    final bookId = snapshot['id'] as String;
    _db.transaction(() {
      _db.raw.execute('DELETE FROM collection_books WHERE book_id = ?', [
        bookId,
      ]);
      restoreBackupSnapshot(
        bookId: bookId,
        snapshot: snapshot,
        filePath: filePath,
        coverPath: coverPath,
        replaceMetadata: true,
        replaceNotes: false,
        preferNewerReading: true,
        cloudOnly: cloudOnly,
      );
      clearSyncPendingForBook(bookId);
    });
  }

  /// Marks a synced book as stored only in Google Drive, or clears the mark
  /// once its file is downloaded locally.
  void setBookCloudOnly(String bookId, bool cloudOnly) {
    if (cloudOnly) {
      _db.raw.execute(
        'INSERT OR IGNORE INTO sync_cloud_books(book_id) VALUES (?)',
        [bookId],
      );
    } else {
      _db.raw.execute('DELETE FROM sync_cloud_books WHERE book_id = ?', [
        bookId,
      ]);
    }
  }

  void mergeSyncBookNotes(String bookId, Map<String, Object?> snapshot) {
    final rawNotes = snapshot['bookNotes'];
    if (rawNotes is! List || rawNotes.isEmpty) return;
    final active = _db.raw.select(
      'SELECT 1 FROM books WHERE id = ? AND deleted_at IS NULL',
      [bookId],
    );
    if (active.isEmpty) return;
    final now = _now();
    final notes = [
      for (final entry in rawNotes) BookNote.fromJson(entry, fallbackTime: now),
    ];
    _db.transaction(() {
      saveBookNotes(bookId, notes, replace: false);
      clearSyncPendingForBook(bookId);
    });
  }

  void applySyncBookDeleted(String bookId, int deletedAt) {
    _db.transaction(() {
      final rows = _db.raw.select('SELECT id FROM books WHERE id = ?', [
        bookId,
      ]);
      if (rows.isEmpty) return;
      _db.raw.execute('UPDATE books SET deleted_at = ? WHERE id = ?', [
        deletedAt,
        bookId,
      ]);
      _db.raw.execute('DELETE FROM book_search WHERE book_id = ?', [bookId]);
      clearSyncPendingForBook(bookId);
    });
  }

  bool mergeSyncStatEvent({
    required String bookId,
    required int page,
    required int startTime,
    required int duration,
    required int totalPages,
    String? sessionId,
    String? speedJson,
  }) {
    if (duration <= 0) return false;
    final rows = _db.raw.select('SELECT id FROM books WHERE id = ?', [bookId]);
    if (rows.isEmpty) return false;
    _db.transaction(() {
      _insertPageEvent(
        bookId: bookId,
        page: page,
        startTime: startTime,
        duration: duration,
        totalPages: totalPages < 0 ? 0 : totalPages,
        sessionId: sessionId,
        speedJson: speedJson,
      );
      recomputeBookStats(bookId);
      clearSyncPendingForBook(bookId);
    });
    return true;
  }

  bool hasPendingSyncChanges() {
    final pending = _db.raw.select('SELECT COUNT(*) AS c FROM sync_pending');
    if (((pending.first['c'] as num?)?.toInt() ?? 0) > 0) return true;
    final outbox = _db.raw.select(
      'SELECT COUNT(*) AS c FROM sync_outbox WHERE uploaded = 0',
    );
    if (((outbox.first['c'] as num?)?.toInt() ?? 0) > 0) return true;
    final selection = _db.raw.select(
      "SELECT value FROM sync_meta WHERE key = 'pending_selection'",
    );
    return selection.isNotEmpty && selection.first['value'] == '1';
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
