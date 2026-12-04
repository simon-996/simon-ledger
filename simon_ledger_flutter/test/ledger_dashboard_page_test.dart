import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/database/database_service.dart';
import 'package:simon_ledger_flutter/core/di/providers.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';
import 'package:simon_ledger_flutter/core/models/person.dart';
import 'package:simon_ledger_flutter/core/models/transaction_record.dart';
import 'package:simon_ledger_flutter/core/utils/transaction_date.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';
import 'package:simon_ledger_flutter/core/widgets/app_components.dart';
import 'package:simon_ledger_flutter/features/ledgers/presentation/screens/ledger_dashboard_page.dart';

void main() {
  testWidgets('long ledger title stays clear of toolbar actions', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = 'title-ledger'
      ..name = '和朋友一起出行的旅行生活账本'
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
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => LedgerDashboardPage(ledger: ledger),
                  ),
                ),
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    final title = find.descendant(
      of: find.byType(AppBar),
      matching: find.text(ledger.name),
    );
    // 64px leading + 144px actions leaves a 102px title slot centered at 155.
    expect(tester.getCenter(title).dx, closeTo(155, 0.5));
    expect(tester.getRect(title).left, greaterThanOrEqualTo(64));
    expect(tester.getRect(title).right, lessThanOrEqualTo(246));
    expect(find.byType(BackButton), findsOneWidget);
    expect(find.byTooltip('刷新'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('duplicate local and remote identities render one person card', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = 'merged-ledger'
      ..name = '合并账本'
      ..baseCurrencyCode = 'CNY'
      ..personUuids = ['self'];
    await database.saveLedger(ledger);
    for (final person in [
      Person()
        ..uuid = 'self:account'
        ..name = '同一人'
        ..isLocalSelf = true
        ..linkedUserUuid = 'user-1',
      Person()
        ..uuid = 'self'
        ..name = '同一人'
        ..isLocalSelf = true
        ..linkedUserUuid = 'user-1'
        ..syncedRemoteUuid = 'remote-1',
      Person()
        ..uuid = 'remote-1'
        ..name = '同一人'
        ..linkedUserUuid = 'user-1',
    ]) {
      await database.savePerson(person);
    }
    for (final (uuid, personUuid) in [
      ('local-expense', 'self'),
      ('remote-expense', 'remote-1'),
    ]) {
      await database.saveTransaction(
        TransactionRecord()
          ..uuid = uuid
          ..ledgerUuid = ledger.uuid
          ..type = 0
          ..amount = 1
          ..currencyCode = 'CNY'
          ..category = '餐饮'
          ..note = ''
          ..personUuids = [personUuid]
          ..createdAt = DateTime(2026, 6, 1, 10),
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
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => LedgerDashboardPage(ledger: ledger),
                  ),
                ),
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    expect(find.text('同一人'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'day totals convert currency and custom drilldown includes late end date',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(const Size(900, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final database = DatabaseService();
      final ledger = Ledger()
        ..uuid = 'foreign-ledger'
        ..name = '外币账本'
        ..baseCurrencyCode = 'USD'
        ..exchangeRateToCNY = 7;
      await database.saveLedger(ledger);
      for (final (id, type, currency, amount, date) in [
        ('usd', 0, 'USD', 2.0, DateTime(2025, 1, 2, 23, 59)),
        ('cny', 0, 'CNY', 7.0, DateTime(2025, 1, 2, 10)),
        ('income', 1, 'USD', 5.0, DateTime(2025, 1, 2, 9)),
        ('outside', 0, 'USD', 9.0, DateTime(2025, 1, 3)),
      ]) {
        await database.saveTransaction(
          TransactionRecord()
            ..uuid = id
            ..ledgerUuid = ledger.uuid
            ..type = type
            ..amount = amount
            ..currencyCode = currency
            ..category = '餐饮'
            ..note = id
            ..createdAt = date,
        );
      }
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(database),
            authTokenProvider.overrideWith((ref) async => null),
          ],
          child: MaterialApp(
            home: LedgerDashboardPage(
              ledger: ledger,
              initialCategory: '餐饮',
              initialTransactionType: 0,
              initialDateRange: TransactionDateRange.custom(
                DateTime(2025, 1, 2),
                DateTime(2025, 1, 2),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('2025年1月2日'), findsOneWidget);
      expect(find.text('支出 CNY 21.00 · 收入 CNY 0.00'), findsOneWidget);
      final heading = find.byKey(const ValueKey('dashboard-summary-heading'));
      expect(
        find.descendant(of: heading, matching: find.text('支出')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: heading, matching: find.text('结余')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('dashboard-summary-amount')),
          matching: find.text('CNY 21.00'),
        ),
        findsOneWidget,
      );
      expect(find.text('outside'), findsNothing);
      expect(find.text('income'), findsNothing);
      expect(find.text('2025-01-02 23:59'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('currency-option-USD')));
      await tester.pumpAndSettle();
      expect(find.text('支出 USD 3.00 · 收入 USD 0.00'), findsOneWidget);
      expect(
        find.descendant(of: heading, matching: find.text('支出')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: heading, matching: find.text('US\$ USD')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('dashboard-summary-amount')),
          matching: find.text('USD 3.00'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('usd'));
      await tester.pumpAndSettle();
      expect(find.text('支出明细'), findsOneWidget);
      expect(find.byTooltip('编辑'), findsOneWidget);
    },
  );
  testWidgets('ledger dashboard filters transactions by search and type', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = 'ledger-1'
      ..name = '旅行账本'
      ..baseCurrencyCode = 'CNY'
      ..personUuids = ['person-1'];
    await database.saveLedger(ledger);
    await database.savePerson(
      Person()
        ..uuid = 'person-1'
        ..name = 'Simon'
        ..avatar = '😎',
    );
    await database.saveTransaction(
      TransactionRecord()
        ..uuid = 'expense-1'
        ..ledgerUuid = ledger.uuid
        ..type = 0
        ..amount = 28
        ..currencyCode = 'CNY'
        ..category = '餐饮'
        ..note = '咖啡'
        ..personUuids = ['person-1']
        ..createdAt = DateTime(2026, 6, 1, 9),
    );
    await database.saveTransaction(
      TransactionRecord()
        ..uuid = 'income-1'
        ..ledgerUuid = ledger.uuid
        ..type = 1
        ..amount = 1200
        ..currencyCode = 'CNY'
        ..category = '工资'
        ..note = '工资到账'
        ..personUuids = ['person-1']
        ..createdAt = DateTime(2026, 6, 2, 10),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(home: LedgerDashboardPage(ledger: ledger)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('咖啡'), findsOneWidget);
    expect(find.text('工资到账'), findsOneWidget);

    expect(
      tester.getTopLeft(find.byType(TextField)).dy,
      lessThan(
        tester
            .getTopLeft(find.byKey(const ValueKey('dashboard-summary-heading')))
            .dy,
      ),
    );
    expect(find.text('6月2日'), findsOneWidget);

    final searchField = find.byType(TextField);
    final scrollView = find.byType(CustomScrollView);
    final searchTop = tester.getTopLeft(searchField).dy;

    expect(
      find.ancestor(of: searchField, matching: find.byType(CustomScrollView)),
      findsNothing,
    );
    expect(
      tester.getTopLeft(scrollView).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(searchField).dy),
    );

    await tester.drag(scrollView, const Offset(0, -260));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(searchField).dy, closeTo(searchTop, 0.1));
    expect(
      tester.getTopLeft(scrollView).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(searchField).dy),
    );
    await tester.drag(scrollView, const Offset(0, 260));
    await tester.pumpAndSettle();

    await tester.binding.setSurfaceSize(const Size(1000, 1100));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('人员结余')).dx, greaterThan(500));
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '咖啡');
    await tester.pumpAndSettle();

    expect(find.text('咖啡'), findsWidgets);
    expect(find.text('工资到账'), findsNothing);

    await tester.tap(find.byTooltip('清除搜索'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('筛选流水'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('收入').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('应用筛选'));
    await tester.pumpAndSettle();

    expect(find.text('工资到账'), findsOneWidget);
    expect(find.text('咖啡'), findsNothing);
    expect(find.text('收入 · CNY'), findsOneWidget);
    final heading = find.byKey(const ValueKey('dashboard-summary-heading'));
    final summaryCard = tester.widget<AppSectionCard>(
      find.ancestor(of: heading, matching: find.byType(AppSectionCard)).first,
    );
    expect(summaryCard.color?.a, 1);
    expect(
      summaryCard.color,
      Theme.of(tester.element(heading)).colorScheme.primaryContainer,
    );
    expect(
      find.descendant(of: heading, matching: find.text('收入')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: heading, matching: find.text('结余')),
      findsNothing,
    );

    await tester.tap(find.byTooltip('筛选流水'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('支出').last);
    await tester.tap(find.text('应用筛选'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: heading, matching: find.text('支出')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('dashboard-summary-amount')),
        matching: find.text('CNY 28.00'),
      ),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField), '不存在的备注');
    await tester.pumpAndSettle();
    expect(find.text('支出 · 搜索：不存在的备注 · CNY'), findsOneWidget);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(find.text('无匹配流水'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '清除筛选').last);
    await tester.pumpAndSettle();
    expect(find.text('工资到账'), findsOneWidget);
    expect(find.text('支出 · CNY'), findsNothing);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 700));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: heading, matching: find.text('结余')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('dashboard-summary-amount')),
        matching: find.text('CNY 1172.00'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('dashboard toolbar stays usable at 280dp and 1.8x text', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = 'narrow-ledger'
      ..name = '窄屏账本'
      ..baseCurrencyCode = 'CNY';
    await database.saveLedger(ledger);
    await database.saveTransaction(
      TransactionRecord()
        ..uuid = 'narrow-expense'
        ..ledgerUuid = ledger.uuid
        ..type = 0
        ..amount = 28
        ..currencyCode = 'CNY'
        ..category = '餐饮'
        ..note = '咖啡'
        ..personUuids = []
        ..createdAt = DateTime(2026, 6, 1, 9),
    );
    await database.saveTransaction(
      TransactionRecord()
        ..uuid = 'narrow-income'
        ..ledgerUuid = ledger.uuid
        ..type = 1
        ..amount = 1200
        ..currencyCode = 'CNY'
        ..category = '工资'
        ..note = '工资到账'
        ..personUuids = []
        ..createdAt = DateTime(2026, 6, 2, 10),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.8)),
            child: child!,
          ),
          home: LedgerDashboardPage(ledger: ledger),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final searchField = find.byType(TextField);
    final filterButton = find.byTooltip('筛选流水');
    expect(searchField, findsOneWidget);
    expect(filterButton, findsOneWidget);
    expect(tester.getSize(filterButton).width, greaterThanOrEqualTo(48));
    expect(tester.getSize(filterButton).height, greaterThanOrEqualTo(48));
    expect(tester.getRect(searchField).right, lessThanOrEqualTo(280));

    final summary = find.byKey(const ValueKey('dashboard-summary-heading'));
    final scrollView = find.byType(CustomScrollView);
    expect(
      tester.getTopLeft(scrollView).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(searchField).dy),
    );
    expect(
      tester.getTopLeft(searchField).dy,
      lessThan(tester.getTopLeft(summary).dy),
    );
    expect(find.ancestor(of: summary, matching: scrollView), findsOneWidget);

    await tester.tap(filterButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('收入').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('应用筛选'));
    await tester.pumpAndSettle();

    final filterSummary = find.text('收入 · CNY');
    expect(filterSummary, findsOneWidget);
    expect(
      tester.getTopLeft(filterSummary).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(searchField).dy),
    );
    expect(
      tester.getBottomLeft(filterSummary).dy,
      lessThanOrEqualTo(tester.getTopLeft(scrollView).dy + 0.1),
    );
    expect(find.text('工资到账'), findsOneWidget);
    expect(find.text('咖啡'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(filterButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('重置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('应用筛选'));
    await tester.pumpAndSettle();
    expect(find.text('咖啡'), findsOneWidget);
    expect(find.text('收入 · CNY'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settlement toggle stacks under its title at 280dp and 1.8x', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = 'narrow-settle-ledger'
      ..name = '窄屏结算'
      ..baseCurrencyCode = 'CNY'
      ..role = 'viewer'
      ..syncedRemoteUuid = 'narrow-settle-remote'
      ..personUuids = ['person-alice', 'person-bob'];
    await database.saveLedger(ledger);
    await database.savePerson(
      Person()
        ..uuid = 'person-alice'
        ..name = 'Alice',
    );
    await database.savePerson(
      Person()
        ..uuid = 'person-bob'
        ..name = 'Bob',
    );
    await database.saveTransaction(
      TransactionRecord()
        ..uuid = 'narrow-advance'
        ..ledgerUuid = ledger.uuid
        ..type = 0
        ..amount = 211
        ..currencyCode = 'CNY'
        ..category = '交通'
        ..note = ''
        ..payerPersonUuid = 'person-bob'
        ..personUuids = ['person-alice']
        ..createdAt = DateTime(2026, 12, 1, 10),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.8)),
            child: child!,
          ),
          home: LedgerDashboardPage(ledger: ledger),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final toggle = find.byKey(const ValueKey('settlement-mode-toggle'));
    await tester.scrollUntilVisible(
      toggle,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    final title = find.text('代付结算');
    expect(title, findsOneWidget);
    expect(tester.getRect(title).right, lessThanOrEqualTo(280));
    expect(tester.getRect(toggle).right, lessThanOrEqualTo(280));
    expect(
      tester.getRect(title).bottom,
      lessThanOrEqualTo(tester.getRect(toggle).top),
      reason: 'title sits above the settlement toggle',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'settlement uses ledger person UUIDs instead of linked accounts',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(const Size(900, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final database = DatabaseService();
      final ledger = Ledger()
        ..uuid = 'settle-ledger'
        ..name = '结清测试'
        ..baseCurrencyCode = 'CNY'
        ..personUuids = ['person-alice', 'person-bob'];
      await database.saveLedger(ledger);
      await database.savePerson(
        Person()
          ..uuid = 'person-alice'
          ..name = 'Alice'
          ..linkedUserUuid = 'user-alice',
      );
      await database.savePerson(
        Person()
          ..uuid = 'person-bob'
          ..name = 'Bob'
          ..linkedUserUuid = 'user-bob',
      );
      await database.saveTransaction(
        TransactionRecord()
          ..uuid = 'advance-1'
          ..ledgerUuid = ledger.uuid
          ..type = 0
          ..amount = 211
          ..currencyCode = 'CNY'
          ..category = '交通'
          ..note = ''
          ..payerPersonUuid = 'person-bob'
          ..personUuids = ['person-alice']
          ..createdAt = DateTime(2026, 12, 1, 10),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(database),
            authTokenProvider.overrideWith((ref) async => null),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: LedgerDashboardPage(ledger: ledger),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('已结清'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('settlement-confirm')));
      await tester.pumpAndSettle();

      final settlement = (await database.getTransactionsForLedger(
        ledger.uuid,
      )).firstWhere((transaction) => transaction.type == 2);
      expect(settlement.payerPersonUuid, 'person-alice');
      expect(settlement.personUuids, ['person-bob']);
      expect(tester.takeException(), isNull);
    },
  );
}
