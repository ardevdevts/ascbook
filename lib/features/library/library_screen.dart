import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../l10n/strings.dart';
import '../reader/epub_reader_screen.dart';
import '../reader/pdf_reader_screen.dart';
import '../settings/app_settings.dart';
import '../settings/settings_screen.dart';
import 'book_actions.dart';
import 'book_detail_screen.dart';
import 'book_importer.dart';
import 'book_record.dart';
import 'library_store.dart';
import 'management_dialogs.dart';
import 'metadata_editor_screen.dart';

/// The home screen: the local library with import and open actions.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, required this.settings});

  final AppSettingsController settings;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  LibraryStore? _store;
  bool _loading = true;
  bool _importing = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final documents = await getApplicationDocumentsDirectory();
      final store = LibraryStore(documents);
      await store.load();
      await widget.settings.load(store.repository!);
      if (!mounted) return;
      setState(() {
        _store = store;
        _loading = false;
      });
    } on Object {
      // No documents directory (e.g. in a widget test): show an empty library.
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _addBooks() async {
    final store = _store;
    if (store == null || _importing) return;
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['epub', 'pdf'],
    );
    if (files.isEmpty || !mounted) return;

    setState(() => _importing = true);
    final importer = BookImporter(store);
    final messages = <String>[];
    var added = 0;
    for (final file in files) {
      final path = file.path;
      if (path == null) continue;
      final outcome = await importer.importFile(path);
      final book = outcome.book;
      if (book != null) {
        store.add(book, probed: outcome.probed);
        added++;
        if (mounted) setState(() {});
      } else if (outcome.isDuplicate) {
        messages.add(AppStrings.duplicateBook);
      } else if (outcome.errorMessage != null) {
        messages.add(outcome.errorMessage!);
      }
    }
    await store.save();
    if (!mounted) return;
    setState(() => _importing = false);
    if (messages.isNotEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(messages.join('\n'))));
    } else if (added > 0) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(AppStrings.booksAdded(added))));
    }
  }

  Future<void> _removeBook(BookRecord book) async {
    final store = _store;
    if (store == null) return;
    await deleteBookWithFeedback(
      context,
      store,
      book,
      onChanged: () {
        if (mounted) setState(() {});
      },
    );
  }

  void _openDetails(BookRecord book) {
    final store = _store;
    if (store == null) return;
    unawaited(
      Navigator.of(context)
          .push(
            MaterialPageRoute<void>(
              builder: (_) => BookDetailScreen(
                store: store,
                bookId: book.id,
                onOpen: _openBook,
                onChanged: () {
                  if (mounted) setState(() {});
                },
              ),
            ),
          )
          .then((_) {
            if (mounted) setState(() {});
          }),
    );
  }

  Future<void> _editMetadata(BookRecord book) async {
    final store = _store;
    if (store == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MetadataEditorScreen(store: store, bookId: book.id),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(settings: widget.settings),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _manageAuthors() async {
    final store = _store;
    if (store == null) return;
    await showDialog<void>(
      context: context,
      builder: (_) => AuthorsDialog(store: store),
    );
    if (mounted) setState(() {});
  }

  Future<void> _manageTags() async {
    final store = _store;
    if (store == null) return;
    await showDialog<void>(
      context: context,
      builder: (_) => TagsDialog(store: store),
    );
    if (mounted) setState(() {});
  }

  void _openBook(BookRecord book) {
    final store = _store;
    if (store == null) return;
    final page = switch (book.format) {
      BookFormat.epub => EpubReaderScreen(
        book: book,
        rootDirectory: store.rootDirectory,
        settings: widget.settings,
        onPosition: (positionJson, progress) =>
            _saveProgress(book, positionJson, progress),
      ),
      BookFormat.pdf => PdfReaderScreen(
        book: book,
        rootDirectory: store.rootDirectory,
        settings: widget.settings,
        onPosition: (positionJson, progress) =>
            _saveProgress(book, positionJson, progress),
      ),
    };
    unawaited(
      Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => page)).then((_) {
        if (mounted) setState(() {});
      }),
    );
  }

  void _saveProgress(
    BookRecord book,
    Map<String, Object?> positionJson,
    double progress,
  ) {
    final store = _store;
    if (store == null) return;
    final updated = book.copyWith(
      lastOpenedAt: DateTime.now(),
      progress: progress.clamp(0, 1).toDouble(),
      positionJson: positionJson,
    );
    store.replace(updated);
    unawaited(store.save());
  }

  @override
  Widget build(BuildContext context) {
    final store = _store;
    final books = store?.books ?? const <BookRecord>[];
    final canImport = store != null && !_importing;

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.libraryTitle),
        actions: [
          if (_importing)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: TextButton.icon(
              onPressed: canImport ? _addBooks : null,
              icon: const Icon(Icons.add),
              label: const Text(AppStrings.addBooks),
            ),
          ),
          IconButton(
            tooltip: AppStrings.settings,
            onPressed: _openSettings,
            icon: const Icon(Icons.settings_outlined),
          ),
          if (store != null)
            PopupMenuButton<String>(
              tooltip: AppStrings.bookMenuTooltip,
              onSelected: (value) {
                if (value == 'authors') _manageAuthors();
                if (value == 'tags') _manageTags();
              },
              itemBuilder: (context) => const [
                PopupMenuItem(
                  value: 'authors',
                  child: Text(AppStrings.manageAuthors),
                ),
                PopupMenuItem(
                  value: 'tags',
                  child: Text(AppStrings.manageTags),
                ),
              ],
            ),
        ],
      ),
      body: Column(
        children: [
          if (_importing) const LinearProgressIndicator(),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : books.isEmpty
                ? _EmptyLibrary(
                    onAdd: canImport ? _addBooks : null,
                    importing: _importing,
                  )
                : _BookGrid(
                    books: books,
                    rootDirectory: store!.rootDirectory,
                    onOpen: _openBook,
                    onDetails: _openDetails,
                    onEdit: _editMetadata,
                    onRemove: _removeBook,
                  ),
          ),
        ],
      ),
      floatingActionButton: books.isEmpty || !canImport
          ? null
          : FloatingActionButton.extended(
              onPressed: _addBooks,
              icon: const Icon(Icons.add),
              label: const Text(AppStrings.addBooks),
            ),
    );
  }
}

