import 'package:material_ui/material_ui.dart';

import '../../core/app_icons.dart';
import '../../l10n/strings.dart';
import '../annotations/book_note.dart';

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
              icon: const Icon(AppIcons.close, size: 20),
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
              icon: AppIcons.note,
              emptyMessage: AppStrings.readerNotesEmpty,
              onOpen: onOpenNote,
            ),
            _NoteList(
              notes: highlights,
              icon: AppIcons.highlight,
              emptyMessage: AppStrings.readerHighlightsEmpty,
              onOpen: onOpenNote,
            ),
            _NoteList(
              notes: bookmarks,
              icon: AppIcons.bookmark,
              emptyMessage: AppStrings.readerBookmarksEmpty,
              onOpen: onOpenNote,
            ),
          ],
        ),
      ),
    );
  }
}

/// Grouped panel: 14px radius, hairline border, no tint.
class _Panel extends StatelessWidget {
  const _Panel({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: scheme.outlineVariant.withValues(alpha: 0.6),
          width: 0.6,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 32, color: muted.withValues(alpha: 0.7)),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: muted,
                height: 1.35,
              ),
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
      return _EmptyState(icon: AppIcons.contents, message: emptyMessage);
    }
    final scheme = Theme.of(context).colorScheme;
    final rows = <Widget>[];
    void addEntries(List<ContentsEntry> list, int depth) {
      for (final entry in list) {
        if (rows.isNotEmpty) {
          rows.add(
            Divider(
              height: 0.6,
              thickness: 0.6,
              indent: 14 + depth * 20,
              color: scheme.outlineVariant,
            ),
          );
        }
        rows.add(_ContentsTile(entry: entry, depth: depth));
        addEntries(entry.children, depth + 1);
      }
    }

    addEntries(entries, 0);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [_Panel(children: rows)],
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
    return ListTile(
      dense: true,
      selected: entry.selected,
      contentPadding: EdgeInsetsDirectional.only(
        start: 14.0 + depth * 20,
        end: 14,
      ),
      title: Text(
        entry.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyMedium?.copyWith(
          fontSize: 15,
          fontWeight: entry.selected ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
      trailing: entry.trailing == null
          ? null
          : Text(
              entry.trailing!,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
      onTap: entry.onTap == null
          ? null
          : () {
              Navigator.of(context).pop();
              entry.onTap!();
            },
    );
  }
}

class _NoteList extends StatelessWidget {
  const _NoteList({
    required this.notes,
    required this.icon,
    required this.emptyMessage,
    required this.onOpen,
  });

  final List<BookNote> notes;
  final IconData icon;
  final String emptyMessage;
  final void Function(BookNote note) onOpen;

  @override
  Widget build(BuildContext context) {
    if (notes.isEmpty) {
      return _EmptyState(icon: icon, message: emptyMessage);
    }
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      itemCount: notes.length,
      itemBuilder: (context, index) {
        final note = notes[index];
        final text = note.text?.trim() ?? '';
        final body = note.note.trim();
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _Panel(
            children: [
              ListTile(
                leading: Icon(icon, size: 20, color: scheme.onSurfaceVariant),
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
                    ? Icon(
                        AppIcons.chevronRight,
                        size: 18,
                        color: scheme.outline,
                      )
                    : Text(
                        AppStrings.pageNumberLabel(note.page!),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                onTap: () {
                  Navigator.of(context).pop();
                  onOpen(note);
                },
              ),
            ],
          ),
        );
      },
    );
  }
}
