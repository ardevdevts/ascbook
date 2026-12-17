import 'package:material_ui/material_ui.dart';

import '../../l10n/strings.dart';

/// One row of the book contents: a chapter, a section, or a PDF bookmark.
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

  /// Displayed label.
  final String title;

  /// Nested entries, shown indented below this one.
  final List<ContentsEntry> children;

  /// Optional trailing label, such as a page number.
  final String? trailing;

  /// Whether this entry is the current reading position.
  final bool selected;

  /// Jumps to the entry, closing the sheet first.
  final VoidCallback? onTap;
}

/// Shows the book contents (table of contents, chapters, or PDF outline) in a
/// bottom sheet.
///
/// Tapping an entry closes the sheet and calls its [ContentsEntry.onTap].
Future<void> showReaderContentsDrawer(
  BuildContext context, {
  required String title,
  required List<ContentsEntry> entries,
  required String emptyMessage,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) {
      final theme = Theme.of(sheetContext);
      final maxHeight = MediaQuery.of(sheetContext).size.height * 0.75;
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(title, style: theme.textTheme.titleMedium),
                    ),
                    IconButton(
                      tooltip: AppStrings.close,
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              if (entries.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      emptyMessage,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                )
              else
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                    children: [
                      for (final entry in entries)
                        _ContentsTile(entry: entry, depth: 0),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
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
                  final onTap = entry.onTap!;
                  Navigator.of(context).pop();
                  onTap();
                },
        ),
        for (final child in entry.children)
          _ContentsTile(entry: child, depth: depth + 1),
      ],
    );
  }
}
