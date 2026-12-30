import 'package:ascbook/features/about/about_screen.dart';
import 'package:ascbook/l10n/strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

void main() {
  testWidgets('about screen describes the app without profile details', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(600, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: AboutScreen()));
    await tester.pump();

    expect(find.text(AppStrings.appTitle), findsOneWidget);
    expect(find.text(AppStrings.aboutTagline), findsOneWidget);
    expect(find.text(AppStrings.aboutOverviewSection), findsOneWidget);
    expect(find.text(AppStrings.aboutOverviewDescription), findsOneWidget);
    expect(find.text(AppStrings.aboutSourceCode), findsOneWidget);
    expect(find.text(AppStrings.aboutStackSection), findsOneWidget);
    expect(find.text(AppStrings.aboutLicenseSection), findsOneWidget);
    expect(find.textContaining('@ardevdevts'), findsNothing);
    expect(find.textContaining('GitHub profile'), findsNothing);
  });
}
