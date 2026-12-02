import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/database/database_service.dart';
import 'package:simon_ledger_flutter/core/di/providers.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';
import 'package:simon_ledger_flutter/core/models/money.dart';
import 'package:simon_ledger_flutter/core/models/transaction_record.dart';
import 'package:simon_ledger_flutter/features/ledgers/presentation/providers/ledger_provider.dart';
import 'package:simon_ledger_flutter/features/ledgers/presentation/providers/ledger_stats_provider.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  Ledger book() => Ledger()
    ..uuid = 'manual-rates'
    ..name = '旅行'
    ..baseCurrencyCode = 'USD'
    ..exchangeRateToCNY = 7;

  test('changing the base retains the original currency conversion', () {
    final ledger = book();
    final record = TransactionRecord()
      ..amount = 100
      ..currencyCode = 'USD';
    ledger.currencyRatesToCny = ledger.effectiveCurrencyRatesToCny;
    ledger
      ..baseCurrencyCode = 'EUR'
      ..exchangeRateToCNY = 8;
    expect(transactionAmountInCny(record, ledger), 700);
    expect(transactionAmountForDisplay(record, ledger, 'EUR'), 87.5);
    expect(record.amount, 100);
    expect(record.currencyCode, 'USD');
  });

  test('manual rates survive local persistence and reload', () async {
    final ledger = book()
      ..baseCurrencyCode = 'EUR'
      ..exchangeRateToCNY = 8
      ..currencyRatesToCny = {'CNY': 1, 'USD': 7, 'EUR': 8};
    final database = DatabaseService();
    await database.saveLedger(ledger);
    final restored = (await database.getAllLedgers()).single;
    expect(restored.rateToCny('USD'), 7);
    expect(restored.rateToCny('EUR'), 8);
  });

  test('changing a ledger rate refreshes watched home statistics', () async {
    final database = DatabaseService();
    final ledger = book();
    await database.saveLedger(ledger);
    await database.saveTransaction(
      TransactionRecord()
        ..uuid = 'rate-history'
        ..ledgerUuid = ledger.uuid
        ..amount = 100
        ..currencyCode = 'USD'
        ..category = '餐饮'
        ..note = ''
        ..createdAt = DateTime(2026),
    );
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(database),
        authTokenProvider.overrideWith((ref) async => null),
      ],
    );
    addTearDown(container.dispose);
    final subscription = container.listen(ledgerStatsProvider, (_, _) {});
    addTearDown(subscription.close);
    expect(
      (await container.read(
        ledgerStatsProvider.future,
      ))[ledger.uuid]!['expense'],
      700,
    );
    await container.read(ledgerProvider.future);
    ledger.exchangeRateToCNY = 8;
    await container.read(ledgerProvider.notifier).updateLedger(ledger);
    expect(
      (await container.read(
        ledgerStatsProvider.future,
      ))[ledger.uuid]!['expense'],
      800,
    );
  });

  test('the latest manually edited rate recalculates historical values', () {
    final ledger = book()
      ..baseCurrencyCode = 'EUR'
      ..exchangeRateToCNY = 8
      ..currencyRatesToCny = {'USD': 7, 'EUR': 8};
    final record = TransactionRecord()
      ..amount = 100
      ..currencyCode = 'USD';
    ledger.currencyRatesToCny['USD'] = 7.2;
    expect(transactionAmountInCny(record, ledger), 720);
    expect(transactionAmountForDisplay(record, ledger, 'EUR'), 90);
  });

  test('legacy base rate and CNY are available without a new map', () {
    final ledger = book();
    expect(ledger.effectiveCurrencyRatesToCny, {'USD': 7, 'CNY': 1});
    expect(cnyToDisplayAmount(700, 'USD', ledger), 100);
    ledger.currencyRatesToCny = {'CNY': 99, 'USD': 6};
    expect(ledger.rateToCny('CNY'), 1);
    expect(ledger.rateToCny('USD'), 7);
  });

  test(
    'converted transaction amounts use one consistent half-up cent rounding',
    () {
      final ledger = book()..exchangeRateToCNY = 1.005;
      final record = TransactionRecord()
        ..amount = 1
        ..currencyCode = 'USD';
      expect(transactionAmountInCny(record, ledger), 1.01);
      expect(transactionAmountForDisplay(record, ledger, 'USD'), 1);
    },
  );

  test('conversion uses decimal operands before rounding at a half cent', () {
    final ledger = book()..exchangeRateToCNY = 1.5;
    final record = TransactionRecord()
      ..amount = 0.29
      ..currencyCode = 'USD';
    expect(transactionAmountInCny(record, ledger), 0.44);
  });

  test('retained legacy currency codes remain convertible', () {
    final ledger = book()
      ..baseCurrencyCode = 'EUR'
      ..exchangeRateToCNY = 8
      ..currencyRatesToCny = {'USDT': 7};
    final record = TransactionRecord()
      ..amount = 100
      ..currencyCode = 'USDT';
    expect(transactionAmountInCny(record, ledger), 700);
  });

  test('input validation rejects unsupported precision before saving', () {
    expect(transactionAmountError(1e14), contains('精确计算范围'));
    expect(transactionAmountError(1.001), contains('两位小数'));
    expect(transactionAmountError(0.29), isNull);
  });

  test('unknown or invalid rates never silently convert at one to one', () {
    final ledger = book()..currencyRatesToCny = {'JPY': double.nan};
    final record = TransactionRecord()
      ..amount = 100
      ..currencyCode = 'JPY';
    expect(
      () => transactionAmountInCny(record, ledger),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('JPY'),
        ),
      ),
    );
    expect(() => cnyToDisplayAmount(700, 'EUR', ledger), throwsFormatException);
    ledger.exchangeRateToCNY = 0;
    expect(() => cnyToDisplayAmount(700, 'USD', ledger), throwsFormatException);
  });
}
