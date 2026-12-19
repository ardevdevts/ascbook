import 'package:material_ui/material_ui.dart';

import '../../l10n/strings.dart';
import '../library/library_repository.dart';
import 'reading_stats_event.dart';
import '../../core/app_icons.dart';

enum _StatsPeriod { today, week, month, year, allTime }

class ReadingStatsScreen extends StatefulWidget {
  const ReadingStatsScreen({
    super.key,
    required this.repository,
    this.embedded = false,
    this.onOpenBook,
  });

  final LibraryRepository repository;
  final bool embedded;
  final ValueChanged<String>? onOpenBook;

  @override
  State<ReadingStatsScreen> createState() => _ReadingStatsScreenState();
}

class _ReadingStatsScreenState extends State<ReadingStatsScreen> {
  _StatsPeriod _period = _StatsPeriod.week;

  static const _periods = [
    (_StatsPeriod.today, AppStrings.statsToday),
    (_StatsPeriod.week, AppStrings.statsThisWeek),
    (_StatsPeriod.month, AppStrings.statsThisMonth),
    (_StatsPeriod.year, AppStrings.statsThisYear),
    (_StatsPeriod.allTime, AppStrings.statsAllTime),
  ];

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final start = _periodStart(_period, now);
    final today = DateTime(now.year, now.month, now.day);
    final activityStart = today.subtract(const Duration(days: 6));
    final queryStart = start == null
        ? null
        : start.isAfter(activityStart)
        ? activityStart
        : start;
    final events = widget.repository.readingEvents(
      startTime: queryStart == null
          ? null
          : queryStart.toUtc().millisecondsSinceEpoch ~/ 1000,
      endTime: now.toUtc().millisecondsSinceEpoch ~/ 1000,
    );
    final summary = _summarize(events, start: start, end: now);
    final activity = _dailyTotals(events, start: activityStart, end: now);

    final content = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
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
              _metricGrid(summary),
              const SizedBox(height: 16),
              _activityCard(context, activity, today),
              const SizedBox(height: 16),
              if (summary.totalSeconds == 0)
                _emptyState(context)
              else
                _mostReadCard(summary.topBooks),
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

