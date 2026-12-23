import 'package:material_ui/material_ui.dart';

import '../../core/app_icons.dart';
import '../../core/glass_surface.dart';
import '../../l10n/strings.dart';
import '../metadata/metadata_rules.dart';
import 'book_record.dart';
import 'library_store.dart';

/// The reader's choices in the delete dialog (FR-LIB-09).
class DeleteBookChoice {
  const DeleteBookChoice({required this.deleteFile, required this.keepStats});

  final bool deleteFile;
  final bool keepStats;
}

Future<DeleteBookChoice?> showDeleteBookDialog(
  BuildContext context,
  BookRecord book,
) {
  var deleteFile = true;
  var discardStats = false;
  return showDialog<DeleteBookChoice>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text(AppStrings.deleteTitle),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(book.title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              const Text(AppStrings.deleteBody),
              const SizedBox(height: 8),
              CheckboxListTile(
                value: deleteFile,
                onChanged: (value) =>
                    setDialogState(() => deleteFile = value ?? false),
                title: const Text(AppStrings.deleteFileOption),
                minTileHeight: 48,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
              ),
              CheckboxListTile(
                value: discardStats,
                onChanged: (value) =>
                    setDialogState(() => discardStats = value ?? false),
                title: const Text(AppStrings.discardStatsOption),
                minTileHeight: 48,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text(AppStrings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(
              DeleteBookChoice(
                deleteFile: deleteFile,
                keepStats: !discardStats,
              ),
            ),
            child: const Text(AppStrings.delete),
          ),
        ],
      ),
    ),
  );
}

/// Deletes [book] with the reader's choices, then reports the result.
///
/// When the row and the file are both kept, the snack bar offers Undo.
Future<void> deleteBookWithFeedback(
  BuildContext context,
  LibraryStore store,
  BookRecord book, {
  required VoidCallback onChanged,
}) async {
  final choice = await showDeleteBookDialog(context, book);
  if (choice == null) return;
  await store.deleteBook(
    book.id,
    keepStats: choice.keepStats,
    deleteFile: choice.deleteFile,
  );
  onChanged();
  if (!context.mounted) return;
  final canUndo = choice.keepStats && !choice.deleteFile;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: const Text(AppStrings.deleted),
      action: canUndo
          ? SnackBarAction(
              label: AppStrings.undo,
              onPressed: () {
                if (store.restoreBook(book.id)) {
                  onChanged();
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text(AppStrings.restoreFailed)),
                  );
                }
              },
            )
          : null,
    ),
  );
}

