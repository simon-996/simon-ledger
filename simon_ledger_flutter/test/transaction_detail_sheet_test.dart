import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/database/database_service.dart';
import 'package:simon_ledger_flutter/core/di/providers.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';
import 'package:simon_ledger_flutter/core/models/person.dart';
import 'package:simon_ledger_flutter/core/models/transaction_record.dart';
import 'package:simon_ledger_flutter/features/transactions/presentation/widgets/transaction_detail_sheet.dart';

void main() {
  testWidgets('record-only detail explains the mode and never fakes shares', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final ledger = _ledger();
    final people = _people();

    await _pump(
      tester,
      ledger: ledger,
      people: people,
      transaction: TransactionRecord()
        ..uuid = 'record-only'
        ..ledgerUuid = ledger.uuid
        ..type = 0
        ..accountingMode = TransactionRecord.accountingModeRecordOnly
        ..amount = 60
        ..currencyCode = 'CNY'
        ..category = '餐饮'
        ..personUuids = ['person-1', 'person-2']
        ..note = '只记账'
        ..createdAt = DateTime(2026, 9, 1, 12),
    );

    expect(find.text('支出方式'), findsOneWidget);
    expect(find.text('纯记账'), findsOneWidget);
    expect(find.text('统计口径'), findsOneWidget);
    expect(find.text('计入总支出与分类统计，不参与成员余额与共同钱包'), findsOneWidget);
    expect(find.text('关联成员 (2人)'), findsOneWidget);
    expect(find.text('30.00'), findsNothing);
    expect(find.text('参与人 (2人)'), findsNothing);
  });

  testWidgets('settled detail still shows the per-person split', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final ledger = _ledger();
    final people = _people();

    await _pump(
      tester,
      ledger: ledger,
      people: people,
      transaction: TransactionRecord()
        ..uuid = 'settled'
        ..ledgerUuid = ledger.uuid
        ..type = 0
        ..amount = 60
        ..currencyCode = 'CNY'
        ..category = '餐饮'
        ..personUuids = ['person-1', 'person-2']
        ..note = ''
        ..createdAt = DateTime(2026, 9, 1, 12),
    );

    expect(find.text('参与人 (2人)'), findsOneWidget);
    expect(find.text('CNY 30.00'), findsNWidgets(2));
    expect(find.text('统计口径'), findsNothing);
  });
}

Ledger _ledger() => Ledger()
  ..uuid = 'ledger-1'
  ..name = '旅行账本'
  ..baseCurrencyCode = 'CNY'
  ..personUuids = ['person-1', 'person-2'];

List<Person> _people() => [
  Person()
    ..uuid = 'person-1'
    ..name = 'Simon'
    ..avatar = '😎',
  Person()
    ..uuid = 'person-2'
    ..name = '朋友'
    ..avatar = '🙂',
];

Future<void> _pump(
  WidgetTester tester, {
  required Ledger ledger,
  required List<Person> people,
  required TransactionRecord transaction,
}) async {
  final database = DatabaseService();
  await database.saveLedger(ledger);
  for (final person in people) {
    await database.savePerson(person);
  }
  await database.saveTransaction(transaction);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(database),
        authTokenProvider.overrideWith((ref) async => null),
      ],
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
}
