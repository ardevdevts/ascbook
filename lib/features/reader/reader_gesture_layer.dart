import 'dart:async';

import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import '../../core/app_icons.dart';
import '../../core/device_controls.dart';
import '../../l10n/strings.dart';
import '../settings/app_settings.dart';
import 'reader_gestures.dart';

const double _maxReaderDim = 0.7;

/// A transient device control shown while dragging an edge of the reader.
enum ReaderQuickControlKind { brightness, volume }

/// Screen edge a quick control was invoked from.
enum ReaderControlEdge { left, right }

/// Owns transient brightness/volume state for one open reader.
///
/// On Android and iOS this drives the device window brightness and media
/// volume. On platforms without native handlers it falls back to page dimming
/// and the read-aloud volume so the same gestures remain useful everywhere.
class ReaderGestureController extends ChangeNotifier {
  ReaderGestureController({required this.settings, required this.bookId});

  final AppSettingsController settings;
  final String bookId;

  double _nativeBrightness = 0.5;
  double _nativeVolume = 0.5;
  bool _brightnessOverrideActive = false;
  bool _levelsInitialized = false;
  bool _disposed = false;

  ReaderQuickControlKind? _controlKind;
  ReaderControlEdge _controlEdge = ReaderControlEdge.left;
  bool _controlVisible = false;
  double _controlValue = 0;
  double _startLevel = 0;
  Timer? _hideTimer;
  Timer? _fallbackTimer;
  ReaderQuickControlKind? _pendingFallbackKind;
  double? _pendingFallbackValue;

  ReaderQuickControlKind? get controlKind => _controlKind;
  ReaderControlEdge get controlEdge => _controlEdge;
  bool get controlVisible => _controlVisible;
  double get controlValue => _controlValue;

  double get brightness {
    if (deviceScreenBrightnessSupported) return _nativeBrightness;
    final dim = settings.readingPrefsFor(bookId).dimLevel;
    return (1 - dim / _maxReaderDim).clamp(0.0, 1.0).toDouble();
  }

  double get volume {
    if (deviceVolumeSupported) return _nativeVolume;
    return settings.tts.volume.clamp(0.0, 1.0).toDouble();
  }

  /// Reads the initial device levels once when the reader opens.
  Future<void> init() async {
    if (_levelsInitialized) return;
    _levelsInitialized = true;
    if (deviceScreenBrightnessSupported) {
      final value = await getDeviceScreenBrightness();
      if (value != null && !_disposed) _nativeBrightness = value;
    }
    if (deviceVolumeSupported) {
      final value = await getDeviceVolume();
      if (value != null && !_disposed) _nativeVolume = value;
    }
    if (!_disposed) notifyListeners();
  }

  /// Re-reads device values, for example when the quick actions sheet opens.
  Future<void> refreshDeviceLevels() async {
    if (deviceScreenBrightnessSupported) {
      final value = await getDeviceScreenBrightness();
      if (value != null && !_disposed) _nativeBrightness = value;
    }
    if (deviceVolumeSupported) {
      final value = await getDeviceVolume();
      if (value != null && !_disposed) _nativeVolume = value;
    }
    if (!_disposed) notifyListeners();
  }

  /// Begins a vertical edge drag for [kind] from [edge].
  void beginEdgeAdjust(ReaderQuickControlKind kind, ReaderControlEdge edge) {
    if (_disposed) return;
    _hideTimer?.cancel();
    _hideTimer = null;
    _controlKind = kind;
    _controlEdge = edge;
    _controlVisible = true;
    _startLevel = kind == ReaderQuickControlKind.brightness
        ? brightness
        : volume;
    _controlValue = _startLevel;
    notifyListeners();
  }

  /// Applies an upward drag of [deltaUp] pixels over [travel] pixels.
  void dragEdgeAdjust({required double deltaUp, required double travel}) {
    final kind = _controlKind;
    if (_disposed || kind == null) return;
    final next = readerAdjustedLevel(
      start: _startLevel,
      deltaUp: deltaUp,
      travel: travel,
    );
    _controlValue = next;
    if (kind == ReaderQuickControlKind.brightness) {
      if (deviceScreenBrightnessSupported) {
        _nativeBrightness = next;
        _brightnessOverrideActive = true;
        unawaited(setDeviceScreenBrightness(next));
      } else {
        _queueFallback(kind, next);
      }
    } else {
      if (deviceVolumeSupported) {
        _nativeVolume = next;
        unawaited(setDeviceVolume(next));
      } else {
        _queueFallback(kind, next);
      }
    }
    notifyListeners();
  }

