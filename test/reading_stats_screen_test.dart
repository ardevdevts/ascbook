import 'dart:io';

import 'package:ascbook/core/app_icons.dart';
import 'package:ascbook/core/app_m3e_theme.dart';
import 'package:ascbook/core/db/app_database.dart';
import 'package:ascbook/core/m3_surface.dart';
import 'package:ascbook/features/library/book_record.dart';
import 'package:ascbook/features/library/library_repository.dart';
import 'package:ascbook/features/stats/reading_stats.dart';
import 'package:ascbook/features/stats/reading_stats_screen.dart';
import 'package:ascbook/l10n/strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

Future<void> _settleData(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 500)),
  );
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

String _clippedWeekLabel(
  MaterialLocalizations localizations,
  DateTime weekStart,
  DateTime monthStart,
  DateTime monthEnd,
) {
  final clippedStart = weekStart.isBefore(monthStart) ? monthStart : weekStart;
  final weekEnd = DateTime(weekStart.year, weekStart.month, weekStart.day + 6);
  final clippedEnd = weekEnd.isAfter(monthEnd) ? monthEnd : weekEnd;
  final startLabel = localizations.formatShortMonthDay(clippedStart);
  final endLabel = localizations.formatShortMonthDay(clippedEnd);
  return clippedStart == clippedEnd ? startLabel : '$startLabel – $endLabel';
}

