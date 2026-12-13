import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';
import 'package:simon_ledger_flutter/core/models/person.dart';
import 'package:simon_ledger_flutter/core/models/person_transaction_stats.dart';
import 'package:simon_ledger_flutter/core/models/transaction_record.dart';
import 'package:simon_ledger_flutter/core/services/ledger_csv_export.dart';
import 'package:simon_ledger_flutter/features/ledgers/presentation/widgets/share_ledger_image_widget.dart';
import 'package:simon_ledger_flutter/features/transactions/presentation/widgets/transaction_detail_sheet.dart';

void main() {
  final ledger = Ledger()
    ..uuid = 'travel'
    ..name = '旅行'
    ..baseCurrencyCode = 'USD'
    ..exchangeRateToCNY = 7
    ..personUuids = ['a', 'b'];
  final people = [
    Person()
      ..uuid = 'a'
      ..syncedRemoteUuid = 'remote-z'
      ..name = '甲',
    Person()
      ..uuid = 'b'
      ..syncedRemoteUuid = 'remote-a'
      ..name = '乙',
  ];
  TransactionRecord expense() => TransactionRecord()
    ..uuid = 'meal'
    ..ledgerUuid = ledger.uuid
    ..amount = 100
    ..currencyCode = 'USD'
    ..category = '餐饮'
    ..note = ''
    ..createdAt = DateTime(2026, 12, 13)
    ..payerPersonUuid = 'a'
    ..personUuids = ['a', 'b']
    ..splitMode = 'EXACT'
    ..personShareAmounts = {'a': 30, 'b': 70};

  TransactionRecord sharesExpense() => TransactionRecord()
    ..uuid = 'shares-meal'
    ..ledgerUuid = ledger.uuid
    ..amount = 100
    ..currencyCode = 'USD'
    ..category = '餐饮'
    ..note = ''
    ..createdAt = DateTime(2026, 12, 13)
    ..payerPersonUuid = 'a'
    ..personUuids = ['a', 'b']
    ..splitMode = 'SHARES'
    ..personShareAmounts = {'a': 33.33, 'b': 66.67}
    ..personShareRatios = {'a': 1, 'b': 2};

  String csv(TransactionRecord row) => utf8.decode(
    LedgerCsvExporter.buildBytes(
      ledger: ledger,
      transactions: [row],
      people: people,
    ),
  );

  testWidgets('share image converts settlement, CSV retains original split', (
    tester,
  ) async {
    final row = expense();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(
              width: 400,
              child: ShareLedgerImageWidget(
                ledger: ledger,
                transactions: [row],
                peoplePool: people,
                displayCurrency: 'CNY',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('490.00'), findsWidgets);
    expect(find.textContaining('350.00'), findsNothing);
    expect(csv(row), contains('甲 30.00 USD；乙 70.00 USD'));
  });

  test(
    'CSV uses synced identity for the extra cent and resolves remote IDs',
    () {
      final row = expense()
        ..splitMode = 'EQUAL'
        ..personShareAmounts = null
        ..amount = 1.01;
      expect(csv(row), contains('甲 0.50 USD；乙 0.51 USD'));
      row.personUuids = ['remote-z', 'remote-a'];
      expect(csv(row), contains('甲 0.50 USD；乙 0.51 USD'));
    },
  );

  test('SHARES split keeps stats, settlements and CSV on the same amounts', () {
    final row = sharesExpense();
    final cents = splitTransactionMinorUnits(row, row.amount);

    expect(cents, {'a': 3333, 'b': 6667});
    final stats = calculatePersonTransactionStats([row]);
    expect(stats.personBalances, {'a': 66.67, 'b': -66.67});
    expect(stats.settlements.single.amount, 66.67);
    expect(stats.minimumSettlements.single.amount, 66.67);
    expect(csv(row), contains('甲 33.33 USD；乙 66.67 USD'));
  });

  test(
    'a settlement row clears the SHARES debt without changing the split',
    () {
      final expenseRow = sharesExpense();
      final repayment = TransactionRecord()
        ..uuid = 'repay'
        ..ledgerUuid = ledger.uuid
        ..type = 2
        ..amount = 66.67
        ..currencyCode = 'USD'
        ..category = '结清'
        ..note = ''
        ..createdAt = DateTime(2026, 12, 13)
        ..payerPersonUuid = 'b'
        ..personUuids = ['a'];

      final stats = calculatePersonTransactionStats([expenseRow, repayment]);
      expect(stats.personBalances['a'], closeTo(0, 1e-9));
      expect(stats.personBalances['b'], closeTo(0, 1e-9));
      expect(stats.settlements, isEmpty);
      expect(csv(expenseRow), contains('甲 33.33 USD；乙 66.67 USD'));
    },
  );

  testWidgets('transaction detail shows the same SHARES amounts', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: TransactionDetailSheet(
              transaction: sharesExpense(),
              peoplePool: people,
              ledger: ledger,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('USD 33.33'), findsOneWidget);
    expect(find.text('USD 66.67'), findsOneWidget);
    expect(find.textContaining('按份数分摊'), findsOneWidget);
  });
}