/// Picks a reading status for [current]; pops with the new status or null.
Future<String?> showBookStatusDialog(BuildContext context, String current) {
  return showDialog<String>(
    context: context,
    builder: (dialogContext) {
      final theme = Theme.of(dialogContext);
      final options = const [
        ('unread', AppStrings.statusUnread, AppIcons.statusUnread),
        ('reading', AppStrings.statusReading, AppIcons.statusReading),
        ('finished', AppStrings.statusFinished, AppIcons.statusFinished),
        ('abandoned', AppStrings.statusAbandoned, AppIcons.statusAbandoned),
      ];
      return GlassDialog(
        padding: const EdgeInsets.all(20),
        child: SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                AppStrings.changeStatus,
                style:
                    theme.dialogTheme.titleTextStyle ??
                    theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              for (var i = 0; i < options.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                ListTile(
                  minTileHeight: 48,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  leading: Icon(options[i].$3, size: 20),
                  title: Text(options[i].$2),
                  trailing: current == options[i].$1
                      ? const Icon(AppIcons.check, size: 18)
                      : null,
                  selected: current == options[i].$1,
                  onTap: () => Navigator.of(dialogContext).pop(options[i].$1),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

/// Lets the reader tick collections for [bookId]. Returns true when saved.
Future<bool> showBookCollectionsDialog(
  BuildContext context,
  LibraryStore store,
  String bookId,
) async {
  final repository = store.repository;
  if (repository == null) return false;
  final collections = repository.listCollections();
  final selected = repository.collectionIdsForBook(bookId);
  final newName = TextEditingController();

  void createLocal(StateSetter setDialogState) {
    final name = cleanText(newName.text);
    if (name == null) return;
    final id = repository.createCollection(name);
    if (!collections.any((c) => c.id == id)) {
      collections.add((id: id, name: name, position: collections.length));
    }
    selected.add(id);
    newName.clear();
    setDialogState(() {});
  }

  final changed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text(AppStrings.addToCollection),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (collections.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text(AppStrings.noCollections),
                ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: collections.length,
                  itemBuilder: (context, index) {
                    final collection = collections[index];
                    return CheckboxListTile(
                      value: selected.contains(collection.id),
                      minTileHeight: 48,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(collection.name),
                      onChanged: (value) => setDialogState(() {
                        if (value == true) {
                          selected.add(collection.id);
                        } else {
                          selected.remove(collection.id);
                        }
                      }),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: newName,
                      decoration: const InputDecoration(
                        hintText: AppStrings.newCollection,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                      ),
                      onSubmitted: (_) => createLocal(setDialogState),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _TonalIconButton(
                    tooltip: AppStrings.create,
                    icon: AppIcons.add,
                    onPressed: () => createLocal(setDialogState),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(AppStrings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(AppStrings.save),
          ),
        ],
      ),
    ),
  );
  newName.dispose();
  if (changed != true) return false;
  for (final collection in collections) {
    if (selected.contains(collection.id)) {
      repository.addBookToCollection(collection.id, bookId);
    } else {
      repository.removeBookFromCollection(collection.id, bookId);
    }
  }
  return true;
}

/// Adds and removes tags for [book]. Returns true when saved.
Future<bool> showBookTagsDialog(
  BuildContext context,
  LibraryStore store,
  BookRecord book,
) async {
  final tags = [...book.tags];
  final input = TextEditingController();

  void addTag(StateSetter setDialogState) {
    final cleaned = cleanText(input.text);
    if (cleaned == null) return;
    if (!tags.any((t) => t.toLowerCase() == cleaned.toLowerCase())) {
      tags.add(cleaned);
    }
    input.clear();
    setDialogState(() {});
  }

  final saved = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text(AppStrings.addTagAction),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (tags.isNotEmpty) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final tag in tags)
                      InputChip(
                        label: Text(tag),
                        onDeleted: () => setDialogState(() {
                          tags.remove(tag);
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: input,
                      decoration: const InputDecoration(
                        hintText: AppStrings.tagHint,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                      ),
                      onSubmitted: (_) => addTag(setDialogState),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () => addTag(setDialogState),
                    child: const Text(AppStrings.addTag),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(AppStrings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(AppStrings.save),
          ),
        ],
      ),
    ),
  );
  input.dispose();
  if (saved != true) return false;
  store.repository?.setBookTags(book.id, tags);
  return true;
}

/// Assigns [book] to existing authors or removes them. New names are optional.
/// Returns true when saved.
Future<bool> showBookAuthorsDialog(
  BuildContext context,
  LibraryStore store,
  BookRecord book,
) async {
  final repository = store.repository;
  if (repository == null) return false;
  final original = [...book.authors];
  final known = <String>[];
  final knownKeys = <String>{};
  for (final author in repository.listAuthors()) {
    if (knownKeys.add(author.name.toLowerCase())) known.add(author.name);
  }
  for (final author in original) {
    if (knownKeys.add(author.toLowerCase())) known.add(author);
  }
  final selected = {for (final author in original) author.toLowerCase()};
  final input = TextEditingController();
  final filter = TextEditingController();

  void addNewAuthor(StateSetter setDialogState) {
    final cleaned = cleanText(input.text);
    if (cleaned == null) return;
    final key = cleaned.toLowerCase();
    if (knownKeys.add(key)) known.add(cleaned);
    selected.add(key);
    input.clear();
    setDialogState(() {});
  }

  final saved = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) {
        final query = filter.text.trim().toLowerCase();
        final visible = [
          for (final name in known)
            if (query.isEmpty || name.toLowerCase().contains(query)) name,
        ];
        return AlertDialog(
          title: const Text(AppStrings.authorsLabel),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (known.isNotEmpty) ...[
                  TextField(
                    controller: filter,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(AppIcons.search, size: 18),
                      prefixIconConstraints: BoxConstraints(
                        minWidth: 40,
                        minHeight: 40,
                      ),
                      hintText: AppStrings.searchAuthorsHint,
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                  const SizedBox(height: 8),
                ],
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: visible.isEmpty ? 1 : visible.length,
                    itemBuilder: (context, index) {
                      if (visible.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Text(AppStrings.noAuthors),
                        );
                      }
                      final name = visible[index];
                      return CheckboxListTile(
                        value: selected.contains(name.toLowerCase()),
                        minTileHeight: 48,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(name),
                        onChanged: (value) => setDialogState(() {
                          final key = name.toLowerCase();
                          if (value == true) {
                            selected.add(key);
                          } else {
                            selected.remove(key);
                          }
                        }),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: input,
                        decoration: const InputDecoration(
                          hintText: AppStrings.newAuthor,
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                        ),
                        onSubmitted: (_) => addNewAuthor(setDialogState),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _TonalIconButton(
                      tooltip: AppStrings.create,
                      icon: AppIcons.add,
                      onPressed: () => addNewAuthor(setDialogState),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text(AppStrings.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text(AppStrings.save),
            ),
          ],
        );
      },
    ),
  );
  input.dispose();
  filter.dispose();
  if (saved != true) return false;
  for (final author in original) {
    if (!selected.contains(author.toLowerCase())) {
      repository.removeAuthorFromBook(book.id, author);
    }
  }
  for (final name in known) {
    final key = name.toLowerCase();
    if (!selected.contains(key)) continue;
    if (original.any((a) => a.toLowerCase() == key)) continue;
    repository.addAuthorToBook(book.id, name);
  }
  return true;
}

class _TonalIconButton extends StatelessWidget {
  const _TonalIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: 20),
      style: IconButton.styleFrom(
        backgroundColor: scheme.surfaceContainerHighest,
        foregroundColor: scheme.onSurface,
        fixedSize: const Size(36, 36),
        minimumSize: const Size(36, 36),
        padding: EdgeInsets.zero,
        iconSize: 20,
      ),
    );
  }
}
