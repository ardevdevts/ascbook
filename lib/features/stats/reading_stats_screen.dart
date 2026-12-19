import 'package:material_ui/material_ui.dart';

import '../../core/app_icons.dart';
import '../../l10n/strings.dart';
import '../library/book_record.dart';
import '../library/library_repository.dart';
import '../settings/app_settings.dart';
import 'reading_stats.dart';
import 'reading_stats_event.dart';

enum _StatsPeriod { today, week, month, year, allTime }

class _LibrarySnapshot {
  const _LibrarySnapshot({required this.books, required this.collectionNames});

  final List<BookRecord> books;
  final Map<String, String> collectionNames;
}

class _AllDailySnapshot {
  const _AllDailySnapshot({
    required this.daily,
    required this.firstDay,
    required this.longestStreak,
  });

  final Map<DateTime, int> daily;
  final DateTime? firstDay;
  final int longestStreak;
}

class _StatsSnapshot {
  _StatsSnapshot({
    required this.period,
    required this.today,
    required this.goalKey,
    required this.start,
    required this.end,
    required this.events,
    required this.summary,
    required this.booksFinished,
    required this.breakdownBooks,
  });

  final _StatsPeriod period;
  final DateTime today;
  final String goalKey;
  final DateTime? start;
  final DateTime end;
  final List<ReadingStatsEvent> events;
  final ReadingSummary summary;
  final int booksFinished;
  final List<ReadingBreakdownBook> breakdownBooks;
  final Map<ReadingBreakdownDimension, List<ReadingBreakdownGroup>> breakdowns =
      {};
}

class ReadingStatsScreen extends StatefulWidget {
  const ReadingStatsScreen({
    super.key,
    required this.repository,
    this.settings,
    this.embedded = false,
    this.onOpenBook,
  });

  final LibraryRepository repository;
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

  _LibrarySnapshot? _library;
  _AllDailySnapshot? _allDaily;
  _StatsSnapshot? _snapshot;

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

  @override
  void didUpdateWidget(covariant ReadingStatsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository) {
      _library = null;
      _allDaily = null;
      _snapshot = null;
      _selectedDay = null;
      _selectedSessions = const [];
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings;
    if (settings != null) {
      return ListenableBuilder(
        listenable: settings,
        builder: (context, _) => _buildContent(context),
      );
    }
    return _buildContent(context);
  }

  String _goalKeyFor(AppSettingsController? settings) {
    if (settings == null) return '';
    final buffer = StringBuffer('${settings.dailyGoalMinutes}');
    for (final entry in settings.dailyGoalHistory) {
      buffer.write('|${entry.startMs}:${entry.minutes}');
    }
    return buffer.toString();
  }

  _LibrarySnapshot _loadLibrary() {
    final collectionNames = {
      for (final collection in widget.repository.listCollections())
        collection.id: collection.name,
    };
    return _LibrarySnapshot(
      books: widget.repository.loadBooks(),
      collectionNames: collectionNames,
    );
  }

  _AllDailySnapshot _allDailyFor(int nowSeconds) {
    final cached = _allDaily;
    if (cached != null) return cached;
    final daily = widget.repository.readingDayTotals(endTime: nowSeconds);
    final firstStart = widget.repository.firstReadingEventTime();
    final firstDay = firstStart == null
        ? null
        : readingDateOnly(
            DateTime.fromMillisecondsSinceEpoch(
              firstStart * 1000,
              isUtc: true,
            ).toLocal(),
          );
    return _allDaily = _AllDailySnapshot(
      daily: daily,
      firstDay: firstDay,
      longestStreak: longestReadingStreak(daily),
    );
  }

