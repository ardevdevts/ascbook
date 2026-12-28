import 'package:ascbook/core/app_icons.dart';
import 'package:ascbook/features/settings/app_settings.dart';
import 'package:ascbook/l10n/strings.dart';
import 'package:ascbook/main.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

void main() {
  testWidgets('app opens on the library screen', (tester) async {
    await tester.pumpWidget(AscBookApp(settings: AppSettingsController()));
    await tester.pump();

    expect(
      find.descendant(
        of: find.byType(M3EAppBar),
        matching: find.text(AppStrings.libraryTitle),
      ),
      findsOneWidget,
    );
  });

  testWidgets('more destination opens the more sheet', (tester) async {
    await tester.pumpWidget(AscBookApp(settings: AppSettingsController()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text(AppStrings.libraryTitle), findsWidgets);
    expect(find.text(AppStrings.searchTab), findsOneWidget);
    expect(find.text(AppStrings.moreOptions), findsOneWidget);
    expect(find.text(AppStrings.statistics), findsNothing);

    await tester.tap(find.text(AppStrings.moreOptions));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text(AppStrings.statistics), findsOneWidget);
    expect(find.text(AppStrings.manageAuthors), findsOneWidget);
    expect(find.text(AppStrings.manageTags), findsOneWidget);
    expect(find.text(AppStrings.manageCollections), findsOneWidget);
    expect(find.text(AppStrings.settings), findsOneWidget);
    expect(find.text(AppStrings.about), findsOneWidget);

    await tester.tapAt(const Offset(8, 120));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text(AppStrings.manageAuthors), findsNothing);

    await tester.tap(find.text(AppStrings.searchTab));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(
      find.descendant(
        of: find.byType(M3EAppBar),
        matching: find.text(AppStrings.searchTab),
      ),
      findsOneWidget,
    );
  });

  testWidgets('more sheet dismisses when tapping outside', (tester) async {
    await tester.pumpWidget(AscBookApp(settings: AppSettingsController()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    await tester.tap(find.text(AppStrings.moreOptions));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text(AppStrings.manageAuthors), findsOneWidget);

    await tester.tapAt(const Offset(8, 120));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text(AppStrings.manageAuthors), findsNothing);
  });

  testWidgets('navigation switches tabs and opens the more sheet', (
    tester,
  ) async {
    await tester.pumpWidget(AscBookApp(settings: AppSettingsController()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.byIcon(AppIcons.unfoldMore), findsOneWidget);
    await tester.tap(find.text(AppStrings.moreOptions));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text(AppStrings.manageAuthors), findsOneWidget);

    await tester.tapAt(const Offset(8, 120));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text(AppStrings.manageAuthors), findsNothing);

    await tester.tap(find.text(AppStrings.searchTab));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(
      find.descendant(
        of: find.byType(M3EAppBar),
        matching: find.text(AppStrings.searchTab),
      ),
      findsOneWidget,
    );
    expect(find.byIcon(AppIcons.unfoldMore), findsOneWidget);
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

    expect(find.byType(M3ENavigationBar), findsOneWidget);
    expect(find.byType(M3ENavigationRail), findsNothing);
    final bar = tester.widget<M3ENavigationBar>(
      find.byType(M3ENavigationBar),
    );
    expect(bar.shapeFamily, M3ENavBarShapeFamily.round);
    expect(bar.size, M3ENavBarSize.small);
    expect(bar.destinations.length, 3);
    expect(bar.destinations.last.label, AppStrings.moreOptions);
    final barContext = tester.element(find.byType(M3ENavigationBar));
    final shape = M3ETheme.of(barContext).navigationBarTheme.containerShape(
      M3ENavBarShapeFamily.round,
    );
    expect(shape, isA<RoundedRectangleBorder>());
    expect(
      (shape as RoundedRectangleBorder).borderRadius,
      const BorderRadius.vertical(
        top: Radius.circular(8),
        bottom: Radius.circular(24),
      ),
    );

    tester.view.physicalSize = const Size(800, 800);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.byType(M3ENavigationBar), findsNothing);
    expect(find.byType(M3ENavigationRail), findsOneWidget);
    final rail = tester.widget<M3ENavigationRail>(
      find.byType(M3ENavigationRail),
    );
    expect(rail.type, M3ENavigationRailType.collapsed);
    expect(rail.sections.single.destinations.length, 3);
    expect(
      rail.sections.single.destinations.last.label,
      AppStrings.moreOptions,
    );

    tester.view.physicalSize = const Size(1300, 800);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(
      tester.widget<M3ENavigationRail>(find.byType(M3ENavigationRail)).type,
      M3ENavigationRailType.expanded,
    );
  });
}