  /// Ends an edge drag and fades the control HUD after a short delay.
  void endEdgeAdjust() {
    if (_disposed || _controlKind == null) return;
    _flushFallback();
    _controlVisible = false;
    notifyListeners();
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(milliseconds: 650), () {
      _hideTimer = null;
      if (_disposed) return;
      _controlKind = null;
      notifyListeners();
    });
  }

  /// Sets brightness from the quick actions sheet.
  void setBrightness(double value) {
    if (_disposed) return;
    final next = clampReaderLevel(value);
    _applyBrightness(next);
    _syncControlValue(ReaderQuickControlKind.brightness, next);
    notifyListeners();
  }

  /// Sets media volume (or the fallback read-aloud volume) from Quick Actions.
  void setVolume(double value) {
    if (_disposed) return;
    final next = clampReaderLevel(value);
    _applyVolume(next);
    _syncControlValue(ReaderQuickControlKind.volume, next);
    notifyListeners();
  }

  void _syncControlValue(ReaderQuickControlKind kind, double value) {
    if (_controlKind == kind) _controlValue = value;
  }

  void _applyBrightness(double value) {
    if (deviceScreenBrightnessSupported) {
      _nativeBrightness = value;
      _brightnessOverrideActive = true;
      unawaited(setDeviceScreenBrightness(value));
    } else {
      settings.setBookReaderDim(bookId, (1 - value) * _maxReaderDim);
    }
  }

  void _applyVolume(double value) {
    if (deviceVolumeSupported) {
      _nativeVolume = value;
      unawaited(setDeviceVolume(value));
    } else {
      settings.setTtsSettings(settings.tts.copyWith(volume: value));
    }
  }

  void _queueFallback(ReaderQuickControlKind kind, double value) {
    _pendingFallbackKind = kind;
    _pendingFallbackValue = value;
    _fallbackTimer ??= Timer(const Duration(milliseconds: 80), () {
      _fallbackTimer = null;
      _flushFallback();
    });
  }

  void _flushFallback() {
    _fallbackTimer?.cancel();
    _fallbackTimer = null;
    final kind = _pendingFallbackKind;
    final value = _pendingFallbackValue;
    _pendingFallbackKind = null;
    _pendingFallbackValue = null;
    if (kind == null || value == null || _disposed) return;
    if (kind == ReaderQuickControlKind.brightness) {
      _applyBrightness(value);
    } else {
      _applyVolume(value);
    }
  }

  /// Releases a native brightness override while the app is backgrounded.
  Future<void> pauseDeviceControls() async {
    if (deviceScreenBrightnessSupported && _brightnessOverrideActive) {
      await setDeviceScreenBrightness(null);
    }
  }

  /// Re-applies the reader's brightness override when the app returns.
  Future<void> resumeDeviceControls() async {
    if (deviceScreenBrightnessSupported && _brightnessOverrideActive) {
      await setDeviceScreenBrightness(_nativeBrightness);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _hideTimer?.cancel();
    _fallbackTimer?.cancel();
    if (deviceScreenBrightnessSupported && _brightnessOverrideActive) {
      unawaited(setDeviceScreenBrightness(null));
    }
    super.dispose();
  }
}

/// Adds configurable edge swipes and the transient quick-control HUD over a
/// reader surface.
class ReaderGestureLayer extends StatelessWidget {
  const ReaderGestureLayer({
    super.key,
    required this.controller,
    required this.onAction,
    required this.child,
    this.enabled = true,
    this.showControlOverlay = true,
  });

  final ReaderGestureController controller;
  final ValueChanged<ReaderGestureAction> onAction;
  final Widget child;
  final bool enabled;

  /// Whether this layer paints the brightness/volume HUD. Readers with a page
  /// dim overlay above the content disable it here and place the HUD above the
  /// dim layer instead.
  final bool showControlOverlay;

