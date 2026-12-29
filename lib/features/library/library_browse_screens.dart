import 'dart:io';

import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import '../../core/app_icons.dart';
import '../../l10n/strings.dart';
import '../settings/app_settings.dart';
import '../sync/drive_sync_controller.dart';
import 'book_record.dart';
import 'library_store.dart';
import 'library_layout.dart';
import 'library_screen.dart' show BookGrid;

/// A library entry page shown inside its tab: the books of one tag,
/// collection, series, or author, with a back button to the entry list.
///
/// Reuses the library's own [BookGrid], so every book renders through the
/// same cover widget as the books tab.
class _BrowseDetail extends StatelessWidget {
  const _BrowseDetail({
    required this.title,
    required this.books,
    required this.rootDirectory,
    required this.prefs,
    required this.bookSyncStatus,
    required this.onOpen,
    required this.onMenu,
    required this.onBack,
  });

  final String title;
  final List<BookRecord> books;
  final Directory rootDirectory;
  final LibraryPrefs prefs;
  final BookSyncStatus Function(BookRecord) bookSyncStatus;
  final ValueChanged<BookRecord> onOpen;
  final Future<void> Function(BuildContext, BookRecord) onMenu;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 16, 8),
            child: Row(
              children: [
                M3EIconButton(
                  tooltip: AppStrings.back,
                  icon: const Icon(AppIcons.back, size: 20),
                  variant: M3EIconButtonVariant.tonal,
                  size: M3EIconButtonSize.sm,
                  onPressed: onBack,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  AppStrings.bookCount(books.length),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (books.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Text(
                AppStrings.bookCount(0),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          )
        else
          BookGrid(
            books: books,
            rootDirectory: rootDirectory,
            columns: prefs.gridColumns,
            coverOnly: prefs.gridCoverOnly,
            onOpen: onOpen,
            onMenu: onMenu,
            bookSyncStatus: bookSyncStatus,
          ),
      ],
    );
  }
}

/// Standalone screens for the library tabs: tags, collections, series, and
/// authors. Each loads its own data from the library store and lists its
/// entries as cards with book counts; tapping an entry shows the entry's
/// books inside the same tab with a back button to the list. They do not
/// filter the books list.
class TagsBrowseScreen extends StatefulWidget {
  const TagsBrowseScreen({
    super.key,
    required this.store,
    required this.prefs,
    required this.bookSyncStatus,
    required this.onOpen,
    required this.onMenu,
  });

  final LibraryStore store;
  final LibraryPrefs prefs;
  final BookSyncStatus Function(BookRecord) bookSyncStatus;
  final ValueChanged<BookRecord> onOpen;
  final Future<void> Function(BuildContext, BookRecord) onMenu;

  @override
  State<TagsBrowseScreen> createState() => _TagsBrowseScreenState();
}

class _TagsBrowseScreenState extends State<TagsBrowseScreen> {
  List<({String id, String name, int count})>? _tags;
  String? _selectedTag;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void didUpdateWidget(covariant TagsBrowseScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.store.books, widget.store.books) ||
        oldWidget.store != widget.store) {
      _reload();
    }
  }

  void _reload() {
    final repository = widget.store.repository;
    setState(() => _tags = repository?.listTags());
  }

  @override
  Widget build(BuildContext context) {
    final tags = _tags;
    if (tags == null) {
      return const _BrowseLoading();
    }
    final selected = _selectedTag;
    if (selected != null) {
      return _BrowseDetail(
        title: selected,
        books: widget.store.books
            .where((book) => book.tags.contains(selected))
            .toList(),
        rootDirectory: widget.store.rootDirectory,
        prefs: widget.prefs,
        bookSyncStatus: widget.bookSyncStatus,
        onOpen: widget.onOpen,
        onMenu: widget.onMenu,
        onBack: () => setState(() => _selectedTag = null),
      );
    }
    if (tags.isEmpty) {
      return const _BrowseEmpty(AppStrings.noTags);
    }
    return _BrowseList(
      itemCount: tags.length,
      itemBuilder: (context, index) => _entryCard(
        context,
        icon: AppIcons.tags,
        label: tags[index].name,
        count: tags[index].count,
        onTap: () => setState(() => _selectedTag = tags[index].name),
      ),
    );
  }
}

