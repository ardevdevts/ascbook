import 'dart:async';

import 'package:uuid/uuid.dart';

import '../library/library_repository.dart';

class ReadingTracker {
  ReadingTracker({
    required this.repository,
    required this.bookId,
    this.checkpointIntervalSeconds = 30,
  }) {
    if (checkpointIntervalSeconds < minEventSeconds) {
      throw ArgumentError.value(
        checkpointIntervalSeconds,
        'checkpointIntervalSeconds',
        'Must be at least $minEventSeconds seconds',
      );
    }
  }

  static const _uuid = Uuid();
  static const int idleTimeoutSeconds = 180;
  static const int minEventSeconds = 3;

  final LibraryRepository repository;
  final String bookId;
  final int checkpointIntervalSeconds;
  final Stopwatch _clock = Stopwatch();

  Timer? _timer;
  bool _running = false;
  bool _paused = false;
  bool _pausedForBackground = false;
  int _page = 1;
  int _totalPages = 0;
  String? _sessionId;
  int _eventStart = 0;
  Duration _activeDuration = Duration.zero;
  Duration _lastTick = Duration.zero;
  Duration _lastActivity = Duration.zero;

  void start({bool isForeground = true, int initialPage = 1, int? totalPages}) {
    if (_running) return;
    _running = true;
    _paused = !isForeground;
    _pausedForBackground = !isForeground;
    _page = initialPage < 1 ? 1 : initialPage;
    _totalPages = totalPages != null && totalPages > 0 ? totalPages : 0;
    _clock.reset();
    if (isForeground) {
      _clock.start();
      _lastActivity = _clock.elapsed;
      _beginEvent();
      _startTimer();
    }
  }

  void pageChanged(int page, int? totalPages) {
    if (!_running) return;
    final nextPage = page < 1 ? 1 : page;
    final nextTotal = totalPages != null && totalPages > 0
        ? totalPages
        : _totalPages;
    if (nextPage != _page || nextTotal != _totalPages) {
      if (!_paused) {
        _accumulate(_clock.elapsed);
        _flush();
      }
      _page = nextPage;
      _totalPages = nextTotal;
      if (!_paused) _beginEvent();
    }
    activity();
  }

  void activity() {
    if (!_running) return;
    if (_paused) {
      if (_pausedForBackground) return;
      _paused = false;
      _clock.start();
      _lastActivity = _clock.elapsed;
      _beginEvent();
      _startTimer();
      return;
    }
    _lastActivity = _clock.elapsed;
  }

  void pause() {
    if (!_running) return;
    if (_paused) {
      _pausedForBackground = true;
      return;
    }
    _accumulate(_clock.elapsed);
    _flush();
    _paused = true;
    _pausedForBackground = true;
    _sessionId = null;
    _clock.stop();
    _stopTimer();
  }

  void resume() {
    if (!_running || !_paused) return;
    _paused = false;
    _pausedForBackground = false;
    _clock.start();
    _lastActivity = _clock.elapsed;
    _beginEvent();
    _startTimer();
  }

  void dispose() {
    if (_running && !_paused) _accumulate(_clock.elapsed);
    _flush();
    _stopTimer();
    _clock.stop();
    _running = false;
    _paused = true;
    _sessionId = null;
  }

  void _startTimer() {
    _timer ??= Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void _beginEvent() {
    _sessionId ??= _uuid.v4();
    _eventStart = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    _activeDuration = Duration.zero;
    _lastTick = _clock.elapsed;
  }

  void _accumulate(Duration through) {
    final elapsed = through - _lastTick;
    if (elapsed > Duration.zero) _activeDuration += elapsed;
    _lastTick = through;
  }

  void _tick() {
    if (!_running || _paused) return;
    final now = _clock.elapsed;
    final idleLimit =
        _lastActivity + const Duration(seconds: idleTimeoutSeconds);
    if (now - _lastActivity > const Duration(seconds: idleTimeoutSeconds)) {
      _accumulate(idleLimit);
      _flush();
      _paused = true;
      _pausedForBackground = false;
      _sessionId = null;
      _clock.stop();
      _stopTimer();
      return;
    }
    _accumulate(now);
    if (_activeDuration.inSeconds >= checkpointIntervalSeconds) _flush();
  }

  void _flush() {
    final duration = _activeDuration.inSeconds;
    _activeDuration = Duration.zero;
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