  @override
  Widget build(BuildContext context) {
    final prefs = controller.settings.readerGestures;
    final active = enabled && prefs.enabled;
    final leftAction = active
        ? prefs.actionFor(ReaderGesture.leftEdgeSwipe)
        : ReaderGestureAction.none;
    final rightAction = active
        ? prefs.actionFor(ReaderGesture.rightEdgeSwipe)
        : ReaderGestureAction.none;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = readerEdgeGestureWidth(constraints.maxWidth);
        final height = constraints.maxHeight;
        return Stack(
          fit: StackFit.expand,
          children: [
            child,
            if (width > 0 && leftAction != ReaderGestureAction.none)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: width,
                child: _EdgeSwipeSurface(
                  key: const ValueKey('reader-left-edge-swipe'),
                  controller: controller,
                  action: leftAction,
                  edge: ReaderControlEdge.left,
                  travel: height,
                  onAction: onAction,
                ),
              ),
            if (width > 0 && rightAction != ReaderGestureAction.none)
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: width,
                child: _EdgeSwipeSurface(
                  key: const ValueKey('reader-right-edge-swipe'),
                  controller: controller,
                  action: rightAction,
                  edge: ReaderControlEdge.right,
                  travel: height,
                  onAction: onAction,
                ),
              ),
            if (showControlOverlay)
              Positioned.fill(
                child: IgnorePointer(
                  child: ReaderQuickControlOverlay(controller: controller),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _EdgeSwipeSurface extends StatefulWidget {
  const _EdgeSwipeSurface({
    super.key,
    required this.controller,
    required this.action,
    required this.edge,
    required this.travel,
    required this.onAction,
  });

  final ReaderGestureController controller;
  final ReaderGestureAction action;
  final ReaderControlEdge edge;
  final double travel;
  final ValueChanged<ReaderGestureAction> onAction;

  @override
  State<_EdgeSwipeSurface> createState() => _EdgeSwipeSurfaceState();
}

class _EdgeSwipeSurfaceState extends State<_EdgeSwipeSurface> {
  double? _startY;
  bool _adjusting = false;
  bool _oneShot = false;

  ReaderQuickControlKind? get _sliderKind => switch (widget.action) {
    ReaderGestureAction.brightness => ReaderQuickControlKind.brightness,
    ReaderGestureAction.volume => ReaderQuickControlKind.volume,
    _ => null,
  };

  void _onDown(DragDownDetails details) {
    _startY = details.globalPosition.dy;
    _adjusting = false;
    _oneShot = _sliderKind == null;
  }

  void _onStart(DragStartDetails details) {
    final kind = _sliderKind;
    if (kind == null) return;
    _adjusting = true;
    _oneShot = false;
    widget.controller.beginEdgeAdjust(kind, widget.edge);
  }

  void _onUpdate(DragUpdateDetails details) {
    if (!_adjusting || _startY == null) return;
    final deltaUp = _startY! - details.globalPosition.dy;
    widget.controller.dragEdgeAdjust(deltaUp: deltaUp, travel: widget.travel);
  }

  void _finish({required bool cancelled}) {
    final wasAdjusting = _adjusting;
    final wasOneShot = _oneShot && !cancelled;
    final action = widget.action;
    _startY = null;
    _adjusting = false;
    _oneShot = false;
    if (wasAdjusting) {
      widget.controller.endEdgeAdjust();
    } else if (wasOneShot) {
      widget.onAction(action);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      excludeFromSemantics: true,
      onVerticalDragDown: _onDown,
      onVerticalDragStart: _onStart,
      onVerticalDragUpdate: _onUpdate,
      onVerticalDragEnd: (_) => _finish(cancelled: false),
      onVerticalDragCancel: () => _finish(cancelled: true),
    );
  }
}

/// Transient capsule at the active screen edge showing the control level.
class ReaderQuickControlOverlay extends StatelessWidget {
  const ReaderQuickControlOverlay({super.key, required this.controller});

  final ReaderGestureController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final kind = controller.controlKind;
        if (kind == null) return const SizedBox.shrink();
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final value = clampReaderLevel(controller.controlValue);
        final percent = readerLevelPercent(value);
        final label = kind == ReaderQuickControlKind.brightness
            ? AppStrings.readerBrightnessLabel
            : AppStrings.readerVolumeLabel;
        final icon = kind == ReaderQuickControlKind.brightness
            ? AppIcons.brightness
            : AppIcons.volume;
        final foreground = scheme.onInverseSurface;
        final capsule = AnimatedOpacity(
          duration: const Duration(milliseconds: 160),
          opacity: controller.controlVisible ? 1 : 0,
          child: Semantics(
            label: '$label $percent%',
            child: Material(
              key: const ValueKey('reader-quick-control-overlay'),
              color: scheme.inverseSurface.withValues(alpha: 0.92),
              elevation: 3,
              borderRadius: BorderRadius.circular(999),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 12,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$percent',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: foreground,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: 6,
                      height: 140,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ColoredBox(
                              color: foreground.withValues(alpha: 0.22),
                            ),
                            Align(
                              alignment: Alignment.bottomCenter,
                              child: FractionallySizedBox(
                                heightFactor: value,
                                widthFactor: 1,
                                child: ColoredBox(color: foreground),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    AppIcon(icon, size: 18, color: foreground),
                  ],
                ),
              ),
            ),
          ),
        );
        return Align(
          alignment: controller.controlEdge == ReaderControlEdge.left
              ? Alignment.centerLeft
              : Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: capsule,
          ),
        );
      },
    );
  }
}

