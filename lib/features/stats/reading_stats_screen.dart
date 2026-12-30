import 'dart:io';
import 'dart:math' as math;

import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import '../../core/app_back_button.dart';
import '../../core/app_drawer_theme.dart';
import '../../core/app_icons.dart';
import '../../core/m3_motion.dart';
import '../../l10n/strings.dart';
import '../library/library_layout.dart';
import '../library/library_repository.dart';
import '../settings/app_settings.dart';
import 'reading_stats.dart';
import 'reading_stats_event.dart';
import 'reading_stats_isolate.dart';
import '../../core/m3_surface.dart';
import '../../core/app_icon_button.dart';

class ReadingStatsScreen extends StatefulWidget {
  const ReadingStatsScreen({
    super.key,
    required this.repository,
    required this.rootDirectory,
    this.settings,
    this.embedded = false,
    this.onOpenBook,
    this.initialGranularity,
    this.initialAnchor,
    this.drawerMode = false,
  });

  final LibraryRepository repository;
  final Directory rootDirectory;
  final AppSettingsController? settings;
  final bool embedded;
  final ValueChanged<String>? onOpenBook;
  final ReadingStatsGranularity? initialGranularity;
  final DateTime? initialAnchor;
  final bool drawerMode;

  @override
  State<ReadingStatsScreen> createState() => _ReadingStatsScreenState();
}

class _ReadingStatsScreenState extends State<ReadingStatsScreen> {
  late ReadingStatsGranularity _granularity;
  late DateTime _anchor;
  late ReadingStatsGranularity _loadedGranularity;
  late DateTime _loadedAnchor;
  ReadingBreakdownDimension _dimension = ReadingBreakdownDimension.author;

  /// Data loaded from the background isolate. Empty until the first load.
  List<ReadingStatsEvent> _events = const [];
  ReadingSummary _summary = const ReadingSummary(
    totalSeconds: 0,
    sessionCount: 0,
    activeDays: 0,
    bestDaySeconds: 0,
    averageSessionSeconds: 0,
    goalDays: 0,
    topBooks: [],
  );
  int _booksFinished = 0;
  List<ReadingBreakdownBook> _breakdownBooks = const [];
  Map<DateTime, int> _daily = const {};
  DateTime? _firstDay;
  int _longestStreak = 0;
  DateTime? _start;
  DateTime _end = DateTime.now();

  bool _loading = true;
  bool _hasLoadedOnce = false;
  Object _loadedRangeKey = const Object();
  Object? _error;
  int _requestId = 0;
  String? _loadedGoalKey;

  static const _dimensions = [
    (ReadingBreakdownDimension.author, AppStrings.statsByAuthor),
    (ReadingBreakdownDimension.series, AppStrings.statsBySeries),
    (ReadingBreakdownDimension.tag, AppStrings.statsByTag),
    (ReadingBreakdownDimension.collection, AppStrings.statsByCollection),
    (ReadingBreakdownDimension.format, AppStrings.statsByFormat),
  ];

  static const _granularities = [
    (ReadingStatsGranularity.day, AppStrings.statsDay),
    (ReadingStatsGranularity.week, AppStrings.statsWeek),
    (ReadingStatsGranularity.month, AppStrings.statsMonth),
    (ReadingStatsGranularity.year, AppStrings.statsYear),
    (ReadingStatsGranularity.allTime, AppStrings.statsAllTime),
  ];

  int _goalForDay(DateTime day) =>
      widget.settings?.goalMinutesForDay(day) ??
      widget.settings?.dailyGoalMinutes ??
      20;

  String _goalKeyFor(AppSettingsController? settings) {
    if (settings == null) return '';
    final buffer = StringBuffer('${settings.dailyGoalMinutes}');
    for (final entry in settings.dailyGoalHistory) {
      buffer.write('|${entry.startMs}:${entry.minutes}');
    }
    return buffer.toString();
  }

  @override
  void initState() {
    super.initState();
    _granularity = widget.initialGranularity ?? ReadingStatsGranularity.week;
    _anchor = readingDateOnly(widget.initialAnchor ?? DateTime.now());
    _loadedGranularity = _granularity;
    _loadedAnchor = _anchor;
    widget.settings?.addListener(_onSettingsChanged);
    _loadData();
  }

