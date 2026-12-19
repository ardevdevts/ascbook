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
}
