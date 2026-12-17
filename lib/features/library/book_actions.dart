import 'package:material_ui/material_ui.dart';

import '../../l10n/strings.dart';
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
              Text(
                book.title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              const Text(AppStrings.deleteBody),
              const SizedBox(height: 8),
              CheckboxListTile(
                value: deleteFile,
                onChanged: (value) =>
                    setDialogState(() => deleteFile = value ?? false),
                title: const Text(AppStrings.deleteFileOption),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
              ),
              CheckboxListTile(
                value: discardStats,
                onChanged: (value) =>
                    setDialogState(() => discardStats = value ?? false),
                title: const Text(AppStrings.discardStatsOption),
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
