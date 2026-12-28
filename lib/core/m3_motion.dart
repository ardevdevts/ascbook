/// Spring-driven motion helpers following the Material 3 Expressive physics
/// system (https://m3.material.io/styles/motion/overview/how-it-works):
/// spatial springs move elements, effects springs animate opacity and color,
/// and every animation retargets mid-flight without losing velocity. Pass
/// `animate: false` (typically `!MediaQuery.disableAnimationsOf(context)`) to
/// snap straight to the target.
library;

import 'dart:async';

import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// The Material 3 Expressive springs the app animates with, taken from the
/// `material_3_expressive` tokens so custom motion matches its components.
abstract final class M3Motion {
  /// Fast expressive spatial: movement of small elements such as reader
  /// chrome and toolbars. Slight overshoot.
  static final SpringDescription spatialFast = M3EMotion.expressiveSpatialFast
      .toDescription();

  /// Default expressive spatial: movement that partially covers the screen,
  /// such as the read-aloud bar and swapped tab content. Slight overshoot.
  static final SpringDescription spatialDefault = M3EMotion
      .expressiveSpatialDefault
      .toDescription();

  /// Fast expressive effects: opacity of small elements, no overshoot.
  static final SpringDescription effectsFast = M3EMotion.effectsFast
      .toDescription();

  /// Default expressive effects: opacity of full content, no overshoot.
  static final SpringDescription effectsDefault = M3EMotion.effectsDefault
      .toDescription();
}

/// Drives one unbounded [AnimationController] with [SpringSimulation]s that
/// inherit the current velocity when retargeted mid-flight.
class _SpringDriver {
  _SpringDriver(this._controller);

  final AnimationController _controller;
  Simulation? _sim;
  Stopwatch? _clock;

  double get value => _controller.value;

  /// The live spring's current velocity (units/s), `0` when idle.
  double get velocity {
    final sim = _sim;
    final clock = _clock;
    if (sim == null || clock == null) return 0;
    final v = sim.dx(clock.elapsedMicroseconds / 1e6);
    return v.isFinite ? v : 0.0;
  }

  /// Stops any animation and holds [value].
  void snap(double value) {
    _sim = null;
    _clock = null;
    _controller
      ..stop()
      ..value = value;
  }

  /// Springs to [target] from the current pose, keeping the velocity of a
  /// spring already in flight unless [velocity] is given. Returns the settle
  /// future; it never completes when the animation is replaced or stopped.
  TickerFuture animate(
    double target,
    SpringDescription spring, {
    double? velocity,
  }) {
    final sim = SpringSimulation(
      spring,
      _controller.value,
      target,
      velocity ?? this.velocity,
      snapToEnd: true,
    );
    _sim = sim;
    _clock = Stopwatch()..start();
    return _controller.animateWith(sim);
  }
}

/// Springs a double [value] and rebuilds through [builder] on every frame;
/// the core behind [SpringFade] and [SpringScale]. [initialValue] starts the
/// first animation elsewhere on mount (entry effects).
class SpringAnimated extends StatefulWidget {
  const SpringAnimated({
    super.key,
    required this.value,
    this.initialValue,
    this.spring,
    this.animate = true,
    required this.builder,
    this.child,
  });

  /// The target value.
  final double value;

  /// The pose the first animation starts from; `null` starts at [value].
  final double? initialValue;

  final SpringDescription? spring;

  /// False snaps to [value] with no animation (reduced motion).
  final bool animate;

  final ValueWidgetBuilder<double> builder;
  final Widget? child;

  @override
  State<SpringAnimated> createState() => _SpringAnimatedState();
}

