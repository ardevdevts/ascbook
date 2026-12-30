import 'package:ascbook/core/app_icons.dart';
import 'package:ascbook/features/annotations/book_note.dart';
import 'package:ascbook/features/reader/reader_navigation_screen.dart';
import 'package:ascbook/features/reader/reader_ribbon.dart';
import 'package:ascbook/features/settings/app_settings.dart';
import 'package:ascbook/l10n/strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

const _colors = ReaderColors(background: '#FFFFFF', foreground: '#111111');

Finder _tooltip(String message) => find.byWidgetPredicate(
  (widget) => widget is M3ETooltip && widget.message == message,
);

Future<void> _openScreen(
  WidgetTester tester, {
  required List<ContentsEntry> entries,
  List<BookNote> notes = const [],
  String emptyMessage = AppStrings.contentsEmptyEpub,
  void Function(BookNote note)? onOpenNote,
  ValueChanged<BookNote>? onUpdateNote,
  ValueChanged<BookNote>? onDeleteNote,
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
                  onUpdateNote: onUpdateNote,
                  onDeleteNote: onDeleteNote,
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
  testWidgets('bottom bar shows three primary actions and a more menu', (
    tester,
  ) async {
    var contents = 0;
    var search = 0;
    var font = 0;
    var theme = 0;
    var layout = 0;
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
            onSearch: () => search++,
            onFont: () => font++,
            onTheme: () => theme++,
            onLayout: () => layout++,
          ),
        ),
      ),
    );

    expect(find.text(AppStrings.readerDrawerContents), findsOneWidget);
    expect(find.text(AppStrings.searchTab), findsOneWidget);
    expect(find.text(AppStrings.readerDrawerFont), findsOneWidget);
    expect(find.text(AppStrings.moreSection), findsOneWidget);
    expect(find.text(AppStrings.readerDrawerTheme), findsNothing);
    expect(find.text(AppStrings.readerDrawerLayout), findsNothing);
    expect(find.text('Page 3 of 12'), findsOneWidget);
    expect(find.text('25%'), findsOneWidget);

    await tester.tap(find.text(AppStrings.readerDrawerContents));
    await tester.tap(find.text(AppStrings.searchTab));
    await tester.tap(find.text(AppStrings.readerDrawerFont));
    await tester.tap(
      find.ancestor(
        of: find.byWidgetPredicate(
          (widget) =>
              widget is AppIcon && identical(widget.icon, AppIcons.chevronLeft),
        ),
        matching: find.byType(IconButton),
      ),
    );
    await tester.tap(
      find.ancestor(
        of: find.byWidgetPredicate(
          (widget) =>
              widget is AppIcon &&
              identical(widget.icon, AppIcons.chevronRight),
        ),
        matching: find.byType(IconButton),
      ),
    );
    expect(contents, 1);
    expect(search, 1);
    expect(font, 1);
    expect(previous, 1);
    expect(next, 1);

    await tester.tap(find.text(AppStrings.moreSection));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppStrings.readerDrawerTheme));
    await tester.pumpAndSettle();
    expect(theme, 1);

    await tester.tap(find.text(AppStrings.moreSection));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppStrings.readerDrawerLayout));
    await tester.pumpAndSettle();
    expect(layout, 1);
  });

  testWidgets('top bar shows the bookmark action on the right', (tester) async {
    var bookmarks = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderTopBar(
            colors: _colors,
            title: 'A Book',
            onBookmark: () => bookmarks++,
          ),
        ),
      ),
    );

    expect(_tooltip(AppStrings.bookmarkAction), findsOneWidget);
    await tester.tap(_tooltip(AppStrings.bookmarkAction));
    expect(bookmarks, 1);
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
      find.ancestor(
        of: find.byWidgetPredicate(
          (widget) =>
              widget is AppIcon && identical(widget.icon, AppIcons.chevronLeft),
        ),
        matching: find.byType(IconButton),
      ),
    );
    final next = tester.widget<IconButton>(
      find.ancestor(
        of: find.byWidgetPredicate(
          (widget) =>
              widget is AppIcon &&
              identical(widget.icon, AppIcons.chevronRight),
        ),
        matching: find.byType(IconButton),
      ),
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

  testWidgets('navigation screen title follows the active tab', (tester) async {
    await _openScreen(tester, entries: const []);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text(AppStrings.readerTabNotes));
    await tester.pumpAndSettle();
    expect(
      (tester.widget<M3EAppBar>(find.byType(M3EAppBar)).title as Text).data,
      AppStrings.readerTabNotes,
    );

    await tester.tap(find.text(AppStrings.readerTabBookmarks));
    await tester.pumpAndSettle();
    expect(
      (tester.widget<M3EAppBar>(find.byType(M3EAppBar)).title as Text).data,
      AppStrings.readerTabBookmarks,
    );
  });

  testWidgets('bookmarks can be renamed and deleted from the bookmarks tab', (
    tester,
  ) async {
    final bookmark = BookNote(
      id: 'bm',
      type: BookNoteType.bookmark.value,
      cfi: 'epubcfi(/6/2)',
      note: 'Start',
      createdAt: 1,
      updatedAt: 1,
    );
    BookNote? updated;
    BookNote? deleted;
    await _openScreen(
      tester,
      entries: const [],
      notes: [bookmark],
      onUpdateNote: (note) => updated = note,
      onDeleteNote: (note) => deleted = note,
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppStrings.readerTabBookmarks));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byWidgetPredicate(
        (widget) => widget is AppIcon && identical(widget.icon, AppIcons.more),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppStrings.rename));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(M3ETextField), 'New start');
    await tester.tap(find.text(AppStrings.save));
    await tester.pumpAndSettle();
    expect(updated?.id, 'bm');
    expect(updated?.note, 'New start');
    expect(find.text('New start'), findsOneWidget);

    await tester.tap(
      find.byWidgetPredicate(
        (widget) => widget is AppIcon && identical(widget.icon, AppIcons.more),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppStrings.delete));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppStrings.delete));
    await tester.pumpAndSettle();
    expect(deleted?.id, 'bm');
    expect(deleted?.deletedAt, isNotNull);
    expect(find.text(AppStrings.readerBookmarksEmpty), findsOneWidget);
  });

  testWidgets('bottom bar hides unavailable drawers and keeps pdf controls '
      'in the more menu', (tester) async {
    var jumps = 0;
    var zooms = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderBottomBar(
            colors: _colors,
            pageLabel: AppStrings.pdfPageOf(2, 5),
            onContents: () {},
            onTheme: () {},
            onZoomOut: () {},
            onZoomIn: () => zooms++,
            onFitWidth: () {},
            onFitPage: () {},
            onPageJump: () => jumps++,
          ),
        ),
      ),
    );

    expect(find.text(AppStrings.readerDrawerLayout), findsNothing);
    expect(find.text(AppStrings.readerDrawerFont), findsNothing);
    expect(find.text(AppStrings.zoomIn), findsNothing);
    expect(find.text(AppStrings.zoomOut), findsNothing);
    expect(_tooltip(AppStrings.fitWidth), findsOneWidget);
    expect(_tooltip(AppStrings.fitPage), findsOneWidget);
    await tester.tap(find.text('Page 2 of 5'));
    expect(jumps, 1);

    await tester.tap(find.text(AppStrings.moreSection));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.zoomIn), findsOneWidget);
    expect(find.text(AppStrings.zoomOut), findsOneWidget);
    expect(find.text(AppStrings.readerDrawerLayout), findsNothing);
    expect(find.text(AppStrings.readerDrawerFont), findsNothing);
    await tester.tap(find.text(AppStrings.zoomIn));
    await tester.pumpAndSettle();
    expect(zooms, 1);
  });
}
