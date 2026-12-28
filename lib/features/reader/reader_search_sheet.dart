import 'dart:async';

import 'package:galley/galley.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import '../../core/app_icons.dart';
import '../../core/m3_surface.dart';
import '../../l10n/strings.dart';

/// Searches the open EPUB and returns the chosen hit, or `null` when closed.
Future<SearchHit?> showBookSearchSheet(
  BuildContext context, {
  required GalleyController reader,
}) {
  return showM3Sheet<SearchHit>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    initialValue: M3EBottomSheetValue.fullScreen,
    builder: (_) => _BookSearchSheet(reader: reader),
  );
}

class _BookSearchSheet extends StatefulWidget {
  const _BookSearchSheet({required this.reader});

  final GalleyController reader;

  @override
  State<_BookSearchSheet> createState() => _BookSearchSheetState();
}

class _BookSearchSheetState extends State<_BookSearchSheet> {
  final _query = TextEditingController();
  final List<SearchHit> _hits = [];
  final List<SearchHit> _pendingHits = [];
  bool _flushScheduled = false;
  Timer? _debounce;
  GalleySearch? _search;
  GalleySearch? _progressSearch;
  VoidCallback? _progressListener;
  StreamSubscription<SearchHit>? _results;
  SearchProgress? _progress;
  SearchSummary? _summary;
  String? _error;
  bool _searching = false;
  int _run = 0;

  @override
  void dispose() {
    _stopSearch();
    _query.dispose();
    super.dispose();
  }

  void _stopSearch({bool cancel = true}) {
    _debounce?.cancel();
    _debounce = null;
    _pendingHits.clear();
    final progressSearch = _progressSearch;
    final progressListener = _progressListener;
    if (progressSearch != null && progressListener != null) {
      progressSearch.progress.removeListener(progressListener);
    }
    _progressSearch = null;
    _progressListener = null;
    final results = _results;
    _results = null;
    unawaited(results?.cancel());
    final search = _search;
    _search = null;
    if (cancel) search?.cancel();
  }

  void _onQueryChanged(String value) {
    _run++;
    _stopSearch();
    widget.reader.clearSearchHighlight();
    final query = value.trim();
    setState(() {
      _hits.clear();
      _progress = null;
      _summary = null;
      _error = null;
      _searching = query.isNotEmpty;
    });
    if (query.isEmpty) return;
    final run = _run;
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted || run != _run) return;
      _startSearch(query, run);
    });
  }

  void _queueHit(SearchHit hit) {
    _pendingHits.add(hit);
    if (_flushScheduled) return;
    _flushScheduled = true;
    scheduleMicrotask(() {
      _flushScheduled = false;
      if (!mounted || _pendingHits.isEmpty) {
        _pendingHits.clear();
        return;
      }
      setState(() {
        _hits.addAll(_pendingHits);
        _pendingHits.clear();
      });
    });
  }

  void _startSearch(String query, int run) {
    final search = widget.reader.search(
      query,
      options: const SearchOptions(maxResults: 200, highlightAll: true),
    );
    _search = search;
    void onProgress() {
      if (!mounted || run != _run) return;
      setState(() => _progress = search.progress.value);
    }

    _progressSearch = search;
    _progressListener = onProgress;
    search.progress.addListener(onProgress);
    _results = search.results.listen(
      (hit) {
        if (!mounted || run != _run) return;
        _queueHit(hit);
      },
      onError: (Object _) {
        if (!mounted || run != _run) return;
        setState(() {
          _error = AppStrings.bookSearchFailed;
          _searching = false;
        });
      },
      onDone: () {},
    );
    unawaited(
      search.done.then(
        (summary) {
          if (!mounted || run != _run) return;
          setState(() {
            _summary = summary;
            _searching = false;
          });
        },
        onError: (Object _) {
          if (!mounted || run != _run) return;
          setState(() {
            _error = AppStrings.bookSearchFailed;
            _searching = false;
          });
        },
      ),
    );
  }

  void _select(SearchHit hit) {
    _stopSearch(cancel: false);
    Navigator.of(context).pop(hit);
  }

  String? get _status {
    if (_error != null) return _error;
    if (_searching) {
      final progress = _progress;
      return progress == null
          ? AppStrings.bookSearching
          : AppStrings.bookSearchProgress(
              progress.chaptersDone,
              progress.chaptersTotal,
            );
    }
    final summary = _summary;
    if (summary == null) {
      return _query.text.trim().isEmpty ? AppStrings.bookSearchPrompt : null;
    }
    if (_hits.isEmpty) return AppStrings.bookSearchNoResults;
    if (summary.truncated) return AppStrings.bookSearchTruncated(_hits.length);
    return AppStrings.bookSearchResults(_hits.length);
  }

  Widget _excerpt(SearchHit hit, ThemeData theme) {
    final excerpt = hit.excerpt;
    final start = hit.matchStart.clamp(0, excerpt.length);
    final end = hit.matchEnd.clamp(start, excerpt.length);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: excerpt.substring(0, start)),
          TextSpan(
            text: excerpt.substring(start, end),
            style: TextStyle(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          TextSpan(text: excerpt.substring(end)),
        ],
      ),
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodyMedium?.copyWith(height: 1.35),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = _status;
    final progress = _progress;
    final progressValue =
        _searching && progress != null && progress.chaptersTotal > 0
        ? progress.chaptersDone / progress.chaptersTotal
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  AppStrings.bookSearchHint,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                  ),
                ),
              ),
              M3EIconButton(
                tooltip: AppStrings.close,
                onPressed: () => Navigator.of(context).pop(),
                variant: M3EIconButtonVariant.standard,
                size: M3EIconButtonSize.sm,
                icon: const Icon(AppIcons.close, size: 20),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: M3ESearchBar(
            controller: _query,
            autoFocus: true,
            textInputAction: TextInputAction.search,
            hintText: AppStrings.bookSearchHint,
            leading: const Icon(AppIcons.search, size: 18),
            trailing: _query.text.isEmpty
                ? null
                : [
                    M3EIconButton(
                      icon: const Icon(AppIcons.clear, size: 18),
                      tooltip: AppStrings.clearSearch,
                      variant: M3EIconButtonVariant.standard,
                      size: M3EIconButtonSize.xs,
                      onPressed: () {
                        _query.clear();
                        _onQueryChanged('');
                      },
                    ),
                  ],
            expandOnFocus: false,
            onChanged: _onQueryChanged,
          ),
        ),
        if (status != null || progressValue != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (status != null)
                  Text(
                    status,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: _error == null
                          ? scheme.onSurfaceVariant
                          : scheme.error,
                    ),
                  ),
                if (progressValue != null) ...[
                  const SizedBox(height: 6),
                  M3EProgressIndicator.linear(
                    value: progressValue,
                    strokeWidth: 2,
                  ),
                ],
              ],
            ),
          ),
        const SizedBox(height: 8),
        Expanded(
          child: _hits.isEmpty
              ? const SizedBox.shrink()
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  itemCount: _hits.length,
                  itemBuilder: (context, index) {
                    final hit = _hits[index];
                    final chapter = hit.chapter.tocEntry?.label.trim() ?? '';
                    final title = chapter.isEmpty
                        ? AppStrings.chapterNumber(hit.spineIndex + 1)
                        : chapter;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: M3ECard(
                        variant: M3ECardVariant.filled,
                        color: scheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(16),
                        padding: const EdgeInsets.all(16),
                        onPressed: () => _select(hit),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _excerpt(hit, theme),
                            const SizedBox(height: 6),
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
