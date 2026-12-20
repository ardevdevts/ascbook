import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../core/db/app_database.dart';
import '../library/library_repository.dart';

/// Hybrid Logical Clock value. Ties break by device id.
class SyncClock implements Comparable<SyncClock> {
  const SyncClock(this.ms, this.counter, this.deviceId);

  final int ms;
  final int counter;
  final String deviceId;

  List<Object> toJson() => [ms, counter, deviceId];

  static SyncClock? fromJson(Object? raw) {
    if (raw is! List || raw.length < 3) return null;
    final ms = raw[0];
    final counter = raw[1];
    final device = raw[2];
    if (ms is! num || counter is! num || device is! String) return null;
    return SyncClock(ms.toInt(), counter.toInt(), device);
  }

  @override
  int compareTo(SyncClock other) {
    final byMs = ms.compareTo(other.ms);
    if (byMs != 0) return byMs;
    final byCounter = counter.compareTo(other.counter);
    if (byCounter != 0) return byCounter;
    return deviceId.compareTo(other.deviceId);
  }

  @override
  bool operator ==(Object other) =>
      other is SyncClock &&
      ms == other.ms &&
      counter == other.counter &&
      deviceId == other.deviceId;

  @override
  int get hashCode => Object.hash(ms, counter, deviceId);

  @override
  String toString() => '$ms:$counter:$deviceId';
}

class SyncOutboxRow {
  const SyncOutboxRow({
    required this.seq,
    required this.kind,
    required this.entityId,
    required this.clock,
    required this.payload,
  });

  final int seq;
  final String kind;
  final String entityId;
  final SyncClock clock;
  final Map<String, Object?> payload;

  Map<String, Object?> toJson() => {
    'kind': kind,
    'id': entityId,
    'clock': clock.toJson(),
    'payload': payload,
  };

  static Map<String, Object?> decodeOp(Map<String, dynamic> json) => {
    'kind': json['kind'],
    'id': json['id'],
    'clock': json['clock'],
    'payload': json['payload'],
  };
}

class SyncPeer {
  const SyncPeer({
    required this.peerId,
    required this.snapshotSeq,
    required this.appliedSeq,
  });

  final String peerId;
  final int snapshotSeq;
  final int appliedSeq;
}

/// Local SQLite side of the operation-log sync.
///
/// The repository triggers write touched book ids into `sync_pending`. This
/// store turns them into immutable clocked outbox operations, uploads batches
/// through [GoogleDriveApi], and applies remote operations with last-writer
/// wins per entity.
class SyncLocalStore {
  SyncLocalStore(this.repository) : _db = repository.database;

  final LibraryRepository repository;
  final AppDatabase _db;

  static const _uuid = Uuid();

  String get deviceId {
    final existing = _meta('device_id');
    if (existing != null && existing.isNotEmpty) return existing;
    final id = _uuid.v4();
    _setMeta('device_id', id);
    return id;
  }

