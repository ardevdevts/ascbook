import 'package:ascbook/features/reader/reader_selection_toolbar.dart';
import 'package:ascbook/l10n/strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galley/galley.dart';
import 'package:material_ui/material_ui.dart';

ReaderSelection _selection({
  String text = 'hello world',
  Rect? anchorRect,
  bool isAdjusting = false,
}) {
  return ReaderSelection(
    start: DocumentPosition(0, 0, 0),
    end: DocumentPosition(0, 11, 0),
    text: text,
    anchorRect: anchorRect ?? const Rect.fromLTWH(100, 100, 120, 24),
    isAdjusting: isAdjusting,
  );
}

Future<void> _pump(
  WidgetTester tester,
  ReaderSelection? selection, {
  required ValueChanged<String> onCopy,
  required VoidCallback onClear,
  required ValueChanged<ReaderSelection> onDictionary,
}) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              child: ReaderSelectionToolbar(
                selection: selection,
                onCopy: onCopy,
                onClear: onClear,
                onDictionary: onDictionary,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('shows Copy and clear; tapping them reports both', (
    tester,
  ) async {
    String? copied;
    ReaderSelection? lookedUp;
    var cleared = 0;

    await _pump(
      tester,
      _selection(),
      onCopy: (text) => copied = text,
      onClear: () => cleared++,
      onDictionary: (selection) => lookedUp = selection,
    );
    await tester.pump();

    expect(find.text('Copy'), findsOneWidget);
    expect(find.text(AppStrings.clearSelection), findsOneWidget);
    expect(find.text(AppStrings.dictionaryAction), findsOneWidget);

    await tester.tap(find.text('Copy'));
    await tester.pump();
    expect(copied, 'hello world');

    await tester.tap(find.text(AppStrings.dictionaryAction));
    await tester.pump();
    expect(lookedUp?.text, 'hello world');

    await tester.tap(find.text(AppStrings.clearSelection));
    await tester.pump();
    expect(cleared, 1);
  });

  testWidgets('hides with no selection', (tester) async {
    await _pump(
      tester,
      null,
      onCopy: (_) {},
      onClear: () {},
      onDictionary: (_) {},
    );
    await tester.pump();

    expect(find.text('Copy'), findsNothing);
    expect(find.text(AppStrings.clearSelection), findsNothing);
  });

  testWidgets('hides while adjusting, with empty text, off screen', (
    tester,
  ) async {
    for (final selection in [
      _selection(isAdjusting: true),
      _selection(text: ''),
      _selection(anchorRect: Rect.zero),
    ]) {
      await _pump(
        tester,
        selection,
        onCopy: (_) {},
        onClear: () {},
        onDictionary: (_) {},
      );
      await tester.pump();

      expect(find.text('Copy'), findsNothing);
      expect(find.text(AppStrings.clearSelection), findsNothing);
    }
  });
}
