import 'package:ascbook/core/m3_motion.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(Widget child) => MaterialApp(
  home: Scaffold(body: SizedBox.expand(child: child)),
);

void main() {
  testWidgets('SpringAnimated springs to the target', (tester) async {
    late double seen;
    await tester.pumpWidget(
      _host(
        SpringAnimated(
          value: 1,
          initialValue: 0,
          spring: M3Motion.effectsFast,
          builder: (context, value, _) {
            seen = value;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(seen, 0);
    await tester.pump(const Duration(milliseconds: 40));
    expect(seen, greaterThan(0));
    expect(seen, lessThan(1));
    await tester.pumpAndSettle();
    expect(seen, 1);
  });

  testWidgets('SpringAnimated snaps when animate is false', (tester) async {
    late double seen;
    await tester.pumpWidget(
      _host(
        SpringAnimated(
          value: 1,
          initialValue: 0,
          animate: false,
          builder: (context, value, _) {
            seen = value;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(seen, 1);
  });

  testWidgets('SpringAnimated retargets mid-flight and settles', (
    tester,
  ) async {
    late double seen;
    Widget build(double value) => SpringAnimated(
      value: value,
      spring: M3Motion.effectsDefault,
      builder: (context, v, _) {
        seen = v;
        return const SizedBox.shrink();
      },
    );
    await tester.pumpWidget(_host(build(1)));
    await tester.pump(const Duration(milliseconds: 30));
    await tester.pumpWidget(_host(build(0)));
    await tester.pumpAndSettle();
    expect(seen, 0);
  });

  testWidgets('SpringSlide slides fractionally and settles on target', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        SpringSlide(
          offset: const Offset(0, 0.5),
          initialOffset: Offset.zero,
          spring: M3Motion.spatialFast,
          child: const SizedBox(width: 100, height: 100),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 40));
    Finder insideSlide(Type type) => find.descendant(
      of: find.byType(SpringSlide),
      matching: find.byType(type),
    );
    var translation = tester.widget<FractionalTranslation>(
      insideSlide(FractionalTranslation),
    );
    expect(translation.translation.dy, greaterThan(0));
    expect(translation.translation.dy, lessThan(0.5));
    await tester.pumpAndSettle();
    translation = tester.widget<FractionalTranslation>(
      insideSlide(FractionalTranslation),
    );
    expect(translation.translation, const Offset(0, 0.5));
  });

  testWidgets('SpringSlide pixel mode uses Transform.translate', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        SpringSlide(
          offset: const Offset(0, -40),
          pixel: true,
          animate: false,
          child: const SizedBox(width: 100, height: 100),
        ),
      ),
    );
    final transform = tester.widget<Transform>(
      find.descendant(
        of: find.byType(SpringSlide),
        matching: find.byType(Transform),
      ),
    );
    expect(transform.transform.getTranslation().y, -40);
  });

  testWidgets('SpringFade crossfades and settles on the target opacity', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        SpringFade(
          opacity: 1,
          initialOpacity: 0,
          spring: M3Motion.effectsFast,
          child: const SizedBox(width: 100, height: 100),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 30));
    expect(
      tester.widget<Opacity>(find.byType(Opacity)).opacity,
      inExclusiveRange(0, 1),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 1);
  });

  testWidgets('SpringFadeThrough swaps children with a crossfade', (
    tester,
  ) async {
    Widget host(int key) => _host(
      SpringFadeThrough(
        transitionKey: ValueKey(key),
        child: Text('child $key', textDirection: TextDirection.ltr),
      ),
    );
    await tester.pumpWidget(host(1));
    expect(find.text('child 1'), findsOneWidget);
    await tester.pumpWidget(host(2));
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.text('child 1'), findsOneWidget);
    expect(find.text('child 2'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('child 1'), findsNothing);
    expect(find.text('child 2'), findsOneWidget);
  });

  testWidgets('SpringFadeThrough swaps instantly when animate is false', (
    tester,
  ) async {
    Widget host(int key) => _host(
      SpringFadeThrough(
        transitionKey: ValueKey(key),
        animate: false,
        child: Text('child $key', textDirection: TextDirection.ltr),
      ),
    );
    await tester.pumpWidget(host(1));
    await tester.pumpWidget(host(2));
    await tester.pump();
    expect(find.text('child 1'), findsNothing);
    expect(find.text('child 2'), findsOneWidget);
  });
}
