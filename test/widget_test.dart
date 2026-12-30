import 'dart:io';

import 'package:ascbook/core/app_colors.dart';
import 'package:ascbook/core/app_icons.dart';
import 'package:ascbook/features/library/library_compact_navigation_bar.dart';
import 'package:ascbook/features/library/library_fab_menu.dart';
import 'package:ascbook/features/library/library_store.dart';
import 'package:ascbook/features/settings/app_settings.dart';
import 'package:ascbook/features/settings/settings_screen.dart';
import 'package:ascbook/features/sync/drive_sync_controller.dart';
import 'package:ascbook/l10n/strings.dart';
import 'package:ascbook/main.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inspire_blur/inspire_blur.dart';
import 'package:material_ui/material_ui.dart'
    show
        AppBar,
        BorderRadius,
        ColorScheme,
        Colors,
        Material,
        MaterialApp,
        NavigationBar,
        NavigationRail,
        Radius,
        RoundedRectangleBorder,
        Scaffold,
        TextField,
        Theme,
        ThemeData;

void main() {
  testWidgets('app opens on the library screen', (tester) async {
    await tester.pumpWidget(AscBookApp(settings: AppSettingsController()));
    await tester.pump();

    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text(AppStrings.libraryTitle),
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'library tabs switch between books, tags, collections, series, and authors',
    (tester) async {
      await tester.pumpWidget(AscBookApp(settings: AppSettingsController()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text(AppStrings.booksTab), findsOneWidget);
      expect(find.text(AppStrings.tagsTab), findsOneWidget);
      expect(find.text(AppStrings.collectionsTab), findsOneWidget);
      expect(find.text(AppStrings.seriesTab), findsOneWidget);
      expect(find.text(AppStrings.authorsTab), findsOneWidget);
      bool isTabSelected(String label) {
        return tester
            .widget<Semantics>(
              find.ancestor(
                of: find.text(label),
                matching: find.byWidgetPredicate(
                  (widget) =>
                      widget is Semantics && widget.properties.selected != null,
                ),
              ),
            )
            .properties
            .selected!;
      }

      expect(isTabSelected(AppStrings.booksTab), isTrue);
      expect(isTabSelected(AppStrings.collectionsTab), isFalse);

      await tester.tap(find.text(AppStrings.collectionsTab));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(isTabSelected(AppStrings.collectionsTab), isTrue);
      expect(isTabSelected(AppStrings.booksTab), isFalse);

      await tester.tap(find.text(AppStrings.booksTab));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(isTabSelected(AppStrings.booksTab), isTrue);
    },
  );

  testWidgets('statistics destination switches tabs', (tester) async {
    tester.view.physicalSize = const Size(500, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AscBookApp(settings: AppSettingsController()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text(AppStrings.libraryTitle), findsWidgets);
    expect(find.text(AppStrings.searchTab), findsNothing);
    expect(find.text(AppStrings.statistics), findsNothing);
    expect(find.bySemanticsLabel(AppStrings.searchTab), findsOneWidget);
    expect(find.bySemanticsLabel(AppStrings.statistics), findsOneWidget);

    await tester.tap(find.bySemanticsLabel(AppStrings.statistics));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text(AppStrings.statistics),
      ),
      findsOneWidget,
    );
    expect(find.text(AppStrings.statistics), findsNWidgets(2));
    expect(find.text(AppStrings.libraryTitle), findsNothing);

    await tester.tap(find.bySemanticsLabel(AppStrings.searchTab));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text(AppStrings.searchTab),
      ),
      findsOneWidget,
    );
    expect(find.text(AppStrings.searchTab), findsNWidgets(2));
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is AppIcon && identical(widget.icon, AppIcons.settings),
      ),
      findsOneWidget,
    );
  });

  testWidgets('app bar has a single settings button and no more overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AscBookApp(settings: AppSettingsController()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is AppIcon && identical(widget.icon, AppIcons.settings),
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (widget) => widget is AppIcon && identical(widget.icon, AppIcons.more),
      ),
      findsNothing,
    );
  });

  testWidgets('settings screen hosts library management', (tester) async {
    tester.view.physicalSize = const Size(500, 1760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final tempDir = Directory.systemTemp.createTempSync(
      'ascbook_settings_test',
    );
    final store = LibraryStore(tempDir);
    addTearDown(() {
      store.close();
      tempDir.deleteSync(recursive: true);
    });
    await tester.runAsync(store.load);
    final settings = AppSettingsController();
    final sync = DriveSyncController(store: store, settings: settings);
    addTearDown(sync.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF5B4A8A)),
        ),
        home: SettingsScreen(settings: settings, store: store, sync: sync),
      ),
    );
    await tester.pump();

    expect(find.text(AppStrings.settingsAppearanceSection), findsOneWidget);
    expect(find.text(AppStrings.settingsReadingSection), findsOneWidget);
    expect(find.text(AppStrings.settingsLibrarySection), findsOneWidget);
    expect(find.text(AppStrings.settingsBackupSyncSection), findsOneWidget);
    expect(find.text(AppStrings.settingsSystemSection), findsOneWidget);
    expect(find.text(AppStrings.readerGesturesSection), findsOneWidget);
    expect(find.text(AppStrings.manageAuthors), findsOneWidget);
    expect(find.text(AppStrings.manageTags), findsOneWidget);
    expect(find.text(AppStrings.manageCollections), findsOneWidget);
    expect(find.text(AppStrings.libraryStorageSection), findsOneWidget);
    expect(find.text(AppStrings.about), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'dictionary');
    await tester.pump();
    expect(find.text(AppStrings.settingsLibrarySection), findsOneWidget);
    expect(find.text(AppStrings.dictionarySettingsSection), findsOneWidget);
    expect(find.text(AppStrings.settingsAppearanceSection), findsNothing);
    expect(find.text(AppStrings.manageAuthors), findsNothing);

    Finder labelText(String text) => find.byWidgetPredicate(
      (widget) => widget is Text && widget.data == text,
    );

    await tester.enterText(find.byType(TextField), 'Appearance');
    await tester.pump();
    expect(labelText(AppStrings.settingsAppearanceSection), findsOneWidget);
    expect(labelText(AppStrings.appThemeSection), findsOneWidget);
    expect(labelText(AppStrings.readerThemesSection), findsOneWidget);
    expect(labelText(AppStrings.settingsLibrarySection), findsNothing);
    expect(labelText(AppStrings.manageAuthors), findsNothing);

    await tester.enterText(find.byType(TextField), 'Backup & sync');
    await tester.pump();
    expect(labelText(AppStrings.settingsBackupSyncSection), findsOneWidget);
    expect(labelText(AppStrings.backupSection), findsOneWidget);
    expect(labelText(AppStrings.googleDriveSection), findsOneWidget);
    expect(labelText(AppStrings.settingsAppearanceSection), findsNothing);

    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    expect(find.text(AppStrings.settingsAppearanceSection), findsOneWidget);
    expect(find.text(AppStrings.manageAuthors), findsOneWidget);

    await tester.tap(find.text(AppStrings.manageAuthors));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(AppStrings.noAuthors), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text(AppStrings.manageTags));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(AppStrings.noTags), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text(AppStrings.manageCollections));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(AppStrings.noCollections), findsOneWidget);
  });

  testWidgets('compact navigation bar places the FAB beside the pill', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: LibraryCompactNavigationBar(
            selectedIndex: 0,
            onDestinationSelected: (_) {},
            fab: const SizedBox(key: ValueKey('fab'), width: 64, height: 64),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(NavigationBar), findsNothing);
    final pillFinder = find.byKey(LibraryCompactNavigationBar.pillKey);
    expect(pillFinder, findsOneWidget);
    final barRect = tester.getRect(pillFinder);
    final fabRect = tester.getRect(find.byKey(const ValueKey('fab')));
    expect(barRect.width, 256);
    expect(barRect.height, 64);
    expect(fabRect.height, barRect.height);
    expect(barRect.left, 16);
    expect(fabRect.left, greaterThan(barRect.right));
    expect(fabRect.overlaps(barRect), isFalse);
    expect(fabRect.right, 344);

    final material = tester.widget<Material>(pillFinder);
    expect(material.elevation, 3);
    expect(material.shape, isA<RoundedRectangleBorder>());
    expect(
      (material.shape as RoundedRectangleBorder).borderRadius,
      const BorderRadius.all(Radius.circular(44)),
    );
    expect(material.color, Colors.transparent);

    final scheme = Theme.of(tester.element(pillFinder)).colorScheme;
    final activeFinder = find.descendant(
      of: pillFinder,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Container &&
            widget.decoration is ShapeDecoration &&
            (widget.decoration! as ShapeDecoration).color ==
                AppColors.activeColor(scheme),
      ),
    );
    expect(activeFinder, findsOneWidget);
    final activeRect = tester.getRect(activeFinder);
    expect(activeRect.height, 56);
    expect(activeRect.top - barRect.top, 4);
    expect(barRect.bottom - activeRect.bottom, 4);
    expect(activeRect.left - barRect.left, 4);

    final blurFinder = find.descendant(
      of: pillFinder,
      matching: find.byType(InspireBackdropBlur),
    );
    expect(blurFinder, findsOneWidget);
    final blur = tester.widget<InspireBackdropBlur>(blurFinder);
    expect(blur.config.sigma, 10);
    expect(blur.useRepaintBoundary, isTrue);
    expect(tester.getSize(blurFinder), const Size(256, 64));
    final expectedTint = Theme.of(tester.element(pillFinder))
        .colorScheme
        .surfaceContainerHighest
        .withValues(alpha: 0.88);
    expect(
      find.descendant(
        of: pillFinder,
        matching: find.byWidgetPredicate(
          (widget) => widget is ColoredBox && widget.color == expectedTint,
        ),
      ),
      findsOneWidget,
    );

    final activeIconRect = tester.getRect(
      find.descendant(
        of: pillFinder,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is AppIcon && identical(widget.icon, AppIcons.library),
        ),
      ),
    );
    final activeLabelFinder = find.descendant(
      of: pillFinder,
      matching: find.text(AppStrings.libraryTitle),
    );
    expect(activeLabelFinder, findsOneWidget);
    final activeLabelRect = tester.getRect(activeLabelFinder);
    expect(activeIconRect.right, lessThan(activeLabelRect.left));
    expect(
      (activeIconRect.center.dy - activeLabelRect.center.dy).abs(),
      lessThan(2),
    );
    expect(
      find.descendant(
        of: pillFinder,
        matching: find.text(AppStrings.searchTab),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: pillFinder,
        matching: find.text(AppStrings.statistics),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: pillFinder,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is AppIcon && identical(widget.icon, AppIcons.search),
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: pillFinder,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is AppIcon && identical(widget.icon, AppIcons.graph),
        ),
      ),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel(AppStrings.searchTab), findsOneWidget);
    expect(find.bySemanticsLabel(AppStrings.statistics), findsOneWidget);
  });

  testWidgets('FAB matches the compact navigation bar height', (tester) async {
    tester.view.physicalSize = const Size(412, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: LibraryCompactNavigationBar(
            selectedIndex: 0,
            onDestinationSelected: (_) {},
            fab: const LibraryFabMenu(items: []),
          ),
        ),
      ),
    );
    await tester.pump();

    final barRect = tester.getRect(
      find.byKey(LibraryCompactNavigationBar.pillKey),
    );
    final fabRect = tester.getRect(find.byType(LibraryFabMenu));
    expect(barRect.size, const Size(264, 64));
    expect(fabRect.size, const Size(64, 64));
    expect(fabRect.height, barRect.height);
  });

  testWidgets('compact navigation bar fits narrow widths', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: LibraryCompactNavigationBar(
            selectedIndex: 2,
            onDestinationSelected: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(tester.takeException(), isNull);
    final pillFinder = find.byKey(LibraryCompactNavigationBar.pillKey);
    final barRect = tester.getRect(pillFinder);
    expect(barRect.width, 216);
    expect(barRect.height, 64);
    expect(
      tester.getSize(find.byType(InspireBackdropBlur)),
      const Size(216, 64),
    );
    final labelFinder = find.descendant(
      of: pillFinder,
      matching: find.text(AppStrings.statistics),
    );
    expect(labelFinder, findsOneWidget);
    final labelRect = tester.getRect(labelFinder);
    final iconRect = tester.getRect(
      find.descendant(
        of: pillFinder,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is AppIcon && identical(widget.icon, AppIcons.graph),
        ),
      ),
    );
    expect(iconRect.right, lessThan(labelRect.left));
    expect(labelRect.left, greaterThanOrEqualTo(barRect.left));
    expect(labelRect.right, lessThanOrEqualTo(barRect.right));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: LibraryCompactNavigationBar(
            selectedIndex: 0,
            onDestinationSelected: (_) {},
            fab: const SizedBox(key: ValueKey('fab'), width: 64, height: 64),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(tester.takeException(), isNull);
    final narrowBarRect = tester.getRect(pillFinder);
    final fabRect = tester.getRect(find.byKey(const ValueKey('fab')));
    expect(narrowBarRect.width, 216);
    expect(fabRect.height, narrowBarRect.height);
    expect(narrowBarRect.left, 16);
    expect(narrowBarRect, barRect);
    expect(fabRect.left, greaterThan(narrowBarRect.right));
    expect(fabRect.overlaps(narrowBarRect), isFalse);
    expect(fabRect.right, 304);
    expect(
      find.descendant(
        of: pillFinder,
        matching: find.text(AppStrings.libraryTitle),
      ),
      findsOneWidget,
    );
  });

  testWidgets('compact navigation bar keeps the same bounds across tabs', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Widget buildBar({required int selectedIndex, Widget? fab}) {
      return MaterialApp(
        home: Scaffold(
          bottomNavigationBar: LibraryCompactNavigationBar(
            selectedIndex: selectedIndex,
            onDestinationSelected: (_) {},
            fab: fab,
          ),
        ),
      );
    }

    const fab = SizedBox(key: ValueKey('fab'), width: 64, height: 64);

    await tester.pumpWidget(buildBar(selectedIndex: 0, fab: fab));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    final pillFinder = find.byKey(LibraryCompactNavigationBar.pillKey);
    final fabFinder = find.byKey(const ValueKey('fab'));
    final libraryRect = tester.getRect(pillFinder);
    final fabRect = tester.getRect(fabFinder);
    expect(libraryRect.size, const Size(256, 64));
    expect(libraryRect.left, 16);
    expect(fabRect.height, libraryRect.height);
    expect(fabRect.left, greaterThan(libraryRect.right));
    expect(fabRect.right, 344);

    await tester.pumpWidget(buildBar(selectedIndex: 1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.getRect(pillFinder), libraryRect);
    expect(fabFinder, findsNothing);

    await tester.pumpWidget(buildBar(selectedIndex: 2));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.getRect(pillFinder), libraryRect);
    expect(fabFinder, findsNothing);

    for (final index in [1, 2]) {
      await tester.pumpWidget(buildBar(selectedIndex: index, fab: fab));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.getRect(pillFinder), libraryRect);
      expect(tester.getRect(fabFinder), fabRect);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('navigation switches from bar to rail at the medium breakpoint', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(AscBookApp(settings: AppSettingsController()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    final pillFinder = find.byKey(LibraryCompactNavigationBar.pillKey);
    expect(pillFinder, findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.byType(NavigationRail), findsNothing);
    expect(tester.widget<Scaffold>(find.byType(Scaffold)).extendBody, isTrue);
    expect(tester.getSize(pillFinder), const Size(264, 64));
    final pill = tester.widget<Material>(pillFinder);
    expect(pill.elevation, 3);
    final shape = pill.shape;
    expect(shape, isA<RoundedRectangleBorder>());
    expect(
      (shape as RoundedRectangleBorder).borderRadius,
      const BorderRadius.all(Radius.circular(44)),
    );
    expect(pill.color, Colors.transparent);
    expect(
      find.descendant(
        of: pillFinder,
        matching: find.byType(InspireBackdropBlur),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: pillFinder,
        matching: find.text(AppStrings.libraryTitle),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: pillFinder,
        matching: find.text(AppStrings.searchTab),
      ),
      findsNothing,
    );
    expect(find.bySemanticsLabel(AppStrings.searchTab), findsOneWidget);
    expect(find.bySemanticsLabel(AppStrings.statistics), findsOneWidget);

    tester.view.physicalSize = const Size(800, 800);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(pillFinder, findsNothing);
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(tester.widget<Scaffold>(find.byType(Scaffold)).extendBody, isFalse);
    final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
    expect(rail.extended, isFalse);
    expect(rail.destinations.length, 3);
    expect((rail.destinations.last.label as Text).data, AppStrings.statistics);

    tester.view.physicalSize = const Size(1300, 800);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(
      tester.widget<NavigationRail>(find.byType(NavigationRail)).extended,
      isTrue,
    );
  });
}
