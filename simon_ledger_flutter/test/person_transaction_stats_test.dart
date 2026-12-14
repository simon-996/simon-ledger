import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';
import 'package:simon_ledger_flutter/core/models/money.dart';
import 'package:simon_ledger_flutter/core/models/person.dart';
import 'package:simon_ledger_flutter/core/models/person_lookup.dart';
import 'package:simon_ledger_flutter/core/models/person_transaction_stats.dart';
import 'package:simon_ledger_flutter/core/models/transaction_record.dart';

void main() {
  group('calculatePersonTransactionStats', () {
    test('wallet repayment reduces only wallet debt, even across aliases', () {
      final rows = [
        _transaction(amount: 20.01, people: ['a', 'b']),
        _transaction(amount: 2, people: ['a'], type: 1),
        _transaction(amount: 4, people: ['a'], payer: 'b'),
        _transaction(amount: 3, people: [], payer: 'alias', type: 2)
          ..category = '归还共同钱包',
      ];
      final stats = calculatePersonTransactionStats(
        rows,
        canonicalPersonUuidOf: (id) => id == 'alias' ? 'a' : id,
      );
      expect(stats.personBalances, {'a': -9.01, 'b': -6});
      expect(stats.settlements.single.amount, 4);
      expect(stats.walletDebts, {'a': 5.01, 'b': 10});
    });

    test('record-only expenses leave every settlement output empty', () {
      final stats = calculatePersonTransactionStats([
        _transaction(amount: 100, people: ['a', 'b'])
          ..accountingMode = TransactionRecord.accountingModeRecordOnly,
        _transaction(amount: 40, people: ['a'], payer: 'b')
          ..accountingMode = TransactionRecord.accountingModeRecordOnly,
      ]);

      expect(stats.personBalances, isEmpty);
      expect(stats.walletDebts, isEmpty);
      expect(stats.settlements, isEmpty);
      expect(stats.minimumSettlements, isEmpty);
    });

    test('record-only income never credits or debits a member', () {
      final stats = calculatePersonTransactionStats([
        _transaction(amount: 80, people: ['a', 'b'], type: 1)
          ..accountingMode = TransactionRecord.accountingModeRecordOnly,
      ]);

      expect(stats.personBalances, isEmpty);
      expect(stats.walletDebts, isEmpty);
      expect(stats.settlements, isEmpty);
    });

    test('mixed ledgers settle only the settling rows', () {
      final stats = calculatePersonTransactionStats([
        _transaction(amount: 50, people: ['a', 'b'], payer: 'a'),
        _transaction(amount: 30, people: ['a', 'b'])
          ..accountingMode = TransactionRecord.accountingModeRecordOnly,
      ]);

      expect(stats.personBalances, {'a': 25, 'b': -25});
      expect(stats.settlements.single.amount, 25);
      expect(stats.walletDebts, isEmpty);
    });

    test('only explicit wallet settlements can omit the recipient', () {
      final stats = calculatePersonTransactionStats([
        _transaction(amount: 5, people: [], payer: 'a', type: 2),
        _transaction(amount: 4, people: ['a']),
        _transaction(amount: 4, people: [], payer: 'a', type: 2)
          ..category = '归还共同钱包',
      ], amountOf: (row) => row.amount * 7);
      expect(stats.personBalances['a'], 0);
      expect(stats.walletDebts['a'], 0);
      expect(stats.settlements, isEmpty);
    });

    test(
      'three local copies of one linked account produce one balance key',
      () {
        final people = peopleByUuid([
          Person()
            ..uuid = 'self:account'
            ..name = 'Simon'
            ..isLocalSelf = true
            ..linkedUserUuid = 'user-simon',
          Person()
            ..uuid = 'self'
            ..name = 'Simon'
            ..isLocalSelf = true
            ..linkedUserUuid = 'user-simon'
            ..syncedRemoteUuid = 'remote-simon',
          Person()
            ..uuid = 'remote-simon'
            ..name = 'Simon'
            ..linkedUserUuid = 'user-simon',
        ]);

        final stats = calculatePersonTransactionStats(
          [
            _transaction(
              amount: 100,
              people: ['self:account'],
              payer: 'remote-simon',
            ),
          ],
          canonicalPersonUuidOf: (uuid) =>
              canonicalPersonUuidFor(people[uuid], uuid),
        );

        expect(stats.personBalances, {'user-simon': 0});
        expect(stats.settlements, isEmpty);
      },
    );

    test('splits cents deterministically and conserves personal advances', () {
      final stats = calculatePersonTransactionStats([
        _transaction(amount: 100, people: ['c', 'b', 'a'], payer: 'a'),
      ]);
      expect(stats.personBalances, {'a': 66.66, 'b': -33.33, 'c': -33.33});
      expect(
        stats.personBalances.values.fold<double>(0, (sum, v) => sum + v),
        closeTo(0, 1e-10),
      );
      final tiny = calculatePersonTransactionStats([
        _transaction(amount: 0.01, people: ['c', 'b', 'a'], payer: 'd'),
      ]);
      expect(tiny.personBalances, {'d': 0.01, 'a': -0.01, 'b': 0, 'c': 0});
      expect(tiny.settlements.single.amount, 0.01);
      expect(tiny.settlements.single.fromPersonUuid, 'a');
    });

    test(
      'allocates remainder cents by canonical identity and outputs canonical keys',
      () {
        final remoteByLocal = {'local-a': 'remote-z', 'local-b': 'remote-a'};
        final stats = calculatePersonTransactionStats([
          _transaction(
            amount: 0.01,
            people: ['local-a', 'local-b'],
            payer: 'local-payer',
          ),
        ], canonicalPersonUuidOf: (uuid) => remoteByLocal[uuid] ?? uuid);
        expect(stats.personBalances, {
          'local-payer': 0.01,
          'remote-a': -0.01,
          'remote-z': 0,
        });
        expect(stats.settlements.single.fromPersonUuid, 'remote-a');
        expect(stats.settlements.single.toPersonUuid, 'local-payer');
        expect(stats.settlements.single.amount, 0.01);
      },
    );

    test('merges local and remote keys for the same person', () {
      final remoteByLocal = {'local-a': 'remote-a', 'local-a-old': 'remote-a'};
      final stats = calculatePersonTransactionStats([
        _transaction(
          amount: 10,
          people: ['local-a', 'local-a-old', 'local-b'],
          payer: 'local-a-old',
        ),
      ], canonicalPersonUuidOf: (uuid) => remoteByLocal[uuid] ?? uuid);
      expect(stats.personBalances.keys, containsAll(['remote-a', 'local-b']));
      expect(
        stats.personBalances.values.fold<double>(0, (sum, v) => sum + v),
        0,
      );
      expect(stats.personBalances['remote-a'], closeTo(3.33, 0.011));
    });

    test('breaks equal canonical identity ties by local UUID', () {
      final stats = calculatePersonTransactionStats([
        _transaction(amount: 0.01, people: ['local-b', 'local-a']),
      ], canonicalPersonUuidOf: (_) => 'same-remote-key');
      expect(stats.personBalances, {'same-remote-key': -0.01});
    });

    test('keeps shared pool expenses compatible with existing behavior', () {
      final stats = calculatePersonTransactionStats([
        _transaction(amount: 100, people: ['a', 'b']),
      ]);

      expect(stats.personBalances['a'], -50);
      expect(stats.personBalances['b'], -50);
      expect(stats.settlements, isEmpty);
    });

    test('calculates payer settlement for paid-by-person expenses', () {
      final stats = calculatePersonTransactionStats([
        _transaction(amount: 300, people: ['a', 'b', 'c'], payer: 'a'),
      ]);

      expect(stats.personBalances['a'], 200);
      expect(stats.personBalances['b'], -100);
      expect(stats.personBalances['c'], -100);
      expect(stats.settlements, hasLength(2));
      expect(stats.settlements.map((item) => item.fromPersonUuid), ['b', 'c']);
      expect(stats.settlements.map((item) => item.toPersonUuid), ['a', 'a']);
      expect(stats.settlements.map((item) => item.amount), [100, 100]);
    });

    test('allows payer to be outside the people who used the expense', () {
      final stats = calculatePersonTransactionStats([
        _transaction(amount: 300, people: ['b', 'c'], payer: 'a'),
      ]);

      expect(stats.personBalances['a'], 300);
      expect(stats.personBalances['b'], -150);
      expect(stats.personBalances['c'], -150);
      expect(stats.settlements.map((item) => item.fromPersonUuid), ['b', 'c']);
    });

    test('nets opposite settlements between two people', () {
      final stats = calculatePersonTransactionStats([
        _transaction(amount: 100, people: ['b'], payer: 'a'),
        _transaction(amount: 70, people: ['a'], payer: 'b'),
      ]);

      expect(stats.settlements, hasLength(1));
      expect(stats.settlements.single.fromPersonUuid, 'b');
      expect(stats.settlements.single.toPersonUuid, 'a');
      expect(stats.settlements.single.amount, 30);
    });
    test('minimum transfer uses fewer rows than pairwise advances', () {
      final stats = calculatePersonTransactionStats([
        _transaction(amount: 60, people: ['a', 'b', 'c'], payer: 'a'),
        _transaction(amount: 90, people: ['a', 'b', 'c'], payer: 'b'),
      ]);

      expect(stats.personBalances['a'], closeTo(10, 1e-9));
      expect(stats.personBalances['b'], closeTo(40, 1e-9));
      expect(stats.personBalances['c'], closeTo(-50, 1e-9));
      expect(stats.settlements, hasLength(3));
      expect(stats.minimumSettlements, hasLength(2));
      expect(stats.minimumSettlements.map((item) => item.fromPersonUuid), [
        'c',
        'c',
      ]);
      expect(stats.minimumSettlements.map((item) => item.toPersonUuid), [
        'b',
        'a',
      ]);
      expect(
        stats.minimumSettlements.fold<double>(
          0,
          (sum, item) => sum + item.amount,
        ),
        50,
      );
    });

    test('a minimum transfer clears the corresponding chain in both views', () {
      final rows = [
        _transaction(amount: 50, people: ['a'], payer: 'b'),
        _transaction(amount: 50, people: ['b'], payer: 'c'),
        _transaction(amount: 50, people: ['c'], payer: 'd'),
        _transaction(amount: 50, people: ['d'], payer: 'a', type: 2),
      ];
      for (final order in [rows, rows.reversed]) {
        final stats = calculatePersonTransactionStats(order);
        expect(stats.settlements, isEmpty);
        expect(stats.minimumSettlements, isEmpty);
        expect(stats.personBalances.values, everyElement(0));
      }
    });

    test(
      'minimum transfer can offset wallet debt against distributed income',
      () {
        final stats = calculatePersonTransactionStats([
          _transaction(amount: 30, people: ['a']),
          _transaction(amount: 20, people: ['b'], type: 1),
          _transaction(amount: 20, people: ['b'], payer: 'a', type: 2),
        ]);
        expect(stats.settlements, isEmpty);
        expect(stats.walletDebts, {'a': 10, 'b': 0});
        expect(stats.personBalances, {'a': -10, 'b': 0});
      },
    );

    test(
      'minimum transfer across separate pairs leaves only unpaid balances',
      () {
        final stats = calculatePersonTransactionStats([
          _transaction(amount: 30, people: ['a'], payer: 'd'),
          _transaction(amount: 30, people: ['b'], payer: 'c'),
          _transaction(amount: 30, people: ['c'], payer: 'a', type: 2),
        ]);
        expect(stats.settlements.single.fromPersonUuid, 'b');
        expect(stats.settlements.single.toPersonUuid, 'd');
        expect(stats.settlements.single.amount, 30);
      },
    );

    test('settlement repayment clears the payer debt without income', () {
      final stats = calculatePersonTransactionStats([
        _transaction(amount: 100, people: ['a', 'b'], payer: 'a'),
        _transaction(amount: 50, type: 2, people: ['a'], payer: 'b'),
      ]);

      expect(stats.personBalances, {'a': 0, 'b': 0});
      expect(stats.settlements, isEmpty);
      expect(stats.minimumSettlements, isEmpty);
    });

    test('uses exact per-person amounts when split mode is EXACT', () {
      final stats = calculatePersonTransactionStats([
        _transaction(
          amount: 100,
          people: ['a', 'b'],
          payer: 'a',
          splitMode: 'EXACT',
          shareAmounts: {'a': 30, 'b': 70},
        ),
      ]);

      expect(stats.personBalances, {'a': 70, 'b': -70});
    });

    test('allocates by share ratio when split mode is SHARES', () {
      final stats = calculatePersonTransactionStats([
        _transaction(
          amount: 100,
          people: ['a', 'b'],
          payer: 'a',
          splitMode: 'SHARES',
          shareRatios: {'a': 1, 'b': 2},
        ),
      ]);

      expect(stats.personBalances['a'], 66.67);
      expect(stats.personBalances['b'], -66.67);
    });

    test('rejects exact amounts that do not add up to the total', () {
      expect(
        () => calculatePersonTransactionStats([
          _transaction(
            amount: 100,
            people: ['a', 'b'],
            payer: 'a',
            splitMode: 'EXACT',
            shareAmounts: {'a': 40, 'b': 40},
          ),
        ]),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            '分摊金额之和必须等于总金额',
          ),
        ),
      );
    });

    test('old EQUAL rows without stored shares still split evenly', () {
      final stats = calculatePersonTransactionStats([
        _transaction(amount: 100, people: ['a', 'b'], payer: 'a'),
      ]);

      expect(stats.personBalances, {'a': 50, 'b': -50});
      expect(stats.settlements.single.amount, 50);
    });

    test('minimum transfer algorithm is deterministic for equal balances', () {
      expect(
        minimumSettlementsFromBalances({
          'c': 10,
          'b': -5,
          'a': -5,
        }).map((item) => '${item.fromPersonUuid}->${item.toPersonUuid}'),
        ['a->c', 'b->c'],
      );
    });
  });

  // BUG001: switching the display currency used to drop EXACT splits back to
  // an equal split because the stored shares were compared with the converted
  // display total instead of the original-currency total.
  group('BUG001 display currency keeps EXACT proportions', () {
    test('USD display keeps the 30/70 split', () {
      final transaction = _exactUsdTransaction();
      final stats = _statsInDisplay(transaction, _usdLedger(7), 'USD');

      expect(stats.personBalances, {'jia': 70, 'yi': -70});
      expect(stats.settlements.single.fromPersonUuid, 'yi');
      expect(stats.settlements.single.toPersonUuid, 'jia');
      expect(stats.settlements.single.amount, 70);
    });

    test('CNY display keeps the 30/70 split of 700 CNY', () {
      final transaction = _exactUsdTransaction();
      final stats = _statsInDisplay(transaction, _usdLedger(7), 'CNY');

      expect(stats.personBalances['jia'], closeTo(490, 1e-9));
      expect(stats.personBalances['yi'], closeTo(-490, 1e-9));
      expect(stats.settlements.single.fromPersonUuid, 'yi');
      expect(stats.settlements.single.amount, closeTo(490, 1e-9));
    });

    test('switching back to USD restores 70', () {
      final transaction = _exactUsdTransaction();
      final ledger = _usdLedger(7);
      _statsInDisplay(transaction, ledger, 'CNY');

      final stats = _statsInDisplay(transaction, ledger, 'USD');
      expect(stats.settlements.single.amount, 70);
    });

    test('changing the rate to 7.2 yields 504 CNY', () {
      final transaction = _exactUsdTransaction();
      final stats = _statsInDisplay(transaction, _usdLedger(7.2), 'CNY');

      expect(stats.personBalances['jia'], closeTo(504, 1e-9));
      expect(stats.settlements.single.amount, closeTo(504, 1e-9));
    });

    test('converted remainder cents stay conserved and proportional', () {
      final transaction = _transaction(
        amount: 10,
        people: ['a', 'b', 'c'],
        payer: 'a',
        splitMode: 'EXACT',
        shareAmounts: {'a': 3.33, 'b': 3.33, 'c': 3.34},
        currency: 'USD',
      );
      final stats = _statsInDisplay(transaction, _usdLedger(7.15), 'CNY');

      // 10.00 USD * 7.15 = 71.50 CNY; the two 33.3% shares take the remainder.
      expect(stats.personBalances['a'], closeTo(47.69, 1e-9));
      expect(stats.personBalances['b'], closeTo(-23.81, 1e-9));
      expect(stats.personBalances['c'], closeTo(-23.88, 1e-9));
      expect(stats.settlements, hasLength(2));
      final repaid = stats.settlements.fold<double>(
        0,
        (sum, item) => sum + item.amount,
      );
      expect(repaid, closeTo(47.69, 1e-9));
    });

    test('same-currency EXACT split is unchanged', () {
      final transaction = _transaction(
        amount: 100,
        people: ['a', 'b'],
        payer: 'a',
        splitMode: 'EXACT',
        shareAmounts: {'a': 30, 'b': 70},
        currency: 'USD',
      );
      final stats = _statsInDisplay(transaction, _usdLedger(7), 'USD');

      expect(stats.personBalances, {'a': 70, 'b': -70});
    });

    test('EQUAL split in a converted currency still splits evenly', () {
      final transaction = _transaction(
        amount: 100,
        people: ['a', 'b'],
        payer: 'a',
        currency: 'USD',
      );
      final stats = _statsInDisplay(transaction, _usdLedger(7), 'CNY');

      expect(stats.personBalances, {'a': 350, 'b': -350});
    });

    test(
      'SHARES conversion stays stable when the API returns stored cents',
      () {
        final transaction = _transaction(
          amount: 100,
          people: ['a', 'b'],
          payer: 'a',
          splitMode: 'SHARES',
          shareRatios: {'a': 1, 'b': 2},
          currency: 'USD',
        );
        final stats = _statsInDisplay(transaction, _usdLedger(7), 'CNY');

        transaction.personShareAmounts = {'a': 33.33, 'b': 66.67};
        final synced = _statsInDisplay(transaction, _usdLedger(7), 'CNY');
        expect(stats.personBalances, synced.personBalances);
        expect(stats.settlements.single.amount, 466.69);
        expect(splitTransactionMinorUnits(transaction, 0.01), {'a': 0, 'b': 1});
      },
    );
  });

  // BUG002: Flutter floored every non-final SHARES row while the API rounds
  // HALF_UP, so the same input produced 66.66/33.34 on Flutter but
  // 66.67/33.33 on Java. Both ends must use the same order and rounding.
  group('BUG002 SHARES parity with SplitRules', () {
    test('two-to-one shares round the first row HALF_UP', () {
      final shares = _shares(
        amount: 100,
        people: ['a', 'b'],
        ratios: {'a': 2, 'b': 1},
      );

      expect(shares, {'a': 6667, 'b': 3333});
    });

    test('one-to-two shares stay 33.33 and 66.67', () {
      final shares = _shares(
        amount: 100,
        people: ['a', 'b'],
        ratios: {'a': 1, 'b': 2},
      );

      expect(shares, {'a': 3333, 'b': 6667});
    });

    test('swapping the input order keeps per-person amounts', () {
      final shares = _shares(
        amount: 100,
        people: ['b', 'a'],
        ratios: {'b': 1, 'a': 2},
      );

      expect(shares, {'b': 3333, 'a': 6667});
    });

    test('three-way one-two-three shares match the API plan', () {
      final shares = _shares(
        amount: 100,
        people: ['a', 'b', 'c'],
        ratios: {'a': 1, 'b': 2, 'c': 3},
      );

      expect(shares, {'a': 1667, 'b': 3333, 'c': 5000});
    });

    test('decimal shares allocate without binary rounding drift', () {
      final shares = _shares(
        amount: 10,
        people: ['a', 'b'],
        ratios: {'a': 1.5, 'b': 2.5},
      );

      expect(shares, {'a': 375, 'b': 625});
    });

    test('a remainder next to the last share keeps every row positive', () {
      final shares = _shares(
        amount: 0.03,
        people: ['a', 'b'],
        ratios: {'a': 1, 'b': 1},
      );

      expect(shares, {'a': 2, 'b': 1});
    });

    test('a tiny total that would zero the last row is rejected', () {
      expect(
        () => _shares(
          amount: 0.01,
          people: ['a', 'b', 'c'],
          ratios: {'a': 1, 'b': 1, 'c': 1},
        ),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            '分摊后每人金额必须大于 0',
          ),
        ),
      );
    });

    test('zero shares are rejected instead of silently split evenly', () {
      expect(
        () =>
            _shares(amount: 100, people: ['a', 'b'], ratios: {'a': 0, 'b': 1}),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            '按份数分摊时每人份数必须大于 0',
          ),
        ),
      );
    });

    test('persisted share amounts win over recomputed ratios', () {
      final transaction = _transaction(
        amount: 100,
        people: ['a', 'b'],
        splitMode: 'SHARES',
        shareRatios: {'a': 2, 'b': 1},
        shareAmounts: {'a': 66.66, 'b': 33.34},
      );

      expect(splitTransactionMinorUnits(transaction, 100), {
        'a': 6666,
        'b': 3334,
      });
    });

    test('persisted shares resolve across local and remote identities', () {
      final transaction = _transaction(
        amount: 100,
        people: ['local-a', 'local-b'],
        splitMode: 'EXACT',
        shareAmounts: {'remote-a': 30, 'remote-b': 70},
      );

      final shares = splitTransactionMinorUnits(
        transaction,
        700,
        canonicalPersonUuidOf: (uuid) => switch (uuid) {
          'local-a' => 'remote-a',
          'local-b' => 'remote-b',
          _ => uuid,
        },
      );

      expect(shares, {'local-a': 21000, 'local-b': 49000});
    });
  });
}

