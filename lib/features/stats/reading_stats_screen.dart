import 'dart:io';

import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import '../../core/app_back_button.dart';
import '../../core/app_icons.dart';
import '../../core/m3_motion.dart';
import '../../l10n/strings.dart';
import '../library/library_layout.dart';
import '../library/library_repository.dart';
import '../settings/app_settings.dart';
import 'reading_stats.dart';
import 'reading_stats_event.dart';
import 'reading_stats_isolate.dart';

enum _StatsPeriod { today, week, month, year, allTime }

class ReadingStatsScreen extends StatefulWidget {
  const ReadingStatsScreen({
    super.key,
    required this.repository,
    required this.rootDirectory,
    this.settings,
    this.embedded = false,
    this.onOpenBook,
  });

  final LibraryRepository repository;
  final Directory rootDirectory;
  final AppSettingsController? settings;
  final bool embedded;
  final ValueChanged<String>? onOpenBook;

  @override
  State<ReadingStatsScreen> createState() => _ReadingStatsScreenState();
}

class _ReadingStatsScreenState extends State<ReadingStatsScreen> {
  _StatsPeriod _period = _StatsPeriod.week;
  DateTime? _selectedDay;
  List<ReadingDaySession> _selectedSessions = const [];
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

  static const _periods = [
    (_StatsPeriod.today, AppStrings.statsToday),
    (_StatsPeriod.week, AppStrings.statsThisWeek),
    (_StatsPeriod.month, AppStrings.statsThisMonth),
    (_StatsPeriod.year, AppStrings.statsThisYear),
    (_StatsPeriod.allTime, AppStrings.statsAllTime),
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
      _selectedDay = null;
      _selectedSessions = const [];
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
    final start = _periodStart(_period, now);
    final startSeconds = start == null
        ? null
        : start.toUtc().millisecondsSinceEpoch ~/ 1000;
    final endSeconds = now.toUtc().millisecondsSinceEpoch ~/ 1000;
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
        now: now,
        today: today,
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
    required DateTime now,
    required DateTime today,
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
        end: now,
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
      _end = now;
      _loadedGoalKey = goalKey;
      _loading = false;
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

  void _selectDay(DateTime day) {
    final selected = readingDateOnly(day);
    final dayStart = selected.toUtc().millisecondsSinceEpoch ~/ 1000;
    final nextDay = DateTime(selected.year, selected.month, selected.day + 1);
    final dayEnd = nextDay.toUtc().millisecondsSinceEpoch ~/ 1000;
    // A narrow, indexed query for the tapped day; keeps the day picker fast.
    final events = widget.repository.readingEvents(
      startTime: dayStart,
      endTime: dayEnd,
    );
    final sessions = readingDaySessions(events, selected);
    setState(() {
      _selectedDay = selected;
      _selectedSessions = sessions;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _error == null) {
      return const Center(child: M3EProgressIndicator.circular());
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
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
            M3EButton.text(onPressed: _loadData, child: const Text('Retry')),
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
    final todaySeconds = _daily[today] ?? 0;
    final groups = _breakdownGroups();
    final calendarWindow = _calendarWindow(
      _period,
      now,
      today,
      MaterialLocalizations.of(context),
    );

    final content = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            widget.embedded ? libraryTabBottomPadding(context, 120) : 32,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final (period, label) in _periods) ...[
                      if (period != _periods.first.$1) const SizedBox(width: 8),
                      M3EButton.filled(
                        onPressed: () {
                          if (_period == period) return;
                          setState(() {
                            _period = period;
                            _selectedDay = null;
                            _selectedSessions = const [];
                          });
                          _loadData();
                        },
                        isSelected: _period == period,
                        size: M3EButtonSize.sm,
                        label: Text(label),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SpringFadeThrough(
                transitionKey: ValueKey(_period),
                animate: !MediaQuery.disableAnimationsOf(context),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_period == _StatsPeriod.today) ...[
                      _goalCard(context, todaySeconds, _goalForDay(today)),
                      const SizedBox(height: 12),
                    ],
                    _metricGrid(
                      context,
                      _summary,
                      period: _period,
                      booksFinished: _booksFinished,
                      currentStreak: currentReadingStreak(_daily, today),
                      longestStreak: _longestStreak,
                    ),
                    if (_period != _StatsPeriod.today) ...[
                      const SizedBox(height: 8),
                      Text(
                        AppStrings.statsStreakRule,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    if (_summary.totalSeconds == 0) ...[
                      _emptyState(context),
                      const SizedBox(height: 12),
                    ] else ...[
                      _mostReadCard(context, _summary.topBooks),
                      const SizedBox(height: 12),
                    ],
                    _breakdownCard(context, groups),
                    if (calendarWindow != null) ...[
                      const SizedBox(height: 12),
                      _calendarCard(
                        context,
                        _daily,
                        today,
                        _firstDay,
                        calendarWindow,
                      ),
                    ],
                  ],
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
        title: const Text(AppStrings.statistics),
      ),
      body: content,
    );
  }

  Widget _goalCard(BuildContext context, int todaySeconds, int goalMinutes) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final targetSeconds = goalMinutes * 60;
    final met = todaySeconds >= targetSeconds;
    final remaining = (targetSeconds - todaySeconds).clamp(0, targetSeconds);
    final progress = targetSeconds <= 0
        ? 1.0
        : (todaySeconds / targetSeconds).clamp(0.0, 1.0);
    return M3ECard(
      variant: M3ECardVariant.filled,
      borderRadius: BorderRadius.circular(16),
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  met ? AppIcons.checkCircle : AppIcons.trending,
                  size: 20,
                  color: scheme.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    AppStrings.statsDailyGoal,
                    style: _sectionTitleStyle(theme),
                  ),
                ),
                Text(
                  '${_formatDuration(todaySeconds)} / '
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
                child: M3EProgressIndicator.linear(
                  value: value,
                  strokeWidth: 4,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              met
                  ? AppStrings.statsGoalMet
                  : AppStrings.statsGoalRemaining(_formatDuration(remaining)),
              style: (met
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

  Widget _metricGrid(
    BuildContext context,
    ReadingSummary summary, {
    required _StatsPeriod period,
    required int booksFinished,
    required int currentStreak,
    required int longestStreak,
  }) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth >= 640
          ? 3
          : constraints.maxWidth >= 420
          ? 2
          : 1;
      final gap = 12.0;
      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
      final metrics = [
        (
          AppStrings.statsReadingTime,
          _formatDuration(summary.totalSeconds),
          AppIcons.clock,
        ),
        (AppStrings.statsSessions, '${summary.sessionCount}', AppIcons.book),
        (
          AppStrings.statsAverageSession,
          _formatDuration(summary.averageSessionSeconds),
          AppIcons.timer,
        ),
        (AppStrings.statsBooksFinished, '$booksFinished', AppIcons.checkCircle),
        if (period != _StatsPeriod.today) ...[
          (
            AppStrings.statsReadingDays,
            '${summary.activeDays}',
            AppIcons.calendar,
          ),
          (
            AppStrings.statsBestDay,
            _formatDuration(summary.bestDaySeconds),
            AppIcons.trending,
          ),
          (AppStrings.statsGoalDays, '${summary.goalDays}', AppIcons.graph),
          (
            AppStrings.statsCurrentStreak,
            AppStrings.statsStreakDays(currentStreak),
            AppIcons.trending,
          ),
          (
            AppStrings.statsLongestStreak,
            AppStrings.statsStreakDays(longestStreak),
            AppIcons.trending,
          ),
        ],
      ];
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final (label, value, icon) in metrics)
            SizedBox(
              width: width,
              child: _MetricCard(label: label, value: value, icon: icon),
            ),
        ],
      );
    },
  );