  String? _meta(String key) {
    final rows = _db.raw.select('SELECT value FROM sync_meta WHERE key = ?', [
      key,
    ]);
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  void _setMeta(String key, String value) {
    _db.raw.execute(
      'INSERT INTO sync_meta(key, value) VALUES (?,?) '
      'ON CONFLICT(key) DO UPDATE SET value = excluded.value',
      [key, value],
    );
  }

  int? _metaInt(String key) => int.tryParse(_meta(key) ?? '');

  int get ownBatchSeq => _metaInt('own_batch_seq') ?? 0;

  /// Advances the local HLC for a write that happened at [changedAtMs].
  SyncClock nextClock([int? changedAtMs]) {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final wall = changedAtMs != null && changedAtMs > now ? changedAtMs : now;
    final lastMs = _metaInt('hlc_ms') ?? 0;
    final lastCounter = _metaInt('hlc_counter') ?? 0;
    final device = deviceId;
    final SyncClock clock;
    if (wall > lastMs) {
      clock = SyncClock(wall, 0, device);
    } else {
      clock = SyncClock(lastMs, lastCounter + 1, device);
    }
    _setMeta('hlc_ms', '${clock.ms}');
    _setMeta('hlc_counter', '${clock.counter}');
    return clock;
  }

  SyncClock? clockFor(String kind, String entityId) {
    final rows = _db.raw.select(
      'SELECT clock_ms, clock_counter, device_id FROM sync_clocks '
      'WHERE kind = ? AND entity_id = ?',
      [kind, entityId],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    return SyncClock(
      (row['clock_ms'] as num).toInt(),
      (row['clock_counter'] as num).toInt(),
      row['device_id'] as String,
    );
  }

  void setClock(String kind, String entityId, SyncClock clock) {
    _db.raw.execute(
      'INSERT INTO sync_clocks(kind, entity_id, clock_ms, clock_counter, '
      'device_id) VALUES (?,?,?,?,?) '
      'ON CONFLICT(kind, entity_id) DO UPDATE SET '
      'clock_ms = excluded.clock_ms, clock_counter = excluded.clock_counter, '
      'device_id = excluded.device_id',
      [kind, entityId, clock.ms, clock.counter, clock.deviceId],
    );
  }

  void observeClock(SyncClock clock) {
    final lastMs = _metaInt('hlc_ms') ?? 0;
    final lastCounter = _metaInt('hlc_counter') ?? 0;
    if (clock.ms > lastMs ||
        (clock.ms == lastMs && clock.counter > lastCounter)) {
      _setMeta('hlc_ms', '${clock.ms}');
      _setMeta('hlc_counter', '${clock.counter}');
    }
  }

  /// Marks the local selection as changed so the next flush publishes it.
  void enqueueSelection(Set<String> hashes) {
    _setMeta('pending_selection', '1');
    _setMeta('pending_selection_value', jsonEncode(hashes.toList()..sort()));
  }

  Set<String>? localSelection() {
    final raw = _meta('selection');
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return null;
      return {
        for (final value in decoded)
          if (value is String && value.isNotEmpty) value,
      };
    } on Object {
      return null;
    }
  }

  Set<String>? applyRemoteSelection(Object? payload) {
    if (payload is! Map || payload['hashes'] is! List) return null;
    final hashes = <String>{
      for (final value in payload['hashes'] as List)
        if (value is String && value.isNotEmpty) value,
    };
    _setMeta('selection', jsonEncode(hashes.toList()..sort()));
    return hashes;
  }

  void _emit(
    String kind,
    String entityId,
    SyncClock clock,
    Map<String, Object?> payload,
  ) {
    _db.raw.execute(
      'INSERT INTO sync_outbox(entity_kind, entity_id, clock_ms, '
      'clock_counter, device_id, payload_json) VALUES (?,?,?,?,?,?)',
      [
        kind,
        entityId,
        clock.ms,
        clock.counter,
        clock.deviceId,
        jsonEncode(payload),
      ],
    );
    setClock(kind, entityId, clock);
  }

  /// Converts every pending local change into clocked outbox operations.
  ///
  /// When [selectedHashes] is given, books whose Readest MD5 is not selected
  /// are skipped and their pending marker is dropped; selecting a book later
  /// marks it pending again.
  int materialize({Set<String>? selectedHashes}) {
    var emitted = 0;
    _db.transaction(() {
      final pending = _db.raw.select(
        'SELECT kind, entity_id, changed_at FROM sync_pending '
        'ORDER BY changed_at ASC, entity_id ASC',
      );
      for (final row in pending) {
        final kind = row['kind'] as String;
        final bookId = row['entity_id'] as String;
        final changedAt = (row['changed_at'] as num?)?.toInt();
        if (kind != 'book') continue;
        if (selectedHashes != null) {
          final md5 = repository.readestMd5ForBook(bookId);
          final selected = md5 != null
              ? selectedHashes.contains(md5)
              : clockFor('book', bookId) != null;
          if (!selected) {
            _db.raw.execute(
              "DELETE FROM sync_pending WHERE kind = 'book' AND entity_id = ?",
              [bookId],
            );
            continue;
          }
        }
        final books = _db.raw.select(
          'SELECT deleted_at FROM books WHERE id = ?',
          [bookId],
        );
        final exists = books.isNotEmpty;
        final deleted = !exists || books.first['deleted_at'] != null;
        final SyncClock clock = nextClock(changedAt);
        if (deleted) {
          _emit('book', bookId, clock, const {'deleted': true});
        } else {
          final snapshot = repository.syncBookSnapshot(bookId);
          if (snapshot == null) {
            _emit('book', bookId, clock, const {'deleted': true});
          } else {
            _emit('book', bookId, clock, {'deleted': false, 'book': snapshot});
          }
        }
        emitted++;
        _emitEventsForBook(bookId, changedAt);
        _db.raw.execute(
          "DELETE FROM sync_pending WHERE kind = 'book' AND entity_id = ?",
          [bookId],
        );
      }
      if (_meta('pending_selection') == '1') {
        final hashes = <String>{};
        try {
          final decoded = jsonDecode(_meta('pending_selection_value') ?? '[]');
          if (decoded is List) {
            for (final value in decoded) {
              if (value is String && value.isNotEmpty) hashes.add(value);
            }
          }
        } on Object {
          // Keep the previous selection when the payload is corrupt.
        }
        final clock = nextClock();
        _emit('selection', 'selected', clock, {
          'hashes': hashes.toList()..sort(),
        });
        _setMeta('selection', jsonEncode(hashes.toList()..sort()));
        _setMeta('pending_selection', '0');
        emitted++;
      }
    });
    return emitted;
  }

  void _emitEventsForBook(String bookId, int? changedAt) {
    final events = _db.raw.select(
      'SELECT page, start_time, duration, total_pages, speed_json, session_id '
      'FROM reading_events WHERE book_id = ? ORDER BY start_time ASC',
      [bookId],
    );
    for (final event in events) {
      final page = (event['page'] as num).toInt();
      final start = (event['start_time'] as num).toInt();
      final key = '$bookId|$page|$start';
      final existing = _db.raw.select(
        'SELECT 1 FROM sync_emitted_events WHERE event_key = ?',
        [key],
      );
      if (existing.isNotEmpty) continue;
      _db.raw.execute(
        'INSERT OR IGNORE INTO sync_emitted_events(event_key) VALUES (?)',
        [key],
      );
      final clock = nextClock(changedAt);
      _emit('stat_event', key, clock, {
        'bookId': bookId,
        'page': page,
        'startTime': start,
        'duration': (event['duration'] as num).toInt(),
        'totalPages': (event['total_pages'] as num?)?.toInt() ?? 0,
        'speedJson': event['speed_json'] as String?,
        'sessionId': event['session_id'] as String?,
      });
    }
  }

  void markEventEmitted(String key) {
    _db.raw.execute(
      'INSERT OR IGNORE INTO sync_emitted_events(event_key) VALUES (?)',
      [key],
    );
  }

  void clearPendingForBook(String bookId) {
    _db.raw.execute(
      "DELETE FROM sync_pending WHERE kind = 'book' AND entity_id = ?",
      [bookId],
    );
  }

  List<SyncOutboxRow> pendingOutbox() {
    final rows = _db.raw.select(
      'SELECT seq, entity_kind, entity_id, clock_ms, clock_counter, '
      'device_id, payload_json FROM sync_outbox WHERE uploaded = 0 '
      'ORDER BY seq ASC',
    );
    return [
      for (final row in rows)
        SyncOutboxRow(
          seq: (row['seq'] as num).toInt(),
          kind: row['entity_kind'] as String,
          entityId: row['entity_id'] as String,
          clock: SyncClock(
            (row['clock_ms'] as num).toInt(),
            (row['clock_counter'] as num).toInt(),
            row['device_id'] as String,
          ),
          payload: (jsonDecode(row['payload_json'] as String) as Map)
              .cast<String, Object?>(),
        ),
    ];
  }

  void updateOutboxPayload(int seq, Map<String, Object?> payload) {
    _db.raw.execute('UPDATE sync_outbox SET payload_json = ? WHERE seq = ?', [
      jsonEncode(payload),
      seq,
    ]);
  }

  void markBatchUploaded(Iterable<int> seqs, int batchSeq) {
    _db.transaction(() {
      for (final seq in seqs) {
        _db.raw.execute('UPDATE sync_outbox SET uploaded = 1 WHERE seq = ?', [
          seq,
        ]);
      }
      _setMeta('own_batch_seq', '$batchSeq');
    });
  }

  /// Latest state authored by this device, for log compaction snapshots.
  List<SyncOutboxRow> latestAuthoredOps() {
    final device = deviceId;
    final rows = _db.raw.select(
      'SELECT o.seq, o.entity_kind, o.entity_id, o.clock_ms, '
      'o.clock_counter, o.device_id, o.payload_json FROM sync_outbox o '
      'JOIN sync_clocks c ON c.kind = o.entity_kind '
      'AND c.entity_id = o.entity_id AND c.clock_ms = o.clock_ms '
      'AND c.clock_counter = o.clock_counter AND c.device_id = o.device_id '
      'WHERE o.device_id = ? ORDER BY o.seq ASC',
      [device],
    );
    return [
      for (final row in rows)
        SyncOutboxRow(
          seq: (row['seq'] as num).toInt(),
          kind: row['entity_kind'] as String,
          entityId: row['entity_id'] as String,
          clock: SyncClock(
            (row['clock_ms'] as num).toInt(),
            (row['clock_counter'] as num).toInt(),
            row['device_id'] as String,
          ),
          payload: (jsonDecode(row['payload_json'] as String) as Map)
              .cast<String, Object?>(),
        ),
    ];
  }

  SyncPeer peer(String peerId) {
    final rows = _db.raw.select(
      'SELECT snapshot_seq, applied_seq FROM sync_peers WHERE peer_id = ?',
      [peerId],
    );
    if (rows.isEmpty) {
      return SyncPeer(peerId: peerId, snapshotSeq: 0, appliedSeq: 0);
    }
    return SyncPeer(
      peerId: peerId,
      snapshotSeq: (rows.first['snapshot_seq'] as num).toInt(),
      appliedSeq: (rows.first['applied_seq'] as num).toInt(),
    );
  }

  void savePeer(SyncPeer peer) {
    _db.raw.execute(
      'INSERT INTO sync_peers(peer_id, snapshot_seq, applied_seq) '
      'VALUES (?,?,?) ON CONFLICT(peer_id) DO UPDATE SET '
      'snapshot_seq = MAX(snapshot_seq, excluded.snapshot_seq), '
      'applied_seq = MAX(applied_seq, excluded.applied_seq)',
      [peer.peerId, peer.snapshotSeq, peer.appliedSeq],
    );
  }
}
