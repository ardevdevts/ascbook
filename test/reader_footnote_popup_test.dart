import 'package:ascbook/features/reader/reader_footnote_popup.dart';
import 'package:ascbook/features/settings/app_settings.dart';
import 'package:ascbook/l10n/strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galley/galley.dart';
import 'package:material_ui/material_ui.dart';

const _colors = ReaderColors(background: '#F4ECD8', foreground: '#5B4636');

const _note = ReaderNote(
  id: '0:1',
  referenceStart: DocumentPosition(0, 1, 0),
  referenceEnd: DocumentPosition(0, 2, 0),
  target: DocumentPosition(0, 3, 0),
  anchorRect: Rect.zero,
  detection: NoteDetection.semantic,
);

void main() {
  testWidgets('popup shows the note and invokes close and go-to actions', (
    tester,
  ) async {
    final controller = GalleyController();
    addTearDown(controller.dispose);
    var closed = 0;
    var jumped = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderFootnotePopup(
            controller: controller,
            note: _note,
            colors: _colors,
            onClose: () => closed++,
            onGoTo: () => jumped++,
          ),
        ),
      ),
    );

    expect(find.byType(GalleyNoteView), findsOneWidget);
    expect(find.text(AppStrings.close), findsOneWidget);
    expect(find.text(AppStrings.footnoteGoTo), findsOneWidget);

    await tester.tap(find.text(AppStrings.close));
    expect(closed, 1);

    await tester.tap(find.text(AppStrings.footnoteGoTo));
    expect(jumped, 1);

    await tester.tapAt(const Offset(4, 4));
    expect(closed, 2);
  });

  testWidgets('popup fits a narrow screen without overflowing', (tester) async {
    tester.view
      ..physicalSize = const Size(240, 320)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final controller = GalleyController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderFootnotePopup(
            controller: controller,
            note: _note,
            colors: _colors,
            onClose: () {},
            onGoTo: () {},
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text(AppStrings.footnoteGoTo), findsOneWidget);
  });
}
