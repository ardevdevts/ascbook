import 'dart:io';

import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;
import 'package:path/path.dart' as p;

import '../../core/app_back_button.dart';
import '../../core/app_icons.dart';
import '../../core/app_status_colors.dart';
import '../../l10n/strings.dart';
import '../annotations/book_note.dart';
import '../stats/reading_pace.dart';
import '../sync/drive_sync_controller.dart';
import '../sync/sync_transfer_summary.dart';
import 'book_actions.dart';
import 'book_details.dart';
import 'book_record.dart';
import 'cover_hero.dart';
import 'library_store.dart';
import 'metadata_editor_screen.dart';
import '../../core/m3_surface.dart';
import '../../core/app_icon_button.dart';

/// One page per book (FR-LIB-05): cover and quick actions, then grouped
/// sections for actions, reading state, metadata, collections, and file facts.
class BookDetailScreen extends StatefulWidget {
  const BookDetailScreen({
    super.key,
    required this.store,
    required this.bookId,
    required this.onOpen,
    required this.onChanged,
    this.sync,
  });

  final LibraryStore store;
  final String bookId;
  final ValueChanged<BookRecord> onOpen;
  final VoidCallback onChanged;
  final DriveSyncController? sync;

  @override
  State<BookDetailScreen> createState() => _BookDetailScreenState();
}

class _BookDetailScreenState extends State<BookDetailScreen> {
  BookDetails? _details;
  BookRecord? _book;
  BookReadingPace? _pace;
  List<BookNote> _bookmarks = const [];

  @override
  void initState() {
    super.initState();
    _read();
    widget.sync?.prepareBook(widget.bookId);
  }

  void _read() {
    _details = widget.store.repository?.loadBookDetails(widget.bookId);
    final index = widget.store.books.indexWhere((b) => b.id == widget.bookId);
    _book = index < 0 ? null : widget.store.books[index];
    _bookmarks = (widget.store.repository?.bookNotes(widget.bookId) ?? const [])
        .where((note) => note.isBookmark)
        .toList();
    _pace = _details == null
        ? null
        : estimateBookPace(
            events:
                widget.store.repository?.readingEvents(bookId: _details!.id) ??
                const [],
            format: _details!.format,
          );
  }

  void _reload() {
    if (!mounted) return;
    setState(_read);
  }

  void _afterChange() {
    widget.store.reload();
    widget.sync?.onLocalChange();
    _reload();
    widget.onChanged();
  }

