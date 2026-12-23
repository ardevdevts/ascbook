import 'package:material_ui/material_ui.dart';

import '../../l10n/strings.dart';
import 'collection_detector.dart';
import 'library_store.dart';
import '../../core/app_icons.dart';
import '../../core/glass_surface.dart';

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
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 360),
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: candidates.length,
            itemBuilder: (context, index) {
              final candidate = candidates[index];
              return SimpleDialogOption(
                onPressed: () => Navigator.of(dialogContext).pop(candidate.id),
                child: Text(
                  '${candidate.name} (${AppStrings.bookCount(candidate.count)})',
                ),
              );
            },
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

  Future<void> _rename(
    ({String id, String name, String sortName, int count}) author,
  ) async {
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

  Future<void> _merge(
    ({String id, String name, String sortName, int count}) author,
  ) async {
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
    return GlassDialog(
      child: SizedBox(
        width: 480,
        height: 560,
        child: Column(
          children: [
            _DialogHeader(
              title: AppStrings.authorsDialogTitle,
              onClose: () => Navigator.of(context).pop(),
            ),
            const Divider(height: 0.6, thickness: 0.6),
            Expanded(
              child: _authors.isEmpty
                  ? const Center(child: Text(AppStrings.noAuthors))
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      itemCount: _authors.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 0.6, thickness: 0.6),
                      itemBuilder: (context, index) {
                        final author = _authors[index];
                        return ListTile(
                          minTileHeight: 48,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                          ),
                          title: Text(author.name),
                          subtitle: Text(AppStrings.bookCount(author.count)),
                          trailing: PopupMenuButton<String>(
                            icon: const Icon(AppIcons.more, size: 20),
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
    final name = await _promptName(
      context,
      AppStrings.renameTagTitle,
      tag.name,
    );
    final repository = widget.store.repository;
    if (name == null || repository == null || name.trim().isEmpty) return;
    final existing = _tags.where(
      (t) =>
          t.id != tag.id && t.name.toLowerCase() == name.trim().toLowerCase(),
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
    return GlassDialog(
      child: SizedBox(
        width: 480,
        height: 560,
        child: Column(
          children: [
            _DialogHeader(
              title: AppStrings.tagsDialogTitle,
              onClose: () => Navigator.of(context).pop(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _newTag,
                      decoration: const InputDecoration(
                        hintText: AppStrings.newTagLabel,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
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
            const Divider(height: 0.6, thickness: 0.6),
            Expanded(
              child: _tags.isEmpty
                  ? const Center(child: Text(AppStrings.noTags))
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      itemCount: _tags.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 0.6, thickness: 0.6),
                      itemBuilder: (context, index) {
                        final tag = _tags[index];
                        return ListTile(
                          minTileHeight: 48,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                          ),
                          title: Text(tag.name),
                          subtitle: Text(AppStrings.bookCount(tag.count)),
                          trailing: PopupMenuButton<String>(
                            icon: const Icon(AppIcons.more, size: 20),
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

/// Creates, renames, merges, and deletes collections (FR-LIB-06).
///
/// Also detects collections declared inside stored EPUB files.
class CollectionsDialog extends StatefulWidget {
  const CollectionsDialog({super.key, required this.store});

  final LibraryStore store;

  @override
  State<CollectionsDialog> createState() => _CollectionsDialogState();
}

class _CollectionsDialogState extends State<CollectionsDialog> {
  final _newCollection = TextEditingController();
  List<({String id, String name, int position})> _collections = [];
  bool _detecting = false;
  (int, int)? _progress;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _newCollection.dispose();
    super.dispose();
  }

  void _reload() {
    final repository = widget.store.repository;
    if (repository == null) return;
    final collections = repository.listCollections();
    widget.store.reload();
    if (!mounted) return;
    setState(() => _collections = collections);
  }

  int _countFor(String id) => widget.store.books
      .where((book) => book.collectionIds.contains(id))
      .length;

  void _create() {
    final repository = widget.store.repository;
    if (repository == null || _newCollection.text.trim().isEmpty) return;
    repository.createCollection(_newCollection.text);
    _newCollection.clear();
    _reload();
  }

  Future<void> _rename(
    ({String id, String name, int position}) collection,
  ) async {
    final name = await _promptName(
      context,
      AppStrings.renameCollectionTitle,
      collection.name,
    );
    final repository = widget.store.repository;
    if (name == null || repository == null || name.trim().isEmpty) return;
    final existing = _collections.where(
      (c) =>
          c.id != collection.id &&
          c.name.toLowerCase() == name.trim().toLowerCase(),
    );
    if (existing.isNotEmpty) {
      repository.mergeCollections(collection.id, existing.first.id);
    } else {
      repository.renameCollection(collection.id, name);
    }
    _reload();
  }

  Future<void> _merge(
    ({String id, String name, int position}) collection,
  ) async {
    final repository = widget.store.repository;
    if (repository == null) return;
    final candidates = [
      for (final other in _collections)
        if (other.id != collection.id)
          (id: other.id, name: other.name, count: _countFor(other.id)),
    ];
    if (candidates.isEmpty) return;
    final targetId = await _pickTarget(
      context,
      AppStrings.mergeCollectionTitle,
      candidates,
    );
    if (targetId == null) return;
    repository.mergeCollections(collection.id, targetId);
    _reload();
  }

  Future<void> _delete(
    ({String id, String name, int position}) collection,
  ) async {
    final repository = widget.store.repository;
    if (repository == null) return;
    final ok = await _confirm(
      context,
      AppStrings.deleteCollection,
      '${collection.name}\n\n${AppStrings.deleteCollectionBody}',
      AppStrings.delete,
    );
    if (!ok) return;
    repository.deleteCollection(collection.id);
    _reload();
  }

  Future<void> _detect() async {
    if (_detecting) return;
    setState(() {
      _detecting = true;
      _progress = null;
    });
    try {
      final result = await detectBookCollections(
        widget.store,
        onProgress: (done, total) {
          if (mounted) setState(() => _progress = (done, total));
        },
      );
      if (!mounted) return;
      _reload();
      final message = result.newLinks == 0
          ? AppStrings.detectCollectionsNone
          : AppStrings.detectCollectionsDone(
              result.updatedBooks,
              result.newLinks,
            );
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _detecting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GlassDialog(
      child: SizedBox(
        width: 480,
        height: 560,
        child: Column(
          children: [
            _DialogHeader(
              title: AppStrings.collectionsSection,
              onClose: () => Navigator.of(context).pop(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _newCollection,
                      decoration: const InputDecoration(
                        hintText: AppStrings.newCollection,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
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
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _detecting ? null : _detect,
                    icon: _detecting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(AppIcons.search, size: 18),
                    label: Text(
                      _detecting && _progress != null
                          ? '${AppStrings.detectingCollections} '
                                '${_progress!.$1}/${_progress!.$2}'
                          : AppStrings.detectCollections,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 0.6, thickness: 0.6),
            Expanded(
              child: _collections.isEmpty
                  ? const Center(child: Text(AppStrings.noCollections))
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      itemCount: _collections.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 0.6, thickness: 0.6),
                      itemBuilder: (context, index) {
                        final collection = _collections[index];
                        return ListTile(
                          minTileHeight: 48,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                          ),
                          title: Text(collection.name),
                          subtitle: Text(
                            AppStrings.bookCount(_countFor(collection.id)),
                          ),
                          trailing: PopupMenuButton<String>(
                            icon: const Icon(AppIcons.more, size: 20),
                            tooltip: AppStrings.bookMenuTooltip,
                            onSelected: (value) {
                              if (value == 'rename') _rename(collection);
                              if (value == 'merge') _merge(collection);
                              if (value == 'delete') _delete(collection);
                            },
                            itemBuilder: (context) => [
                              const PopupMenuItem(
                                value: 'rename',
                                child: Text(AppStrings.rename),
                              ),
                              if (_collections.length > 1)
                                const PopupMenuItem(
                                  value: 'merge',
                                  child: Text(AppStrings.merge),
                                ),
                              const PopupMenuItem(
                                value: 'delete',
                                child: Text(AppStrings.deleteCollection),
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

class _DialogHeader extends StatelessWidget {
  const _DialogHeader({required this.title, required this.onClose});

  final String title;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 12, 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style:
                  theme.dialogTheme.titleTextStyle ??
                  theme.textTheme.titleLarge,
            ),
          ),
          _TonalIconButton(
            tooltip: AppStrings.close,
            icon: AppIcons.close,
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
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
