import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/database/database_service.dart';
import 'package:simon_ledger_flutter/core/di/providers.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';
import 'package:simon_ledger_flutter/core/models/person.dart';
import 'package:simon_ledger_flutter/core/models/transaction_record.dart';
import 'package:simon_ledger_flutter/features/ledgers/presentation/screens/ledger_dashboard_page.dart';
import 'package:simon_ledger_flutter/features/transactions/presentation/widgets/edit_transaction_sheet.dart';
import 'package:simon_ledger_flutter/features/transactions/presentation/widgets/transaction_detail_sheet.dart';
import 'package:simon_ledger_flutter/features/ledgers/presentation/widgets/create_ledger_sheet.dart';

void main() {
  testWidgets('transaction detail shows the actual canonical cent remainder', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final ledger = Ledger()
      ..uuid = 'detail-cents'
      ..name = '分摊'
      ..baseCurrencyCode = 'CNY';
    final people = [
      Person()
        ..uuid = 'a'
        ..name = 'A'
        ..avatar = 'A'
        ..syncedRemoteUuid = 'z',
      Person()
        ..uuid = 'b'
        ..name = 'B'
        ..avatar = 'B'
        ..syncedRemoteUuid = 'a',
      Person()
        ..uuid = 'c'
        ..name = 'C'
        ..avatar = 'C'
        ..syncedRemoteUuid = 'm',
    ];
    final transaction = TransactionRecord()
      ..uuid = 'split-cents'
      ..ledgerUuid = ledger.uuid
      ..amount = 100
      ..currencyCode = 'CNY'
      ..category = '餐饮'
      ..note = ''
      ..personUuids = ['a', 'b', 'c']
      ..createdAt = DateTime(2026);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: TransactionDetailSheet(
              transaction: transaction,
              peoplePool: people,
              ledger: ledger,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('CNY 33.34'), findsOneWidget);
    expect(find.text('CNY 33.33'), findsNWidgets(2));
  });

  testWidgets(
    'offline cloud editor can edit own transaction with local account only',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'auth_token_name': 'Bearer',
        'auth_token_value': 'offline-token',
        'auth_account_uuid': 'editor-account',
      });
      await tester.binding.setSurfaceSize(const Size(900, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final ledger = Ledger()
        ..uuid = '11111111-1111-1111-1111-111111111111'
        ..name = '共享账本'
        ..baseCurrencyCode = 'CNY'
        ..role = 'editor'
        ..memberCount = 2
        ..cloudPolicy = LedgerCloudPolicy.cloudManaged
        ..syncedRemoteUuid = '11111111-1111-1111-1111-111111111111';
      final person = Person()
        ..uuid = 'person-a'
        ..name = '小王'
        ..avatar = '王';
      final transaction = TransactionRecord()
        ..uuid = 'own-record'
        ..ledgerUuid = ledger.uuid
        ..amount = 10
        ..currencyCode = 'CNY'
        ..category = '餐饮'
        ..note = ''
        ..personUuids = ['person-a']
        ..createdByUserUuid = 'editor-account'
        ..createdAt = DateTime(2026);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: TransactionDetailSheet(
                transaction: transaction,
                peoplePool: [person],
                ledger: ledger,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('编辑'), findsOneWidget);
      expect(find.byTooltip('删除'), findsOneWidget);
    },
  );

  testWidgets(
    'legacy pending cloud editor can edit own null-creator transaction',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'auth_token_name': 'Bearer',
        'auth_token_value': 'offline-token',
        'auth_account_uuid': 'editor-account',
      });
      await tester.binding.setSurfaceSize(const Size(900, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final ledger = Ledger()
        ..uuid = '11111111-1111-1111-1111-111111111111'
        ..name = '共享账本'
        ..baseCurrencyCode = 'CNY'
        ..role = 'editor'
        ..memberCount = 2
        ..cloudPolicy = LedgerCloudPolicy.cloudManaged
        ..syncedRemoteUuid = '11111111-1111-1111-1111-111111111111';
      final person = Person()
        ..uuid = 'person-a'
        ..name = '小王'
        ..avatar = '王';
      final transaction = TransactionRecord()
        ..uuid = 'legacy-pending-record'
        ..ledgerUuid = ledger.uuid
        ..amount = 10
        ..currencyCode = 'CNY'
        ..category = '餐饮'
        ..note = ''
        ..personUuids = ['person-a']
        ..pendingSync = true
        ..localAccountUuid = 'editor-account'
        ..createdAt = DateTime(2026);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: TransactionDetailSheet(
                transaction: transaction,
                peoplePool: [person],
                ledger: ledger,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('编辑'), findsOneWidget);
      expect(find.byTooltip('删除'), findsOneWidget);
    },
  );

  for (final (currency, amount) in [('USD', 100.0), ('CNY', 1e14)]) {
    testWidgets(
      'unavailable conversion preserves raw $currency records and editing',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        await tester.binding.setSurfaceSize(const Size(900, 1400));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final database = DatabaseService();
        final ledger = Ledger()
          ..uuid = 'legacy-currency'
          ..name = '旧账本'
          ..baseCurrencyCode = 'EUR'
          ..exchangeRateToCNY = 8;
        await database.saveLedger(ledger);
        await database.savePerson(
          Person()
            ..uuid = 'a'
            ..name = '小王'
            ..avatar = '王',
        );
        await database.saveTransaction(
          TransactionRecord()
            ..uuid = 'raw-record'
            ..ledgerUuid = ledger.uuid
            ..amount = amount
            ..currencyCode = currency
            ..category = '餐饮'
            ..note = '旧原币记录'
            ..personUuids = ['a']
            ..createdAt = DateTime(2026),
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
        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const ValueKey('ledger-conversion-warning')),
          findsOneWidget,
        );
        expect(find.text('旧原币记录'), findsOneWidget);
        await tester.tap(find.text('旧原币记录'));
        await tester.pumpAndSettle();
        expect(find.text('支出明细'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byTooltip('编辑'));
        await tester.pumpAndSettle();
        expect(find.byType(EditTransactionSheet), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('exploring an unused currency does not create a required rate', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    CreateLedgerResult? result;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(DatabaseService()),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await showModalBottomSheet<CreateLedgerResult>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => const CreateLedgerSheet(),
                  );
                },
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '旅行');
    await tester.tap(find.text('¥ CNY · 人民币'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('US\$ USD · 美元').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('US\$ USD · 美元'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('€ EUR · 欧元').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('ledger-exchange-rate-input')),
      '8',
    );
    await tester.tap(find.text('创建账本'));
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(result!.currencyRatesToCny, {'CNY': 1, 'EUR': 8});
  });

  testWidgets(
    'base change preserves old manual rates and requires a new rate',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final ledger = Ledger()
        ..uuid = 'rate-edit'
        ..name = '旅行'
        ..baseCurrencyCode = 'USD'
        ..exchangeRateToCNY = 7;
      CreateLedgerResult? result;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(DatabaseService()),
            authTokenProvider.overrideWith((ref) async => null),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async {
                    result = await showModalBottomSheet<CreateLedgerResult>(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => CreateLedgerSheet(existingLedger: ledger),
                    );
                  },
                  child: const Text('打开'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('US\$ USD · 美元'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('€ EUR · 欧元').last);
      await tester.pumpAndSettle();
      final current = find.byKey(const ValueKey('ledger-exchange-rate-input'));
      expect(tester.widget<TextField>(current).controller!.text, isEmpty);
      expect(
        find.byKey(const ValueKey('ledger-retained-rate-USD')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey('ledger-retained-rate-USD')),
            )
            .controller!
            .text,
        '7',
      );
      await tester.enterText(current, '8');
      await tester.tap(find.text('保存修改'));
      await tester.pumpAndSettle();
      expect(result, isNotNull);
      expect(result!.baseCurrencyCode, 'EUR');
      expect(result!.currencyRatesToCny, {'CNY': 1, 'USD': 7, 'EUR': 8});
      expect(ledger.baseCurrencyCode, 'USD');
    },
  );
}