  Future<void> _editMetadata() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            MetadataEditorScreen(store: widget.store, bookId: widget.bookId),
      ),
    );
    widget.store.reload();
    widget.sync?.onLocalChange();
    _reload();
    widget.onChanged();
  }

  Future<void> _delete() async {
    final book = _book;
    if (book == null) return;
    var deleted = false;
    await deleteBookWithFeedback(
      context,
      widget.store,
      book,
      onChanged: () {
        deleted = true;
        widget.onChanged();
      },
    );
    if (deleted && mounted) Navigator.of(context).pop();
  }

  Future<void> _changeStatus() async {
    final details = _details;
    if (details == null) return;
    final next = await showBookStatusDialog(context, details.status);
    if (next == null || next == details.status || !mounted) return;
    widget.store.repository?.setReadingStatus(widget.bookId, next);
    _afterChange();
  }

  Future<void> _editCollections() async {
    final changed = await showBookCollectionsDialog(
      context,
      widget.store,
      widget.bookId,
    );
    if (!changed || !mounted) return;
    _afterChange();
  }

  Future<void> _editTags() async {
    final book = _book;
    if (book == null) return;
    final changed = await showBookTagsDialog(context, widget.store, book);
    if (!changed || !mounted) return;
    _afterChange();
  }

  Future<void> _editAuthors() async {
    final book = _book;
    if (book == null) return;
    final changed = await showBookAuthorsDialog(context, widget.store, book);
    if (!changed || !mounted) return;
    _afterChange();
  }

  Future<void> _toggleSync() async {
    final sync = widget.sync;
    if (sync == null) return;
    final added = await sync.toggleBook(widget.bookId);
    if (!mounted) return;
    if (added == null) {
      _showMessage(AppStrings.googleDriveSyncBookPrepareFailed);
    } else if (added) {
      _showMessage(
        sync.connected
            ? AppStrings.googleDriveSyncBookAdded
            : AppStrings.googleDriveSyncBookAddedNotConnected,
      );
    } else {
      _showMessage(AppStrings.googleDriveSyncBookRemoved);
    }
  }

  Future<void> _syncNow() async {
    final sync = widget.sync;
    if (sync == null) return;
    if (sync.paused) {
      await sync.resumeSync();
      return;
    }
    final result = await sync.syncNow();
    if (!mounted) return;
    if (result != null) {
      _showMessage(
        AppStrings.googleDriveSyncDone(
          result.pulledBooks,
          result.uploadedFiles,
        ),
      );
    } else if (sync.lastError != null) {
      _showMessage(AppStrings.googleDriveSyncFailed(sync.lastError!));
    } else if (sync.offline) {
      _showMessage(AppStrings.googleDriveOffline);
    } else if (sync.waitingForWifi) {
      _showMessage(AppStrings.googleDriveWaitingForWifi);
    }
  }

  Future<void> _downloadBook() async {
    final sync = widget.sync;
    if (sync == null) return;
    if (!sync.connected) {
      _showMessage(AppStrings.googleDriveDownloadNeedsConnection);
      return;
    }
    final ok = await sync.downloadBook(widget.bookId);
    if (!mounted) return;
    if (ok) {
      _afterChange();
      _showMessage(AppStrings.googleDriveDownloadDone);
    } else {
      _showMessage(AppStrings.googleDriveDownloadFailed(sync.lastError ?? ''));
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final details = _details;
    final book = _book;
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(
          details?.title ?? AppStrings.details,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (details != null)
            _TonalIconButton(
              tooltip: AppStrings.editMetadata,
              icon: AppIcons.edit,
              onPressed: _editMetadata,
            ),
        ],
      ),
      body: details == null
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(AppStrings.bookNotFound),
              ),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                  children: [
                    _header(context, details, book),
                    const SizedBox(height: 12),
                    _actionsSection(context, details),
                    if (widget.sync != null) ...[
                      const SizedBox(height: 12),
                      _syncSection(context),
                    ],
                    const SizedBox(height: 12),
                    _readingSection(context, details),
                    const SizedBox(height: 12),
                    if (_bookmarks.isNotEmpty) ...[
                      _bookmarksSection(context),
                      const SizedBox(height: 12),
                    ],
                    _metadataSection(context, details),
                    const SizedBox(height: 12),
                    _collectionsSection(context, details),
                    const SizedBox(height: 12),
                    _fileSection(context, details),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _header(BuildContext context, BookDetails details, BookRecord? book) {
    final theme = Theme.of(context);
    final coverPath = details.coverRelativePath == null
        ? null
        : p.join(widget.store.rootDirectory.path, details.coverRelativePath!);
    final hasCover = coverPath != null && File(coverPath).existsSync();
    final authors = details.displayAuthors.isEmpty
        ? AppStrings.unknownAuthor
        : details.displayAuthors.map((a) => a.name).join(', ');
    Widget cover = ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: 120,
        height: 172,
        child: hasCover
            ? Image.file(
                File(coverPath),
                cacheHeight: (172 * MediaQuery.devicePixelRatioOf(context))
                    .ceil(),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const _CoverFallback(),
              )
            : const _CoverFallback(),
      ),
    );
    final bookId = book?.id;
    if (bookId != null) {
      cover = Hero(tag: bookCoverHeroTag(bookId), child: cover);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        cover,
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(details.title, style: theme.textTheme.titleLargeEmphasized),
              if (details.subtitle != null) ...[
                const SizedBox(height: 4),
                Text(
                  details.subtitle!,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 6),
              Text(
                authors,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              _StatusPill(status: details.status),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: book == null ? null : () => widget.onOpen(book),
                    icon: const AppIcon(AppIcons.book),
                    label: Text(
                      book?.cloudOnly == true
                          ? AppStrings.googleDriveDownloadAndRead
                          : AppStrings.read,
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _editMetadata,
                    icon: const AppIcon(AppIcons.edit),
                    label: const Text(AppStrings.editMetadata),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _actionsSection(BuildContext context, BookDetails details) {
    final scheme = Theme.of(context).colorScheme;
    return _Section(
      title: AppStrings.details,
      children: [
        _ActionRow(
          icon: AppIcons.checkCircle,
          label: AppStrings.changeStatus,
          value: AppStrings.statusLabelFor(details.status),
          onTap: _changeStatus,
        ),
        _ActionRow(
          icon: AppIcons.collections,
          label: AppStrings.collectionsSection,
          value: details.collections.isEmpty
              ? AppStrings.noneOption
              : '${details.collections.length}',
          onTap: _editCollections,
        ),
        _ActionRow(
          icon: AppIcons.tags,
          label: AppStrings.tagsLabel,
          value: details.tags.isEmpty
              ? AppStrings.noneOption
              : '${details.tags.length}',
          onTap: _editTags,
        ),
        _ActionRow(
          icon: AppIcons.authors,
          label: AppStrings.authorsLabel,
          value: details.authors.isEmpty
              ? AppStrings.noneOption
              : '${details.authors.length}',
          onTap: _editAuthors,
        ),
        _ActionRow(
          icon: AppIcons.edit,
          label: AppStrings.editMetadata,
          onTap: _editMetadata,
        ),
        _ActionRow(
          icon: AppIcons.delete,
          label: AppStrings.delete,
          color: scheme.error,
          onTap: _delete,
        ),
      ],
    );
  }

  Widget _syncSection(BuildContext context) {
    final sync = widget.sync!;
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) {
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final status = sync.bookStatus(widget.bookId);
        final selected = status != BookSyncStatus.notSelected;
        final (AppIconData icon, String label, Color color) = switch (status) {
          BookSyncStatus.synced => (
            AppIcons.checkCircle,
            AppStrings.googleDriveSyncBookOn,
            scheme.primary,
          ),
          BookSyncStatus.syncing => (
            AppIcons.sync,
            AppStrings.googleDriveSyncBookSyncing,
            scheme.primary,
          ),
          BookSyncStatus.waiting => (
            AppIcons.sync,
            AppStrings.googleDriveSyncBookWaiting,
            scheme.onSurfaceVariant,
          ),
          BookSyncStatus.failed => (
            AppIcons.warning,
            AppStrings.googleDriveSyncBookFailed,
            scheme.error,
          ),
          BookSyncStatus.notConnected => (
            AppIcons.cloud,
            AppStrings.googleDriveSyncBookNotConnected,
            scheme.onSurfaceVariant,
          ),
          BookSyncStatus.notSelected => (
            AppIcons.cloud,
            AppStrings.googleDriveSyncBookOff,
            scheme.onSurfaceVariant,
          ),
        };
        final progress = sync.bookProgress(widget.bookId);
        final transfer = sync.bookTransfer(widget.bookId);
        final syncedAt = sync.bookLastSyncedAt(widget.bookId);
        final cloudOnly = _book?.cloudOnly ?? false;
        final downloading = sync.isDownloadingBook(widget.bookId);
        final muted = theme.textTheme.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        );
        final actionLabel = selected
            ? AppStrings.googleDriveSyncBookActionOff
            : AppStrings.googleDriveSyncBookActionOn;
        return _Section(
          title: AppStrings.googleDriveSyncBook,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      AppIcon(icon, size: 20, color: color),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          label,
                          style: theme.textTheme.bodyMediumEmphasized?.copyWith(
                            color: status == BookSyncStatus.failed
                                ? scheme.error
                                : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (status == BookSyncStatus.syncing) ...[
                    const SizedBox(height: 10),
                    if (transfer != null) ...[
                      ClipRRect(
                        borderRadius: const BorderRadius.all(
                          Radius.circular(2),
                        ),
                        child: LinearProgressIndicator(
                          value: transfer.totalBytes > 0 || transfer.complete
                              ? transfer.fraction
                              : null,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(transferBookProgressText(transfer), style: muted),
                    ] else ...[
                      const ClipRRect(
                        borderRadius: BorderRadius.all(Radius.circular(2)),
                        child: LinearProgressIndicator(),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        progress ?? AppStrings.googleDriveSyncing,
                        style: muted,
                      ),
                    ],
                  ],
                  if (status == BookSyncStatus.failed &&
                      sync.lastError != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      AppStrings.googleDriveSyncFailed(sync.lastError!),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.error,
                      ),
                    ),
                  ],
                  if (syncedAt != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      AppStrings.googleDriveBookLastSync(
                        _formatDateTime(
                          DateTime.fromMillisecondsSinceEpoch(syncedAt),
                        ),
                      ),
                      style: muted,
                    ),
                  ],
                  if (cloudOnly) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        AppIcon(
                          AppIcons.cloudDownload,
                          size: 18,
                          color: scheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            AppStrings.googleDriveCloudOnly,
                            style: muted,
                          ),
                        ),
                      ],
                    ),
                    if (downloading && transfer != null) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: const BorderRadius.all(
                          Radius.circular(2),
                        ),
                        child: LinearProgressIndicator(
                          value: transfer.totalBytes > 0 || transfer.complete
                              ? transfer.fraction
                              : null,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(transferBookProgressText(transfer), style: muted),
                    ],
                  ],
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (cloudOnly)
                        FilledButton.tonalIcon(
                          onPressed: downloading || !sync.connected
                              ? null
                              : _downloadBook,
                          icon: downloading
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const AppIcon(AppIcons.download, size: 18),
                          label: Text(
                            downloading
                                ? AppStrings.googleDriveDownloading
                                : AppStrings.googleDriveDownload,
                          ),
                        ),
                      OutlinedButton.icon(
                        onPressed: _toggleSync,
                        icon: AppIcon(
                          selected ? AppIcons.close : AppIcons.cloud,
                          size: 18,
                        ),
                        label: Text(actionLabel),
                      ),
                      if (selected && sync.connected)
                        FilledButton.tonalIcon(
                          onPressed: sync.syncing ? null : _syncNow,
                          icon: const AppIcon(AppIcons.sync, size: 18),
                          label: const Text(AppStrings.googleDriveSyncNow),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _readingSection(BuildContext context, BookDetails details) {
    final hasActivity =
        ((details.totalActiveSeconds ?? 0) > 0 ||
        (details.sessionCount ?? 0) > 0);
    final started = details.startedAt ?? details.firstSessionAt;
    final lastRead = details.lastReadAt ?? details.lastSessionAt;
    final pace =
        _pace ?? estimateBookPace(events: const [], format: details.format);
    final timeLeft = estimatedTimeLeftMinutes(
      format: details.format,
      progress: details.progress,
      wordCount: details.wordCount,
      pageCount: details.pageCount,
      pace: pace,
    );
    final children = <Widget>[
      _infoRow(
        context,
        AppStrings.statusLabel,
        AppStrings.statusLabelFor(details.status),
      ),
      if (hasActivity)
        _infoRow(
          context,
          AppStrings.progressLabel,
          '${(details.progress * 100).round()}%',
        )
      else
        _infoRow(context, AppStrings.progressLabel, AppStrings.notStarted),
      _infoRow(
        context,
        AppStrings.lastReadLabel,
        lastRead == null ? AppStrings.never : _formatDateTime(lastRead),
      ),
      if ((details.totalActiveSeconds ?? 0) > 0)
        _infoRow(
          context,
          AppStrings.timeReadLabel,
          _formatDuration(details.totalActiveSeconds!),
        ),
      if ((details.sessionCount ?? 0) > 0)
        _infoRow(context, AppStrings.sessionsLabel, '${details.sessionCount}'),
      if ((details.pagesRead ?? 0) > 0)
        _infoRow(context, AppStrings.pagesReadLabel, '${details.pagesRead}'),
      if (hasActivity) ...[
        _infoRow(context, AppStrings.statsPace, formatPaceValue(pace)),
        if (details.progress < 1 && timeLeft != null)
          _infoRow(
            context,
            AppStrings.statsTimeLeft,
            formatTimeLeftMinutes(timeLeft),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 4),
          child: Text(
            pace.isFallback
                ? AppStrings.statsPaceFallback
                : AppStrings.statsPaceMeasured,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
      if (started != null)
        _infoRow(context, AppStrings.startedLabel, _formatDateTime(started)),
      if (details.finishedAt != null)
        _infoRow(
          context,
          AppStrings.finishedLabel,
          _formatDateTime(details.finishedAt!),
        ),
    ];
    return _Section(title: AppStrings.readingSection, children: children);
  }

  Widget _bookmarksSection(BuildContext context) {
    final theme = Theme.of(context);
    return _Section(
      title: AppStrings.readerTabBookmarks,
      children: [
        for (final bookmark in _bookmarks)
          ListTile(
            minTileHeight: 48,
            contentPadding: EdgeInsets.zero,
            leading: const AppIcon(AppIcons.bookmark, size: 18),
            title: Text(
              _bookmarkTitle(bookmark),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              _formatDate(
                DateTime.fromMillisecondsSinceEpoch(bookmark.createdAt),
              ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }

  String _bookmarkTitle(BookNote bookmark) {
    final text = bookmark.text?.trim() ?? '';
    if (text.isNotEmpty) return text;
    final body = bookmark.note.trim();
    if (body.isNotEmpty) return body;
    return AppStrings.readerBookmarkUntitled;
  }

  Widget _metadataSection(BuildContext context, BookDetails details) {
    final authorText = details.authors.isEmpty
        ? null
        : details.authors
              .map(
                (a) => a.role == 'author'
                    ? a.name
                    : '${a.name} (${AppStrings.creatorRoleLabel(a.role)})',
              )
              .join(', ');
    final seriesText = details.seriesName == null
        ? null
        : [
            details.seriesName!,
            if (details.seriesIndexDisplay != null)
              '#${details.seriesIndexDisplay}'
            else if (details.seriesIndex != null)
              _formatIndex(details.seriesIndex!),
            if (details.seriesTotal != null) 'of ${details.seriesTotal}',
          ].join(' ');
    final languageText = details.language == 'und' || details.language.isEmpty
        ? AppStrings.unspecifiedLanguage
        : details.language;
    return _Section(
      title: AppStrings.metadataSection,
      children: [
        _infoRow(
          context,
          AppStrings.subtitleLabel,
          details.subtitle,
          field: 'subtitle',
        ),
        _infoRow(
          context,
          AppStrings.authorsLabel,
          authorText,
          field: 'authors',
        ),
        _infoRow(
          context,
          AppStrings.seriesLabel,
          seriesText,
          field: 'seriesName',
        ),
        _infoRow(
          context,
          AppStrings.publisherLabel,
          details.publisher,
          field: 'publisher',
        ),
        _infoRow(
          context,
          AppStrings.publishDateLabel,
          details.publishDate,
          field: 'publishDate',
        ),
        _infoRow(
          context,
          AppStrings.languageLabel,
          languageText,
          field: 'language',
        ),
        _infoRow(
          context,
          AppStrings.descriptionLabel,
          details.description,
          field: 'description',
        ),
        if (details.tags.isNotEmpty)
          _infoRow(
            context,
            AppStrings.tagsLabel,
            null,
            field: 'tags',
            chips: [for (final tag in details.tags) tag],
          ),
        if (details.subjects.isNotEmpty)
          _infoRow(
            context,
            AppStrings.subjectsLabel,
            details.subjects.join(', '),
            field: 'subjects',
          ),
        if (details.identifiers.isNotEmpty)
          _infoRow(
            context,
            AppStrings.identifiersLabel,
            details.identifiers
                .map(
                  (id) =>
                      '${id.scheme.toUpperCase()}: ${id.value}'
                      '${id.isValid == false ? ' (${AppStrings.invalidIdentifier})' : ''}',
                )
                .join('\n'),
          ),
      ],
    );
  }

  Widget _collectionsSection(BuildContext context, BookDetails details) {
    return _Section(
      title: AppStrings.collectionsSection,
      children: [
        if (details.collections.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              AppStrings.noCollections,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          )
        else
          _infoRow(
            context,
            AppStrings.collectionsSection,
            null,
            chips: [
              for (final collection in details.collections) collection.name,
            ],
          ),
      ],
    );
  }

  Widget _fileSection(BuildContext context, BookDetails details) {
    return _Section(
      title: AppStrings.fileSection,
      children: [
        _infoRow(context, AppStrings.formatLabel, details.format.toUpperCase()),
        _infoRow(context, AppStrings.filePathLabel, details.originalFileName),
        _infoRow(
          context,
          AppStrings.fileSizeLabel,
          _formatBytes(details.fileSizeBytes),
        ),
        _infoRow(context, AppStrings.addedLabel, _formatDate(details.addedAt)),
        if (details.pageCount != null)
          _infoRow(context, AppStrings.pagesLabel, '${details.pageCount}'),
        if (details.wordCount != null)
          _infoRow(context, AppStrings.wordsLabel, '${details.wordCount}'),
      ],
    );
  }

  Widget _infoRow(
    BuildContext context,
    String label,
    String? value, {
    String? field,
    List<String>? chips,
  }) {
    if ((value == null || value.isEmpty) && (chips == null || chips.isEmpty)) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final source = field == null ? null : _details?.provenance[field];
    final locked = field != null && (_details?.locks.contains(field) ?? false);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          if (chips != null)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [for (final chip in chips) Chip(label: Text(chip))],
            )
          else
            Text(value!, style: theme.textTheme.bodyMedium),
          if (source != null) ...[
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppIcon(
                  locked ? AppIcons.lock : AppIcons.info,
                  size: 12,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 3),
                Text(
                  AppStrings.sourceLabel(source),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String _formatIndex(double value) {
    if (value == value.roundToDouble()) return value.round().toString();
    return value.toString();
  }

  String _formatDateTime(DateTime value) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${value.year}-${two(value.month)}-${two(value.day)} '
        '${two(value.hour)}:${two(value.minute)}';
  }

  String _formatDate(DateTime value) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${value.year}-${two(value.month)}-${two(value.day)}';
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String _formatDuration(int seconds) {
    if (seconds < 60) return '${seconds}s';
    final minutes = seconds ~/ 60;
    final hours = minutes ~/ 60;
    final rest = minutes % 60;
    if (hours == 0) return '${minutes}m';
    return '${hours}h ${rest}m';
  }
}

/// iOS-style grouped section: a small header above a rounded panel.
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final visible = [
      for (final child in children)
        if (child is! SizedBox || child.child != null) child,
    ];
    final rows = <Widget>[];
    for (var i = 0; i < visible.length; i++) {
      if (i > 0) {
        rows.add(const Divider(height: 0.6, thickness: 0.6));
      }
      rows.add(visible[i]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            title,
            style: theme.textTheme.labelMediumEmphasized?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: rows,
          ),
        ),
      ],
    );
  }
}

/// A tappable action row with icon, label, optional value, and chevron.
class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.value,
    this.color,
  });

  final AppIconData icon;
  final String label;
  final VoidCallback onTap;
  final String? value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final foreground = color ?? scheme.primary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        height: 48,
        child: Row(
          children: [
            AppIcon(icon, size: 20, color: foreground),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.bodyLarge?.copyWith(color: color),
              ),
            ),
            if (value != null) ...[
              Text(
                value!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 4),
            ],
            if (color == null)
              AppIcon(AppIcons.chevronRight, size: 16, color: scheme.outline),
          ],
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = AppStatusColors.of(context);
    final (background, foreground) = switch (status) {
      'reading' => (
        statusColors.readingBackground,
        statusColors.readingForeground,
      ),
      'finished' => (
        statusColors.finishedBackground,
        statusColors.finishedForeground,
      ),
      'abandoned' => (
        statusColors.abandonedBackground,
        statusColors.abandonedForeground,
      ),
      _ => (statusColors.unreadBackground, statusColors.unreadForeground),
    };
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: ShapeDecoration(
          color: background,
          shape: const StadiumBorder(),
        ),
        child: Text(
          AppStrings.statusLabelFor(status),
          style: theme.textTheme.labelMediumEmphasized?.copyWith(
            color: foreground,
          ),
        ),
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

  final AppIconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return AppIconButton(
      icon: AppIcon(icon, size: 20),
      tooltip: tooltip,
      variant: AppIconButtonVariant.tonal,
      size: AppIconButtonSize.sm,
      onPressed: onPressed,
    );
  }
}

class _CoverFallback extends StatelessWidget {
  const _CoverFallback();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Center(
        child: AppIcon(
          AppIcons.book,
          size: 40,
          color: theme.colorScheme.outline,
        ),
      ),
    );
  }
}
