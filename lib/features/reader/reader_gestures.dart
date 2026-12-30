/// A configurable gesture on the reader surface.
enum ReaderGesture {
  tapLeft,
  tapCenter,
  tapRight,
  swipeLeft,
  swipeRight,
  leftEdgeSwipe,
  rightEdgeSwipe;

  bool get isEdge =>
      this == ReaderGesture.leftEdgeSwipe ||
      this == ReaderGesture.rightEdgeSwipe;

  bool get isTap =>
      this == ReaderGesture.tapLeft ||
      this == ReaderGesture.tapCenter ||
      this == ReaderGesture.tapRight;
}

/// An action a reader gesture can run.
enum ReaderGestureAction {
  none,
  previousPage,
  nextPage,
  toggleChrome,
  brightness,
  volume,
  bookmark,
  contents,
  search,
  readAloud,
  quickActions,
}

/// Fraction of the reader width taken by each tap zone.
const double readerTapEdgeFraction = 0.28;

/// Fraction of the reader width reserved for each edge swipe.
const double readerEdgeGestureFraction = 0.10;

/// Minimum and maximum width of an edge swipe zone, in logical pixels.
const double readerEdgeGestureMinWidth = 28;
const double readerEdgeGestureMaxWidth = 72;

/// Minimum horizontal travel for a swipe to count as a page gesture.
const double readerSwipeDistance = 48;

/// Fraction of the viewport a vertical edge swipe must cross to move the
/// controlled value from 0 to 1.
const double readerEdgeSwipeTravelFraction = 0.8;

/// Width of an edge swipe strip for a reader [viewportWidth] pixels wide.
double readerEdgeGestureWidth(double viewportWidth) {
  if (!viewportWidth.isFinite || viewportWidth <= 0) return 0;
  return (viewportWidth * readerEdgeGestureFraction).clamp(
    readerEdgeGestureMinWidth,
    readerEdgeGestureMaxWidth,
  );
}

/// Which tap zone [x] falls into for a reader [width] pixels wide.
ReaderTapZone readerTapZoneFor(
  double x,
  double width, {
  double edgeFraction = readerTapEdgeFraction,
}) {
  if (!width.isFinite || width <= 0) return ReaderTapZone.center;
  final fraction = edgeFraction.isFinite
      ? edgeFraction.clamp(0.0, 0.5).toDouble()
      : readerTapEdgeFraction;
  final band = fraction * width;
  if (x < band) return ReaderTapZone.left;
  if (x > width - band) return ReaderTapZone.right;
  return ReaderTapZone.center;
}

/// The three horizontal tap zones of a reader surface.
enum ReaderTapZone { left, center, right }

/// Applies an upward drag [deltaUp] pixels to [start] across [travel] pixels.
///
/// Positive [deltaUp] raises the value; negative lowers it.
double readerAdjustedLevel({
  required double start,
  required double deltaUp,
  required double travel,
}) {
  if (!travel.isFinite || travel <= 0) return start.clamp(0.0, 1.0);
  final moved = start + deltaUp / (travel * readerEdgeSwipeTravelFraction);
  return moved.clamp(0.0, 1.0).toDouble();
}

/// Configurable reader gestures, persisted under `reader.gestures`.
///
/// Bindings are independent of the book format. Actions that a format does not
/// support are ignored by that reader.
class ReaderGestureSettings {
  ReaderGestureSettings({
    this.enabled = true,
    Map<ReaderGesture, ReaderGestureAction>? bindings,
  }) : bindings = Map.unmodifiable({
         for (final gesture in ReaderGesture.values)
           gesture: _sanitize(
             gesture,
             bindings?[gesture] ?? defaultActionFor(gesture),
           ),
       });

  final bool enabled;
  final Map<ReaderGesture, ReaderGestureAction> bindings;

  static const Map<ReaderGesture, ReaderGestureAction> defaults = {
    ReaderGesture.tapLeft: ReaderGestureAction.previousPage,
    ReaderGesture.tapCenter: ReaderGestureAction.toggleChrome,
    ReaderGesture.tapRight: ReaderGestureAction.nextPage,
    ReaderGesture.swipeLeft: ReaderGestureAction.nextPage,
    ReaderGesture.swipeRight: ReaderGestureAction.previousPage,
    ReaderGesture.leftEdgeSwipe: ReaderGestureAction.brightness,
    ReaderGesture.rightEdgeSwipe: ReaderGestureAction.volume,
  };

