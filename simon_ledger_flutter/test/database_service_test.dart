import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/database/database_service.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';
import 'package:simon_ledger_flutter/core/models/local_profile.dart';
import 'package:simon_ledger_flutter/core/models/person.dart';
import 'package:simon_ledger_flutter/core/models/transaction_record.dart';
import 'package:simon_ledger_flutter/core/preferences/local_profile_store.dart';

void main() {
  group('DatabaseService', () {
    late DatabaseService database;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      database = DatabaseService();
    });

    test('initializes the default local person', () async {
      await database.init();

      final people = await database.getAllPeople();

      expect(people, hasLength(1));
      expect(people.single.uuid, 'self');
      expect(people.single.name, '我');
      expect(people.single.avatar, '🧑');
    });

    test('normalizes legacy default local person', () async {
      await database.savePerson(
        Person()
          ..uuid = 'self'
          ..name = '本人'
          ..avatar = '😎',
      );

      await database.init();

      final people = await database.getAllPeople();
      expect(people.single.name, '我');
      expect(people.single.avatar, '🧑');
    });

    test('syncs local self person from saved local profile on init', () async {
      await const LocalProfileStore().save(
        const LocalProfile(nickname: 'Simon', avatarIcon: 'star'),
      );
      await database.savePerson(
        Person()
          ..uuid = 'self'
          ..name = '本人'
          ..avatar = '😎',
      );

      await database.init();

      final people = await database.getAllPeople();
      expect(people.single.name, 'Simon');
      expect(people.single.avatar, '⭐');
    });

    test('stores ledgers and transactions in local preferences', () async {
      await database.init();
      await database.saveLedger(
        Ledger()
          ..uuid = 'ledger-1'
          ..name = '家庭账本'
          ..baseCurrencyCode = 'CNY'
          ..sortOrder = 1,
      );
      await database.saveTransaction(
        TransactionRecord()
          ..uuid = 'tx-older'
          ..ledgerUuid = 'ledger-1'
          ..type = 0
          ..payerPersonUuid = 'p1'
          ..amount = 12
          ..currencyCode = 'CNY'
          ..category = '餐饮'
          ..note = ''
          ..createdAt = DateTime(2026, 5, 21),
      );
      await database.saveTransaction(
        TransactionRecord()
          ..uuid = 'tx-newer'
          ..ledgerUuid = 'ledger-1'
          ..type = 1
          ..amount = 20
          ..currencyCode = 'CNY'
          ..category = '收入'
          ..note = ''
          ..createdAt = DateTime(2026, 5, 22),
      );

      final ledgers = await database.getAllLedgers();
      final transactions = await database.getTransactionsForLedger('ledger-1');

      expect(ledgers.single.name, '家庭账本');
      expect(transactions.last.payerPersonUuid, 'p1');
      expect(transactions.map((transaction) => transaction.uuid), [
        'tx-newer',
        'tx-older',
      ]);
    });

    test('soft deletes a ledger and its transactions', () async {
      await database.init();
      await database.saveLedger(
        Ledger()
          ..uuid = 'ledger-1'
          ..name = '家庭账本'
          ..baseCurrencyCode = 'CNY',
      );
      await database.saveTransaction(
        TransactionRecord()
          ..uuid = 'tx-1'
          ..ledgerUuid = 'ledger-1'
          ..type = 0
          ..amount = 12
          ..currencyCode = 'CNY'
          ..category = '餐饮'
          ..note = ''
          ..createdAt = DateTime(2026, 5, 22),
      );

      await database.deleteLedger('ledger-1');

      expect(await database.getAllLedgers(), isEmpty);
      expect(await database.getTransactionsForLedger('ledger-1'), isEmpty);
      expect(
        await database.getTransactionsForLedger(
          'ledger-1',
          includeDeleted: true,
        ),
        hasLength(1),
      );
    });

    test('hides a ledger without deleting its transactions', () async {
      await database.saveLedger(
        Ledger()
          ..uuid = 'ledger-1'
          ..name = 'shared'
          ..baseCurrencyCode = 'CNY',
      );
      await database.saveTransaction(
        TransactionRecord()
          ..uuid = 'tx-1'
          ..ledgerUuid = 'ledger-1'
          ..type = 0
          ..amount = 12
          ..currencyCode = 'CNY'
          ..category = 'food'
          ..note = ''
          ..createdAt = DateTime(2026, 6, 8),
      );

      await database.hideLedger('ledger-1');

      expect(await database.getAllLedgers(), isEmpty);
      expect(await database.getTransactionsForLedger('ledger-1'), hasLength(1));
      final hiddenLedger = (await database.getAllLedgers(
        includeDeleted: true,
      )).single;
      expect(hiddenLedger.isDeleted, isTrue);
    });

    test('returns ledgers with the newest sort order first', () async {
      await database.saveLedger(
        Ledger()
          ..uuid = 'ledger-older'
          ..name = '旧账本'
          ..baseCurrencyCode = 'CNY'
          ..sortOrder = 0,
      );
      await database.saveLedger(
        Ledger()
          ..uuid = 'ledger-newer'
          ..name = '新账本'
          ..baseCurrencyCode = 'CNY'
          ..sortOrder = 1,
      );

      final ledgers = await database.getAllLedgers();

      expect(ledgers.map((ledger) => ledger.uuid), [
        'ledger-newer',
        'ledger-older',
      ]);
    });

    test('defaults missing optimistic versions to one', () async {
      SharedPreferences.setMockInitialValues({
        'local_store.ledgers.v1': jsonEncode([
          {'uuid': 'ledger-legacy', 'name': '旧账本', 'baseCurrencyCode': 'CNY'},
        ]),
        'local_store.people.v1': jsonEncode([
          {'uuid': 'person-legacy', 'name': '旧参与人'},
        ]),
        'local_store.transactions.v1': jsonEncode([
          {
            'uuid': 'transaction-legacy',
            'ledgerUuid': 'ledger-legacy',
            'amount': 12,
            'currencyCode': 'CNY',
            'category': '餐饮',
            'createdAt': '2026-08-26T08:00:00.000',
          },
        ]),
      });

      final legacyDatabase = DatabaseService();
      expect((await legacyDatabase.getAllLedgers()).single.version, 1);
      expect((await legacyDatabase.getAllPeople()).single.version, 1);
      final legacyTransaction = (await legacyDatabase.getTransactionsForLedger(
        'ledger-legacy',
      )).single;
      expect(legacyTransaction.version, 1);
      expect(legacyTransaction.splitMode, 'EQUAL');
      expect(legacyTransaction.personShareAmounts, isNull);
    });

    test('round trips person split amounts and ratios', () async {
      final transaction = TransactionRecord()
        ..uuid = 'transaction-split'
        ..ledgerUuid = 'ledger-split'
        ..type = 0
        ..splitMode = 'EXACT'
        ..personShareAmounts = {'p1': 30, 'p2': 70}
        ..personShareRatios = {'p1': 1, 'p2': 2}
        ..amount = 100
        ..currencyCode = 'CNY'
        ..category = '餐饮'
        ..personUuids = ['p1', 'p2']
        ..note = ''
        ..createdAt = DateTime(2026, 12, 1);

      await database.saveTransaction(transaction);
      final restored = (await database.getTransactionsForLedger(
        'ledger-split',
      )).single;

      expect(restored.splitMode, 'EXACT');
      expect(restored.personShareAmounts, {'p1': 30, 'p2': 70});
      expect(restored.personShareRatios, {'p1': 1, 'p2': 2});
    });

    test('round trips optimistic versions for cached entities', () async {
      final ledger = Ledger()
        ..uuid = 'ledger-versioned'
        ..name = '版本账本'
        ..baseCurrencyCode = 'CNY'
        ..version = 5
        ..members = [
          const LedgerMemberSummary(
            uuid: 'member-versioned',
            nickname: '成员',
            version: 4,
          ),
        ];
      final person = Person()
        ..uuid = 'person-versioned'
        ..name = '版本参与人'
        ..version = 3;
      final transaction = TransactionRecord()
        ..uuid = 'transaction-versioned'
        ..ledgerUuid = ledger.uuid
        ..amount = 21
        ..currencyCode = 'CNY'
        ..category = '交通'
        ..note = ''
        ..createdAt = DateTime(2026, 8, 26)
        ..version = 6;

      await database.saveLedger(ledger);
      await database.savePerson(person);
      await database.saveTransaction(transaction);

      expect((await database.getAllLedgers()).single.version, 5);
      expect((await database.getAllLedgers()).single.members.single.version, 4);
      expect((await database.getAllPeople()).single.version, 3);
      expect(
        (await database.getTransactionsForLedger(ledger.uuid)).single.version,
        6,
      );
    });

    test('round-trips transaction date precision', () async {
      await database.saveTransaction(
        TransactionRecord()
          ..uuid = 'tx-day'
          ..ledgerUuid = 'ledger-1'
          ..amount = 12
          ..currencyCode = 'CNY'
          ..category = '餐饮'
          ..note = ''
          ..createdAt = DateTime(2026, 11, 29)
          ..datePrecision = 'DAY',
      );

      final transaction = (await database.getTransactionsForLedger(
        'ledger-1',
      )).single;
      expect(transaction.datePrecision, 'DAY');
    });

    test(
      'round-trips accounting mode and defaults legacy rows to settle',
      () async {
        await database.saveTransaction(
          TransactionRecord()
            ..uuid = 'tx-record-only'
            ..ledgerUuid = 'ledger-1'
            ..accountingMode = TransactionRecord.accountingModeRecordOnly
            ..amount = 12
            ..currencyCode = 'CNY'
            ..category = '餐饮'
            ..note = ''
            ..personUuids = ['person-1']
            ..createdAt = DateTime(2026, 12, 2),
        );
        await database.saveTransaction(
          TransactionRecord()
            ..uuid = 'tx-legacy'
            ..ledgerUuid = 'ledger-1'
            ..amount = 8
            ..currencyCode = 'CNY'
            ..category = '交通'
            ..note = ''
            ..personUuids = ['person-1']
            ..createdAt = DateTime(2026, 12, 3),
        );

        final rows = await database.getTransactionsForLedger('ledger-1');
        expect(
          rows
              .singleWhere((row) => row.uuid == 'tx-record-only')
              .accountingMode,
          TransactionRecord.accountingModeRecordOnly,
        );
        expect(
          rows.singleWhere((row) => row.uuid == 'tx-legacy').accountingMode,
          TransactionRecord.accountingModeSettle,
        );
      },
    );

    test(
      'recovers a corrupted transaction list from the previous backup',
      () async {
        Future<void> save(String uuid, int day) => database.saveTransaction(
          TransactionRecord()
            ..uuid = uuid
            ..ledgerUuid = 'ledger-1'
            ..amount = 12
            ..currencyCode = 'CNY'
            ..category = '餐饮'
            ..note = ''
            ..createdAt = DateTime(2026, 11, day),
        );
        await save('tx-1', 20);
        await save('tx-2', 21);

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('local_store.guest.transactions.v2', '{not-json');

        final recovered = await database.getTransactionsForLedger('ledger-1');
        expect(recovered.map((transaction) => transaction.uuid), ['tx-1']);
      },
    );

    test(
      'throws a diagnostic error when primary and backup are both corrupt',
      () async {
        await database.saveTransaction(
          TransactionRecord()
            ..uuid = 'tx-1'
            ..ledgerUuid = 'ledger-1'
            ..amount = 12
            ..currencyCode = 'CNY'
            ..category = '餐饮'
            ..note = ''
            ..createdAt = DateTime(2026, 11, 20),
        );
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('local_store.guest.transactions.v2', '{bad');
        await prefs.setString(
          'local_store.guest.transactions.v2.backup',
          '[bad',
        );

        await expectLater(
          database.getTransactionsForLedger('ledger-1'),
          throwsA(isA<LocalStorageCorruptionException>()),
        );
      },
    );
  });
}