void main() {
  testWidgets('calendar hierarchies open stackable drawers', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final root = Directory.systemTemp.createTempSync('ascbook_stats_ui_');
    addTearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });
    final db = AppDatabase.open(root);
    addTearDown(db.close);
    final repository = LibraryRepository(db);
    repository.insertBook(
      BookRecord(
        id: 'book-1',
        title: 'The Test Book',
        authors: const ['Jane Doe'],
        format: BookFormat.epub,
        fileRelativePath: 'library/book-1.epub',
        originalFileName: 'book-1.epub',
        fileSizeBytes: 1000,
        sha256: 'sha-1',
        addedAt: DateTime.now(),
      ),
    );

    final now = DateTime.now();
    final today = readingDateOnly(now);
    final weekStart = readingWeekStart(today);
    int seconds(DateTime local) => local.toUtc().millisecondsSinceEpoch ~/ 1000;
    repository.recordPageEvent(
      bookId: 'book-1',
      page: 1,
      startTime: seconds(
        DateTime(weekStart.year, weekStart.month, weekStart.day, 8),
      ),
      duration: 30 * 60,
      totalPages: 200,
      sessionId: 'session-start',
    );
    repository.recordPageEvent(
      bookId: 'book-1',
      page: 2,
      startTime: seconds(now.subtract(const Duration(minutes: 50))),
      duration: 45 * 60,
      totalPages: 200,
      sessionId: 'session-today',
    );

    final scheme = ColorScheme.fromSeed(seedColor: Colors.teal);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(colorScheme: scheme, useMaterial3: true),
        home: AppM3ETheme(
          data: M3EThemeData(
            colorScheme: M3EColorScheme.fromColorScheme(scheme),
            typography: M3ETypography.material3(),
          ),
          child: Scaffold(
            body: ReadingStatsScreen(
              repository: repository,
              rootDirectory: root,
              embedded: true,
            ),
          ),
        ),
      ),
    );
    await _settleData(tester);

    final localizations = MaterialLocalizations.of(
      tester.element(find.byType(ReadingStatsScreen).first),
    );

    expect(find.text(AppStrings.statsDay), findsOneWidget);
    expect(find.text(AppStrings.statsWeek), findsOneWidget);
    expect(find.text(AppStrings.statsMonth), findsOneWidget);
    expect(find.text(AppStrings.statsYear), findsOneWidget);
    expect(find.text(AppStrings.statsAllTime), findsOneWidget);
    expect(find.byTooltip(AppStrings.statsPreviousPeriod), findsOneWidget);
    expect(find.byTooltip(AppStrings.statsNextPeriod), findsOneWidget);
    expect(find.text(AppStrings.statsCalendarTitle), findsOneWidget);
    expect(find.text(AppStrings.statsCalendarHint), findsOneWidget);
    expect(find.text(AppStrings.statsLongestStreak), findsOneWidget);
    expect(find.text(AppStrings.statsReadingDays), findsOneWidget);
    expect(tester.takeException(), isNull);

    final weekCard = find.ancestor(
      of: find.text(AppStrings.statsCalendarHint),
      matching: find.byType(AppCard),
    );
    await tester.tap(
      find.descendant(of: weekCard, matching: find.text('${today.day}')),
    );
    await _settleData(tester);

    expect(find.byType(BottomSheet), findsOneWidget);
    final daySheet = find.byType(BottomSheet);
    expect(
      find.descendant(
        of: daySheet,
        matching: find.text(AppStrings.statsCalendarTitle),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: daySheet,
        matching: find.text(AppStrings.statsLongestStreak),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: daySheet,
        matching: find.text(AppStrings.statsMostReadBooks),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: daySheet,
        matching: find.text(AppStrings.statsDailyGoal),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    await tester.tap(
      find.byWidgetPredicate(
        (widget) => widget is AppIcon && identical(widget.icon, AppIcons.close),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(BottomSheet), findsNothing);

    await tester.tap(find.text(AppStrings.statsMonth));
    await _settleData(tester);
    expect(find.text(AppStrings.statsCalendarHintWeek), findsOneWidget);
    expect(find.text(AppStrings.statsCalendarHint), findsNothing);
    final monthStart = DateTime(today.year, today.month);
    final monthEnd = DateTime(today.year, today.month + 1, 0);
    final currentWeekLabel = _clippedWeekLabel(
      localizations,
      readingWeekStart(today),
      monthStart,
      monthEnd,
    );
    expect(find.text(currentWeekLabel), findsOneWidget);
    final monthCalendar = find.ancestor(
      of: find.text(currentWeekLabel),
      matching: find.byType(AppCard),
    );
    expect(
      find.descendant(of: monthCalendar, matching: find.text('${today.day}')),
      findsNothing,
    );

    await tester.ensureVisible(find.text(currentWeekLabel));
    await tester.pump();
    await tester.tap(find.text(currentWeekLabel));
    await _settleData(tester);
    expect(find.byType(BottomSheet), findsOneWidget);
    final weekSheet = find.byType(BottomSheet);
    expect(
      find.descendant(
        of: weekSheet,
        matching: find.text(AppStrings.statsCalendarTitle),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: weekSheet,
        matching: find.text(AppStrings.statsCalendarHint),
      ),
      findsOneWidget,
    );

    final sheetWeekCard = find.ancestor(
      of: find.descendant(
        of: weekSheet,
        matching: find.text(AppStrings.statsCalendarHint),
      ),
      matching: find.byType(AppCard),
    );
    final dayInWeek = find.descendant(
      of: sheetWeekCard,
      matching: find.text('${today.day}'),
    );
    await tester.ensureVisible(dayInWeek);
    await tester.pump();
    await tester.tap(dayInWeek);
    await _settleData(tester);
    expect(find.byType(BottomSheet), findsNWidgets(2));
    final topDaySheet = find.byType(BottomSheet).last;
    expect(
      find.descendant(
        of: topDaySheet,
        matching: find.text(AppStrings.statsMostReadBooks),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: topDaySheet,
        matching: find.text(AppStrings.statsCalendarTitle),
      ),
      findsNothing,
    );

    await tester.tap(
      find.descendant(
        of: topDaySheet,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is AppIcon && identical(widget.icon, AppIcons.close),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text(AppStrings.statsCalendarTitle),
      ),
      findsOneWidget,
    );

    await tester.tap(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is AppIcon && identical(widget.icon, AppIcons.close),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text(AppStrings.statsCalendarHintWeek), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text(AppStrings.statsYear));
    await tester.pump();
    await tester.tap(find.text(AppStrings.statsYear));
    await _settleData(tester);
    expect(find.text(AppStrings.statsCalendarHintMonth), findsOneWidget);
    final monthShortName = localizations
        .formatShortMonthDay(DateTime(today.year, today.month, 1))
        .split(' ')
        .first;
    expect(find.text(monthShortName), findsOneWidget);
    await tester.ensureVisible(find.text(monthShortName));
    await tester.pump();
    await tester.tap(find.text(monthShortName));
    await _settleData(tester);
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text(AppStrings.statsCalendarHintWeek),
      ),
      findsOneWidget,
    );
    await tester.tap(
      find.byWidgetPredicate(
        (widget) => widget is AppIcon && identical(widget.icon, AppIcons.close),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(BottomSheet), findsNothing);

    await tester.ensureVisible(find.text(AppStrings.statsWeek));
    await tester.pump();
    await tester.tap(find.text(AppStrings.statsWeek));
    await _settleData(tester);
    expect(find.text(AppStrings.statsCalendarTitle), findsOneWidget);

    await tester.tap(find.byTooltip(AppStrings.statsPreviousPeriod));
    await tester.pump();
    expect(find.text(AppStrings.statsCalendarTitle), findsOneWidget);
    await _settleData(tester);
    expect(find.text(AppStrings.statsBackToThisWeek), findsOneWidget);

    await tester.tap(find.text(AppStrings.statsBackToThisWeek));
    await _settleData(tester);
    expect(find.text(AppStrings.statsBackToThisWeek), findsNothing);

    await tester.ensureVisible(find.text(AppStrings.statsAllTime));
    await tester.pump();
    await tester.tap(find.text(AppStrings.statsAllTime));
    await _settleData(tester);
    expect(find.text(AppStrings.statsAllTime), findsNWidgets(2));
    expect(find.text(AppStrings.statsCalendarHintYear), findsOneWidget);
    expect(find.byTooltip(AppStrings.statsPreviousPeriod), findsNothing);
    expect(find.byTooltip(AppStrings.statsNextPeriod), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