/// Standalone screen listing collections with the books they hold.
class CollectionsBrowseScreen extends StatefulWidget {
  const CollectionsBrowseScreen({
    super.key,
    required this.store,
    required this.prefs,
    required this.bookSyncStatus,
    required this.onOpen,
    required this.onMenu,
  });

  final LibraryStore store;
  final LibraryPrefs prefs;
  final BookSyncStatus Function(BookRecord) bookSyncStatus;
  final ValueChanged<BookRecord> onOpen;
  final Future<void> Function(BuildContext, BookRecord) onMenu;

  @override
  State<CollectionsBrowseScreen> createState() =>
      _CollectionsBrowseScreenState();
}

class _CollectionsBrowseScreenState extends State<CollectionsBrowseScreen> {
  List<({String id, String name, int position})>? _collections;
  ({String id, String name})? _selectedCollection;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void didUpdateWidget(covariant CollectionsBrowseScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.store.books, widget.store.books) ||
        oldWidget.store != widget.store) {
      _reload();
    }
  }

  void _reload() {
    final repository = widget.store.repository;
    setState(() => _collections = repository?.listCollections());
  }

  @override
  Widget build(BuildContext context) {
    final collections = _collections;
    if (collections == null) {
      return const _BrowseLoading();
    }
    final selected = _selectedCollection;
    if (selected != null) {
      return _BrowseDetail(
        title: selected.name,
        books: widget.store.books
            .where((book) => book.collectionIds.contains(selected.id))
            .toList(),
        rootDirectory: widget.store.rootDirectory,
        prefs: widget.prefs,
        bookSyncStatus: widget.bookSyncStatus,
        onOpen: widget.onOpen,
        onMenu: widget.onMenu,
        onBack: () => setState(() => _selectedCollection = null),
      );
    }
    if (collections.isEmpty) {
      return const _BrowseEmpty(AppStrings.noCollections);
    }
    return _BrowseList(
      itemCount: collections.length,
      itemBuilder: (context, index) => _entryCard(
        context,
        icon: AppIcons.collections,
        label: collections[index].name,
        count: widget.store.books
            .where((book) => book.collectionIds.contains(collections[index].id))
            .length,
        onTap: () => setState(
          () => _selectedCollection = (
            id: collections[index].id,
            name: collections[index].name,
          ),
        ),
      ),
    );
  }
}

/// Standalone screen grouping books by series name.
class SeriesBrowseScreen extends StatefulWidget {
  const SeriesBrowseScreen({
    super.key,
    required this.store,
    required this.prefs,
    required this.bookSyncStatus,
    required this.onOpen,
    required this.onMenu,
  });

  final LibraryStore store;
  final LibraryPrefs prefs;
  final BookSyncStatus Function(BookRecord) bookSyncStatus;
  final ValueChanged<BookRecord> onOpen;
  final Future<void> Function(BuildContext, BookRecord) onMenu;

  @override
  State<SeriesBrowseScreen> createState() => _SeriesBrowseScreenState();
}

class _SeriesBrowseScreenState extends State<SeriesBrowseScreen> {
  String? _selectedSeries;

  @override
  Widget build(BuildContext context) {
    final selected = _selectedSeries;
    if (selected != null) {
      return _BrowseDetail(
        title: selected,
        books: widget.store.books
            .where((book) => book.seriesName?.trim() == selected)
            .toList(),
        rootDirectory: widget.store.rootDirectory,
        prefs: widget.prefs,
        bookSyncStatus: widget.bookSyncStatus,
        onOpen: widget.onOpen,
        onMenu: widget.onMenu,
        onBack: () => setState(() => _selectedSeries = null),
      );
    }
    final counts = <String, int>{};
    for (final book in widget.store.books) {
      final series = book.seriesName?.trim();
      if (series == null || series.isEmpty) continue;
      counts.update(series, (count) => count + 1, ifAbsent: () => 1);
    }
    final series = counts.entries.toList()
      ..sort((a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase()));
    if (series.isEmpty) {
      return const _BrowseEmpty(AppStrings.noSeries);
    }
    return _BrowseList(
      itemCount: series.length,
      itemBuilder: (context, index) => _entryCard(
        context,
        icon: AppIcons.series,
        label: series[index].key,
        count: series[index].value,
        onTap: () => setState(() => _selectedSeries = series[index].key),
      ),
    );
  }
}

