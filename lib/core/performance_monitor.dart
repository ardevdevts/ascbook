import 'dart:ffi';
import 'dart:io';
import 'dart:math' as math;

import 'package:ffi/ffi.dart';
import 'package:flutter/scheduler.dart';

typedef _GetCurrentProcessNative = IntPtr Function();
typedef _GetCurrentProcess = int Function();

typedef _GetProcessTimesNative = Int32 Function(
  IntPtr process,
  Pointer<Uint64> creation,
  Pointer<Uint64> exit,
  Pointer<Uint64> kernel,
  Pointer<Uint64> user,
);
typedef _GetProcessTimes = int Function(
  int process,
  Pointer<Uint64> creation,
  Pointer<Uint64> exit,
  Pointer<Uint64> kernel,
  Pointer<Uint64> user,
);

typedef _GetSystemTimesNative = Int32 Function(
  Pointer<Uint64> idle,
  Pointer<Uint64> kernel,
  Pointer<Uint64> user,
);
typedef _GetSystemTimes = int Function(
  Pointer<Uint64> idle,
  Pointer<Uint64> kernel,
  Pointer<Uint64> user,
);

/// Best-effort sampling of AscBook's own resource usage.
///
/// Memory (resident set size) and UI frame timings are sampled on every
/// platform. CPU usage is measured on Windows (via `kernel32`) and on
/// Linux/Android (via `/proc`); on other platforms it is reported as
/// unavailable because there is no portable, sandbox-safe API for it.
class PerformanceMonitor {
  PerformanceMonitor._();
  static final PerformanceMonitor instance = PerformanceMonitor._();

  DateTime _appStartedAt = DateTime.now();

  int _rssBytes = 0;
  int _peakRssBytes = 0;

  int? _lastFrameTimeUs;
  final _frameIntervalsUs = <int>[];
  int _jankyFrames = 0;

  /// Previous CPU tick samples, for computing a delta-based percent.
  int? _lastProcessTicks;
  int? _lastSystemTicks;

  static const int _maxFrameSamples = 600;
  static const int _jankThresholdUs = 16 * 1000 + 667; // one frame at 60 fps

  /// Gaps longer than this mean the app was idle (no frames were scheduled),
  /// not that a single frame took that long.
  static const int _idleGapThresholdUs = 1000 * 1000;

  bool _sampling = false;
  bool _frameCallbackRegistered = false;

  /// Record the app launch time so uptime reflects the whole process lifetime.
  void markAppStart() {
    _appStartedAt = DateTime.now();
  }

  /// Start collecting frame timings. Call when the debug screen opens.
  void start() {
    if (_sampling) return;
    _sampling = true;
    _lastFrameTimeUs = null;
    if (!_frameCallbackRegistered) {
      _frameCallbackRegistered = true;
      SchedulerBinding.instance.addPersistentFrameCallback(_onFrame);
    }
  }

  /// Stop collecting frame timings. Call when the debug screen closes.
  void stop() {
    _sampling = false;
  }

  /// Reset peak memory, frame, and CPU samples.
  void reset() {
    _peakRssBytes = _rssBytes;
    _jankyFrames = 0;
    _frameIntervalsUs.clear();
    _lastFrameTimeUs = null;
    _lastProcessTicks = null;
    _lastSystemTicks = null;
  }

  void _onFrame(Duration frameTime) {
    if (!_sampling) return;
    final nowUs = frameTime.inMicroseconds;
    final previousUs = _lastFrameTimeUs;
    _lastFrameTimeUs = nowUs;
    if (previousUs == null) return;
    final interval = nowUs - previousUs;
    if (interval <= 0 || interval > _idleGapThresholdUs) return;
    _frameIntervalsUs.add(interval);
    if (_frameIntervalsUs.length > _maxFrameSamples) {
      _frameIntervalsUs.removeAt(0);
    }
    if (interval > _jankThresholdUs) {
      _jankyFrames++;
    }
  }

  void _sampleMemory() {
    try {
      final rss = ProcessInfo.currentRss;
      _rssBytes = rss;
      if (rss > _peakRssBytes) _peakRssBytes = rss;
    } on Object {
      // Memory reporting is unsupported on this platform.
    }
  }

  /// Latest sampled metrics. Call roughly once per second.
  PerformanceSnapshot snapshot() {
    _sampleMemory();
    final cpuPercent = _sampleCpuPercent();
    final uptime = DateTime.now().difference(_appStartedAt);
    final intervals = _frameIntervalsUs;
    double averageFrameUs = 0;
    double maxFrameUs = 0;
    if (intervals.isNotEmpty) {
      var total = 0;
      for (final interval in intervals) {
        total += interval;
      }
      averageFrameUs = total / intervals.length;
      maxFrameUs = intervals.reduce(math.max).toDouble();
    }
    return PerformanceSnapshot(
      rssBytes: _rssBytes,
      peakRssBytes: _peakRssBytes,
      cpuPercent: cpuPercent,
      uptime: uptime,
      averageFrameUs: averageFrameUs,
      maxFrameUs: maxFrameUs,
      jankyFrames: _jankyFrames,
      frameCount: intervals.length,
    );
  }

