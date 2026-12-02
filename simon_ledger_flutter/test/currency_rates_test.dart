import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/models/currency_reference.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';
import 'package:simon_ledger_flutter/core/models/money.dart';

void main() {
  group('supportedCurrenciesForLedger', () {
    test('returns all configured currencies with CNY and base first', () {
      final ledger = Ledger()
        ..baseCurrencyCode = 'JPY'
        ..currencyRatesToCny = {
          'CNY': 1,
          'JPY': 0.0472,
          'HKD': 0.93,
          'USD': 7.24,
        };

      final currencies = supportedCurrenciesForLedger(ledger);

      expect(currencies, ['CNY', 'JPY', 'HKD', 'USD']);
      expect(
        convertCurrencyAmount(100, 'HKD', 'CNY', ledger),
        closeTo(93, 0.001),
      );
    });

    test('keeps CNY only for a legacy ledger without configured rates', () {
      final ledger = Ledger()..baseCurrencyCode = 'CNY';
      expect(supportedCurrenciesForLedger(ledger), ['CNY']);
    });
  });

  test('whole-unit currencies are identified', () {
    expect(currencyUsesWholeUnits('JPY'), isTrue);
    expect(currencyUsesWholeUnits('KRW'), isTrue);
    expect(currencyUsesWholeUnits('VND'), isTrue);
    expect(currencyUsesWholeUnits('USD'), isFalse);
  });

  test('parses reference rate payload with stale flag', () {
    final reference = CurrencyReference.fromJson({
      'updatedAt': '2026-12-01T03:00:00Z',
      'source': 'open.er-api.com',
      'stale': true,
      'ratesToCny': {'CNY': 1, 'USD': 7.24, 'JPY': 0.0472},
    });

    expect(reference.source, 'open.er-api.com');
    expect(reference.stale, isTrue);
    expect(reference.updatedAt, DateTime.parse('2026-12-01T03:00:00Z'));
    expect(reference.ratesToCny['USD'], 7.24);
  });
}
