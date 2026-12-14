import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/database/database_service.dart';
import 'package:simon_ledger_flutter/core/database/ledger_store.dart';
import 'package:simon_ledger_flutter/core/database/local_data_scope.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';
import 'package:simon_ledger_flutter/core/models/person.dart';
import 'package:simon_ledger_flutter/core/models/transaction_record.dart';
import 'package:simon_ledger_flutter/core/services/ledger_backup.dart';

void main() {
  late LedgerStore store;
  late DatabaseService db;
  const guestKey = 'local_store.guest.ledgers.v2';

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'local_store.scope_migration.v2': true,
      guestKey: jsonEncode([
        {
          'uuid': 'book',
          'name': '出行',
          'baseCurrencyCode': 'USD',
          'exchangeRateToCNY': 7,
          'personUuids': ['a', 'b'],
        },
      ]),
    });
    store = LedgerStore(
      await newDatabaseFactoryMemory().openDatabase('ledger'),
    );
    db = DatabaseService(store: store);
    addTearDown(store.database.close);
    await db.init();
  });

  test(
    'wallet repayment round trip keeps payer without a fake recipient',
    () async {
      for (final id in ['a', 'b']) {
        await db.savePerson(
          Person()
            ..uuid = id
            ..name = id,
        );
      }
      final row = TransactionRecord()
        ..uuid = 'return'
        ..ledgerUuid = 'book'
        ..type = 2
        ..amount = 7.5
        ..currencyCode = 'USD'
        ..payerPersonUuid = 'a'
        ..category = '结清'
        ..note = ''
        ..createdAt = DateTime(2026);
      await db.saveTransaction(row);
      final backup = LedgerBackup(db);
      await expectLater(backup.exportBytes(), throwsFormatException);
      await db.saveTransaction(row..category = '归还共同钱包');
      await backup.restore(backup.preview(await backup.exportBytes()));
      final copy = (await db.getAllLedgers()).singleWhere(
        (b) => b.uuid != 'book',
      );
      final restored = (await db.getTransactionsForLedger(copy.uuid)).single;
      expect(restored.payerPersonUuid, copy.personUuids.first);
      expect(restored.personUuids, isEmpty);
      expect(restored.category, '归还共同钱包');
    },
  );

  test('imports legacy data once, even after deleting the last row', () async {
    expect((await db.getAllLedgers()).single.name, '出行');
    await store.replace(guestKey, []);
    final restarted = DatabaseService(store: store);
    await restarted.init();
    expect(await restarted.getAllLedgers(), isEmpty);
    expect(
      (await SharedPreferences.getInstance()).getString(guestKey),
      contains('出行'),
    );
  });

  test('failure rolls back the whole mutation across collections', () async {
    await expectLater(
      db.exclusive(() async {
        await db.savePerson(
          Person()
            ..uuid = 'p'
            ..name = '未提交',
        );
        await db.saveLedger(
          Ledger()
            ..uuid = 'new'
            ..name = '新增'
            ..baseCurrencyCode = 'CNY',
        );
        throw StateError('interrupted');
      }),
      throwsStateError,
    );
    expect((await db.getAllPeople()).any((p) => p.uuid == 'p'), isFalse);
    expect((await db.getAllLedgers()).single.uuid, 'book');
  });

  test(
    'round trip appends separate local copies, preserving references and exact amounts',
    () async {
      for (final id in ['a', 'b']) {
        await db.savePerson(
          Person()
            ..uuid = id
            ..name = id,
        );
      }
      await db.saveTransaction(
        TransactionRecord()
          ..uuid = 'bill'
          ..ledgerUuid = 'book'
          ..amount = 100
          ..currencyCode = 'USD'
          ..personUuids = ['a', 'b']
          ..payerPersonUuid = 'a'
          ..splitMode = 'EXACT'
          ..personShareAmounts = {'a': 30, 'b': 70}
          ..category = '晚饭'
          ..note = '早安'
          ..createdAt = DateTime(2026, 1, 1)
          ..createdByUserUuid = 'private-user'
          ..pendingSync = true,
      );
      final backup = LedgerBackup(db);
      final data = await backup.exportBytes();
      expect(utf8.decode(data), isNot(contains('private-user')));
      final preview = backup.preview(data);
      expect(preview.transactionCount, 1);
      expect(preview.ledgerCount, 1);
      await backup.restore(preview);
      await expectLater(backup.restore(preview), throwsStateError);
      final books = await db.getAllLedgers();
      expect(books, hasLength(2));
      final copy = books.singleWhere((b) => b.uuid != 'book');
      expect(copy.isLocalOnly, isTrue);
      expect(copy.rateToCny('USD'), 7);
      final tx = (await db.getTransactionsForLedger(copy.uuid)).single;
      expect(tx.pendingSync, isFalse);
      expect(tx.personUuids, copy.personUuids);
      expect(tx.payerPersonUuid, copy.personUuids.first);
      expect(tx.personShareAmounts?[copy.personUuids.last], 70);
      expect(tx.note, '早安');
      expect(
        (await db.getTransactionsForLedger('book')).single.pendingSync,
        isTrue,
      );
    },
  );

  test(
    'account copies remain private and previews cannot cross scopes',
    () async {
      final one = DatabaseService(
        store: store,
        scope: const LocalDataScope.account('one'),
      );
      final two = DatabaseService(
        store: store,
        scope: const LocalDataScope.account('two'),
      );
      final backup = LedgerBackup(one);
      final preview = backup.preview(await backup.exportBytes());
      await expectLater(LedgerBackup(two).restore(preview), throwsStateError);
      await backup.restore(preview);
      expect(await one.getAllLedgers(), hasLength(2));
      expect(await two.getAllLedgers(), hasLength(1));
      expect(await db.getAllLedgers(), hasLength(1));
    },
  );

  test(
    'record-only rows round trip and reject hidden settlement data',
    () async {
      for (final id in ['a', 'b']) {
        await db.savePerson(
          Person()
            ..uuid = id
            ..name = id,
        );
      }
      final row = TransactionRecord()
        ..uuid = 'record-only'
        ..ledgerUuid = 'book'
        ..type = 0
        ..accountingMode = TransactionRecord.accountingModeRecordOnly
        ..amount = 100
        ..currencyCode = 'USD'
        ..personUuids = ['a', 'b']
        ..category = '餐饮'
        ..note = '只记账'
        ..createdAt = DateTime(2026, 7, 1);
      await db.saveTransaction(row);
      final backup = LedgerBackup(db);
      final data = await backup.exportBytes();
      expect(utf8.decode(data), contains('RECORD_ONLY'));

      await backup.restore(backup.preview(data));
      final books = await db.getAllLedgers();
      final copy = books.singleWhere((b) => b.uuid != 'book');
      final restored = (await db.getTransactionsForLedger(copy.uuid)).single;
      expect(
        restored.accountingMode,
        TransactionRecord.accountingModeRecordOnly,
      );
      expect(restored.payerPersonUuid, isNull);
      expect(restored.personShareAmounts, isNull);

      await db.saveTransaction(
        TransactionRecord()
          ..uuid = 'bad-record-only'
          ..ledgerUuid = 'book'
          ..type = 0
          ..accountingMode = TransactionRecord.accountingModeRecordOnly
          ..payerPersonUuid = 'a'
          ..amount = 10
          ..currencyCode = 'USD'
          ..personUuids = ['a']
          ..category = '餐饮'
          ..note = ''
          ..createdAt = DateTime(2026, 7, 2),
      );
      await expectLater(backup.exportBytes(), throwsFormatException);

      final parsed = jsonDecode(utf8.decode(data)) as Map<String, dynamic>;
      final inner = jsonDecode(parsed['payload'] as String) as Map<String, dynamic>;
      ((inner['rows'] as List).first as Map<String, dynamic>)['accounting'] =
          'UNKNOWN_MODE';
      final tamperedPayload = jsonEncode(inner);
      final tamperedBytes = Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'payload': tamperedPayload,
            'sha256': sha256.convert(utf8.encode(tamperedPayload)).toString(),
          }),
        ),
      );
      expect(() => backup.preview(tamperedBytes), throwsFormatException);
    },
  );

  test(
    'bad checksum, oversized and malformed files cannot modify ledgers',
    () async {
      final backup = LedgerBackup(db);
      final text = utf8.decode(await backup.exportBytes());
      expect(
        () => backup.preview(utf8.encode(text.replaceFirst('出行', '坏数据'))),
        throwsFormatException,
      );
      expect(() => backup.preview(Uint8List(0)), throwsFormatException);
      expect(
        () => backup.preview(Uint8List(LedgerBackup.maxBytes + 1)),
        throwsFormatException,
      );
      expect((await db.getAllLedgers()).single.name, '出行');
    },
  );
}