/// Standalone screen listing authors with their book counts.
class AuthorsBrowseScreen extends StatefulWidget {
  const AuthorsBrowseScreen({
    super.key,
    required this.store,
    required this.prefs,
    required this.bookSyncStatus,
    required this.onOpen,
    required this.onMenu,
  });

  final LibraryStore store;
  final LibraryPrefs prefs;
  final BookSyncStatus Function(BookRecord) bookSyncStatus;
  final ValueChanged<BookRecord> onOpen;
  final Future<void> Function(BuildContext, BookRecord) onMenu;

  @override
  State<AuthorsBrowseScreen> createState() => _AuthorsBrowseScreenState();
}

class _AuthorsBrowseScreenState extends State<AuthorsBrowseScreen> {
  List<({String id, String name, String sortName, int count})>? _authors;
  String? _selectedAuthor;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void didUpdateWidget(covariant AuthorsBrowseScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.store.books, widget.store.books) ||
        oldWidget.store != widget.store) {
      _reload();
    }
  }

  void _reload() {
    final repository = widget.store.repository;
    setState(() => _authors = repository?.listAuthors());
  }

  @override
  Widget build(BuildContext context) {
    final authors = _authors;
    if (authors == null) {
      return const _BrowseLoading();
    }
    final selected = _selectedAuthor;
    if (selected != null) {
      return _BrowseDetail(
        title: selected,
        books: widget.store.books
            .where((book) => book.authors.contains(selected))
            .toList(),
        rootDirectory: widget.store.rootDirectory,
        prefs: widget.prefs,
        bookSyncStatus: widget.bookSyncStatus,
        onOpen: widget.onOpen,
        onMenu: widget.onMenu,
        onBack: () => setState(() => _selectedAuthor = null),
      );
    }
    if (authors.isEmpty) {
      return const _BrowseEmpty(AppStrings.noAuthors);
    }
    return _BrowseList(
      itemCount: authors.length,
      itemBuilder: (context, index) => _entryCard(
        context,
        icon: AppIcons.authors,
        label: authors[index].name,
        count: authors[index].count,
        onTap: () => setState(() => _selectedAuthor = authors[index].name),
      ),
    );
  }
}

/// Scrollable card list shared by the browse screens.
class _BrowseList extends StatelessWidget {
  const _BrowseList({required this.itemCount, required this.itemBuilder});

  final int itemCount;
  final Widget Function(BuildContext, int) itemBuilder;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        libraryTabBottomPadding(context, 24),
      ),
      itemCount: itemCount,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: itemBuilder,
    );
  }
}

class _BrowseLoading extends StatelessWidget {
  const _BrowseLoading();

  @override
  Widget build(BuildContext context) {
    return const Center(child: M3EProgressIndicator.circular());
  }
}

class _BrowseEmpty extends StatelessWidget {
  const _BrowseEmpty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: scheme.onSurfaceVariant),
      ),
    );
  }
}

Widget _entryCard(
  BuildContext context, {
  required IconData icon,
  required String label,
  required int count,
  required VoidCallback onTap,
}) {
  final theme = Theme.of(context);
  final scheme = theme.colorScheme;
  return M3ECard(
    variant: M3ECardVariant.filled,
    color: scheme.surfaceContainerHigh,
    borderRadius: const BorderRadius.all(Radius.circular(16)),
    padding: EdgeInsets.zero,
    onPressed: onTap,
    child: SizedBox(
      height: 56,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 18, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$count',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              AppIcons.chevronRight,
              size: 18,
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    ),
  );
}