class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary({required this.onAdd, required this.importing});

  final VoidCallback? onAdd;
  final bool importing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.menu_book_outlined,
              size: 64,
              color: theme.colorScheme.outline,
            ),
            const SizedBox(height: 16),
            Text(
              AppStrings.emptyLibraryTitle,
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Text(
                AppStrings.emptyLibraryBody,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: onAdd,
              icon: importing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.library_add_outlined),
              label: const Text(AppStrings.addBooks),
            ),
          ],
        ),
      ),
    );
  }
}

class _BookGrid extends StatelessWidget {
  const _BookGrid({
    required this.books,
    required this.rootDirectory,
    required this.onOpen,
    required this.onDetails,
    required this.onEdit,
    required this.onRemove,
  });

  final List<BookRecord> books;
  final Directory rootDirectory;
  final ValueChanged<BookRecord> onOpen;
  final ValueChanged<BookRecord> onDetails;
  final ValueChanged<BookRecord> onEdit;
  final ValueChanged<BookRecord> onRemove;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = (width / 190).floor().clamp(1, 8);
        final tileWidth = (width - 32 - (columns - 1) * 16) / columns;
        final coverHeight = tileWidth * 1.45;
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 16,
            mainAxisSpacing: 20,
            mainAxisExtent: coverHeight + 96,
          ),
          itemCount: books.length,
          itemBuilder: (context, index) {
            final book = books[index];
            return _BookCard(
              book: book,
              rootDirectory: rootDirectory,
              onTap: () => onOpen(book),
              onDetails: () => onDetails(book),
              onEdit: () => onEdit(book),
              onRemove: () => onRemove(book),
            );
          },
        );
      },
    );
  }
}

class _BookCard extends StatelessWidget {
  const _BookCard({
    required this.book,
    required this.rootDirectory,
    required this.onTap,
    required this.onDetails,
    required this.onEdit,
    required this.onRemove,
  });

  final BookRecord book;
  final Directory rootDirectory;
  final VoidCallback onTap;
  final VoidCallback onDetails;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final coverPath = book.coverRelativePath == null
        ? null
        : p.join(rootDirectory.path, book.coverRelativePath!);
    final author = book.authors.isEmpty
        ? AppStrings.unknownAuthor
        : book.displayAuthor;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              Material(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
                clipBehavior: Clip.antiAlias,
                elevation: 1,
                child: InkWell(
                  onTap: onTap,
                  child: coverPath != null && File(coverPath).existsSync()
                      ? Image.file(
                          File(coverPath),
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const _CoverPlaceholder(),
                        )
                      : const _CoverPlaceholder(),
                ),
              ),
              Positioned(
                top: 4,
                right: 4,
                child: Material(
                  color: theme.colorScheme.surface.withValues(alpha: 0.85),
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: PopupMenuButton<String>(
                    tooltip: AppStrings.bookMenuTooltip,
                    icon: const Icon(Icons.more_vert, size: 20),
                    padding: EdgeInsets.zero,
                    onSelected: (value) {
                      if (value == 'details') onDetails();
                      if (value == 'edit') onEdit();
                      if (value == 'remove') onRemove();
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: 'details',
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.info_outline),
                          title: const Text(AppStrings.details),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'edit',
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.edit_outlined),
                          title: const Text(AppStrings.editMetadata),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'remove',
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.delete_outline),
                          title: const Text(AppStrings.removeBook),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: 8,
                left: 8,
                child: _FormatBadge(label: book.format.label),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          book.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleSmall,
        ),
        const SizedBox(height: 2),
        Text(
          author,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 4,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: book.progress.clamp(0.0, 1.0),
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
            ),
          ),
        ),
      ],
    );
  }
}

class _FormatBadge extends StatelessWidget {
  const _FormatBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _CoverPlaceholder extends StatelessWidget {
  const _CoverPlaceholder();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            theme.colorScheme.surfaceContainerHighest,
            theme.colorScheme.surfaceContainer,
          ],
        ),
      ),
      child: Center(
        child: Icon(
          Icons.menu_book_outlined,
          size: 40,
          color: theme.colorScheme.outline,
        ),
      ),
    );
  }
}