  _StatsSnapshot _snapshotFor({
    required DateTime now,
    required DateTime today,
    required int nowSeconds,
    required String goalKey,
  }) {
    final cached = _snapshot;
    if (cached != null &&
        cached.period == _period &&
        cached.today == today &&
        cached.goalKey == goalKey) {
      return cached;
    }
    final start = _periodStart(_period, now);
    final startSeconds = start == null
        ? null
        : start.toUtc().millisecondsSinceEpoch ~/ 1000;
    final events = widget.repository.readingEvents(
      startTime: startSeconds,
      endTime: nowSeconds,
    );
    final summary = summarizeReadingEvents(
      events,
      start: start,
      end: now,
      goalMinutesForDay: _goalForDay,
    );
    final finishedIds = widget.repository.finishedBookIds(
      startTime: startSeconds,
      endTime: nowSeconds,
    );
    final library = _library ??= _loadLibrary();
    final breakdownBooks = [
      for (final book in library.books)
        ReadingBreakdownBook(
          bookId: book.id,
          authors: book.authors,
          seriesName: book.seriesName,
          tags: book.tags,
          collections: [
            for (final id in book.collectionIds)
              if (library.collectionNames[id] != null)
                library.collectionNames[id]!,
          ],
          format: book.format.name,
          isFinished: finishedIds.contains(book.id),
        ),
    ];
    return _snapshot = _StatsSnapshot(
      period: _period,
      today: today,
      goalKey: goalKey,
      start: start,
      end: now,
      events: events,
      summary: summary,
      booksFinished: finishedIds.length,
      breakdownBooks: breakdownBooks,
    );
  }

  List<ReadingBreakdownGroup> _breakdownGroups(_StatsSnapshot snapshot) {
    return snapshot.breakdowns.putIfAbsent(
      _dimension,
      () => readingBreakdownGroups(
        snapshot.events,
        books: snapshot.breakdownBooks,
        dimension: _dimension,
        start: snapshot.start,
        end: snapshot.end,
        unknownAuthor: AppStrings.statsUnknownAuthorGroup,
        noSeries: AppStrings.statsNoSeriesGroup,
        untagged: AppStrings.statsUntaggedGroup,
        noCollection: AppStrings.statsNoCollectionGroup,
      ),
    );
  }