  static ReaderGestureAction defaultActionFor(ReaderGesture gesture) =>
      defaults[gesture] ?? ReaderGestureAction.none;

  /// Actions offered for [gesture] in the settings UI.
  static List<ReaderGestureAction> allowedActionsFor(ReaderGesture gesture) {
    if (gesture.isEdge) {
      return const [
        ReaderGestureAction.none,
        ReaderGestureAction.brightness,
        ReaderGestureAction.volume,
        ReaderGestureAction.quickActions,
        ReaderGestureAction.toggleChrome,
        ReaderGestureAction.bookmark,
        ReaderGestureAction.contents,
        ReaderGestureAction.search,
        ReaderGestureAction.readAloud,
      ];
    }
    return const [
      ReaderGestureAction.none,
      ReaderGestureAction.previousPage,
      ReaderGestureAction.nextPage,
      ReaderGestureAction.toggleChrome,
      ReaderGestureAction.quickActions,
      ReaderGestureAction.bookmark,
      ReaderGestureAction.contents,
      ReaderGestureAction.search,
      ReaderGestureAction.readAloud,
    ];
  }

  static bool isAllowed(ReaderGesture gesture, ReaderGestureAction action) =>
      allowedActionsFor(gesture).contains(action);

  static ReaderGestureAction _sanitize(
    ReaderGesture gesture,
    ReaderGestureAction action,
  ) => isAllowed(gesture, action) ? action : defaultActionFor(gesture);

  ReaderGestureAction actionFor(ReaderGesture gesture) =>
      bindings[gesture] ?? defaultActionFor(gesture);

  bool get isDefault =>
      enabled &&
      ReaderGesture.values.every(
        (gesture) => actionFor(gesture) == defaultActionFor(gesture),
      );

  ReaderGestureSettings copyWith({
    bool? enabled,
    Map<ReaderGesture, ReaderGestureAction>? bindings,
  }) => ReaderGestureSettings(
    enabled: enabled ?? this.enabled,
    bindings: bindings ?? this.bindings,
  );

  ReaderGestureSettings withBinding(
    ReaderGesture gesture,
    ReaderGestureAction action,
  ) {
    final next = Map<ReaderGesture, ReaderGestureAction>.from(bindings);
    next[gesture] = _sanitize(gesture, action);
    return copyWith(bindings: next);
  }

  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'bindings': {
      for (final gesture in ReaderGesture.values)
        gesture.name: actionFor(gesture).name,
    },
  };

  static ReaderGestureSettings fromJson(Map<String, dynamic> json) {
    final rawBindings = json['bindings'];
    final bindings = <ReaderGesture, ReaderGestureAction>{};
    if (rawBindings is Map) {
      for (final gesture in ReaderGesture.values) {
        final raw = rawBindings[gesture.name];
        final parsed = raw is String ? _actionByName(raw) : null;
        if (parsed != null) bindings[gesture] = parsed;
      }
    }
    final enabled = json['enabled'];
    return ReaderGestureSettings(
      enabled: enabled is bool ? enabled : true,
      bindings: bindings,
    );
  }

  static ReaderGestureAction? _actionByName(String name) {
    for (final action in ReaderGestureAction.values) {
      if (action.name == name) return action;
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is ReaderGestureSettings &&
      other.enabled == enabled &&
      ReaderGesture.values.every(
        (gesture) => other.actionFor(gesture) == actionFor(gesture),
      );

  @override
  int get hashCode => Object.hash(
    enabled,
    Object.hashAll([
      for (final gesture in ReaderGesture.values) actionFor(gesture),
    ]),
  );
}

/// Clamped fraction for a quick control value.
double clampReaderLevel(double value) =>
    value.isFinite ? value.clamp(0.0, 1.0).toDouble() : 0.0;

/// Integer percentage shown by the quick control HUD and the quick sheet.
int readerLevelPercent(double value) => (clampReaderLevel(value) * 100).round();
