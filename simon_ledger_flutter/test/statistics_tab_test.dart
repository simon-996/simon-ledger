import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/database/database_service.dart';
import 'package:simon_ledger_flutter/core/di/providers.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';
import 'package:simon_ledger_flutter/core/models/person.dart';
import 'package:simon_ledger_flutter/core/models/transaction_record.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';
import 'package:simon_ledger_flutter/core/utils/transaction_date.dart';
import 'package:simon_ledger_flutter/core/widgets/app_components.dart';
import 'package:simon_ledger_flutter/features/statistics/presentation/widgets/statistics_tab.dart';
import 'package:simon_ledger_flutter/features/statistics/presentation/widgets/statistics_date_preference.dart';
import 'package:simon_ledger_flutter/features/transactions/presentation/widgets/transaction_form_components.dart';

void main() {
  testWidgets(
    'monthly trend aggregates through today and default headers hide internal codes',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final database = DatabaseService();
      final now = DateTime.now();
      // On the first day of a month the current-month range contains only today;
      // the single-day case intentionally renders no one-point trend canvas.
      if (now.day == 1) return;
      final ledger = Ledger()
        ..uuid = 'trend-ledger'
        ..name = '趋势账本'
        ..baseCurrencyCode = 'CNY';
      await database.saveLedger(ledger);
      await database.saveTransaction(
        TransactionRecord()
          ..uuid = 'today-record'
          ..ledgerUuid = ledger.uuid
          ..category = '餐饮'
          ..note = '今天'
          ..type = 0
          ..amount = 20
          ..currencyCode = 'CNY'
          ..createdAt = now,
      );
      await database.saveTransaction(
        TransactionRecord()
          ..uuid = 'yesterday-record'
          ..ledgerUuid = ledger.uuid
          ..category = '餐饮'
          ..note = '昨天'
          ..type = 0
          ..amount = 10
          ..currencyCode = 'CNY'
          ..createdAt = now.subtract(const Duration(days: 1)),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(database),
            authTokenProvider.overrideWith((ref) async => null),
          ],
          child: MaterialApp(
            home: Scaffold(body: StatisticsTab(ledgers: [ledger])),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final chart = tester.widget<BarChart>(find.byType(BarChart));
      expect(chart.data.barGroups.single.barRods.single.toY, 30);
      expect(find.text('12月'), findsWidgets);
      expect(find.text(ledger.displayCode), findsNothing);
    },
  );
  testWidgets('replacing the selected ledger restores its own calendar month', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    final first = Ledger()
      ..uuid = 'first-calendar'
      ..name = '账本一'
      ..baseCurrencyCode = 'CNY';
    final second = Ledger()
      ..uuid = 'second-calendar'
      ..name = '账本二'
      ..baseCurrencyCode = 'CNY';
    await database.saveLedger(first);
    await database.saveLedger(second);
    await StatisticsDatePreference(
      month: DateTime(2024, 2),
      mode: 'month',
    ).write(first.uuid);
    await StatisticsDatePreference(
      month: DateTime(2025, 7),
      mode: 'month',
    ).write(second.uuid);
    Widget app(List<Ledger> ledgers) => ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(database),
        authTokenProvider.overrideWith((ref) async => null),
      ],
      child: MaterialApp(
        home: Scaffold(body: StatisticsTab(ledgers: ledgers)),
      ),
    );
    await tester.pumpWidget(app([first, second]));
    await tester.pumpAndSettle();
    expect(find.text('2024年2月'), findsOneWidget);
    await tester.pumpWidget(app([second]));
    await tester.pumpAndSettle();
    expect(find.text('2025年7月'), findsOneWidget);
    expect(find.text('2024年2月'), findsNothing);
  });
  testWidgets('statistics keeps the restored range across calendar drilldown', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(900, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final database = DatabaseService();
    final now = DateTime.now();
    final previous = DateTime(now.year, now.month - 1);
    final ledger = Ledger()
      ..uuid = 'drilldown-ledger'
      ..name = '分类账本'
      ..baseCurrencyCode = 'CNY';
    await database.saveLedger(ledger);
    await StatisticsDatePreference(
      month: previous,
      mode: 'month',
    ).write(ledger.uuid);
    for (final (id, category, monthOffset) in [
      ('a', '餐饮', -1),
      ('b', '交通', -1),
      ('c', '餐饮', 0),
    ]) {
      await database.saveTransaction(
        TransactionRecord()
          ..uuid = id
          ..ledgerUuid = ledger.uuid
          ..amount = 20
          ..type = 0
          ..currencyCode = 'CNY'
          ..category = category
          ..note = '记录$id'
          ..createdAt = DateTime(now.year, now.month + monthOffset, 5),
      );
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(body: StatisticsTab(ledgers: [ledger])),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('${previous.year}年${previous.month}月'), findsOneWidget);
    expect(find.byTooltip('上个月'), findsNothing);
    expect(find.byTooltip('下个月'), findsNothing);
    expect(
      find.byKey(const ValueKey('statistics-custom-date')),
      findsOneWidget,
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('statistics-category-餐饮')),
    );
    await tester.tap(find.byKey(const ValueKey('statistics-category-餐饮')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('筛选流水'), findsOneWidget);
    await tester.drag(
      find.byType(CustomScrollView).last,
      const Offset(0, -500),
    );
    await tester.pumpAndSettle();
    expect(find.text('记录a'), findsOneWidget);
    expect(find.text('记录b'), findsNothing);
    expect(find.text('记录c'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('${previous.year}年${previous.month}月'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('statistics-summary-card')),
      findsOneWidget,
    );
  });
  testWidgets(
    'statistics filters stay complete before a ledger preference loads',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(const Size(360, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final database = DatabaseService();
      final ledger = Ledger()
        ..uuid = 'stats-ledger'
        ..name = '旅行账本'
        ..baseCurrencyCode = 'CNY';
      await database.saveLedger(ledger);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(database),
            authTokenProvider.overrideWith((ref) async => null),
          ],
          child: MaterialApp(
            home: Scaffold(body: StatisticsTab(ledgers: [ledger])),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      expect(find.text('正在准备统计'), findsNothing);
      expect(find.text('旅行账本'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('statistics-filter-scroll')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('statistics-custom-date')),
        findsOneWidget,
      );
      expect(find.text('近7天'), findsOneWidget);
      expect(find.text('本月'), findsOneWidget);
      expect(find.text('本年'), findsOneWidget);
      expect(find.text('全部'), findsOneWidget);
      final timeFilterTop = tester.getTopLeft(find.text('近7天')).dy;
      expect(
        tester.getTopLeft(find.text('本月')).dy,
        moreOrLessEquals(timeFilterTop),
      );
      expect(
        tester.getTopLeft(find.text('本年')).dy,
        moreOrLessEquals(timeFilterTop),
      );
      expect(
        tester.getTopLeft(find.text('全部')).dy,
        moreOrLessEquals(timeFilterTop),
      );
      for (final filter in ['week', 'month', 'year', 'all']) {
        final chip = find.byKey(ValueKey('statistics-time-filter-$filter'));
        expect(chip, findsOneWidget);
        expect(
          tester.getSize(chip).height,
          greaterThanOrEqualTo(AppLayout.minTapTarget),
          reason: '$filter keeps a 48dp tap target',
        );
        final decoration =
            tester
                    .widget<AnimatedContainer>(
                      find.descendant(
                        of: chip,
                        matching: find.byType(AnimatedContainer),
                      ),
                    )
                    .decoration!
                as BoxDecoration;
        expect(decoration.borderRadius, AppBorderRadius.pill);
      }
      final now = DateTime.now();
      expect(find.text('${now.year}年${now.month}月'), findsOneWidget);
      final customButtonSize = tester.getSize(
        find.byKey(const ValueKey('statistics-custom-date')),
      );
      expect(customButtonSize.width, greaterThanOrEqualTo(48));
      expect(customButtonSize.height, greaterThanOrEqualTo(48));
    },
  );

  testWidgets('statistics time filters fit a 280dp screen', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(280, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = 'narrow-stats-ledger'
      ..name = '旅行账本'
      ..baseCurrencyCode = 'CNY';
    await database.saveLedger(ledger);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(body: StatisticsTab(ledgers: [ledger])),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    expect(tester.takeException(), isNull);
    for (final label in ['近7天', '本月', '本年', '全部']) {
      expect(find.text(label), findsOneWidget);
    }
  });

  testWidgets('statistics segmented controls keep 48dp hit targets', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = 'segmented-ledger'
      ..name = '旅行账本'
      ..baseCurrencyCode = 'CNY'
      ..personUuids = ['p1', 'p2'];
    await database.saveLedger(ledger);
    for (final (uuid, name) in [('p1', 'Simon'), ('p2', 'Nora')]) {
      await database.savePerson(
        Person()
          ..uuid = uuid
          ..name = name,
      );
    }
    await database.saveTransaction(
      TransactionRecord()
        ..uuid = 'seg-expense-1'
        ..ledgerUuid = ledger.uuid
        ..type = 0
        ..amount = 30
        ..currencyCode = 'CNY'
        ..category = '餐饮'
        ..note = ''
        ..payerPersonUuid = 'p1'
        ..personUuids = ['p1', 'p2']
        ..createdAt = DateTime.now(),
    );
    await database.saveTransaction(
      TransactionRecord()
        ..uuid = 'seg-expense-2'
        ..ledgerUuid = ledger.uuid
        ..type = 0
        ..amount = 10
        ..currencyCode = 'CNY'
        ..category = '交通'
        ..note = ''
        ..payerPersonUuid = 'p2'
        ..personUuids = ['p1', 'p2']
        ..createdAt = DateTime.now(),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(body: StatisticsTab(ledgers: [ledger])),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final ledgerSelector = find
        .ancestor(of: find.text('旅行账本'), matching: find.byType(InkWell))
        .first;
    expect(
      tester.getSize(ledgerSelector).height,
      greaterThanOrEqualTo(AppLayout.minTapTarget),
    );

    final settlementToggle = find.byKey(
      const ValueKey('statistics-settlement-mode'),
    );
    expect(settlementToggle, findsOneWidget);
    expect(
      tester.getSize(settlementToggle).height,
      greaterThanOrEqualTo(AppLayout.minTapTarget),
    );
    final settlementRect = tester.getRect(settlementToggle);
    await tester.tapAt(settlementRect.centerRight - const Offset(2, 0));
    await tester.pumpAndSettle();

    final typeSelector = find.byType(TransactionTypeSelector);
    expect(typeSelector, findsOneWidget);
    expect(
      tester.getSize(typeSelector).height,
      greaterThanOrEqualTo(AppLayout.minTapTarget),
    );
    final incomeOption = find.byKey(
      const ValueKey('transaction-type-option-1'),
    );
    expect(
      tester.getSize(incomeOption).height,
      greaterThanOrEqualTo(AppLayout.minTapTarget),
    );
    final optionDecoration =
        tester.widget<AnimatedContainer>(incomeOption).decoration!
            as BoxDecoration;
    expect(optionDecoration.borderRadius, AppBorderRadius.pill);
    await tester.tap(incomeOption);
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(incomeOption).flagsCollection.isSelected,
      Tristate.isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('statistics stays usable at 280dp and 1.8x in both themes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = 'matrix-stats-ledger'
      ..name = '旅行账本'
      ..baseCurrencyCode = 'CNY';
    await database.saveLedger(ledger);
    await database.saveTransaction(
      TransactionRecord()
        ..uuid = 'matrix-stats-tx'
        ..ledgerUuid = ledger.uuid
        ..type = 0
        ..amount = 28
        ..currencyCode = 'CNY'
        ..category = '餐饮'
        ..note = ''
        ..createdAt = DateTime.now(),
    );

    for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(database),
            authTokenProvider.overrideWith((ref) async => null),
          ],
          child: MaterialApp(
            theme: theme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.8)),
              child: child!,
            ),
            home: Scaffold(body: StatisticsTab(ledgers: [ledger])),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      for (final label in ['近7天', '本月', '本年', '全部']) {
        expect(find.text(label), findsOneWidget);
      }
      final customButton = find.byKey(const ValueKey('statistics-custom-date'));
      expect(customButton, findsOneWidget);
      expect(tester.getSize(customButton).width, greaterThanOrEqualTo(48));
      expect(tester.getSize(customButton).height, greaterThanOrEqualTo(48));
      expect(tester.getRect(find.text('近7天')).right, lessThanOrEqualTo(280));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('statistics summary uses a white Apple surface', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = 'stats-ledger'
      ..name = '旅行账本'
      ..baseCurrencyCode = 'CNY';
    await database.saveLedger(ledger);
    await database.saveTransaction(
      TransactionRecord()
        ..uuid = 'stats-tx'
        ..ledgerUuid = ledger.uuid
        ..type = 0
        ..amount = 28
        ..currencyCode = 'CNY'
        ..category = '餐饮'
        ..note = ''
        ..createdAt = DateTime.now(),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(body: StatisticsTab(ledgers: [ledger])),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final summaryCard = tester.widget<AppSectionCard>(
      find.byKey(const ValueKey('statistics-summary-card')),
    );

    expect(summaryCard.color, isNull);
    expect(summaryCard.borderColor, isNull);
  });

  testWidgets('statistics summary follows bookkeeping transaction colors', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = 'stats-ledger'
      ..name = '旅行账本'
      ..baseCurrencyCode = 'CNY';
    await database.saveLedger(ledger);
    await database.saveTransaction(
      TransactionRecord()
        ..uuid = 'expense-tx'
        ..ledgerUuid = ledger.uuid
        ..type = 0
        ..amount = 28
        ..currencyCode = 'CNY'
        ..category = '餐饮'
        ..note = ''
        ..createdAt = DateTime.now(),
    );
    await database.saveTransaction(
      TransactionRecord()
        ..uuid = 'income-tx'
        ..ledgerUuid = ledger.uuid
        ..type = 1
        ..amount = 100
        ..currencyCode = 'CNY'
        ..category = '工资'
        ..note = ''
        ..createdAt = DateTime.now(),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(body: StatisticsTab(ledgers: [ledger])),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(
      tester
          .widget<Icon>(
            find
                .descendant(
                  of: find.byKey(const ValueKey('statistics-summary-card')),
                  matching: find.byIcon(Icons.trending_down_rounded),
                )
                .first,
          )
          .color,
      AppColors.light.expense,
    );

    await tester.tap(find.text('收入'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(
      tester
          .widget<Icon>(
            find
                .descendant(
                  of: find.byKey(const ValueKey('statistics-summary-card')),
                  matching: find.byIcon(Icons.trending_up_rounded),
                )
                .first,
          )
          .color,
      AppColors.light.income,
    );
  });

  testWidgets('single-day statistics avoids a one-point trend canvas', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = 'single-day-stats-ledger'
      ..name = '单日账本'
      ..baseCurrencyCode = 'CNY';
    await database.saveLedger(ledger);
    await database.saveTransaction(
      TransactionRecord()
        ..uuid = 'single-day-record'
        ..ledgerUuid = ledger.uuid
        ..category = '餐饮'
        ..note = ''
        ..type = 0
        ..amount = 12.34
        ..currencyCode = 'CNY'
        ..createdAt = DateTime.now(),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(body: StatisticsTab(ledgers: [ledger])),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(BarChart), findsNothing);
    expect(find.text('再记一天，就能看到每日趋势。'), findsOneWidget);
  });

  testWidgets('empty statistics hides the empty trend canvas', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = 'empty-stats-ledger'
      ..name = '空账本'
      ..baseCurrencyCode = 'CNY';
    await database.saveLedger(ledger);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(body: StatisticsTab(ledgers: [ledger])),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(BarChart), findsNothing);
    final now = DateTime.now();
    expect(find.text('${now.year}年${now.month}月 · 统计币种'), findsOneWidget);
    expect(find.text('¥ CNY'), findsOneWidget);
    expect(find.text('这个时间段没有记录'), findsOneWidget);
  });

  testWidgets('the single calendar action opens the date range picker', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = 'picker-stats-ledger'
      ..name = '日期账本'
      ..baseCurrencyCode = 'CNY';
    await database.saveLedger(ledger);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(body: StatisticsTab(ledgers: [ledger])),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('statistics-custom-date')));
    await tester.pumpAndSettle();

    expect(find.text('选择日期范围（含起止日）'), findsOneWidget);
    expect(find.text('应用'), findsOneWidget);
  });

  testWidgets('custom range preference keeps its plain text label', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    final now = DateTime.now();
    final start = DateTime(now.year, now.month - 1, 1);
    final end = DateTime(now.year, now.month, 0);
    final ledger = Ledger()
      ..uuid = 'custom-range-ledger'
      ..name = '自定义范围'
      ..baseCurrencyCode = 'CNY';
    await database.saveLedger(ledger);
    await database.saveTransaction(
      TransactionRecord()
        ..uuid = 'custom-a'
        ..ledgerUuid = ledger.uuid
        ..amount = 88
        ..type = 0
        ..currencyCode = 'CNY'
        ..category = '餐饮'
        ..note = '范围内的记录'
        ..createdAt = DateTime(start.year, start.month, 8),
    );
    await StatisticsDatePreference(
      month: now,
      mode: 'custom',
      custom: TransactionDateRange.custom(start, end),
    ).write(ledger.uuid);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(body: StatisticsTab(ledgers: [ledger])),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        '${start.year}/${start.month}/${start.day} – '
        '${end.year}/${end.month}/${end.day}',
      ),
      findsWidgets,
    );
    expect(find.text('全部'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('360x640 at 1.5x text keeps the filter usable', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = 'large-text-stats'
      ..name = '很长很长的账本名称用于验证截断'
      ..baseCurrencyCode = 'CNY';
    await database.saveLedger(ledger);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          builder: (context, child) {
            return MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            );
          },
          home: Scaffold(body: StatisticsTab(ledgers: [ledger])),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('近7天'), findsOneWidget);
    expect(find.text('本月'), findsOneWidget);
    expect(find.text('本年'), findsOneWidget);
    expect(find.text('全部'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('statistics-custom-date')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