  @override
  void didUpdateWidget(covariant ReadingStatsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository ||
        oldWidget.rootDirectory != widget.rootDirectory ||
        oldWidget.settings != widget.settings) {
      oldWidget.settings?.removeListener(_onSettingsChanged);
      widget.settings?.addListener(_onSettingsChanged);
      // The data source changed, so discard the cached snapshot and reload.
      _loadedGoalKey = null;
      _loading = false;
      _hasLoadedOnce = false;
      _loadedRangeKey = const Object();
      _error = null;
      _events = const [];
      _summary = const ReadingSummary(
        totalSeconds: 0,
        sessionCount: 0,
        activeDays: 0,
        bestDaySeconds: 0,
        averageSessionSeconds: 0,
        goalDays: 0,
        topBooks: [],
      );
      _booksFinished = 0;
      _breakdownBooks = const [];
      _daily = const {};
      _firstDay = null;
      _longestStreak = 0;
      _start = null;
      _end = DateTime.now();
      _granularity = widget.initialGranularity ?? ReadingStatsGranularity.week;
      _anchor = readingDateOnly(widget.initialAnchor ?? DateTime.now());
      _loadedGranularity = _granularity;
      _loadedAnchor = _anchor;
      _loadData();
    }
  }

  @override
  void dispose() {
    widget.settings?.removeListener(_onSettingsChanged);
    super.dispose();
  }

  void _onSettingsChanged() {
    final goalKey = _goalKeyFor(widget.settings);
    if (goalKey != _loadedGoalKey) {
      _loadData();
    }
  }

  /// Loads stats on a background isolate so opening the page does not block
  /// the UI thread. Safe to call repeatedly; only the latest request is applied.
  Future<void> _loadData() async {
    final requestId = ++_requestId;
    final now = DateTime.now();
    final today = readingDateOnly(now);
    final range = readingStatsRange(_granularity, _anchor, now: now);
    final start = range.start;
    final startSeconds = start == null
        ? null
        : start.toUtc().millisecondsSinceEpoch ~/ 1000;
    final endSeconds = range.end.toUtc().millisecondsSinceEpoch ~/ 1000;
    final goalKey = _goalKeyFor(widget.settings);

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final data = await ReadingStatsIsolate.load(
        rootDirectory: widget.rootDirectory,
        startSeconds: startSeconds,
        endSeconds: endSeconds,
        today: today,
      );
      if (!mounted || requestId != _requestId) return;
      _applyLoadedData(
        data: data,
        granularity: _granularity,
        anchor: _anchor,
        rangeEnd: range.end,
        exclusiveEnd: range.exclusiveEnd,
        start: start,
        goalKey: goalKey,
      );
    } on Object catch (error) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _loading = false;
        _error = error;
      });
    }
  }

  void _applyLoadedData({
    required Map<String, Object?> data,
    required ReadingStatsGranularity granularity,
    required DateTime anchor,
    required DateTime rangeEnd,
    required DateTime? exclusiveEnd,
    required DateTime? start,
    required String goalKey,
  }) {
    final events = (data['events'] as List)
        .map(
          (e) => ReadingStatsEvent(
            bookId: e['bookId'] as String,
            bookTitle: e['bookTitle'] as String,
            startTime: e['startTime'] as int,
            duration: e['duration'] as int,
            sessionId: e['sessionId'] as String?,
            page: e['page'] as int,
            totalPages: e['totalPages'] as int,
            format: e['format'] as String,
          ),
        )
        .toList();

    final daily = (data['daily'] as Map).map(
      (key, value) => MapEntry(DateTime.parse(key as String), value as int),
    );

    setState(() {
      _events = events;
      _summary = summarizeReadingEvents(
        events,
        start: start,
        end: rangeEnd,
        goalMinutesForDay: _goalForDay,
      );
      _booksFinished = data['finishedBooksCount'] as int;
      _breakdownBooks = (data['breakdownBooks'] as List)
          .map(
            (b) => ReadingBreakdownBook(
              bookId: b['bookId'] as String,
              authors: (b['authors'] as List).cast<String>(),
              seriesName: b['seriesName'] as String?,
              tags: (b['tags'] as List).cast<String>(),
              collections: (b['collections'] as List).cast<String>(),
              format: b['format'] as String,
              isFinished: b['isFinished'] as bool,
            ),
          )
          .toList();
      _daily = daily;
      _firstDay = data['firstDay'] == null
          ? null
          : DateTime.parse(data['firstDay'] as String);
      _longestStreak = data['longestStreak'] as int;
      _start = start;
      _end = rangeEnd;
      _loadedGoalKey = goalKey;
      _loading = false;
      _hasLoadedOnce = true;
      _loadedGranularity = granularity;
      _loadedAnchor = anchor;
      _loadedRangeKey = (
        granularity: granularity,
        start: start,
        end: exclusiveEnd,
      );
    });
  }

  List<ReadingBreakdownGroup> _breakdownGroups() => readingBreakdownGroups(
    _events,
    books: _breakdownBooks,
    dimension: _dimension,
    start: _start,
    end: _end,
    unknownAuthor: AppStrings.statsUnknownAuthorGroup,
    noSeries: AppStrings.statsNoSeriesGroup,
    untagged: AppStrings.statsUntaggedGroup,
    noCollection: AppStrings.statsNoCollectionGroup,
  );

  void _openStatsDrawer(
    BuildContext context,
    ReadingStatsGranularity granularity,
    DateTime anchor,
  ) {
    final selected = readingDateOnly(anchor);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.42),
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 380),
        reverseDuration: Duration(milliseconds: 280),
      ),
      builder: (sheetContext) => AppDrawerTheme(
        child: _StatsDrawer(
          repository: widget.repository,
          rootDirectory: widget.rootDirectory,
          settings: widget.settings,
          onOpenBook: widget.onOpenBook,
          granularity: granularity,
          anchor: selected,
        ),
      ),
    );
  }

  void _shiftRange(int direction) {
    if (_granularity == ReadingStatsGranularity.allTime) return;
    setState(() {
      _anchor = readingStatsShiftAnchor(_granularity, _anchor, direction);
    });
    _loadData();
  }

  void _jumpToCurrent() {
    if (_granularity == ReadingStatsGranularity.allTime) return;
    setState(() {
      _anchor = readingDateOnly(DateTime.now());
    });
    _loadData();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && !_hasLoadedOnce && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && !_hasLoadedOnce) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcon(
              AppIcons.graph,
              size: 40,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              'Failed to load statistics',
              style: _sectionTitleStyle(Theme.of(context)),
            ),
            const SizedBox(height: 8),
            TextButton(onPressed: _loadData, child: const Text('Retry')),
          ],
        ),
      );
    }
    final settings = widget.settings;
    if (settings != null) {
      return ListenableBuilder(
        listenable: settings,
        builder: (context, _) => _buildContent(context),
      );
    }
    return _buildContent(context);
  }

  Widget _buildContent(BuildContext context) {
    final now = DateTime.now();
    final today = readingDateOnly(now);
    final localizations = MaterialLocalizations.of(context);
    final range = readingStatsRange(_granularity, _anchor, now: now);
    final loadedRange = readingStatsRange(
      _loadedGranularity,
      _loadedAnchor,
      now: now,
    );
    final isDay = _loadedGranularity == ReadingStatsGranularity.day;
    final anchorDay = readingDateOnly(_loadedAnchor);
    final groups = _breakdownGroups();
    final jumpLabel = switch (_granularity) {
      ReadingStatsGranularity.day => AppStrings.statsBackToToday,
      ReadingStatsGranularity.week => AppStrings.statsBackToThisWeek,
      ReadingStatsGranularity.month => AppStrings.statsBackToThisMonth,
      ReadingStatsGranularity.year => AppStrings.statsBackToThisYear,
      ReadingStatsGranularity.allTime => '',
    };
    final canGoNext =
        _granularity != ReadingStatsGranularity.allTime && !range.isCurrent;
    final rangeLabel = _rangeLabel(_granularity, range, localizations);
    final animate = !MediaQuery.disableAnimationsOf(context);

    final content = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            widget.drawerMode
                ? 24
                : widget.embedded
                ? libraryTabBottomPadding(context, 120)
                : 32,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!widget.drawerMode) ...[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final (granularity, label) in _granularities) ...[
                        if (granularity != _granularities.first.$1)
                          const SizedBox(width: 8),
                        FilledButton(
                          onPressed: () {
                            if (_granularity == granularity) return;
                            setState(() {
                              _granularity = granularity;
                            });
                            _loadData();
                          },
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 40),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                            ),
                            backgroundColor: _granularity == granularity
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(
                                    context,
                                  ).colorScheme.secondaryContainer,
                            foregroundColor: _granularity == granularity
                                ? Theme.of(context).colorScheme.onPrimary
                                : Theme.of(
                                    context,
                                  ).colorScheme.onSecondaryContainer,
                          ),
                          child: Text(label),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                if (_granularity == ReadingStatsGranularity.allTime)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Center(
                      child: Text(
                        AppStrings.statsAllTime,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                  )
                else
                  Row(
                    children: [
                      IconButton(
                        onPressed: () => _shiftRange(-1),
                        tooltip: AppStrings.statsPreviousPeriod,
                        icon: const AppIcon(AppIcons.chevronLeft),
                        visualDensity: VisualDensity.compact,
                      ),
                      Expanded(
                        child: SpringFadeThrough(
                          transitionKey: ValueKey(rangeLabel),
                          incomingScale: 0.96,
                          animate: animate,
                          child: SizedBox(
                            width: double.infinity,
                            child: Text(
                              rangeLabel,
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: canGoNext ? () => _shiftRange(1) : null,
                        tooltip: AppStrings.statsNextPeriod,
                        icon: const AppIcon(AppIcons.chevronRight),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                if (!range.isCurrent &&
                    _granularity != ReadingStatsGranularity.allTime) ...[
                  const SizedBox(height: 2),
                  Center(
                    child: TextButton(
                      onPressed: _jumpToCurrent,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                      ),
                      child: Text(jumpLabel),
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                SizedBox(
                  height: 8,
                  child: SpringFadeThrough(
                    transitionKey: ValueKey(_loading && _hasLoadedOnce),
                    incomingScale: null,
                    animate: animate,
                    child: _loading && _hasLoadedOnce
                        ? Center(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(2),
                              child: LinearProgressIndicator(
                                value: null,
                                minHeight: 3,
                              ),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
              ],
              if (_error != null) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Failed to load statistics',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _loadData,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 12),
              SpringFade(
                opacity: 1,
                initialOpacity: 0,
                spring: M3Motion.effectsDefault,
                animate: animate,
                child: SpringFadeThrough(
                  transitionKey: ValueKey(_loadedRangeKey),
                  animate: animate,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (isDay) ...[
                        _goalCard(
                          context,
                          _summary.totalSeconds,
                          _goalForDay(anchorDay),
                          title: anchorDay == today
                              ? AppStrings.statsDailyGoal
                              : AppStrings.dailyGoalSection,
                        ),
                        const SizedBox(height: 12),
                      ],
                      _metricBento(
                        context,
                        _summary,
                        granularity: _loadedGranularity,
                        booksFinished: _booksFinished,
                        currentStreak: currentReadingStreak(_daily, today),
                        longestStreak: _longestStreak,
                        isCurrentRange: loadedRange.isCurrent,
                      ),
                      if (!isDay) ...[
                        const SizedBox(height: 8),
                        Text(
                          AppStrings.statsStreakRule,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      if (_loadedGranularity ==
                          ReadingStatsGranularity.week) ...[
                        _weekCalendarCard(context, _daily, today, _firstDay),
                        const SizedBox(height: 12),
                      ] else if (!isDay) ...[
                        _calendarCard(context, _daily, today, _firstDay),
                        const SizedBox(height: 12),
                      ],
                      if (_summary.totalSeconds == 0) ...[
                        _emptyState(context, dayFiltered: isDay),
                        const SizedBox(height: 12),
                      ] else ...[
                        _mostReadCard(context, _summary.topBooks),
                        const SizedBox(height: 12),
                      ],
                      _breakdownCard(context, groups),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (widget.embedded) return content;
    return Scaffold(
      appBar: M3EAppBar.top(
        leading: const AppBackButton(),
        title: Text(
          widget.drawerMode
              ? localizations.formatShortDate(anchorDay)
              : AppStrings.statistics,
        ),
      ),
      body: content,
    );
  }

  Widget _goalCard(
    BuildContext context,
    int daySeconds,
    int goalMinutes, {
    String title = AppStrings.statsDailyGoal,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final targetSeconds = goalMinutes * 60;
    final met = daySeconds >= targetSeconds;
    final remaining = (targetSeconds - daySeconds).clamp(0, targetSeconds);
    final progress = targetSeconds <= 0
        ? 1.0
        : (daySeconds / targetSeconds).clamp(0.0, 1.0);
    return AppCard(
      borderRadius: BorderRadius.circular(16),
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                AppIcon(
                  met ? AppIcons.checkCircle : AppIcons.trending,
                  size: 20,
                  color: scheme.primary,
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(title, style: _sectionTitleStyle(theme))),
                Text(
                  '${_formatDuration(daySeconds)} / '
                  '${AppStrings.statsGoalMinutes(goalMinutes)}',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SpringAnimated(
              value: progress,
              initialValue: 0,
              spring: M3Motion.effectsDefault,
              animate: !MediaQuery.disableAnimationsOf(context),
              builder: (context, value, _) => ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: value,
                  minHeight: 4,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              met
                  ? AppStrings.statsGoalMet
                  : AppStrings.statsGoalRemaining(_formatDuration(remaining)),
              style:
                  (met
                          ? theme.textTheme.bodySmallEmphasized
                          : theme.textTheme.bodySmall)
                      ?.copyWith(
                        color: met ? scheme.primary : scheme.onSurfaceVariant,
                      ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _metricBento(
    BuildContext context,
    ReadingSummary summary, {
    required ReadingStatsGranularity granularity,
    required int booksFinished,
    required int currentStreak,
    required int longestStreak,
    required bool isCurrentRange,
  }) {
    final isDay = granularity == ReadingStatsGranularity.day;
    final metrics = <_MetricData>[
      (
        label: AppStrings.statsReadingTime,
        value: _formatDuration(summary.totalSeconds),
        icon: AppIcons.clock,
        accent: true,
      ),
      (
        label: AppStrings.statsSessions,
        value: '${summary.sessionCount}',
        icon: AppIcons.book,
        accent: false,
      ),
      (
        label: AppStrings.statsAverageSession,
        value: _formatDuration(summary.averageSessionSeconds),
        icon: AppIcons.timer,
        accent: false,
      ),
      (
        label: AppStrings.statsBooksFinished,
        value: '$booksFinished',
        icon: AppIcons.checkCircle,
        accent: false,
      ),
      if (!isDay) ...[
        (
          label: AppStrings.statsReadingDays,
          value: '${summary.activeDays}',
          icon: AppIcons.calendar,
          accent: false,
        ),
        (
          label: AppStrings.statsBestDay,
          value: _formatDuration(summary.bestDaySeconds),
          icon: AppIcons.trending,
          accent: false,
        ),
        (
          label: AppStrings.statsGoalDays,
          value: '${summary.goalDays}',
          icon: AppIcons.graph,
          accent: false,
        ),
        if (isCurrentRange)
          (
            label: AppStrings.statsCurrentStreak,
            value: AppStrings.statsStreakDays(currentStreak),
            icon: AppIcons.trending,
            accent: false,
          ),
        (
          label: AppStrings.statsLongestStreak,
          value: AppStrings.statsStreakDays(longestStreak),
          icon: AppIcons.trending,
          accent: false,
        ),
      ],
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = metrics.length == 4
            ? (width >= 640 ? 4 : 2)
            : (width < 300 ? 2 : 3);
        const gap = 8.0;
        final rows = <List<_MetricData>>[];
        for (var i = 0; i < metrics.length; i += columns) {
          rows.add(metrics.sublist(i, math.min(i + columns, metrics.length)));
        }
        return Column(
          children: [
            for (var row = 0; row < rows.length; row++) ...[
              if (row > 0) const SizedBox(height: gap),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (
                      var column = 0;
                      column < rows[row].length;
                      column++
                    ) ...[
                      if (column > 0) const SizedBox(width: gap),
                      Expanded(
                        child: _MetricCard(
                          label: rows[row][column].label,
                          value: rows[row][column].value,
                          icon: rows[row][column].icon,
                          accent: rows[row][column].accent,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _calendarHeader(BuildContext context, String hint) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(AppStrings.statsCalendarTitle, style: _sectionTitleStyle(theme)),
        const SizedBox(height: 2),
        Text(
          hint,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _weekCalendarCard(
    BuildContext context,
    Map<DateTime, int> dailyTotals,
    DateTime today,
    DateTime? firstDay,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final days = readingWeekDays(_loadedAnchor);
    var maxDaySeconds = 0;
    for (final day in days) {
      final seconds = dailyTotals[day] ?? 0;
      if (seconds > maxDaySeconds) maxDaySeconds = seconds;
    }
    final axisMax = readingWeekChartMaxSeconds(maxDaySeconds);
    final axisMid = axisMax ~/ 2;
    const chartHeight = 148.0;
    const plotPadding = 8.0;
    const plotHeight = chartHeight - plotPadding * 2;

    Widget gridLine() => Container(
      height: 1,
      color: scheme.outlineVariant.withValues(alpha: 0.5),
    );

    return AppCard(
      borderRadius: BorderRadius.circular(16),
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _calendarHeader(context, AppStrings.statsCalendarHint),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 44,
                  height: chartHeight,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      _axisLabel(context, _formatAxisDuration(axisMax)),
                      _axisLabel(context, _formatAxisDuration(axisMid)),
                      _axisLabel(context, '0'),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Stack(
                    children: [
                      Positioned(
                        top: plotPadding,
                        left: 0,
                        right: 0,
                        child: gridLine(),
                      ),
                      Positioned(
                        top: chartHeight / 2,
                        left: 0,
                        right: 0,
                        child: gridLine(),
                      ),
                      Positioned(
                        top: chartHeight - plotPadding,
                        left: 0,
                        right: 0,
                        child: gridLine(),
                      ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final day in days)
                            Expanded(
                              child: _weekDayColumn(
                                context,
                                day,
                                seconds: dailyTotals[day] ?? 0,
                                axisMax: axisMax,
                                chartHeight: chartHeight,
                                plotHeight: plotHeight,
                                isToday: day == today,
                                beforeTracking:
                                    firstDay != null && day.isBefore(firstDay),
                                future: day.isAfter(today),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _weekDayColumn(
    BuildContext context,
    DateTime day, {
    required int seconds,
    required int axisMax,
    required double chartHeight,
    required double plotHeight,
    required bool isToday,
    required bool beforeTracking,
    required bool future,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final localizations = MaterialLocalizations.of(context);
    final selectable = !future;
    final ratio = axisMax <= 0 ? 0.0 : (seconds / axisMax).clamp(0.0, 1.0);
    final dimmed = future || beforeTracking;
    final barColor = isToday
        ? scheme.primary.withValues(alpha: 0.82)
        : scheme.primary.withValues(alpha: 0.55);
    final weekdayColor = dimmed
        ? scheme.onSurfaceVariant.withValues(alpha: 0.4)
        : scheme.onSurfaceVariant;
    final dayColor = dimmed
        ? scheme.onSurfaceVariant.withValues(alpha: 0.4)
        : isToday
        ? scheme.primary
        : scheme.onSurface;
    final dayStyle = isToday
        ? theme.textTheme.labelMediumEmphasized
        : theme.textTheme.labelMedium;
    final activity = seconds <= 0
        ? AppStrings.statsCalendarNone
        : _formatDuration(seconds);
    final label = '${localizations.formatFullDate(day)}: $activity';

    final content = Column(
      children: [
        Container(
          height: chartHeight,
          padding: const EdgeInsets.symmetric(vertical: 8),
          alignment: Alignment.bottomCenter,
          child: SpringAnimated(
            value: ratio,
            initialValue: 0,
            spring: M3Motion.effectsDefault,
            animate: !MediaQuery.disableAnimationsOf(context),
            builder: (context, value, _) {
              final height = seconds <= 0
                  ? 0.0
                  : math.max(4.0, plotHeight * value.clamp(0.0, 1.0));
              return SizedBox(
                width: 18,
                height: height,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: barColor,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(6),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 6),
        Text(
          localizations.narrowWeekdays[day.weekday % 7],
          style: theme.textTheme.labelSmall?.copyWith(color: weekdayColor),
        ),
        const SizedBox(height: 4),
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          child: Text(
            '${day.day}',
            style: dayStyle?.copyWith(
              color: dayColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );

    if (!selectable) {
      return Semantics(label: label, excludeSemantics: true, child: content);
    }
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () =>
            _openStatsDrawer(context, ReadingStatsGranularity.day, day),
        child: content,
      ),
    );
  }

  Widget _axisLabel(BuildContext context, String text) {
    final theme = Theme.of(context);
    return Text(
      text,
      maxLines: 1,
      softWrap: false,
      textAlign: TextAlign.right,
      style: theme.textTheme.labelSmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }

  Widget _calendarCard(
    BuildContext context,
    Map<DateTime, int> dailyTotals,
    DateTime today,
    DateTime? firstDay,
  ) {
    return switch (_loadedGranularity) {
      ReadingStatsGranularity.month => _monthCalendarCard(
        context,
        dailyTotals,
        today,
      ),
      ReadingStatsGranularity.year => _yearCalendarCard(
        context,
        dailyTotals,
        today,
      ),
      ReadingStatsGranularity.allTime => _allTimeCalendarCard(
        context,
        dailyTotals,
        today,
        firstDay,
      ),
      ReadingStatsGranularity.day ||
      ReadingStatsGranularity.week => const SizedBox.shrink(),
    };
  }

  Widget _monthCalendarCard(
    BuildContext context,
    Map<DateTime, int> dailyTotals,
    DateTime today,
  ) {
    final month = DateTime(_loadedAnchor.year, _loadedAnchor.month);
    final monthStart = month;
    final monthEnd = DateTime(month.year, month.month + 1, 0);
    final firstWeekStart = readingWeekStart(monthStart);
    final lastWeekStart = readingWeekStart(monthEnd);
    final currentWeekStart = readingWeekStart(today);
    final weeks =
        <
          ({
            DateTime start,
            DateTime clippedStart,
            DateTime clippedEnd,
            int seconds,
          })
        >[];
    var maxSeconds = 0;
    for (
      var weekStart = firstWeekStart;
      !weekStart.isAfter(lastWeekStart);
      weekStart = DateTime(weekStart.year, weekStart.month, weekStart.day + 7)
    ) {
      final clippedStart = weekStart.isBefore(monthStart)
          ? monthStart
          : weekStart;
      final weekEnd = DateTime(
        weekStart.year,
        weekStart.month,
        weekStart.day + 6,
      );
      final clippedEnd = weekEnd.isAfter(monthEnd) ? monthEnd : weekEnd;
      var seconds = 0;
      var cursor = clippedStart;
      while (!cursor.isAfter(clippedEnd)) {
        seconds += dailyTotals[cursor] ?? 0;
        cursor = DateTime(cursor.year, cursor.month, cursor.day + 1);
      }
      if (seconds > maxSeconds) maxSeconds = seconds;
      weeks.add((
        start: weekStart,
        clippedStart: clippedStart,
        clippedEnd: clippedEnd,
        seconds: seconds,
      ));
    }

    return AppCard(
      borderRadius: BorderRadius.circular(16),
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _calendarHeader(context, AppStrings.statsCalendarHintWeek),
            const SizedBox(height: 8),
            for (var index = 0; index < weeks.length; index++) ...[
              if (index > 0) const Divider(height: 1),
              _weekSummaryRow(
                context,
                week: weeks[index],
                maxSeconds: maxSeconds,
                isCurrentWeek: weeks[index].start == currentWeekStart,
                onTap: () => _openStatsDrawer(
                  context,
                  ReadingStatsGranularity.week,
                  weeks[index].start,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _weekSummaryRow(
    BuildContext context, {
    required ({
      DateTime start,
      DateTime clippedStart,
      DateTime clippedEnd,
      int seconds,
    })
    week,
    required int maxSeconds,
    required bool isCurrentWeek,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final localizations = MaterialLocalizations.of(context);
    final startLabel = localizations.formatShortMonthDay(week.clippedStart);
    final endLabel = localizations.formatShortMonthDay(week.clippedEnd);
    final rangeLabel = week.clippedStart == week.clippedEnd
        ? startLabel
        : '$startLabel – $endLabel';
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      rangeLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMediumEmphasized?.copyWith(
                        color: isCurrentWeek ? scheme.primary : null,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicator(
                        value: maxSeconds == 0 ? 0 : week.seconds / maxSeconds,
                        minHeight: 4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                _formatDuration(week.seconds),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 4),
              AppIcon(
                AppIcons.chevronRight,
                size: 16,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _yearCalendarCard(
    BuildContext context,
    Map<DateTime, int> dailyTotals,
    DateTime today,
  ) {
    final localizations = MaterialLocalizations.of(context);
    final year = _loadedAnchor.year;
    final months = [
      for (var month = 1; month <= 12; month++) DateTime(year, month),
    ];
    final tiles = <_SummaryTileData>[];
    var maxSeconds = 0;
    for (final month in months) {
      final monthEnd = DateTime(month.year, month.month + 1, 0);
      var seconds = 0;
      var cursor = month;
      while (!cursor.isAfter(monthEnd)) {
        seconds += dailyTotals[cursor] ?? 0;
        cursor = DateTime(cursor.year, cursor.month, cursor.day + 1);
      }
      if (seconds > maxSeconds) maxSeconds = seconds;
      tiles.add((
        label: _shortMonthName(localizations, month),
        seconds: seconds,
        isCurrent: month.year == today.year && month.month == today.month,
        onTap: () =>
            _openStatsDrawer(context, ReadingStatsGranularity.month, month),
      ));
    }
    return _summaryCalendarCard(
      context,
      hint: AppStrings.statsCalendarHintMonth,
      tiles: tiles,
      maxSeconds: maxSeconds,
    );
  }

  Widget _allTimeCalendarCard(
    BuildContext context,
    Map<DateTime, int> dailyTotals,
    DateTime today,
    DateTime? firstDay,
  ) {
    final localizations = MaterialLocalizations.of(context);
    final firstYear = firstDay?.year ?? today.year;
    final totalsByYear = <int, int>{};
    for (final entry in dailyTotals.entries) {
      totalsByYear[entry.key.year] =
          (totalsByYear[entry.key.year] ?? 0) + entry.value;
    }
    final tiles = <_SummaryTileData>[];
    var maxSeconds = 0;
    for (var year = firstYear; year <= today.year; year++) {
      final seconds = totalsByYear[year] ?? 0;
      if (seconds > maxSeconds) maxSeconds = seconds;
      tiles.add((
        label: localizations.formatYear(DateTime(year)),
        seconds: seconds,
        isCurrent: year == today.year,
        onTap: () => _openStatsDrawer(
          context,
          ReadingStatsGranularity.year,
          DateTime(year),
        ),
      ));
    }
    return _summaryCalendarCard(
      context,
      hint: AppStrings.statsCalendarHintYear,
      tiles: tiles,
      maxSeconds: maxSeconds,
    );
  }

  Widget _summaryCalendarCard(
    BuildContext context, {
    required String hint,
    required List<_SummaryTileData> tiles,
    required int maxSeconds,
  }) {
    return AppCard(
      borderRadius: BorderRadius.circular(16),
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _calendarHeader(context, hint),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final columns = width >= 680
                    ? 6
                    : width >= 440
                    ? 4
                    : 3;
                const gap = 8.0;
                final tileWidth = (width - gap * (columns - 1)) / columns;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final tile in tiles)
                      SizedBox(
                        width: tileWidth,
                        child: _summaryTile(
                          context,
                          tile: tile,
                          maxSeconds: maxSeconds,
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            _calendarLegend(context),
          ],
        ),
      ),
    );
  }

  Widget _summaryTile(
    BuildContext context, {
    required _SummaryTileData tile,
    required int maxSeconds,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final level = _relativeHeatLevel(tile.seconds, maxSeconds);
    final background = level == 0
        ? scheme.surfaceContainerHighest.withValues(alpha: 0.55)
        : scheme.primary.withValues(
            alpha: const [0.0, 0.28, 0.48, 0.72, 1.0][level],
          );
    final foreground = level >= 3 ? scheme.onPrimary : scheme.onSurface;
    final muted = level >= 3
        ? scheme.onPrimary.withValues(alpha: 0.78)
        : scheme.onSurfaceVariant;
    return AppCard(
      color: background,
      borderRadius: BorderRadius.circular(12),
      padding: EdgeInsets.zero,
      border: tile.isCurrent
          ? BorderSide(color: scheme.primary, width: 1.4)
          : null,
      onPressed: tile.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tile.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMediumEmphasized?.copyWith(
                color: foreground,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _formatDuration(tile.seconds),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _calendarLegend(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    Widget swatch(Color color, {bool bordered = false}) {
      return Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(3),
          border: bordered
              ? Border.all(color: scheme.outlineVariant, width: 0.8)
              : null,
        ),
      );
    }

    return Wrap(
      spacing: 12,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _LegendItem(
          label: AppStrings.statsCalendarBefore,
          swatch: swatch(scheme.surfaceContainerLow, bordered: true),
        ),
        _LegendItem(
          label: AppStrings.statsCalendarNone,
          swatch: swatch(
            scheme.surfaceContainerHighest.withValues(alpha: 0.55),
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              AppStrings.statsCalendarLess,
              style: theme.textTheme.labelSmall,
            ),
            const SizedBox(width: 4),
            for (var level = 0; level <= 4; level++) ...[
              if (level > 0) const SizedBox(width: 2),
              swatch(
                level == 0
                    ? scheme.surfaceContainerHighest.withValues(alpha: 0.55)
                    : scheme.primary.withValues(
                        alpha: const [0.0, 0.28, 0.48, 0.72, 1.0][level],
                      ),
              ),
            ],
            const SizedBox(width: 4),
            Text(
              AppStrings.statsCalendarMore,
              style: theme.textTheme.labelSmall,
            ),
          ],
        ),
      ],
    );
  }

  Widget _mostReadCard(BuildContext context, List<ReadingBookTotal> books) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final maxSeconds = books.isEmpty ? 0 : books.first.seconds;
    return AppCard(
      borderRadius: BorderRadius.circular(16),
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppStrings.statsMostReadBooks,
              style: _sectionTitleStyle(theme),
            ),
            const SizedBox(height: 8),
            for (final book in books) ...[
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: widget.onOpenBook == null
                    ? null
                    : () => widget.onOpenBook!(book.bookId),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                book.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMediumEmphasized,
                              ),
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(2),
                                child: LinearProgressIndicator(
                                  value: maxSeconds == 0
                                      ? 0
                                      : book.seconds / maxSeconds,
                                  minHeight: 4,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 16),
                        Text(
                          _formatDuration(book.seconds),
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        if (widget.onOpenBook != null) ...[
                          const SizedBox(width: 4),
                          AppIcon(
                            AppIcons.chevronRight,
                            size: 16,
                            color: scheme.onSurfaceVariant,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _breakdownCard(
    BuildContext context,
    List<ReadingBreakdownGroup> groups,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final anyFallback = groups.any((group) => group.paceIsFallback);
    return AppCard(
      borderRadius: BorderRadius.circular(16),
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppStrings.statsBreakdownTitle,
              style: _sectionTitleStyle(theme),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final (dimension, label) in _dimensions) ...[
                    if (dimension != _dimensions.first.$1)
                      const SizedBox(width: 8),
                    M3EChip(
                      label: label,
                      type: M3EChipType.filter,
                      selected: _dimension == dimension,
                      onPressed: () {
                        setState(() => _dimension = dimension);
                      },
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            SpringFadeThrough(
              transitionKey: ValueKey(_dimension),
              animate: !MediaQuery.disableAnimationsOf(context),
              child: groups.isEmpty
                  ? Text(
                      AppStrings.statsBreakdownEmpty,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final group in groups) ...[
                          ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 48),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          group.label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme
                                              .textTheme
                                              .bodyMediumEmphasized,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${AppStrings.statsBooksFinishedShort(group.booksFinished)} · '
                                          '${AppStrings.statsPaceRefPages(group.referencePagesPerHour.round())}',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: scheme.onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Text(
                                    _formatDuration(group.seconds),
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: scheme.onSurfaceVariant,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const Divider(height: 1),
                        ],
                        if (anyFallback) ...[
                          const SizedBox(height: 8),
                          Text(
                            AppStrings.statsPaceFallback,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyState(BuildContext context, {bool dayFiltered = false}) {
    final theme = Theme.of(context);
    return AppCard(
      borderRadius: BorderRadius.circular(16),
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Column(
            children: [
              AppIcon(
                AppIcons.graph,
                size: 40,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 12),
              Text(
                dayFiltered
                    ? AppStrings.statsEmptyDayTitle
                    : AppStrings.statsEmptyTitle,
                style: _sectionTitleStyle(theme),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                dayFiltered
                    ? AppStrings.statsEmptyDayBody
                    : AppStrings.statsEmptyBody,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatsDrawer extends StatelessWidget {
  const _StatsDrawer({
    required this.repository,
    required this.rootDirectory,
    required this.settings,
    required this.onOpenBook,
    required this.granularity,
    required this.anchor,
  });

  final LibraryRepository repository;
  final Directory rootDirectory;
  final AppSettingsController? settings;
  final ValueChanged<String>? onOpenBook;
  final ReadingStatsGranularity granularity;
  final DateTime anchor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final localizations = MaterialLocalizations.of(context);
    final height = MediaQuery.sizeOf(context).height;
    final range = readingStatsRange(granularity, anchor, now: DateTime.now());
    final title = _rangeLabel(granularity, range, localizations);
    return SizedBox(
      height: height,
      child: Material(
        color: scheme.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 4),
                child: Container(
                  width: 32,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                    AppIconButton(
                      tooltip: localizations.closeButtonTooltip,
                      onPressed: () => Navigator.of(context).pop(),
                      variant: AppIconButtonVariant.tonal,
                      size: AppIconButtonSize.sm,
                      icon: const AppIcon(AppIcons.close, size: 20),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ReadingStatsScreen(
                  repository: repository,
                  rootDirectory: rootDirectory,
                  settings: settings,
                  onOpenBook: onOpenBook,
                  initialGranularity: granularity,
                  initialAnchor: anchor,
                  embedded: true,
                  drawerMode: true,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.label, required this.swatch});

  final String label;
  final Widget swatch;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        swatch,
        const SizedBox(width: 4),
        Text(label, style: theme.textTheme.labelSmall),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.icon,
    this.accent = false,
  });

  final String label;
  final String value;
  final AppIconData icon;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final foreground = accent ? scheme.onPrimaryContainer : scheme.onSurface;
    final muted = accent
        ? scheme.onPrimaryContainer.withValues(alpha: 0.78)
        : scheme.onSurfaceVariant;
    final iconColor = accent ? scheme.onPrimaryContainer : scheme.primary;
    return AppCard(
      color: accent ? scheme.primaryContainer : null,
      borderRadius: BorderRadius.circular(16),
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 66),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  AppIcon(icon, size: 16, color: iconColor),
                  const SizedBox(width: 6),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        value,
                        maxLines: 1,
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: foreground,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(color: muted),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

TextStyle? _sectionTitleStyle(ThemeData theme) =>
    theme.textTheme.titleMediumEmphasized;

String _rangeLabel(
  ReadingStatsGranularity granularity,
  ReadingStatsRange range,
  MaterialLocalizations localizations,
) {
  final start = range.start;
  switch (granularity) {
    case ReadingStatsGranularity.allTime:
      return AppStrings.statsAllTime;
    case ReadingStatsGranularity.day:
      return localizations.formatShortDate(start!);
    case ReadingStatsGranularity.week:
      final exclusiveEnd = range.exclusiveEnd!;
      final last = DateTime(
        exclusiveEnd.year,
        exclusiveEnd.month,
        exclusiveEnd.day - 1,
      );
      return '${localizations.formatShortMonthDay(start!)} – '
          '${localizations.formatShortMonthDay(last)}';
    case ReadingStatsGranularity.month:
      return localizations.formatMonthYear(start!);
    case ReadingStatsGranularity.year:
      return localizations.formatYear(start!);
  }
}

typedef _MetricData = ({
  String label,
  String value,
  AppIconData icon,
  bool accent,
});

typedef _SummaryTileData = ({
  String label,
  int seconds,
  bool isCurrent,
  VoidCallback onTap,
});

int _relativeHeatLevel(int seconds, int maxSeconds) {
  if (seconds <= 0 || maxSeconds <= 0) return 0;
  final ratio = seconds / maxSeconds;
  if (ratio < 0.25) return 1;
  if (ratio < 0.5) return 2;
  if (ratio < 0.75) return 3;
  return 4;
}

String _shortMonthName(MaterialLocalizations localizations, DateTime month) {
  final label = localizations.formatShortMonthDay(
    DateTime(month.year, month.month, 1),
  );
  final space = label.indexOf(' ');
  return space < 0 ? label : label.substring(0, space);
}

String _formatAxisDuration(int seconds) {
  if (seconds <= 0) return '0';
  final minutes = (seconds / 60).round();
  final hours = minutes ~/ 60;
  final remainingMinutes = minutes % 60;
  if (hours > 0) {
    return remainingMinutes == 0
        ? '$hours${AppStrings.statsHoursShort}'
        : '$hours${AppStrings.statsHoursShort} '
              '$remainingMinutes${AppStrings.statsMinutesShort}';
  }
  return '$minutes${AppStrings.statsMinutesShort}';
}

String _formatDuration(int seconds) {
  if (seconds <= 0) return '0${AppStrings.statsMinutesShort}';
  final minutes = seconds ~/ 60;
  final hours = minutes ~/ 60;
  final remainingMinutes = minutes % 60;
  if (hours > 0) {
    return '$hours${AppStrings.statsHoursShort} '
        '$remainingMinutes${AppStrings.statsMinutesShort}';
  }
  if (minutes > 0) return '$minutes${AppStrings.statsMinutesShort}';
  return AppStrings.statsLessThanMinute;
}