  Widget _calendarCard(
    BuildContext context,
    Map<DateTime, int> dailyTotals,
    DateTime today,
    DateTime? firstDay,
    _CalendarWindow window,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final localizations = MaterialLocalizations.of(context);
    final firstWeekdayIndex = localizations.firstDayOfWeekIndex;
    final gridStart = window.gridStart;
    final weeks = window.weeks;
    final rangeStart = window.rangeStart;
    final rangeEnd = window.rangeEnd;

    Widget swatch(Color color, {bool bordered = false, bool selected = false}) {
      return Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(3),
          border: selected
              ? Border.all(color: scheme.onSurface, width: 1.4)
              : bordered
              ? Border.all(color: scheme.outlineVariant, width: 0.8)
              : null,
        ),
      );
    }

    final selected = _selectedDay;
    final selectedTotal = selected == null ? 0 : dailyTotals[selected] ?? 0;

    Widget dayCell(int offset) {
      final day = DateTime(
        gridStart.year,
        gridStart.month,
        gridStart.day + offset,
      );
      if (day.isAfter(today) ||
          day.isAfter(rangeEnd) ||
          (rangeStart != null && day.isBefore(rangeStart))) {
        return const SizedBox(width: 16, height: 16);
      }
      final seconds = dailyTotals[day] ?? 0;
      final beforeTracking = firstDay != null && day.isBefore(firstDay);
      final level = readingHeatLevel(seconds);
      final color = beforeTracking
          ? scheme.surfaceContainerLow
          : level == 0
          ? scheme.surfaceContainerHighest.withValues(alpha: 0.55)
          : scheme.primary.withValues(
              alpha: const [0.0, 0.28, 0.48, 0.72, 1.0][level],
            );
      final activity = seconds == 0
          ? AppStrings.statsCalendarNone
          : _formatDuration(seconds);
      final tooltip = '${localizations.formatFullDate(day)}: $activity';
      return M3ETooltip(
        message: tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _selectDay(day),
          child: SizedBox(
            width: 16,
            height: 16,
            child: Center(
              child: swatch(
                color,
                bordered: beforeTracking,
                selected: selected == day,
              ),
            ),
          ),
        ),
      );
    }

    return M3ECard(
      variant: M3ECardVariant.filled,
      borderRadius: BorderRadius.circular(16),
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppStrings.statsCalendarTitle,
              style: _sectionTitleStyle(theme),
            ),
            const SizedBox(height: 2),
            Text(
              AppStrings.statsCalendarHint,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 112,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Column(
                    children: [
                      for (var row = 0; row < 7; row++)
                        SizedBox(
                          width: 24,
                          height: 16,
                          child: Text(
                            localizations.narrowWeekdays[(firstWeekdayIndex +
                                    row) %
                                7],
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                  Expanded(
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemExtent: 16,
                      itemCount: weeks,
                      itemBuilder: (context, week) => Column(
                        children: [
                          for (var row = 0; row < 7; row++)
                            dayCell(week * 7 + row),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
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
                            ? scheme.surfaceContainerHighest.withValues(
                                alpha: 0.55,
                              )
                            : scheme.primary.withValues(
                                alpha: const [
                                  0.0,
                                  0.28,
                                  0.48,
                                  0.72,
                                  1.0,
                                ][level],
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
            ),
            const Divider(),
            if (selected == null)
              Text(
                AppStrings.statsCalendarHint,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              )
            else ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      localizations.formatFullDate(selected),
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  Text(
                    _formatDuration(selectedTotal),
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                selectedTotal <= 0
                    ? AppStrings.statsCalendarNone
                    : AppStrings.statsDaySummary(
                        _formatDuration(selectedTotal),
                        selectedTotal >= _goalForDay(selected) * 60
                            ? AppStrings.statsDayGoalMet
                            : AppStrings.statsDayGoalNotMet,
                      ),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              if (_selectedSessions.isEmpty)
                Text(
                  AppStrings.statsNoSessions,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                )
              else
                for (final session in _selectedSessions)
                  ListTile(
                    leading: const Icon(AppIcons.book, size: 20),
                    title: Text(
                      session.bookTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Text(
                      _formatDuration(session.seconds),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    onTap: widget.onOpenBook == null
                        ? null
                        : () => widget.onOpenBook!(session.bookId),
                  ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _mostReadCard(BuildContext context, List<ReadingBookTotal> books) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final maxSeconds = books.isEmpty ? 0 : books.first.seconds;
    return M3ECard(
      variant: M3ECardVariant.filled,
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
                                child: M3EProgressIndicator.linear(
                                  value: maxSeconds == 0
                                      ? 0
                                      : book.seconds / maxSeconds,
                                  strokeWidth: 4,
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
                          Icon(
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
    return M3ECard(
      variant: M3ECardVariant.filled,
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

  Widget _emptyState(BuildContext context) {
    final theme = Theme.of(context);
    return M3ECard(
      variant: M3ECardVariant.filled,
      borderRadius: BorderRadius.circular(16),
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Column(
            children: [
              Icon(
                AppIcons.graph,
                size: 40,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 12),
              Text(
                AppStrings.statsEmptyTitle,
                style: _sectionTitleStyle(theme),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                AppStrings.statsEmptyBody,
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
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return M3ECard(
      variant: M3ECardVariant.filled,
      borderRadius: BorderRadius.circular(16),
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: theme.colorScheme.primary),
            const SizedBox(height: 12),
            Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

TextStyle? _sectionTitleStyle(ThemeData theme) =>
    theme.textTheme.titleMediumEmphasized;

DateTime? _periodStart(_StatsPeriod period, DateTime now) {
  final today = readingDateOnly(now);
  return switch (period) {
    _StatsPeriod.today => today,
    _StatsPeriod.week => today.subtract(Duration(days: today.weekday - 1)),
    _StatsPeriod.month => DateTime(now.year, now.month),
    _StatsPeriod.year => DateTime(now.year),
    _StatsPeriod.allTime => null,
  };
}

typedef _CalendarWindow = ({
  DateTime gridStart,
  int weeks,
  DateTime? rangeStart,
  DateTime rangeEnd,
});

_CalendarWindow? _calendarWindow(
  _StatsPeriod period,
  DateTime now,
  DateTime today,
  MaterialLocalizations localizations,
) {
  if (period == _StatsPeriod.today) return null;
  final firstWeekdayIndex = localizations.firstDayOfWeekIndex;
  int dayIndex(DateTime day) => day.weekday % 7;
  DateTime weekStart(DateTime day) {
    final daysSince = (dayIndex(day) - firstWeekdayIndex + 7) % 7;
    return DateTime(day.year, day.month, day.day - daysSince);
  }

  int daysBetween(DateTime a, DateTime b) {
    final aUtc = DateTime.utc(a.year, a.month, a.day);
    final bUtc = DateTime.utc(b.year, b.month, b.day);
    return bUtc.difference(aUtc).inDays;
  }

  int weeksBetween(DateTime gridStart, DateTime lastDay) {
    final lastWeekStart = weekStart(lastDay);
    return daysBetween(gridStart, lastWeekStart) ~/ 7 + 1;
  }

  return switch (period) {
    _StatsPeriod.today => null,
    _StatsPeriod.week => () {
      final start = _periodStart(period, now)!;
      final gridStart = weekStart(start);
      return (
        gridStart: gridStart,
        weeks: 1,
        rangeStart: start,
        rangeEnd: today,
      );
    }(),
    _StatsPeriod.month => () {
      final start = DateTime(now.year, now.month);
      final end = DateTime(now.year, now.month + 1, 0);
      final gridStart = weekStart(start);
      return (
        gridStart: gridStart,
        weeks: weeksBetween(gridStart, end),
        rangeStart: start,
        rangeEnd: end,
      );
    }(),
    _StatsPeriod.year => () {
      final start = DateTime(now.year);
      final end = DateTime(now.year, 12, 31);
      final gridStart = weekStart(start);
      return (
        gridStart: gridStart,
        weeks: weeksBetween(gridStart, end),
        rangeStart: start,
        rangeEnd: end,
      );
    }(),
    _StatsPeriod.allTime => () {
      final thisWeekStart = weekStart(today);
      final gridStart = DateTime(
        thisWeekStart.year,
        thisWeekStart.month,
        thisWeekStart.day - 52 * 7,
      );
      return (
        gridStart: gridStart,
        weeks: 53,
        rangeStart: null,
        rangeEnd: today,
      );
    }(),
  };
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
