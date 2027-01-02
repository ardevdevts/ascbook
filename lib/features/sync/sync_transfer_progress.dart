enum SyncTransferDirection { upload, download }

/// Byte progress for one book during a sync pass or on-demand download.
class SyncTransferProgress {
  const SyncTransferProgress({
    required this.bookId,
    required this.direction,
    required this.transferredBytes,
    required this.totalBytes,
    required this.bytesPerSecond,
    required this.complete,
  });

  final String bookId;
  final SyncTransferDirection direction;
  final int transferredBytes;
  final int totalBytes;
  final double bytesPerSecond;
  final bool complete;

  double get fraction {
    if (totalBytes <= 0) return complete ? 1 : 0;
    return (transferredBytes / totalBytes).clamp(0.0, 1.0);
  }

  int get percent {
    if (complete) return 100;
    if (totalBytes <= 0) return 0;
    return ((transferredBytes * 100) ~/ totalBytes).clamp(0, 99);
  }
}

/// Byte progress across every transfer in the active phase.
class SyncOverallProgress {
  const SyncOverallProgress({
    required this.direction,
    required this.transferredBytes,
    required this.totalBytes,
    required this.bytesPerSecond,
    required this.completedCount,
    required this.activeCount,
    required this.totalCount,
  });

  final SyncTransferDirection direction;
  final int transferredBytes;
  final int totalBytes;
  final double bytesPerSecond;
  final int completedCount;
  final int activeCount;
  final int totalCount;

  bool get complete => totalCount > 0 && completedCount >= totalCount;

  double get fraction {
    if (totalBytes <= 0) return complete ? 1 : 0;
    return (transferredBytes / totalBytes).clamp(0.0, 1.0);
  }

  int get percent {
    if (complete) return 100;
    if (totalBytes <= 0) return 0;
    return ((transferredBytes * 100) ~/ totalBytes).clamp(0, 99);
  }
}

/// One file transfer planned for a phase.
class SyncTransferPlan {
  const SyncTransferPlan({
    required this.taskId,
    required this.bookId,
    required this.totalBytes,
  });

  final String taskId;
  final String bookId;
  final int totalBytes;
}

/// Aggregates byte updates for one sync phase into per-book and overall
/// progress snapshots, including sliding-window transfer speeds.
class SyncTransferTracker {
  SyncTransferTracker({
    DateTime Function()? clock,
    this.reportInterval = const Duration(milliseconds: 100),
    this.rateWindow = const Duration(seconds: 3),
    this.onUpdate,
  }) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final Duration reportInterval;
  final Duration rateWindow;
  void Function(SyncTransferProgress? transfer, SyncOverallProgress? overall)?
  onUpdate;

  SyncTransferDirection? _direction;
  final Map<String, _TransferTask> _tasks = {};
  final Map<String, _BookState> _books = {};
  _RateMeter? _overallMeter;
  DateTime? _lastEmitAt;

  void beginPhase(
    SyncTransferDirection direction,
    Iterable<SyncTransferPlan> plans,
  ) {
    _direction = direction;
    _tasks.clear();
    _books.clear();
    final now = _clock();
    _overallMeter = _RateMeter(now, rateWindow);
    _lastEmitAt = null;
    for (final plan in plans) {
      _tasks[plan.taskId] = _TransferTask(plan);
      _books
          .putIfAbsent(plan.bookId, () => _BookState(plan.bookId, direction))
          .taskIds
          .add(plan.taskId);
    }
    _emit(now: now, force: true);
  }

  void startTask(String taskId) {
    final task = _tasks[taskId];
    if (task == null || task.started) return;
    task.started = true;
    final book = _books[task.bookId];
    if (book != null && book.meter == null) {
      book.meter = _RateMeter(_clock(), rateWindow);
    }
    final now = _clock();
    _emit(now: now, bookId: task.bookId, force: true);
  }

  void updateTask(String taskId, int transferredBytes, {int? totalBytes}) {
    final task = _tasks[taskId];
    if (task == null) return;
    if (totalBytes != null && totalBytes > 0) {
      task.totalBytes = totalBytes;
    }
    if (!task.started) {
      task.started = true;
      final book = _books[task.bookId];
      if (book != null && book.meter == null) {
        book.meter = _RateMeter(_clock(), rateWindow);
      }
    }
    final received = task.totalBytes > 0
        ? transferredBytes.clamp(0, task.totalBytes)
        : (transferredBytes < 0 ? 0 : transferredBytes);
    final delta = received - task.transferredBytes;
    if (delta <= 0) return;
    task.transferredBytes = received;
    final now = _clock();
    _overallMeter?.add(now, delta);
    _books[task.bookId]?.meter?.add(now, delta);
    _emit(now: now, bookId: task.bookId, force: false);
  }