  Widget _metricGrid(_StatsSummary summary) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth >= 760 ? 4 : 2;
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
          AppStrings.statsReadingDays,
          '${summary.activeDays}',
          AppIcons.calendar,
        ),
        (
          AppStrings.statsBestDay,
          _formatDuration(summary.bestDaySeconds),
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

  Widget _activityCard(
    BuildContext context,
    Map<DateTime, int> activity,
    DateTime today,
  ) {
    final theme = Theme.of(context);
    final localizations = MaterialLocalizations.of(context);
    final days = [
      for (var offset = 6; offset >= 0; offset--)
        today.subtract(Duration(days: offset)),
    ];
    final maxSeconds = activity.values.fold<int>(
      0,
      (maximum, seconds) => seconds > maximum ? seconds : maximum,
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppStrings.statsLastSevenDays,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 116,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final day in days)
                    Expanded(
                      child: Tooltip(
                        message: AppStrings.statsDayActivity(
                          localizations.formatFullDate(day),
                          _formatDuration(activity[day] ?? 0),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Column(
                            children: [
                              Expanded(
                                child: Align(
                                  alignment: Alignment.bottomCenter,
                                  child: Container(
                                    width: 22,
                                    height: maxSeconds == 0
                                        ? 3
                                        : 72 *
                                              ((activity[day] ?? 0) /
                                                  maxSeconds),
                                    decoration: BoxDecoration(
                                      color: (activity[day] ?? 0) == 0
                                          ? theme
                                                .colorScheme
                                                .surfaceContainerHighest
                                          : theme.colorScheme.primary,
                                      borderRadius: const BorderRadius.vertical(
                                        top: Radius.circular(4),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                localizations.narrowWeekdays[day.weekday % 7],
                                style: theme.textTheme.labelSmall,
                              ),
                              Text(
                                '${day.day}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mostReadCard(List<_BookReadingTotal> books) {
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

  _StatsSummary _summarize(
    List<ReadingStatsEvent> events, {
    required DateTime? start,
    required DateTime end,
  }) {
    final totalsByDay = _dailyTotals(events, start: start, end: end);
    final secondsByBook = <String, _BookReadingTotal>{};
    final sessionIds = <String>{};
    final lastLegacyEndByBook = <String, int>{};
    var legacySessionCount = 0;
    var totalSeconds = 0;

    for (final event in events) {
      final interval = _eventInterval(event, start: start, end: end);
      if (interval == null) continue;
      final seconds = interval.end.difference(interval.start).inSeconds;
      if (seconds <= 0) continue;
      totalSeconds += seconds;
      final current = secondsByBook[event.bookId];
      secondsByBook[event.bookId] = _BookReadingTotal(
        bookId: event.bookId,
        title: event.bookTitle,
        seconds: (current?.seconds ?? 0) + seconds,
      );
      final sessionId = event.sessionId;
      if (sessionId != null) {
        sessionIds.add(sessionId);
      } else {
        final previousEnd = lastLegacyEndByBook[event.bookId];
        if (previousEnd == null || event.startTime - previousEnd > 180) {
          legacySessionCount++;
        }
        final eventEnd = event.startTime + event.duration;
        if (previousEnd == null || eventEnd > previousEnd) {
          lastLegacyEndByBook[event.bookId] = eventEnd;
        }
      }
    }

    final dayTotals = totalsByDay.values.toList();
    final activeDays = dayTotals.where((seconds) => seconds >= 60).length;
    final bestDaySeconds = dayTotals.fold<int>(
      0,
      (maximum, seconds) => seconds > maximum ? seconds : maximum,
    );
    final topBooks = secondsByBook.values.toList()
      ..sort((a, b) => b.seconds.compareTo(a.seconds));

    return _StatsSummary(
      totalSeconds: totalSeconds,
      sessionCount: sessionIds.length + legacySessionCount,
      activeDays: activeDays,
      bestDaySeconds: bestDaySeconds,
      topBooks: topBooks.take(5).toList(),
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

class _StatsSummary {
  const _StatsSummary({
    required this.totalSeconds,
    required this.sessionCount,
    required this.activeDays,
    required this.bestDaySeconds,
    required this.topBooks,
  });

  final int totalSeconds;
  final int sessionCount;
  final int activeDays;
  final int bestDaySeconds;
  final List<_BookReadingTotal> topBooks;
}

class _BookReadingTotal {
  const _BookReadingTotal({
    required this.bookId,
    required this.title,
    required this.seconds,
  });

  final String bookId;
  final String title;
  final int seconds;
}

({DateTime start, DateTime end})? _eventInterval(
  ReadingStatsEvent event, {
  required DateTime? start,
  required DateTime end,
}) {
  final eventStart = DateTime.fromMillisecondsSinceEpoch(
    event.startTime * 1000,
    isUtc: true,
  ).toLocal();
  final eventEnd = eventStart.add(Duration(seconds: event.duration));
  final clippedStart = start != null && eventStart.isBefore(start)
      ? start
      : eventStart;
  final clippedEnd = eventEnd.isAfter(end) ? end : eventEnd;
  if (!clippedStart.isBefore(clippedEnd)) return null;
  return (start: clippedStart, end: clippedEnd);
}

Map<DateTime, int> _dailyTotals(
  List<ReadingStatsEvent> events, {
  required DateTime? start,
  required DateTime end,
}) {
  final totals = <DateTime, int>{};
  for (final event in events) {
    final interval = _eventInterval(event, start: start, end: end);
    if (interval == null) continue;
    var cursor = interval.start;
    while (cursor.isBefore(interval.end)) {
      final nextDay = DateTime(cursor.year, cursor.month, cursor.day + 1);
      final segmentEnd = interval.end.isBefore(nextDay)
          ? interval.end
          : nextDay;
      final seconds = segmentEnd.difference(cursor).inSeconds;
      if (seconds > 0) {
        final day = DateTime(cursor.year, cursor.month, cursor.day);
        totals[day] = (totals[day] ?? 0) + seconds;
      }
      cursor = segmentEnd;
    }
  }
  return totals;
}

DateTime? _periodStart(_StatsPeriod period, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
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
