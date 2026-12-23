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
class ReaderNavigationScreen extends StatefulWidget {
  const ReaderNavigationScreen({
    super.key,
    required this.title,
    required this.contents,
    required this.notes,
    required this.emptyContentsMessage,
    required this.onOpenNote,
    this.onUpdateNote,
    this.onDeleteNote,
    this.currentTitle,
    this.currentPageLabel,
    this.progress,
  });

  final String title;
  final List<ContentsEntry> contents;
  final List<BookNote> notes;
  final String emptyContentsMessage;
  final void Function(BookNote note) onOpenNote;

  /// Called when a bookmark is renamed; the updated note is saved by owner.
  final ValueChanged<BookNote>? onUpdateNote;

  /// Called when a bookmark is deleted; the tombstone note is saved by owner.
  final ValueChanged<BookNote>? onDeleteNote;

  /// Name of the chapter or section the reader is on, for the summary card.
  final String? currentTitle;

  /// Page position label, for example "Page 12 of 320".
  final String? currentPageLabel;

  /// Reading progress from 0 to 1, for the summary card bar.
  final double? progress;

  @override
  State<ReaderNavigationScreen> createState() => _ReaderNavigationScreenState();
}

class _ReaderNavigationScreenState extends State<ReaderNavigationScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  late List<BookNote> _notes;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this)..addListener(_onTabChanged);
    _notes = List.of(widget.notes);
  }

  void _onTabChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _tabs
      ..removeListener(_onTabChanged)
      ..dispose();
    super.dispose();
  }

  String _titleForTab(int index) =>
      index == 0 ? widget.title : _tabLabels[index];

  static const _tabLabels = [
    AppStrings.readerTabContents,
    AppStrings.readerTabNotes,
    AppStrings.readerTabHighlights,
    AppStrings.readerTabBookmarks,
  ];

  Future<void> _renameBookmark(BookNote note) async {
    final label = await showDialog<String>(
      context: context,
      builder: (_) => _RenameBookmarkDialog(initialValue: note.note),
    );
    if (label == null || !mounted) return;
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final updated = note.copyWith(note: label, updatedAt: now);
    setState(() {
      _notes = [
        for (final item in _notes) item.id == updated.id ? updated : item,
      ];
    });
    widget.onUpdateNote?.call(updated);
  }

  Future<void> _deleteBookmark(BookNote note) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(AppStrings.deleteBookmarkTitle),
        content: const Text(AppStrings.deleteBookmarkBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(AppStrings.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(AppStrings.delete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final deleted = note.copyWith(updatedAt: now, deletedAt: now);
    setState(() {
      _notes = [
        for (final item in _notes)
          if (item.id != deleted.id) item,
      ];
    });
    widget.onDeleteNote?.call(deleted);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bookmarks = _notes.where((note) => note.isBookmark).toList();
    final highlights = _notes.where((note) => note.isHighlight).toList();
    final generalNotes = _notes.where((note) {
      if (note.isBookmark) return false;
      if (note.note.trim().isNotEmpty) return true;
      return const {
        BookNoteType.notebook,
        BookNoteType.excerpt,
        BookNoteType.ink,
      }.contains(note.noteType);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        leading: Center(
          child: _TonalIconButton(
            tooltip: AppStrings.back,
            icon: AppIcons.back,
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ),
        title: Text(_titleForTab(_tabs.index)),
        actions: [
          _TonalIconButton(
            tooltip: AppStrings.close,
            icon: AppIcons.close,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          labelPadding: const EdgeInsets.symmetric(horizontal: 12),
          dividerColor: Colors.transparent,
          indicatorSize: TabBarIndicatorSize.label,
          labelStyle: theme.textTheme.titleSmall?.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
          unselectedLabelStyle: theme.textTheme.titleSmall?.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w400,
          ),
          tabs: const [
            Tab(text: AppStrings.readerTabContents),
            Tab(text: AppStrings.readerTabNotes),
            Tab(text: AppStrings.readerTabHighlights),
            Tab(text: AppStrings.readerTabBookmarks),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _ContentsList(
            entries: widget.contents,
            emptyMessage: widget.emptyContentsMessage,
            currentTitle: widget.currentTitle,
            currentPageLabel: widget.currentPageLabel,
            progress: widget.progress,
          ),
          _NoteList(
            notes: generalNotes,
            icon: AppIcons.note,
            emptyMessage: AppStrings.readerNotesEmpty,
            preferNoteBody: true,
            onOpen: widget.onOpenNote,
          ),
          _NoteList(
            notes: highlights,
            icon: AppIcons.highlight,
            emptyMessage: AppStrings.readerHighlightsEmpty,
            onOpen: widget.onOpenNote,
          ),
          _NoteList(
            notes: bookmarks,
            icon: AppIcons.bookmark,
            emptyMessage: AppStrings.readerBookmarksEmpty,
            onOpen: widget.onOpenNote,
            onRename: widget.onUpdateNote == null ? null : _renameBookmark,
            onDelete: widget.onDeleteNote == null ? null : _deleteBookmark,
          ),
        ],
      ),
    );
  }
}

/// 36px circular tonal app bar action.
class _TonalIconButton extends StatelessWidget {
  const _TonalIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 36, height: 36),
      style: IconButton.styleFrom(
        shape: const CircleBorder(),
        backgroundColor: scheme.surfaceContainerHighest,
        foregroundColor: scheme.onSurface,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      icon: Icon(icon, size: 20, color: scheme.onSurface),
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
      color: scheme.surfaceContainerHigh,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: scheme.outlineVariant, width: 0.6),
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
            Icon(icon, size: 36, color: muted.withValues(alpha: 0.7)),
            const SizedBox(height: 12),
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
  const _ContentsList({
    required this.entries,
    required this.emptyMessage,
    this.currentTitle,
    this.currentPageLabel,
    this.progress,
  });

  final List<ContentsEntry> entries;
  final String emptyMessage;
  final String? currentTitle;
  final String? currentPageLabel;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final hasSummary =
        currentTitle != null || currentPageLabel != null || progress != null;
    if (entries.isEmpty && !hasSummary) {
      return _EmptyState(icon: AppIcons.contents, message: emptyMessage);
    }
    final scheme = Theme.of(context).colorScheme;
    final rows = <({ContentsEntry entry, int depth})>[];
    void addEntries(List<ContentsEntry> list, int depth) {
      for (final entry in list) {
        rows.add((entry: entry, depth: depth));
        addEntries(entry.children, depth + 1);
      }
    }

    addEntries(entries, 0);
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          sliver: SliverMainAxisGroup(
            slivers: [
              if (hasSummary)
                SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _CurrentLocationCard(
                        title: currentTitle,
                        pageLabel: currentPageLabel,
                        progress: progress,
                      ),
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
              if (rows.isEmpty)
                SliverToBoxAdapter(
                  child: _EmptyState(
                    icon: AppIcons.contents,
                    message: emptyMessage,
                  ),
                )
              else
                SliverClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  sliver: DecoratedSliver(
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: scheme.outlineVariant,
                        width: 0.6,
                      ),
                    ),
                    sliver: SliverList.builder(
                      itemCount: rows.length,
                      itemBuilder: (context, index) {
                        final row = rows[index];
                        return Material(
                          type: MaterialType.transparency,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (index > 0)
                                Divider(
                                  height: 0.6,
                                  thickness: 0.6,
                                  indent: 14 + row.depth * 20,
                                  color: scheme.outlineVariant,
                                ),
                              _ContentsTile(entry: row.entry, depth: row.depth),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Card at the top of Contents that shows where the user is reading now.
class _CurrentLocationCard extends StatelessWidget {
  const _CurrentLocationCard({
    required this.title,
    required this.pageLabel,
    required this.progress,
  });

  final String? title;
  final String? pageLabel;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final value = progress?.clamp(0.0, 1.0);
    return _Panel(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(AppIcons.book, size: 16, color: scheme.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      AppStrings.currentlyReadingLabel,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (value != null)
                    Text(
                      '${(value * 100).round()}%',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
              if (title != null) ...[
                const SizedBox(height: 8),
                Text(
                  title!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              if (pageLabel != null) ...[
                const SizedBox(height: 3),
                Text(
                  pageLabel!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (value != null) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: value,
                    minHeight: 4,
                    backgroundColor: scheme.surfaceContainerHighest,
                    color: scheme.primary,
                  ),
                ),
              ],
            ],
          ),
        ),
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
    final scheme = theme.colorScheme;
    return ListTile(
      selected: entry.selected,
      minTileHeight: 48,
      tileColor: Colors.transparent,
      selectedTileColor: scheme.primary.withValues(alpha: 0.15),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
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
      trailing: entry.selected || entry.trailing != null
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (entry.selected)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: ShapeDecoration(
                      color: theme.colorScheme.primaryContainer,
                      shape: const StadiumBorder(),
                    ),
                    child: Text(
                      AppStrings.currentBadge,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onPrimaryContainer,
                        fontWeight: FontWeight.w600,
                        fontSize: 11,
                      ),
                    ),
                  ),
                if (entry.selected && entry.trailing != null)
                  const SizedBox(width: 8),
                if (entry.trailing != null)
                  Text(
                    entry.trailing!,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            )
          : null,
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
    this.preferNoteBody = false,
    this.onRename,
    this.onDelete,
  });

  final List<BookNote> notes;
  final IconData icon;
  final String emptyMessage;
  final void Function(BookNote note) onOpen;
  final bool preferNoteBody;
  final ValueChanged<BookNote>? onRename;
  final ValueChanged<BookNote>? onDelete;

  String _titleFor(BookNote note) {
    final text = note.text?.trim() ?? '';
    final body = note.note.trim();
    if (preferNoteBody) {
      if (body.isNotEmpty) return body;
      if (text.isNotEmpty) return text;
    } else {
      if (text.isNotEmpty) return text;
      if (body.isNotEmpty) return body;
    }
    return note.isBookmark
        ? AppStrings.readerBookmarkUntitled
        : AppStrings.readerNoteUntitled;
  }

  String? _subtitleFor(BookNote note) {
    final text = note.text?.trim() ?? '';
    final body = note.note.trim();
    if (text.isEmpty || body.isEmpty || text == body) return null;
    return preferNoteBody ? text : body;
  }

  @override
  Widget build(BuildContext context) {
    if (notes.isEmpty) {
      return _EmptyState(icon: icon, message: emptyMessage);
    }
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasMenu = onRename != null || onDelete != null;
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      itemCount: notes.length,
      itemBuilder: (context, index) {
        final note = notes[index];
        final subtitle = _subtitleFor(note);
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _Panel(
            children: [
              ListTile(
                minTileHeight: 48,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                leading: Icon(icon, size: 20, color: scheme.onSurfaceVariant),
                title: Text(
                  _titleFor(note),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: subtitle == null
                    ? null
                    : Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (note.page == null)
                      Icon(
                        AppIcons.chevronRight,
                        size: 18,
                        color: scheme.outline,
                      )
                    else
                      Text(
                        AppStrings.pageNumberLabel(note.page!),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    if (hasMenu)
                      PopupMenuButton<_NoteMenuAction>(
                        tooltip: AppStrings.moreOptions,
                        icon: Icon(
                          AppIcons.more,
                          size: 18,
                          color: scheme.onSurfaceVariant,
                        ),
                        onSelected: (action) {
                          switch (action) {
                            case _NoteMenuAction.rename:
                              onRename?.call(note);
                            case _NoteMenuAction.delete:
                              onDelete?.call(note);
                          }
                        },
                        itemBuilder: (context) => [
                          if (onRename != null)
                            const PopupMenuItem(
                              value: _NoteMenuAction.rename,
                              child: ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(AppIcons.edit, size: 18),
                                title: Text(AppStrings.rename),
                              ),
                            ),
                          if (onDelete != null)
                            const PopupMenuItem(
                              value: _NoteMenuAction.delete,
                              child: ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(AppIcons.delete, size: 18),
                                title: Text(AppStrings.delete),
                              ),
                            ),
                        ],
                      ),
                  ],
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

enum _NoteMenuAction { rename, delete }

class _RenameBookmarkDialog extends StatefulWidget {
  const _RenameBookmarkDialog({required this.initialValue});

  final String initialValue;

  @override
  State<_RenameBookmarkDialog> createState() => _RenameBookmarkDialogState();
}

class _RenameBookmarkDialogState extends State<_RenameBookmarkDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(AppStrings.renameBookmarkTitle),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: const InputDecoration(
          hintText: AppStrings.readerBookmarkUntitled,
        ),
        onSubmitted: (value) => Navigator.of(context).pop(value.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(AppStrings.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text(AppStrings.save),
        ),
      ],
    );
  }
}
