import 'package:ascbook/core/app_icons.dart';
import 'package:ascbook/features/settings/app_settings.dart';
import 'package:ascbook/l10n/strings.dart';
import 'package:ascbook/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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

  testWidgets('floating navigation bar opens the extra options menu', (
    tester,
  ) async {
    await tester.pumpWidget(AscBookApp(settings: AppSettingsController()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.byTooltip(AppStrings.libraryTitle), findsOneWidget);
    expect(find.byTooltip(AppStrings.searchTab), findsOneWidget);
    expect(find.byTooltip(AppStrings.statistics), findsOneWidget);
    expect(find.byTooltip(AppStrings.moreOptions), findsOneWidget);

    final libraryRect = tester.getRect(find.byTooltip(AppStrings.libraryTitle));
    final moreRect = tester.getRect(find.byTooltip(AppStrings.moreOptions));
    expect(libraryRect.height, 44);
    expect(libraryRect.bottom, lessThanOrEqualTo(600));
    expect(libraryRect.bottom, greaterThan(560));
    expect(moreRect.right, lessThanOrEqualTo(800));

    await tester.tap(find.byTooltip(AppStrings.moreOptions));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text(AppStrings.manageAuthors), findsOneWidget);
    expect(find.text(AppStrings.manageTags), findsOneWidget);
    expect(find.text(AppStrings.manageCollections), findsOneWidget);
    expect(find.text(AppStrings.settings), findsOneWidget);
    expect(find.text(AppStrings.about), findsOneWidget);
    final menuItemRect = tester.getRect(find.text(AppStrings.manageAuthors));
    expect(menuItemRect.top, greaterThan(0));
    expect(menuItemRect.bottom, lessThan(moreRect.top));
    final panelRect = tester.getRect(find.byKey(const ValueKey('more-menu')));
    expect(panelRect.bottom, greaterThanOrEqualTo(moreRect.bottom));
    expect(panelRect.top, lessThan(moreRect.top));
    expect(panelRect.right, greaterThanOrEqualTo(moreRect.right));
    expect(panelRect.left, lessThanOrEqualTo(moreRect.left));

    await tester.tap(find.text(AppStrings.searchTab));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text(AppStrings.searchTab),
      ),
      findsOneWidget,
    );
    expect(find.text(AppStrings.manageAuthors), findsNothing);
  });

  testWidgets('extra options menu dismisses when tapping outside', (
    tester,
  ) async {
    await tester.pumpWidget(AscBookApp(settings: AppSettingsController()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    await tester.tap(find.byTooltip(AppStrings.moreOptions));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text(AppStrings.manageAuthors), findsOneWidget);

    await tester.tapAt(const Offset(8, 120));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text(AppStrings.manageAuthors), findsNothing);
  });

  testWidgets('navigation pill switches tabs and toggles the extra options', (
    tester,
  ) async {
    await tester.pumpWidget(AscBookApp(settings: AppSettingsController()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.byIcon(AppIcons.unfoldMore), findsOneWidget);
    await tester.tap(find.byTooltip(AppStrings.moreOptions));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byIcon(AppIcons.unfoldLess), findsOneWidget);

    await tester.tapAt(const Offset(8, 120));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byIcon(AppIcons.unfoldMore), findsOneWidget);

    await tester.tap(find.byTooltip(AppStrings.statistics));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text(AppStrings.statistics),
      ),
      findsOneWidget,
    );
    expect(find.byIcon(AppIcons.unfoldMore), findsOneWidget);
  });
}
