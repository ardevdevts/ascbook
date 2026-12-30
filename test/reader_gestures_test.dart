import 'package:ascbook/core/db/app_database.dart';
import 'package:ascbook/features/library/library_repository.dart';
import 'package:ascbook/features/reader/reader_gesture_layer.dart';
import 'package:ascbook/features/reader/reader_gestures.dart';
import 'package:ascbook/features/reader/reader_quick_actions_sheet.dart';
import 'package:ascbook/features/settings/app_settings.dart';
import 'package:ascbook/features/settings/reader_gestures_settings_screen.dart';
import 'package:ascbook/l10n/strings.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

void main() {
  group('reader gesture model', () {
    test(
      'has Readest-style defaults including brightness and volume edges',
      () {
        final prefs = ReaderGestureSettings();
        expect(prefs.enabled, isTrue);
        expect(prefs.isDefault, isTrue);
        expect(
          prefs.actionFor(ReaderGesture.tapLeft),
          ReaderGestureAction.previousPage,
        );
        expect(
          prefs.actionFor(ReaderGesture.tapCenter),
          ReaderGestureAction.toggleChrome,
        );
        expect(
          prefs.actionFor(ReaderGesture.tapRight),
          ReaderGestureAction.nextPage,
        );
        expect(
          prefs.actionFor(ReaderGesture.swipeLeft),
          ReaderGestureAction.nextPage,
        );
        expect(
          prefs.actionFor(ReaderGesture.swipeRight),
          ReaderGestureAction.previousPage,
        );
        expect(
          prefs.actionFor(ReaderGesture.leftEdgeSwipe),
          ReaderGestureAction.brightness,
        );
        expect(
          prefs.actionFor(ReaderGesture.rightEdgeSwipe),
          ReaderGestureAction.volume,
        );
      },
    );

    test('rejects actions that do not make sense for a gesture', () {
      final prefs = ReaderGestureSettings().withBinding(
        ReaderGesture.tapCenter,
        ReaderGestureAction.brightness,
      );
      // Brightness is an edge-drag control; the default action stays.
      expect(
        prefs.actionFor(ReaderGesture.tapCenter),
        ReaderGestureAction.toggleChrome,
      );
      expect(
        ReaderGestureSettings.isAllowed(
          ReaderGesture.leftEdgeSwipe,
          ReaderGestureAction.brightness,
        ),
        isTrue,
      );
      expect(
        ReaderGestureSettings.isAllowed(
          ReaderGesture.tapLeft,
          ReaderGestureAction.volume,
        ),
        isFalse,
      );
    });

    test('round-trips bindings and falls back on corrupt entries', () {
      final custom = ReaderGestureSettings(
        enabled: false,
        bindings: {
          ReaderGesture.tapCenter: ReaderGestureAction.quickActions,
          ReaderGesture.rightEdgeSwipe: ReaderGestureAction.brightness,
        },
      );
      final restored = ReaderGestureSettings.fromJson(custom.toJson());
      expect(restored, custom);
      expect(restored.enabled, isFalse);
      expect(
        restored.actionFor(ReaderGesture.tapCenter),
        ReaderGestureAction.quickActions,
      );
      expect(
        restored.actionFor(ReaderGesture.rightEdgeSwipe),
        ReaderGestureAction.brightness,
      );
      expect(
        restored.actionFor(ReaderGesture.leftEdgeSwipe),
        ReaderGestureAction.brightness,
      );

      final corrupt = ReaderGestureSettings.fromJson({
        'enabled': 'yes',
        'bindings': {
          'tapLeft': 'notAnAction',
          'tapCenter': 'brightness',
          'rightEdgeSwipe': 'volume',
          'unknownGesture': 'bookmark',
        },
      });
      expect(corrupt.enabled, isTrue);
      expect(
        corrupt.actionFor(ReaderGesture.tapLeft),
        ReaderGestureAction.previousPage,
      );
      expect(
        corrupt.actionFor(ReaderGesture.tapCenter),
        ReaderGestureAction.toggleChrome,
      );
      expect(
        corrupt.actionFor(ReaderGesture.rightEdgeSwipe),
        ReaderGestureAction.volume,
      );
    });

    test('geometry helpers split tap zones and map edge travel', () {
      expect(readerTapZoneFor(10, 400), ReaderTapZone.left);
      expect(readerTapZoneFor(200, 400), ReaderTapZone.center);
      expect(readerTapZoneFor(390, 400), ReaderTapZone.right);
      expect(readerTapZoneFor(0, 0), ReaderTapZone.center);

      expect(readerEdgeGestureWidth(360), closeTo(36, 0.001));
      expect(readerEdgeGestureWidth(100), readerEdgeGestureMinWidth);
      expect(readerEdgeGestureWidth(2000), readerEdgeGestureMaxWidth);
      expect(readerEdgeGestureWidth(0), 0);

      expect(
        readerAdjustedLevel(start: 0.5, deltaUp: 160, travel: 400),
        closeTo(1.0, 0.001),
      );
      expect(
        readerAdjustedLevel(start: 0.5, deltaUp: -160, travel: 400),
        closeTo(0.0, 0.001),
      );
      expect(
        readerAdjustedLevel(start: 0.5, deltaUp: 40, travel: 400),
        closeTo(0.625, 0.001),
      );
      expect(readerAdjustedLevel(start: 0.5, deltaUp: 40, travel: 0), 0.5);
    });
  });

  group('reader gesture settings persistence', () {
    test('persist, reload, back up, restore, and reset', () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final repo = LibraryRepository(db);
      final settings = AppSettingsController();
      await settings.load(repo);
      expect(settings.readerGestures, ReaderGestureSettings());

      settings.setReaderGestureAction(
        ReaderGesture.tapLeft,
        ReaderGestureAction.nextPage,
      );
      settings.setReaderGestureAction(
        ReaderGesture.leftEdgeSwipe,
        ReaderGestureAction.volume,
      );
      settings.setReaderGestureAction(
        ReaderGesture.rightEdgeSwipe,
        ReaderGestureAction.brightness,
      );
      settings.setReaderGesturesEnabled(false);

      final reloaded = AppSettingsController();
      await reloaded.load(repo);
      expect(reloaded.readerGestures.enabled, isFalse);
      expect(
        reloaded.readerGestures.actionFor(ReaderGesture.tapLeft),
        ReaderGestureAction.nextPage,
      );
      expect(
        reloaded.readerGestures.actionFor(ReaderGesture.leftEdgeSwipe),
        ReaderGestureAction.volume,
      );
      expect(
        reloaded.readerGestures.actionFor(ReaderGesture.rightEdgeSwipe),
        ReaderGestureAction.brightness,
      );

      final snapshot = reloaded.backupSnapshot();
      expect(snapshot['readerGestures'], isA<Map<String, Object?>>());
      final restored = AppSettingsController();
      await restored.load(repo);
      restored.resetReaderGestures();
      expect(restored.readerGestures, ReaderGestureSettings());
      restored.applyBackupSnapshot(snapshot);
      expect(restored.readerGestures, reloaded.readerGestures);

      restored.resetReaderGestures();
      expect(restored.readerGestures, ReaderGestureSettings());
    });
  });

  group('reader gesture layer', () {
    testWidgets('left-edge drag adjusts brightness fallback and shows HUD', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final settings = AppSettingsController();
      final controller = ReaderGestureController(
        settings: settings,
        bookId: 'book-1',
      );
      addTearDown(controller.dispose);
      await controller.init();
      final actions = <ReaderGestureAction>[];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReaderGestureLayer(
              controller: controller,
              onAction: actions.add,
              child: const ColoredBox(color: Color(0xFFFFFFFF)),
            ),
          ),
        ),
      );

      await tester.dragFrom(const Offset(10, 200), const Offset(0, 200));
      await tester.pump();

      expect(actions, isEmpty);
      expect(
        find.byKey(const ValueKey('reader-quick-control-overlay')),
        findsOneWidget,
      );
      expect(find.text('61'), findsOneWidget);
      expect(
        settings.readingPrefsFor('book-1').dimLevel,
        closeTo(0.2734375, 0.001),
      );

      await tester.pump(const Duration(milliseconds: 700));
      expect(
        find.byKey(const ValueKey('reader-quick-control-overlay')),
        findsNothing,
      );
    });

    testWidgets('right-edge drag adjusts volume fallback and shows HUD', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final settings = AppSettingsController();
      final controller = ReaderGestureController(
        settings: settings,
        bookId: 'book-1',
      );
      addTearDown(controller.dispose);
      await controller.init();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReaderGestureLayer(
              controller: controller,
              onAction: (_) {},
              child: const ColoredBox(color: Color(0xFFFFFFFF)),
            ),
          ),
        ),
      );

      await tester.dragFrom(const Offset(350, 100), const Offset(0, 320));
      await tester.pump();

      expect(settings.tts.volume, closeTo(0.375, 0.001));
      expect(
        find.byKey(const ValueKey('reader-quick-control-overlay')),
        findsOneWidget,
      );
      expect(find.text('38'), findsOneWidget);
    });

    testWidgets('one-shot edge bindings run once without showing the HUD', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final settings = AppSettingsController();
      settings.setReaderGestureAction(
        ReaderGesture.rightEdgeSwipe,
        ReaderGestureAction.bookmark,
      );
      final controller = ReaderGestureController(
        settings: settings,
        bookId: 'book-1',
      );
      addTearDown(controller.dispose);
      await controller.init();
      final actions = <ReaderGestureAction>[];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReaderGestureLayer(
              controller: controller,
              onAction: actions.add,
              child: const ColoredBox(color: Color(0xFFFFFFFF)),
            ),
          ),
        ),
      );

      await tester.dragFrom(const Offset(350, 400), const Offset(0, -100));
      await tester.pump();

      expect(actions, [ReaderGestureAction.bookmark]);
      expect(
        find.byKey(const ValueKey('reader-quick-control-overlay')),
        findsNothing,
      );
    });

    testWidgets('disabled gestures remove edge surfaces and HUD', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final settings = AppSettingsController();
      settings.setReaderGesturesEnabled(false);
      final controller = ReaderGestureController(
        settings: settings,
        bookId: 'book-1',
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReaderGestureLayer(
              controller: controller,
              onAction: (_) {},
              child: const ColoredBox(color: Color(0xFFFFFFFF)),
            ),
          ),
        ),
      );

      expect(
        find.byKey(const ValueKey('reader-left-edge-swipe')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('reader-right-edge-swipe')),
        findsNothing,
      );
    });

    testWidgets('horizontal swipe detector reports both directions', (
      tester,
    ) async {
      final swipes = <ReaderSwipeDirection>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReaderHorizontalSwipeDetector(
              onSwipe: swipes.add,
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );

      final left = await tester.startGesture(const Offset(300, 300));
      await left.moveBy(const Offset(-30, 0));
      await tester.pump();
      await left.moveBy(const Offset(-100, 0));
      await tester.pump();
      await left.up();
      await tester.pump();
      final right = await tester.startGesture(const Offset(100, 300));
      await right.moveBy(const Offset(30, 0));
      await tester.pump();
      await right.moveBy(const Offset(100, 0));
      await tester.pump();
      await right.up();
      await tester.pump();

      expect(swipes, [ReaderSwipeDirection.left, ReaderSwipeDirection.right]);
    });

    testWidgets('quick actions sheet exposes sliders and common actions', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(600, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final settings = AppSettingsController();
      final controller = ReaderGestureController(
        settings: settings,
        bookId: 'book-1',
      );
      addTearDown(controller.dispose);
      var bookmarks = 0;
      var contents = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showReaderQuickActionsSheet(
                  context,
                  settings: settings,
                  gestures: controller,
                  onBookmark: () => bookmarks++,
                  onContents: () => contents++,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.readerQuickActionsTitle), findsOneWidget);
      expect(find.text(AppStrings.readerBrightnessLabel), findsOneWidget);
      expect(find.text(AppStrings.readerVolumeLabel), findsOneWidget);
      expect(find.byType(Slider), findsNWidgets(2));
      expect(find.text(AppStrings.gestureActionBookmark), findsOneWidget);
      expect(find.text(AppStrings.gestureActionContents), findsOneWidget);

      await tester.ensureVisible(find.text(AppStrings.gestureActionBookmark));
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppStrings.gestureActionBookmark));
      await tester.pumpAndSettle();
      expect(bookmarks, 1);

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(AppStrings.gestureActionContents));
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppStrings.gestureActionContents));
      await tester.pumpAndSettle();
      expect(contents, 1);
    });
  });

  group('reader gestures settings screen', () {
    testWidgets('edits a binding and resets to defaults', (tester) async {
      tester.view.physicalSize = const Size(420, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final settings = AppSettingsController();
      await tester.pumpWidget(
        MaterialApp(home: ReaderGesturesSettingsScreen(settings: settings)),
      );

      expect(find.text(AppStrings.readerGesturesSection), findsWidgets);
      expect(find.text(AppStrings.readerGesturesTapZones), findsOneWidget);
      expect(find.text(AppStrings.readerGesturesSwipes), findsOneWidget);
      expect(find.text(AppStrings.readerGesturesEdges), findsOneWidget);

      final tapCenter = find.byKey(const ValueKey('gesture-binding-tapCenter'));
      await tester.ensureVisible(tapCenter);
      await tester.tap(tapCenter);
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppStrings.gestureActionQuickActions).last);
      await tester.pumpAndSettle();

      expect(
        settings.readerGestures.actionFor(ReaderGesture.tapCenter),
        ReaderGestureAction.quickActions,
      );
      expect(settings.readerGestures.isDefault, isFalse);

      await tester.ensureVisible(
        find.byKey(const ValueKey('reader-gestures-reset')),
      );
      await tester.tap(find.byKey(const ValueKey('reader-gestures-reset')));
      await tester.pumpAndSettle();
      expect(settings.readerGestures, ReaderGestureSettings());
    });

    testWidgets(
      'phone-width layout keeps the full title and single-line rows',
      (tester) async {
        tester.view.physicalSize = const Size(384, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final settings = AppSettingsController();
        await tester.pumpWidget(
          MaterialApp(home: ReaderGesturesSettingsScreen(settings: settings)),
        );
        await tester.pumpAndSettle();

        final title = find.descendant(
          of: find.byType(AppBar),
          matching: find.text(AppStrings.readerGesturesSection),
        );
        expect(title, findsOneWidget);
        final titleParagraph = tester.renderObject<RenderParagraph>(title);
        expect(titleParagraph.didExceedMaxLines, isFalse);
        expect(
          find.descendant(
            of: find.byType(AppBar),
            matching: find.text(AppStrings.readerGesturesReset),
          ),
          findsNothing,
        );

        expect(find.text(AppStrings.readerGesturesTapRight), findsOneWidget);
        expect(find.text(AppStrings.gestureActionToggleChrome), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