/// Which way a horizontal swipe travelled.
enum ReaderSwipeDirection { left, right }

/// Detects horizontal swipes without consuming taps or vertical scrolling.
class ReaderHorizontalSwipeDetector extends StatefulWidget {
  const ReaderHorizontalSwipeDetector({
    super.key,
    required this.onSwipe,
    required this.child,
  });

  final ValueChanged<ReaderSwipeDirection> onSwipe;
  final Widget child;

  @override
  State<ReaderHorizontalSwipeDetector> createState() =>
      _ReaderHorizontalSwipeDetectorState();
}

class _ReaderHorizontalSwipeDetectorState
    extends State<ReaderHorizontalSwipeDetector> {
  double _dx = 0;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onHorizontalDragStart: (_) => _dx = 0,
      onHorizontalDragUpdate: (details) => _dx += details.delta.dx,
      onHorizontalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        if (_dx.abs() < readerSwipeDistance && velocity.abs() < 500) return;
        final left = _dx.abs() >= 8 ? _dx < 0 : velocity < 0;
        widget.onSwipe(
          left ? ReaderSwipeDirection.left : ReaderSwipeDirection.right,
        );
      },
      onHorizontalDragCancel: () => _dx = 0,
      child: widget.child,
    );
  }
}

/// Raw horizontal swipe observer for surfaces owned by a native gesture engine.
///
/// It ignores multi-touch, long presses, and vertical-dominant motion so pinch
/// zoom, scrolling, and selection keep working in the wrapped child.
class ReaderRawSwipeDetector extends StatefulWidget {
  const ReaderRawSwipeDetector({
    super.key,
    required this.onSwipe,
    required this.child,
  });

  final ValueChanged<ReaderSwipeDirection> onSwipe;
  final Widget child;

  @override
  State<ReaderRawSwipeDetector> createState() => _ReaderRawSwipeDetectorState();
}

class _ReaderRawSwipeDetectorState extends State<ReaderRawSwipeDetector> {
  int? _pointer;
  Offset? _start;
  DateTime? _startedAt;
  bool _multiTouch = false;

  void _reset() {
    _pointer = null;
    _start = null;
    _startedAt = null;
    _multiTouch = false;
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        if (_pointer != null) {
          _multiTouch = true;
          return;
        }
        _pointer = event.pointer;
        _start = event.localPosition;
        _startedAt = DateTime.now();
        _multiTouch = false;
      },
      onPointerUp: (event) {
        if (event.pointer != _pointer) return;
        final start = _start;
        final startedAt = _startedAt;
        final multi = _multiTouch;
        final end = event.localPosition;
        _reset();
        if (multi || start == null || startedAt == null) return;
        final elapsed = DateTime.now().difference(startedAt);
        if (elapsed > const Duration(milliseconds: 800)) return;
        final dx = end.dx - start.dx;
        final dy = end.dy - start.dy;
        if (dx.abs() < readerSwipeDistance || dx.abs() <= dy.abs()) return;
        widget.onSwipe(
          dx < 0 ? ReaderSwipeDirection.left : ReaderSwipeDirection.right,
        );
      },
      onPointerCancel: (event) {
        if (event.pointer == _pointer) _reset();
      },
      child: widget.child,
    );
  }
}

/// Raw tap observer that never competes with selection, scrolling, or editing.
///
/// It reports short, nearly stationary single-pointer taps at their local
/// position. Text readers use it because their content owns the gesture arena.
class ReaderTapListener extends StatefulWidget {
  const ReaderTapListener({
    super.key,
    required this.onTapAt,
    required this.child,
  });

  final ValueChanged<Offset> onTapAt;
  final Widget child;

  @override
  State<ReaderTapListener> createState() => _ReaderTapListenerState();
}

class _ReaderTapListenerState extends State<ReaderTapListener> {
  int? _pointer;
  Offset? _downPosition;
  bool _moved = false;

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        if (_pointer != null) {
          _moved = true;
          return;
        }
        _pointer = event.pointer;
        _downPosition = event.localPosition;
        _moved = false;
      },
      onPointerMove: (event) {
        if (event.pointer != _pointer || _downPosition == null) return;
        if ((event.localPosition - _downPosition!).distance > 12) {
          _moved = true;
        }
      },
      onPointerUp: (event) {
        if (event.pointer != _pointer) return;
        final down = _downPosition;
        final moved = _moved;
        _reset();
        if (!moved && down != null) {
          widget.onTapAt(event.localPosition);
        }
      },
      onPointerCancel: (event) {
        if (event.pointer == _pointer) _reset();
      },
      child: widget.child,
    );
  }

  void _reset() {
    _pointer = null;
    _downPosition = null;
    _moved = false;
  }
}
