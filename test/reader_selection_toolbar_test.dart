import 'package:ascbook/core/app_icons.dart';
import 'package:ascbook/features/reader/reader_selection_toolbar.dart';
import 'package:ascbook/l10n/strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galley/galley.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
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

Future<void> _pump(WidgetTester tester, ReaderSelection? selection) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              child: ReaderSelectionToolbar(
                selection: selection,
                onHighlight: (_) {},
                onNote: (_) {},
                onDictionary: (_) {},
                onCopy: (_) {},
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Finder _tooltip(String message) => find.byWidgetPredicate(
  (widget) => widget is M3ETooltip && widget.message == message,
);

void main() {
  testWidgets('shows Highlight, Note, Copy and reports each tap', (
    tester,
  ) async {
    ReaderSelection? highlighted;
    ReaderSelection? noted;
    ReaderSelection? dictionary;
    String? copied;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Positioned.fill(
                child: ReaderSelectionToolbar(
                  selection: _selection(),
                  onHighlight: (selection) => highlighted = selection,
                  onNote: (selection) => noted = selection,
                  onDictionary: (selection) => dictionary = selection,
                  onCopy: (text) => copied = text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(_tooltip(AppStrings.highlightAction), findsOneWidget);
    expect(_tooltip(AppStrings.noteAction), findsOneWidget);
    expect(_tooltip(AppStrings.dictionaryAction), findsOneWidget);
    expect(_tooltip(AppStrings.copyAction), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is AppIcon && identical(widget.icon, AppIcons.highlight),
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (widget) => widget is AppIcon && identical(widget.icon, AppIcons.note),
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is AppIcon && identical(widget.icon, AppIcons.dictionary),
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (widget) => widget is AppIcon && identical(widget.icon, AppIcons.copy),
      ),
      findsOneWidget,
    );
    for (final action in [
      AppStrings.highlightAction,
      AppStrings.noteAction,
      AppStrings.dictionaryAction,
      AppStrings.copyAction,
    ]) {
      expect(find.text(action), findsNothing);
    }

    await tester.tap(_tooltip(AppStrings.highlightAction));
    await tester.pump();
    expect(highlighted?.text, 'hello world');

    await tester.tap(_tooltip(AppStrings.noteAction));
    await tester.pump();
    expect(noted?.text, 'hello world');

    await tester.tap(_tooltip(AppStrings.dictionaryAction));
    await tester.pump();
    expect(dictionary?.text, 'hello world');

    await tester.tap(_tooltip(AppStrings.copyAction));
    await tester.pump();
    expect(copied, 'hello world');
  });

  testWidgets('hides with no selection', (tester) async {
    await _pump(tester, null);
    await tester.pump();

    expect(_tooltip(AppStrings.highlightAction), findsNothing);
    expect(_tooltip(AppStrings.dictionaryAction), findsNothing);
    expect(_tooltip(AppStrings.copyAction), findsNothing);
  });

  testWidgets('hides while adjusting, with empty text, off screen', (
    tester,
  ) async {
    for (final selection in [
      _selection(isAdjusting: true),
      _selection(text: ''),
      _selection(anchorRect: Rect.zero),
    ]) {
      await _pump(tester, selection);
      await tester.pump();

      expect(_tooltip(AppStrings.highlightAction), findsNothing);
      expect(_tooltip(AppStrings.dictionaryAction), findsNothing);
      expect(_tooltip(AppStrings.copyAction), findsNothing);
    }
  });
}
