import 'package:material_ui/material_ui.dart';

import '../../l10n/strings.dart';
import '../annotations/book_note.dart';
import '../../core/app_icons.dart';

/// One row of the book contents: a chapter, a section, or a PDF outline item.
///
/// Entries nest through [children]; a row without [onTap] is a grouping label
/// that cannot be opened.
class ContentsEntry {
  const ContentsEntry({
    required this.title,
    this.children = const [],
    this.trailing,
    this.selected = false,
    this.onTap,
  });

  final String title;
  final List<ContentsEntry> children;
  final String? trailing;
  final bool selected;
  final VoidCallback? onTap;
}

/// A full reader screen with the book's contents and its saved notes.
///
/// Every row is tappable and closes the screen before navigating. Notes are
/// split into Notes, Highlights, and Bookmarks using Readest's note types.
class ReaderNavigationScreen extends StatelessWidget {
  const ReaderNavigationScreen({
    super.key,
    required this.title,
    required this.contents,
    required this.notes,
    required this.emptyContentsMessage,
    required this.onOpenNote,
  });

  final String title;
  final List<ContentsEntry> contents;
  final List<BookNote> notes;
  final String emptyContentsMessage;
  final void Function(BookNote note) onOpenNote;

  @override
  Widget build(BuildContext context) {
    final bookmarks = notes.where((note) => note.isBookmark).toList();
    final highlights = notes.where((note) => note.isHighlight).toList();
    final generalNotes = notes.where((note) {
      if (note.isBookmark) return false;
      if (note.note.trim().isNotEmpty) return true;
      return const {
        BookNoteType.notebook,
        BookNoteType.excerpt,
        BookNoteType.ink,
      }.contains(note.noteType);
    }).toList();

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Text(title),
          actions: [
            IconButton(
              tooltip: AppStrings.close,
              icon: const Icon(AppIcons.close),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: AppStrings.readerTabContents),
              Tab(text: AppStrings.readerTabNotes),
              Tab(text: AppStrings.readerTabHighlights),
              Tab(text: AppStrings.readerTabBookmarks),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _ContentsList(
              entries: contents,
              emptyMessage: emptyContentsMessage,
            ),
            _NoteList(
              notes: generalNotes,
              emptyMessage: AppStrings.readerNotesEmpty,
              onOpen: onOpenNote,
            ),
            _NoteList(
              notes: highlights,
              emptyMessage: AppStrings.readerHighlightsEmpty,
              onOpen: onOpenNote,
            ),
            _NoteList(
              notes: bookmarks,
              emptyMessage: AppStrings.readerBookmarksEmpty,
              onOpen: onOpenNote,
            ),
          ],
        ),
      ),
    );
  }
}

class _ContentsList extends StatelessWidget {
  const _ContentsList({required this.entries, required this.emptyMessage});

  final List<ContentsEntry> entries;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(emptyMessage, textAlign: TextAlign.center),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
      children: [
        for (final entry in entries) _ContentsTile(entry: entry, depth: 0),
      ],
    );
  }
}

class _ContentsTile extends StatelessWidget {
  const _ContentsTile({required this.entry, required this.depth});

  final ContentsEntry entry;
  final int depth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          dense: true,
          selected: entry.selected,
          contentPadding: EdgeInsetsDirectional.only(
            start: 16.0 + depth * 20,
            end: 16,
          ),
          title: Text(
            entry.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: entry.trailing == null
              ? null
              : Text(entry.trailing!, style: theme.textTheme.labelMedium),
          onTap: entry.onTap == null
              ? null
              : () {
                  Navigator.of(context).pop();
                  entry.onTap!();
                },
        ),
        for (final child in entry.children)
          _ContentsTile(entry: child, depth: depth + 1),
      ],
    );
  }
}

class _NoteList extends StatelessWidget {
  const _NoteList({
    required this.notes,
    required this.emptyMessage,
    required this.onOpen,
  });

  final List<BookNote> notes;
  final String emptyMessage;
  final void Function(BookNote note) onOpen;

  @override
  Widget build(BuildContext context) {
    if (notes.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(emptyMessage, textAlign: TextAlign.center),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
      itemCount: notes.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final note = notes[index];
        final text = note.text?.trim() ?? '';
        final body = note.note.trim();
        return ListTile(
          dense: true,
          title: Text(
            text.isEmpty
                ? (body.isEmpty ? AppStrings.readerNoteUntitled : body)
                : text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: text.isNotEmpty && body.isNotEmpty && text != body
              ? Text(body, maxLines: 1, overflow: TextOverflow.ellipsis)
              : null,
          trailing: note.page == null
              ? const Icon(AppIcons.chevronRight, size: 16)
              : Text(
                  AppStrings.pageNumberLabel(note.page!),
                  style: Theme.of(context).textTheme.labelMedium,
                ),
          onTap: () {
            Navigator.of(context).pop();
            onOpen(note);
          },
        );
      },
    );
  }
}