  void completeTask(String taskId) {
    final task = _tasks[taskId];
    if (task == null || task.completed) return;
    task.started = true;
    task.completed = true;
    final book = _books[task.bookId];
    if (book != null && book.meter == null) {
      book.meter = _RateMeter(_clock(), rateWindow);
    }
    final remaining = task.totalBytes - task.transferredBytes;
    if (remaining > 0) {
      final now = _clock();
      task.transferredBytes = task.totalBytes;
      _overallMeter?.add(now, remaining);
      book?.meter?.add(now, remaining);
    }
    _emit(now: _clock(), bookId: task.bookId, force: true);
  }

  void _emit({required DateTime now, String? bookId, required bool force}) {
    if (!force &&
        _lastEmitAt != null &&
        now.difference(_lastEmitAt!) < reportInterval) {
      return;
    }
    _lastEmitAt = now;
    final direction = _direction;
    if (direction == null) return;
    final transfer = bookId == null ? null : _buildBook(bookId, now);
    final overall = _buildOverall(direction, now);
    onUpdate?.call(transfer, overall);
  }

  SyncTransferProgress? _buildBook(String bookId, DateTime now) {
    final book = _books[bookId];
    if (book == null) return null;
    var transferred = 0;
    var total = 0;
    var complete = book.taskIds.isNotEmpty;
    for (final taskId in book.taskIds) {
      final task = _tasks[taskId];
      if (task == null) continue;
      transferred += task.transferredBytes;
      total += task.totalBytes;
      if (!task.completed) complete = false;
    }
    return SyncTransferProgress(
      bookId: book.bookId,
      direction: book.direction,
      transferredBytes: transferred,
      totalBytes: total,
      bytesPerSecond: book.meter?.rate(now) ?? 0,
      complete: complete,
    );
  }

  SyncOverallProgress _buildOverall(
    SyncTransferDirection direction,
    DateTime now,
  ) {
    var transferred = 0;
    var total = 0;
    var completed = 0;
    var active = 0;
    for (final task in _tasks.values) {
      transferred += task.transferredBytes;
      total += task.totalBytes;
      if (task.completed) {
        completed++;
      } else if (task.started) {
        active++;
      }
    }
    return SyncOverallProgress(
      direction: direction,
      transferredBytes: transferred,
      totalBytes: total,
      bytesPerSecond: _overallMeter?.rate(now) ?? 0,
      completedCount: completed,
      activeCount: active,
      totalCount: _tasks.length,
    );
  }
}

class _TransferTask {
  _TransferTask(this.plan) : totalBytes = plan.totalBytes;

  final SyncTransferPlan plan;
  String get taskId => plan.taskId;
  String get bookId => plan.bookId;
  int totalBytes;
  int transferredBytes = 0;
  bool started = false;
  bool completed = false;
}

class _BookState {
  _BookState(this.bookId, this.direction);

  final String bookId;
  final SyncTransferDirection direction;
  final List<String> taskIds = [];
  _RateMeter? meter;
}

class _RateMeter {
  _RateMeter(DateTime start, this.window) {
    _samples.add((at: start, bytes: 0));
  }

  final Duration window;
  final List<({DateTime at, int bytes})> _samples = [];
  int _total = 0;

  void add(DateTime at, int delta) {
    _total += delta;
    if (_samples.isNotEmpty && _samples.last.at.isAtSameMomentAs(at)) {
      _samples[_samples.length - 1] = (at: at, bytes: _total);
    } else {
      _samples.add((at: at, bytes: _total));
    }
    _trim(at);
  }

  void _trim(DateTime now) {
    final cutoff = now.subtract(window);
    while (_samples.length > 2 && !_samples[1].at.isAfter(cutoff)) {
      _samples.removeAt(0);
    }
  }

  double rate(DateTime now) {
    if (_samples.length < 2) return 0;
    _trim(now);
    final first = _samples.first;
    final last = _samples.last;
    if (now.difference(last.at) > window) return 0;
    final millis = last.at.difference(first.at).inMilliseconds;
    if (millis <= 0) return 0;
    final bytes = last.bytes - first.bytes;
    if (bytes <= 0) return 0;
    return bytes * 1000 / millis;
  }
}

String formatTransferBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
  final mb = kb / 1024;
  if (mb < 1024) return '${mb.toStringAsFixed(1)} MB';
  final gb = mb / 1024;
  return '${gb.toStringAsFixed(1)} GB';
}

String formatTransferSpeed(double bytesPerSecond) {
  if (!bytesPerSecond.isFinite || bytesPerSecond <= 0) return '';
  final rounded = bytesPerSecond.round();
  if (rounded <= 0) return '';
  return '${formatTransferBytes(rounded)}/s';
}