Map<String, int> _shares({
  required double amount,
  required List<String> people,
  required Map<String, double> ratios,
}) {
  return splitTransactionMinorUnits(
    _transaction(
      amount: amount,
      people: people,
      splitMode: 'SHARES',
      shareRatios: ratios,
    ),
    amount,
  );
}

TransactionRecord _transaction({
  required double amount,
  required List<String> people,
  String? payer,
  int type = 0,
  String splitMode = 'EQUAL',
  Map<String, double>? shareAmounts,
  Map<String, double>? shareRatios,
  String currency = 'CNY',
}) {
  return TransactionRecord()
    ..uuid = DateTime.now().microsecondsSinceEpoch.toString()
    ..ledgerUuid = 'ledger-1'
    ..type = type
    ..splitMode = splitMode
    ..personShareAmounts = shareAmounts
    ..personShareRatios = shareRatios
    ..payerPersonUuid = payer
    ..amount = amount
    ..currencyCode = currency
    ..category = type == 2 ? '结清' : '餐饮'
    ..personUuids = people
    ..note = ''
    ..createdAt = DateTime(2026, 5, 23);
}

TransactionRecord _exactUsdTransaction() => _transaction(
  amount: 100,
  people: ['jia', 'yi'],
  payer: 'jia',
  splitMode: 'EXACT',
  shareAmounts: {'jia': 30, 'yi': 70},
  currency: 'USD',
);

Ledger _usdLedger(double usdToCny) => Ledger()
  ..uuid = 'ledger-1'
  ..name = 'Tokyo'
  ..baseCurrencyCode = 'USD'
  ..exchangeRateToCNY = usdToCny
  ..currencyRatesToCny = {'USD': usdToCny};

PersonTransactionStats _statsInDisplay(
  TransactionRecord transaction,
  Ledger ledger,
  String displayCurrency,
) {
  return calculatePersonTransactionStats(
    [transaction],
    amountOf: (item) =>
        transactionAmountForDisplay(item, ledger, displayCurrency),
  );
}