  int? _sampleCpuPercent() {
    if (Platform.isWindows) return _windowsCpuPercent();
    if (Platform.isLinux || Platform.isAndroid) return _linuxCpuPercent();
    return null;
  }

  int? _windowsCpuPercent() {
    final buffer = calloc<Uint64>(7);
    try {
      final kernel32 = DynamicLibrary.open('kernel32.dll');
      final getCurrentProcess = kernel32
          .lookupFunction<_GetCurrentProcessNative, _GetCurrentProcess>(
            'GetCurrentProcess',
          );
      final getProcessTimes = kernel32
          .lookupFunction<_GetProcessTimesNative, _GetProcessTimes>(
            'GetProcessTimes',
          );
      final getSystemTimes = kernel32
          .lookupFunction<_GetSystemTimesNative, _GetSystemTimes>(
            'GetSystemTimes',
          );

      // creation, exit, process kernel, process user, idle, system kernel,
      // system user.
      final creation = buffer;
      final exit = buffer + 1;
      final processKernel = buffer + 2;
      final processUser = buffer + 3;
      final idle = buffer + 4;
      final systemKernel = buffer + 5;
      final systemUser = buffer + 6;
      final process = getCurrentProcess();
      if (getProcessTimes(
            process,
            creation,
            exit,
            processKernel,
            processUser,
          ) ==
          0) {
        return null;
      }
      if (getSystemTimes(idle, systemKernel, systemUser) == 0) {
        return null;
      }
      final processTicks = processKernel.value + processUser.value;
      // Kernel time already includes idle time.
      final systemTicks = systemKernel.value + systemUser.value;
      return _cpuPercent(processTicks, systemTicks);
    } on Object {
      return null;
    } finally {
      calloc.free(buffer);
    }
  }

  int? _linuxCpuPercent() {
    try {
      final stat = File('/proc/stat').readAsStringSync();
      final systemTicks = _totalJiffies(stat.split('\n').first);
      final self = File('/proc/self/stat').readAsStringSync();
      final processTicks = _processJiffies(self);
      return _cpuPercent(processTicks, systemTicks);
    } on Object {
      return null;
    }
  }

  int? _cpuPercent(int processTicks, int systemTicks) {
    final lastProcess = _lastProcessTicks;
    final lastSystem = _lastSystemTicks;
    _lastProcessTicks = processTicks;
    _lastSystemTicks = systemTicks;
    if (lastProcess == null || lastSystem == null) return null;
    final processDelta = processTicks - lastProcess;
    final systemDelta = systemTicks - lastSystem;
    if (systemDelta <= 0 || processDelta < 0) return null;
    return (processDelta / systemDelta * 100).round().clamp(0, 100);
  }

  /// Sum of all jiffy counters on the aggregate `cpu` line of /proc/stat.
  static int _totalJiffies(String line) {
    var total = 0;
    for (final part in line.split(RegExp(r'\s+')).skip(1)) {
      final value = int.tryParse(part);
      if (value != null) {
        total += value;
      }
    }
    return total;
  }

  /// `utime + stime` of the current process from /proc/self/stat, in jiffies.
  static int _processJiffies(String line) {
    final marker = line.indexOf(')');
    if (marker < 0) return 0;
    // The command name (field 2) may contain spaces and parentheses, so the
    // fixed fields start right after the closing parenthesis.
    final fields = line.substring(marker + 2).split(RegExp(r'\s+'));
    // Fields after the command name: state, ppid, ..., utime (12th), stime
    // (13th).
    if (fields.length < 13) return 0;
    final utime = int.tryParse(fields[11]) ?? 0;
    final stime = int.tryParse(fields[12]) ?? 0;
    return utime + stime;
  }
}

/// One sample of resource and performance metrics.
class PerformanceSnapshot {
  const PerformanceSnapshot({
    required this.rssBytes,
    required this.peakRssBytes,
    this.cpuPercent,
    required this.uptime,
    required this.averageFrameUs,
    required this.maxFrameUs,
    required this.jankyFrames,
    required this.frameCount,
  });

  /// Current resident set size of the app process, in bytes.
  final int rssBytes;

  /// Peak resident set size observed since the monitor started, in bytes.
  final int peakRssBytes;

  /// CPU usage as a percent of total processor capacity, or `null` when the
  /// platform does not support measuring it or not enough samples exist yet.
  final int? cpuPercent;

  /// How long ago the monitor started.
  final Duration uptime;

  /// Average frame interval, in microseconds, over the rolling sample window.
  final double averageFrameUs;

  /// Slowest frame interval observed, in microseconds.
  final double maxFrameUs;

  /// Frames slower than one 60 fps frame (~16.7 ms).
  final int jankyFrames;

  /// Number of frame intervals in the rolling sample window.
  final int frameCount;

  /// Average frame interval, in milliseconds.
  double get averageFrameMs => averageFrameUs / 1000;

  /// Slowest frame interval, in milliseconds.
  double get maxFrameMs => maxFrameUs / 1000;

  /// Estimated frames per second from the average frame interval.
  double get averageFps =>
      averageFrameUs <= 0 ? 0 : Duration.microsecondsPerSecond / averageFrameUs;
}