  void _selectDay(DateTime day) {
    final selected = readingDateOnly(day);
    final dayStart = selected.toUtc().millisecondsSinceEpoch ~/ 1000;
    final nextDay = DateTime(selected.year, selected.month, selected.day + 1);
    final dayEnd = nextDay.toUtc().millisecondsSinceEpoch ~/ 1000;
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

  Widget _buildContent(BuildContext context) {
    final now = DateTime.now();
    final today = readingDateOnly(now);
    final nowSeconds = now.toUtc().millisecondsSinceEpoch ~/ 1000;
    final goalKey = _goalKeyFor(widget.settings);
    final snapshot = _snapshotFor(
      now: now,
      today: today,
      nowSeconds: nowSeconds,
      goalKey: goalKey,
    );
    final allDaily = _allDailyFor(nowSeconds);
    final todaySeconds = allDaily.daily[today] ?? 0;
    final groups = _breakdownGroups(snapshot);

    final content = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final (period, label) in _periods) ...[
                      if (period != _periods.first.$1) const SizedBox(width: 8),
                      ChoiceChip(
                        label: Text(label),
                        selected: _period == period,
                        onSelected: (_) => setState(() => _period = period),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _goalCard(context, todaySeconds, _goalForDay(today)),
              const SizedBox(height: 12),
              _metricGrid(
                context,
                snapshot.summary,
                booksFinished: snapshot.booksFinished,
                currentStreak: currentReadingStreak(allDaily.daily, today),
                longestStreak: allDaily.longestStreak,
              ),
              const SizedBox(height: 6),
              Text(
                AppStrings.statsStreakRule,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              if (snapshot.summary.totalSeconds == 0) ...[
                _emptyState(context),
                const SizedBox(height: 16),
              ] else ...[
                _mostReadCard(context, snapshot.summary.topBooks),
                const SizedBox(height: 16),
              ],
              _breakdownCard(context, groups),
              const SizedBox(height: 16),
              _calendarCard(context, allDaily.daily, today, allDaily.firstDay),
            ],
          ),
        ),
      ),
    );

    if (widget.embedded) return content;
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.statistics)),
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
    return Card(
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
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                Text(
                  '${_formatDuration(todaySeconds)} / '
                  '${AppStrings.statsGoalMinutes(goalMinutes)}',
                  style: theme.textTheme.labelLarge,
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: progress, minHeight: 6),
            ),
            const SizedBox(height: 8),
            Text(
              met
                  ? AppStrings.statsGoalMet
                  : AppStrings.statsGoalRemaining(_formatDuration(remaining)),
              style: theme.textTheme.bodySmall?.copyWith(
                color: met ? scheme.primary : scheme.onSurfaceVariant,
                fontWeight: met ? FontWeight.w600 : null,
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
    required int booksFinished,
    required int currentStreak,
    required int longestStreak,
  }) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth >= 760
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
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final localizations = MaterialLocalizations.of(context);
    const weeks = 53;
    final firstWeekdayIndex = localizations.firstDayOfWeekIndex;
    int dayIndex(DateTime day) => day.weekday % 7;
    final daysSinceWeekStart = (dayIndex(today) - firstWeekdayIndex + 7) % 7;
    final thisWeekStart = today.subtract(Duration(days: daysSinceWeekStart));
    final gridStart = thisWeekStart.subtract(
      const Duration(days: (weeks - 1) * 7),
    );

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

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppStrings.statsCalendarTitle,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 2),
            Text(
              AppStrings.statsCalendarHint,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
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
                  Row(
                    children: [
                      for (var week = 0; week < weeks; week++)
                        Column(
                          children: [
                            for (var row = 0; row < 7; row++) ...[
                              Builder(
                                builder: (context) {
                                  final day = gridStart.add(
                                    Duration(days: week * 7 + row),
                                  );
                                  if (day.isAfter(today)) {
                                    return const SizedBox(
                                      width: 16,
                                      height: 16,
                                    );
                                  }
                                  final seconds = dailyTotals[day] ?? 0;
                                  final beforeTracking =
                                      firstDay != null &&
                                      day.isBefore(firstDay);
                                  final level = readingHeatLevel(seconds);
                                  final color = beforeTracking
                                      ? scheme.surfaceContainerLow
                                      : level == 0
                                      ? scheme.surfaceContainerHighest
                                            .withValues(alpha: 0.55)
                                      : scheme.primary.withValues(
                                          alpha: const [
                                            0.0,
                                            0.28,
                                            0.48,
                                            0.72,
                                            1.0,
                                          ][level],
                                        );
                                  final activity = seconds == 0
                                      ? AppStrings.statsCalendarNone
                                      : _formatDuration(seconds);
                                  final tooltip =
                                      '${localizations.formatFullDate(day)}: '
                                      '$activity';
                                  return Tooltip(
                                    message: tooltip,
                                    waitDuration: const Duration(
                                      milliseconds: 400,
                                    ),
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
                                },
                              ),
                            ],
                          ],
                        ),
                    ],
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
            const Divider(height: 24),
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
                    style: theme.textTheme.labelLarge,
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
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    leading: const Icon(AppIcons.book, size: 18),
                    title: Text(
                      session.bookTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Text(
                      _formatDuration(session.seconds),
                      style: theme.textTheme.labelMedium,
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
    final maxSeconds = books.isEmpty ? 0 : books.first.seconds;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppStrings.statsMostReadBooks,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            for (final book in books) ...[
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: widget.onOpenBook == null
                    ? null
                    : () => widget.onOpenBook!(book.bookId),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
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
                              style: theme.textTheme.bodyMedium,
                            ),
                            const SizedBox(height: 6),
                            LinearProgressIndicator(
                              value: maxSeconds == 0
                                  ? 0
                                  : book.seconds / maxSeconds,
                              minHeight: 3,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Text(
                        _formatDuration(book.seconds),
                        style: theme.textTheme.labelMedium,
                      ),
                      if (widget.onOpenBook != null) ...[
                        const SizedBox(width: 4),
                        Icon(
                          AppIcons.chevronRight,
                          size: 16,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ],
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppStrings.statsBreakdownTitle,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final (dimension, label) in _dimensions) ...[
                    if (dimension != _dimensions.first.$1)
                      const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text(label),
                      selected: _dimension == dimension,
                      onSelected: (_) => setState(() => _dimension = dimension),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (groups.isEmpty)
              Text(
                AppStrings.statsBreakdownEmpty,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              )
            else ...[
              for (final group in groups) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              group.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${AppStrings.statsBooksFinishedShort(group.booksFinished)} · '
                              '${AppStrings.statsPaceRefPages(group.referencePagesPerHour.round())}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        _formatDuration(group.seconds),
                        style: theme.textTheme.labelMedium,
                      ),
                    ],
                  ),
                ),
                Divider(
                  height: 1,
                  thickness: 0.6,
                  color: scheme.outlineVariant,
                ),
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
          ],
        ),
      ),
    );
  }

  Widget _emptyState(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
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
                style: theme.textTheme.titleMedium,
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: theme.colorScheme.primary),
            const SizedBox(height: 12),
            Text(value, style: theme.textTheme.headlineSmall),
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
