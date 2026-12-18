import 'package:material_ui/material_ui.dart';

import '../../l10n/strings.dart';
import 'library_store.dart';
import '../../core/app_icons.dart';

Future<String?> _promptName(
  BuildContext context,
  String title,
  String initial,
) {
  final controller = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 360,
        child: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: AppStrings.nameLabel),
          onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text(AppStrings.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(controller.text),
          child: const Text(AppStrings.save),
        ),
      ],
    ),
  );
}

Future<String?> _pickTarget(
  BuildContext context,
  String title,
  List<({String id, String name, int count})> candidates,
) {
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => SimpleDialog(
      title: Text(title),
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
          child: Text(AppStrings.mergeBody),
        ),
        for (final candidate in candidates)
          SimpleDialogOption(
            onPressed: () => Navigator.of(dialogContext).pop(candidate.id),
            child: Text(
              '${candidate.name} (${AppStrings.bookCount(candidate.count)})',
            ),
          ),
      ],
    ),
  );
}

Future<bool> _confirm(
  BuildContext context,
  String title,
  String body,
  String action,
) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text(AppStrings.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(action),
        ),
      ],
    ),
  );
  return result == true;
}

/// Renames and merges author entries across all books (FR-MET-10).
class AuthorsDialog extends StatefulWidget {
  const AuthorsDialog({super.key, required this.store});

  final LibraryStore store;

  @override
  State<AuthorsDialog> createState() => _AuthorsDialogState();
}

class _AuthorsDialogState extends State<AuthorsDialog> {
  List<({String id, String name, String sortName, int count})> _authors = [];

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    final repository = widget.store.repository;
    if (repository == null) return;
    final authors = repository.listAuthors();
    widget.store.reload();
    if (!mounted) return;
    setState(() => _authors = authors);
  }

  Future<void> _rename(({String id, String name, String sortName, int count}) author) async {
    final name = await _promptName(
      context,
      AppStrings.renameAuthorTitle,
      author.name,
    );
    final repository = widget.store.repository;
    if (name == null || repository == null || name.trim().isEmpty) return;
    repository.metadata.renameAuthor(author.id, name);
    _reload();
  }

  Future<void> _merge(({String id, String name, String sortName, int count}) author) async {
    final repository = widget.store.repository;
    if (repository == null) return;
    final candidates = [
      for (final other in _authors)
        if (other.id != author.id)
          (id: other.id, name: other.name, count: other.count),
    ];
    if (candidates.isEmpty) return;
    final targetId = await _pickTarget(
      context,
      AppStrings.mergeAuthorTitle,
      candidates,
    );
    if (targetId == null) return;
    repository.metadata.mergeAuthors(author.id, targetId);
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      child: SizedBox(
        width: 480,
        height: 560,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      AppStrings.authorsDialogTitle,
                      style:
                          theme.dialogTheme.titleTextStyle ??
                          theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: AppStrings.close,
                    icon: const Icon(AppIcons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _authors.isEmpty
                  ? const Center(child: Text(AppStrings.noAuthors))
                  : ListView.builder(
                      itemCount: _authors.length,
                      itemBuilder: (context, index) {
                        final author = _authors[index];
                        return ListTile(
                          title: Text(author.name),
                          subtitle: Text(
                            AppStrings.bookCount(author.count),
                          ),
                          trailing: PopupMenuButton<String>(
                            tooltip: AppStrings.bookMenuTooltip,
                            onSelected: (value) {
                              if (value == 'rename') _rename(author);
                              if (value == 'merge') _merge(author);
                            },
                            itemBuilder: (context) => [
                              const PopupMenuItem(
                                value: 'rename',
                                child: Text(AppStrings.rename),
                              ),
                              if (_authors.length > 1)
                                const PopupMenuItem(
                                  value: 'merge',
                                  child: Text(AppStrings.merge),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Creates, renames, merges, and deletes tags (FR-MET-12).
class TagsDialog extends StatefulWidget {
  const TagsDialog({super.key, required this.store});

  final LibraryStore store;

  @override
  State<TagsDialog> createState() => _TagsDialogState();
}

class _TagsDialogState extends State<TagsDialog> {
  final _newTag = TextEditingController();
  List<({String id, String name, int count})> _tags = [];

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _newTag.dispose();
    super.dispose();
  }

  void _reload() {
    final repository = widget.store.repository;
    if (repository == null) return;
    final tags = repository.listTags();
    widget.store.reload();
    if (!mounted) return;
    setState(() => _tags = tags);
  }

  void _create() {
    final repository = widget.store.repository;
    if (repository == null || _newTag.text.trim().isEmpty) return;
    repository.createTag(_newTag.text);
    _newTag.clear();
    _reload();
  }

  Future<void> _rename(({String id, String name, int count}) tag) async {
    final name = await _promptName(context, AppStrings.renameTagTitle, tag.name);
    final repository = widget.store.repository;
    if (name == null || repository == null || name.trim().isEmpty) return;
    final existing = _tags.where(
      (t) => t.id != tag.id && t.name.toLowerCase() == name.trim().toLowerCase(),
    );
    if (existing.isNotEmpty) {
      repository.mergeTags(tag.id, existing.first.id);
    } else {
      repository.renameTag(tag.id, name);
    }
    _reload();
  }

  Future<void> _merge(({String id, String name, int count}) tag) async {
    final repository = widget.store.repository;
    if (repository == null) return;
    final candidates = [
      for (final other in _tags)
        if (other.id != tag.id)
          (id: other.id, name: other.name, count: other.count),
    ];
    if (candidates.isEmpty) return;
    final targetId = await _pickTarget(
      context,
      AppStrings.mergeTagTitle,
      candidates,
    );
    if (targetId == null) return;
    repository.mergeTags(tag.id, targetId);
    _reload();
  }

  Future<void> _delete(({String id, String name, int count}) tag) async {
    final repository = widget.store.repository;
    if (repository == null) return;
    final ok = await _confirm(
      context,
      AppStrings.deleteTag,
      '${tag.name}\n\n${AppStrings.deleteTagBody}',
      AppStrings.delete,
    );
    if (!ok) return;
    repository.deleteTag(tag.id);
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      child: SizedBox(
        width: 480,
        height: 560,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      AppStrings.tagsDialogTitle,
                      style:
                          theme.dialogTheme.titleTextStyle ??
                          theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: AppStrings.close,
                    icon: const Icon(AppIcons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _newTag,
                      decoration: const InputDecoration(
                        labelText: AppStrings.newTagLabel,
                      ),
                      onSubmitted: (_) => _create(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _create,
                    child: const Text(AppStrings.create),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _tags.isEmpty
                  ? const Center(child: Text(AppStrings.noTags))
                  : ListView.builder(
                      itemCount: _tags.length,
                      itemBuilder: (context, index) {
                        final tag = _tags[index];
                        return ListTile(
                          title: Text(tag.name),
                          subtitle: Text(AppStrings.bookCount(tag.count)),
                          trailing: PopupMenuButton<String>(
                            tooltip: AppStrings.bookMenuTooltip,
                            onSelected: (value) {
                              if (value == 'rename') _rename(tag);
                              if (value == 'merge') _merge(tag);
                              if (value == 'delete') _delete(tag);
                            },
                            itemBuilder: (context) => [
                              const PopupMenuItem(
                                value: 'rename',
                                child: Text(AppStrings.rename),
                              ),
                              if (_tags.length > 1)
                                const PopupMenuItem(
                                  value: 'merge',
                                  child: Text(AppStrings.merge),
                                ),
                              const PopupMenuItem(
                                value: 'delete',
                                child: Text(AppStrings.deleteTag),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
