import 'package:ascbook/features/annotations/book_note.dart';
import 'package:ascbook/features/reader/reader_navigation_screen.dart';
import 'package:ascbook/features/reader/reader_ribbon.dart';
import 'package:ascbook/features/settings/app_settings.dart';
import 'package:ascbook/l10n/strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _colors = ReaderColors(background: '#FFFFFF', foreground: '#111111');

Future<void> _openScreen(
  WidgetTester tester, {
  required List<ContentsEntry> entries,
  List<BookNote> notes = const [],
  String emptyMessage = AppStrings.contentsEmptyEpub,
  void Function(BookNote note)? onOpenNote,
}) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => ReaderNavigationScreen(
                  title: AppStrings.contentsTitle,
                  contents: entries,
                  notes: notes,
                  emptyContentsMessage: emptyMessage,
                  onOpenNote: onOpenNote ?? (note) {},
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('bottom bar exposes contents and page navigation', (
    tester,
  ) async {
    var contents = 0;
    var bookmarks = 0;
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
            onBookmark: () => bookmarks++,
            onTheme: () {},
            onLayout: () {},
            onFont: () {},
          ),
        ),
      ),
    );

    expect(find.text(AppStrings.readerDrawerContents), findsOneWidget);
    expect(find.text(AppStrings.bookmarkAction), findsOneWidget);
    expect(find.text('Page 3 of 12'), findsOneWidget);
    expect(find.text('25%'), findsOneWidget);

    await tester.tap(find.text(AppStrings.readerDrawerContents));
    await tester.tap(find.text(AppStrings.bookmarkAction));
    await tester.tap(find.widgetWithIcon(IconButton, Icons.chevron_left));
    await tester.tap(find.widgetWithIcon(IconButton, Icons.chevron_right));
    expect(contents, 1);
    expect(bookmarks, 1);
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

  testWidgets('navigation screen shows all four tabs and nested contents', (
    tester,
  ) async {
    var jumped = '';
    await _openScreen(
      tester,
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
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(TabBar),
        matching: find.text(AppStrings.readerTabContents),
      ),
      findsOneWidget,
    );
    expect(find.text(AppStrings.readerTabNotes), findsOneWidget);
    expect(find.text(AppStrings.readerTabHighlights), findsOneWidget);
    expect(find.text(AppStrings.readerTabBookmarks), findsOneWidget);
    expect(find.text('Part One'), findsOneWidget);
    expect(find.text('Chapter 1'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);

    await tester.tap(find.text('Chapter 1'));
    await tester.pumpAndSettle();

    expect(jumped, 'chapter-1');
    expect(find.text('Chapter 1'), findsNothing);
  });

  testWidgets('note tabs split note kinds and navigate on tap', (tester) async {
    BookNote note(
      String id,
      String type,
      String body, {
      String? style,
      String? text,
    }) {
      return BookNote(
        id: id,
        type: type,
        cfi: 'epubcfi(/6/2)',
        text: text,
        style: style,
        note: body,
        createdAt: 1,
        updatedAt: 1,
      );
    }

    BookNote? opened;
    await _openScreen(
      tester,
      entries: const [],
      notes: [
        note('bm', BookNoteType.bookmark.value, 'Bookmark note'),
        note(
          'hl',
          BookNoteType.annotation.value,
          'My note',
          style: 'highlight',
          text: 'Highlighted text',
        ),
        note('nt', BookNoteType.annotation.value, 'Just a note'),
      ],
      onOpenNote: (value) => opened = value,
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text(AppStrings.readerTabHighlights));
    await tester.pumpAndSettle();
    expect(find.text('Highlighted text'), findsOneWidget);
    await tester.tap(find.text('Highlighted text'));
    await tester.pumpAndSettle();
    expect(opened?.id, 'hl');
    expect(find.text(AppStrings.readerTabHighlights), findsNothing);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppStrings.readerTabNotes));
    await tester.pumpAndSettle();
    expect(find.text('Just a note'), findsOneWidget);
    expect(find.text('My note'), findsOneWidget);

    await tester.tap(find.text(AppStrings.readerTabBookmarks));
    await tester.pumpAndSettle();
    expect(find.text('Bookmark note'), findsOneWidget);
  });

  testWidgets('navigation screen shows the empty contents message', (
    tester,
  ) async {
    await _openScreen(
      tester,
      entries: const [],
      emptyMessage: AppStrings.contentsEmptyPdf,
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.contentsEmptyPdf), findsOneWidget);
  });
}
