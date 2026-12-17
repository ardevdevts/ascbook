import 'package:ascbook/features/reader/contents_drawer.dart';
import 'package:ascbook/features/reader/reader_ribbon.dart';
import 'package:ascbook/features/settings/app_settings.dart';
import 'package:ascbook/l10n/strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _colors = ReaderColors(background: '#FFFFFF', foreground: '#111111');

void main() {
  testWidgets('bottom bar exposes contents and page navigation', (
    tester,
  ) async {
    var contents = 0;
    var previous = 0;
    var next = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderBottomBar(
            colors: _colors,
            progress: 0.25,
            pageLabel: AppStrings.pageOf(3, 12),
            onPrevious: () => previous++,
            onNext: () => next++,
            onContents: () => contents++,
            onTheme: () {},
            onLayout: () {},
            onFont: () {},
          ),
        ),
      ),
    );

    expect(find.text(AppStrings.readerDrawerContents), findsOneWidget);
    expect(find.text('Page 3 of 12'), findsOneWidget);
    expect(find.text('25%'), findsOneWidget);

    await tester.tap(find.text(AppStrings.readerDrawerContents));
    await tester.tap(find.widgetWithIcon(IconButton, Icons.chevron_left));
    await tester.tap(find.widgetWithIcon(IconButton, Icons.chevron_right));
    expect(contents, 1);
    expect(previous, 1);
    expect(next, 1);
  });

  testWidgets('bottom bar disables page navigation when callbacks are null', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderBottomBar(
            colors: _colors,
            pageLabel: AppStrings.pageOf(1, 12),
            onContents: () {},
            onTheme: () {},
            onLayout: () {},
            onFont: () {},
          ),
        ),
      ),
    );

    final previous = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.chevron_left),
    );
    final next = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.chevron_right),
    );
    expect(previous.onPressed, isNull);
    expect(next.onPressed, isNull);
  });

  testWidgets('contents drawer shows nested entries and jumps on tap', (
    tester,
  ) async {
    var jumped = '';

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showReaderContentsDrawer(
                context,
                title: AppStrings.contentsTitle,
                emptyMessage: AppStrings.contentsEmptyEpub,
                entries: [
                  ContentsEntry(
                    title: 'Part One',
                    children: [
                      ContentsEntry(
                        title: 'Chapter 1',
                        selected: true,
                        trailing: '3',
                        onTap: () => jumped = 'chapter-1',
                      ),
                    ],
                  ),
                ],
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.contentsTitle), findsOneWidget);
    expect(find.text('Part One'), findsOneWidget);
    expect(find.text('Chapter 1'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);

    await tester.tap(find.text('Chapter 1'));
    await tester.pumpAndSettle();

    expect(jumped, 'chapter-1');
    expect(find.text('Chapter 1'), findsNothing);
  });

  testWidgets('contents drawer shows the empty message', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showReaderContentsDrawer(
                context,
                title: AppStrings.contentsTitle,
                entries: const [],
                emptyMessage: AppStrings.contentsEmptyPdf,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.contentsEmptyPdf), findsOneWidget);
  });
}
