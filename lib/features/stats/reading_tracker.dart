import 'dart:async';

import 'package:uuid/uuid.dart';

import '../library/library_repository.dart';

/// Records active reading time as Readest-compatible page events.
///
/// Time counts while the tracker is running and the app is in the foreground.
/// A gap of more than 180 seconds ends the session; events shorter than three
/// seconds are dropped, matching Readest's tracker settings.
class ReadingTracker {
  ReadingTracker({
    required this.repository,
    required this.bookId,
  });

  static const _uuid = Uuid();
  static const int idleTimeoutSeconds = 180;
  static const int minEventSeconds = 3;

  final LibraryRepository repository;
  final String bookId;

  Timer? _timer;
  bool _running = false;
  bool _paused = false;
  int _page = 1;
  int _totalPages = 0;
  String? _sessionId;
  int _eventStart = 0;
  int _activeSeconds = 0;
  DateTime? _lastTick;
  DateTime? _lastActivity;

  void start() {
    if (_running) return;
    _running = true;
    _paused = false;
    _lastTick = DateTime.now();
    _lastActivity = _lastTick;
    _beginEvent();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void pageChanged(int page, int? totalPages) {
    if (!_running) return;
    final nextPage = page < 1 ? 1 : page;
    final nextTotal = totalPages != null && totalPages > 0
        ? totalPages
        : _totalPages;
    if (nextPage != _page || nextTotal != _totalPages) {
      _flush();
      _page = nextPage;
      _totalPages = nextTotal;
      _beginEvent();
    }
    activity();
  }

  /// Marks reader interaction, which resets the idle timer.
  void activity() {
    if (!_running) return;
    _lastActivity = DateTime.now();
    if (_paused) {
      _paused = false;
      _beginEvent();
    }
  }

  /// Stops counting while the app is in the background.
  void pause() {
    if (!_running || _paused) return;
    _flush();
    _paused = true;
  }

  void resume() {
    if (!_running || !_paused) return;
    _paused = false;
    _lastTick = DateTime.now();
    _lastActivity = _lastTick;
    _beginEvent();
  }

  void dispose() {
    _flush();
    _timer?.cancel();
    _timer = null;
    _running = false;
  }

  void _beginEvent() {
    _sessionId ??= _uuid.v4();
    _eventStart = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    _activeSeconds = 0;
    _lastTick = DateTime.now();
  }

  void _tick() {
    if (!_running || _paused) return;
    final now = DateTime.now();
    final lastActivity = _lastActivity;
    if (lastActivity != null &&
        now.difference(lastActivity).inSeconds > idleTimeoutSeconds) {
      _flush();
      _paused = true;
      _sessionId = null;
      return;
    }
    final lastTick = _lastTick;
    _lastTick = now;
    if (lastTick == null) return;
    final elapsed = now.difference(lastTick).inSeconds;
    if (elapsed > 0) _activeSeconds += elapsed;
  }

  void _flush() {
    final duration = _activeSeconds;
    _activeSeconds = 0;
    if (duration < minEventSeconds) {
      _eventStart = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
      return;
    }
    final sessionId = _sessionId ??= _uuid.v4();
    repository.recordPageEvent(
      bookId: bookId,
      page: _page,
      startTime: _eventStart,
      duration: duration,
      totalPages: _totalPages,
      sessionId: sessionId,
    );
    _eventStart = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
  }
}