class _SpringAnimatedState extends State<SpringAnimated>
    with SingleTickerProviderStateMixin {
  late final _driver = _SpringDriver(
    AnimationController.unbounded(vsync: this),
  );

  @override
  void initState() {
    super.initState();
    final initial = widget.initialValue;
    _driver.snap(widget.animate ? (initial ?? widget.value) : widget.value);
    if (widget.animate && initial != null && initial != widget.value) {
      _goTo(widget.value);
    }
  }

  @override
  void didUpdateWidget(SpringAnimated old) {
    super.didUpdateWidget(old);
    if (!widget.animate) {
      _driver.snap(widget.value);
    } else if (widget.value != old.value || !old.animate) {
      _goTo(widget.value);
    }
  }

  void _goTo(double target) {
    final spring = widget.spring ?? M3Motion.effectsDefault;
    final velocity = _driver.velocity;
    _driver.snap(_driver.value);
    unawaited(_driver.animate(target, spring, velocity: velocity));
  }

  @override
  void dispose() {
    _driver._controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _driver._controller,
      builder: (context, child) =>
          widget.builder(context, _driver.value, child),
      child: widget.child,
    );
  }
}

/// Springs [child]'s opacity to [opacity] on an effects spring (no
/// overshoot); [initialOpacity] starts the first animation elsewhere on
/// mount (entry effects).
class SpringFade extends StatelessWidget {
  const SpringFade({
    super.key,
    required this.opacity,
    this.initialOpacity,
    this.spring,
    this.animate = true,
    required this.child,
  });

  final double opacity;
  final double? initialOpacity;
  final SpringDescription? spring;

  /// False snaps to [opacity] with no animation (reduced motion).
  final bool animate;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SpringAnimated(
      value: opacity,
      initialValue: initialOpacity,
      spring: spring ?? M3Motion.effectsFast,
      animate: animate,
      builder: (context, value, child) =>
          Opacity(opacity: value.clamp(0.0, 1.0), child: child),
      child: child,
    );
  }
}

/// Springs [child] to [scale] on a spatial spring; [initialScale] starts the
/// first animation elsewhere on mount (entry effects).
class SpringScale extends StatelessWidget {
  const SpringScale({
    super.key,
    required this.scale,
    this.initialScale,
    this.alignment = Alignment.center,
    this.spring,
    this.animate = true,
    required this.child,
  });

  final double scale;
  final double? initialScale;
  final AlignmentGeometry alignment;
  final SpringDescription? spring;

  /// False snaps to [scale] with no animation (reduced motion).
  final bool animate;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SpringAnimated(
      value: scale,
      initialValue: initialScale,
      spring: spring ?? M3Motion.spatialFast,
      animate: animate,
      builder: (context, value, child) => Transform.scale(
        scale: value.clamp(0.0, double.infinity),
        alignment: alignment,
        child: child,
      ),
      child: child,
    );
  }
}

/// Springs [child] to [offset]. Like [AnimatedSlide], [offset] is a fraction
/// of the child's size unless [pixel] moves it in logical pixels;
/// [initialOffset] starts the first animation elsewhere on mount (entry
/// effects).
class SpringSlide extends StatefulWidget {
  const SpringSlide({
    super.key,
    required this.offset,
    this.initialOffset,
    this.pixel = false,
    this.spring,
    this.animate = true,
    required this.child,
  });

  final Offset offset;
  final Offset? initialOffset;
  final bool pixel;
  final SpringDescription? spring;

  /// False snaps to [offset] with no animation (reduced motion).
  final bool animate;
  final Widget child;

  @override
  State<SpringSlide> createState() => _SpringSlideState();
}

class _SpringSlideState extends State<SpringSlide>
    with TickerProviderStateMixin {
  late final _x = _SpringDriver(AnimationController.unbounded(vsync: this));
  late final _y = _SpringDriver(AnimationController.unbounded(vsync: this));

  @override
  void initState() {
    super.initState();
    final initial = widget.animate
        ? (widget.initialOffset ?? widget.offset)
        : widget.offset;
    _x.snap(initial.dx);
    _y.snap(initial.dy);
    if (widget.animate && initial != widget.offset) {
      _goTo(widget.offset);
    }
  }

  @override
  void didUpdateWidget(SpringSlide old) {
    super.didUpdateWidget(old);
    if (!widget.animate) {
      _x.snap(widget.offset.dx);
      _y.snap(widget.offset.dy);
    } else if (widget.offset != old.offset || !old.animate) {
      _goTo(widget.offset);
    }
  }

  void _goTo(Offset target) {
    final spring = widget.spring ?? M3Motion.spatialFast;
    final vx = _x.velocity;
    final vy = _y.velocity;
    _x.snap(_x.value);
    _y.snap(_y.value);
    unawaited(_x.animate(target.dx, spring, velocity: vx));
    unawaited(_y.animate(target.dy, spring, velocity: vy));
  }

  @override
  void dispose() {
    _x._controller.dispose();
    _y._controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_x._controller, _y._controller]),
      builder: (context, child) {
        final offset = Offset(_x.value, _y.value);
        return widget.pixel
            ? Transform.translate(offset: offset, child: child)
            : FractionalTranslation(translation: offset, child: child);
      },
      child: widget.child,
    );
  }
}

