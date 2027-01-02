import 'dart:async';

/// Bounded slot pool shared by every transfer path that must obey one
/// concurrency limit, such as sync-pass downloads and on-demand downloads.
class SyncTransferSlots {
  SyncTransferSlots({required int limit}) : _limit = _normalize(limit);

  int _limit;
  bool _disposed = false;
  int _active = 0;
  final List<Completer<void>> _waiters = <Completer<void>>[];

  static int _normalize(int value) => value < 1 ? 1 : value;

  int get limit => _limit;

  /// Changes the limit for running and future acquisitions. Raising the limit
  /// immediately wakes waiting callers; lowering it lets active work finish
  /// before new work starts.
  void updateLimit(int value) {
    final next = _normalize(value);
    if (next == _limit) return;
    _limit = next;
    _wakeWaiters();
  }

  /// Waits for a slot and returns false when the pool has been disposed.
  Future<bool> acquire() async {
    while (true) {
      if (_disposed) return false;
      if (_active < _limit) {
        _active++;
        return true;
      }
      final waiter = Completer<void>();
      _waiters.add(waiter);
      await waiter.future;
    }
  }

  void release() {
    if (_active > 0) _active--;
    _wakeWaiters();
  }

  void dispose() {
    _disposed = true;
    _wakeWaiters();
  }

  void _wakeWaiters() {
    while (_waiters.isNotEmpty) {
      _waiters.removeAt(0).complete();
    }
  }
}
