import 'package:ascbook/core/app_icons.dart';
import 'package:ascbook/features/settings/app_settings.dart';
import 'package:ascbook/l10n/strings.dart';
import 'package:ascbook/main.dart';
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

  testWidgets('navigation bar opens the more sheet', (tester) async {
    await tester.pumpWidget(AscBookApp(settings: AppSettingsController()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text(AppStrings.libraryTitle), findsWidgets);
    expect(find.text(AppStrings.searchTab), findsOneWidget);
    expect(find.text(AppStrings.statistics), findsOneWidget);
    expect(find.text(AppStrings.moreOptions), findsOneWidget);

    await tester.tap(find.text(AppStrings.moreOptions));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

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

  testWidgets('navigation bar switches tabs and opens the more sheet', (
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

    await tester.tap(find.text(AppStrings.statistics));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(
      find.descendant(
        of: find.byType(M3EAppBar),
        matching: find.text(AppStrings.statistics),
      ),
      findsOneWidget,
    );
    expect(find.byIcon(AppIcons.unfoldMore), findsOneWidget);
  });
}