/// The M3 fade-through swap: the outgoing content fades out through zero
/// opacity while the incoming fades in from [incomingScale], both on springs.
/// Animates when [transitionKey] changes (pass one per logical state);
/// updates within the same key swap in place. The outgoing subtree keeps its
/// state during the fade (its element moves by key), so scroll positions and
/// controllers survive the swap.
class SpringFadeThrough extends StatefulWidget {
  const SpringFadeThrough({
    super.key,
    required this.child,
    this.transitionKey,
    this.incomingScale = 0.92,
    this.animate = true,
  });

  final Widget child;

  /// Identifies the logical state of [child]; a change starts the swap.
  final Key? transitionKey;

  /// The scale the incoming content springs from; `null` disables it.
  final double? incomingScale;

  /// False swaps instantly (reduced motion).
  final bool animate;

  @override
  State<SpringFadeThrough> createState() => _SpringFadeThroughState();
}

class _SpringFadeThroughState extends State<SpringFadeThrough>
    with TickerProviderStateMixin {
  late final _out = _SpringDriver(
    AnimationController.unbounded(vsync: this, value: 0),
  );
  late final _in = _SpringDriver(
    AnimationController.unbounded(vsync: this, value: 1),
  );
  late final _scale = _SpringDriver(
    AnimationController.unbounded(vsync: this, value: 1),
  );

  Key _currentKey = GlobalKey();
  Key? _previousKey;
  Widget? _previousChild;

  @override
  void didUpdateWidget(SpringFadeThrough old) {
    super.didUpdateWidget(old);
    if (widget.transitionKey == old.transitionKey) return;
    if (!widget.animate) {
      setState(() {
        _currentKey = GlobalKey();
        _previousKey = null;
        _previousChild = null;
      });
      _out.snap(0);
      _in.snap(1);
      _scale.snap(1);
      return;
    }
    setState(() {
      _previousKey = _currentKey;
      _previousChild = old.child;
      _currentKey = GlobalKey();
    });
    _out.snap(_in.value);
    unawaited(
      _out.animate(0, M3Motion.effectsDefault).whenComplete(() {
        if (mounted) {
          setState(() {
            _previousKey = null;
            _previousChild = null;
          });
        }
      }),
    );
    _in.snap(0);
    unawaited(_in.animate(1, M3Motion.effectsDefault));
    final from = widget.incomingScale;
    if (from == null) {
      _scale.snap(1);
    } else {
      _scale.snap(from);
      unawaited(_scale.animate(1, M3Motion.spatialDefault));
    }
  }

  @override
  void dispose() {
    _out._controller.dispose();
    _in._controller.dispose();
    _scale._controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final previousKey = _previousKey;
    final previousChild = _previousChild;
    return Stack(
      children: [
        if (previousKey != null && previousChild != null)
          AnimatedBuilder(
            animation: _out._controller,
            builder: (context, child) =>
                Opacity(opacity: _out.value.clamp(0.0, 1.0), child: child),
            child: KeyedSubtree(key: previousKey, child: previousChild),
          ),
        AnimatedBuilder(
          animation: Listenable.merge([_in._controller, _scale._controller]),
          builder: (context, child) => Opacity(
            opacity: _in.value.clamp(0.0, 1.0),
            child: Transform.scale(
              scale: _scale.value.clamp(0.0, double.infinity),
              alignment: Alignment.center,
              child: child,
            ),
          ),
          child: KeyedSubtree(key: _currentKey, child: widget.child),
        ),
      ],
    );
  }
}
