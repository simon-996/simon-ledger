import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';
import 'package:simon_ledger_flutter/core/models/person.dart';
import 'package:simon_ledger_flutter/core/models/transaction_record.dart';
import 'package:simon_ledger_flutter/core/services/ledger_csv_export.dart';

void main() {
  final ledger = Ledger()
    ..uuid = 'ledger-1'
    ..name = '东京旅行,2026'
    ..baseCurrencyCode = 'JPY'
    ..exchangeRateToCNY = 0.052;

  Person person(String uuid, String name) => Person()
    ..uuid = uuid
    ..name = name;

  test('CSV has UTF-8 BOM, required headers and renderable amounts', () {
    final people = [person('a', '张三'), person('b', '李四')];
    final expense = TransactionRecord()
      ..uuid = 'tx-1'
      ..ledgerUuid = 'ledger-1'
      ..type = 0
      ..payerPersonUuid = 'a'
      ..amount = 100
      ..currencyCode = 'JPY'
      ..category = '餐饮'
      ..personUuids = ['a', 'b']
      ..splitMode = 'EQUAL'
      ..note = '便利店, "早餐"'
      ..datePrecision = 'TIME'
      ..createdAt = DateTime(2026, 11, 30, 14, 5)
      ..createdByNickname = '陈希萌';

    final bytes = LedgerCsvExporter.buildBytes(
      ledger: ledger,
      transactions: [expense],
      people: people,
    );
    final csv = utf8.decode(bytes);

    expect(bytes.sublist(0, 3), [0xEF, 0xBB, 0xBF]);
    expect(
      csv.split('\r\n').first,
      '"发生日期","类型","分类","原始金额","币种","换算人民币","付款方式","垫付人","分摊方式","参与人与各自分摊额","备注","添加人"',
    );
    expect(
      csv,
      contains(
        '"2026-11-30 14:05","支出","餐饮","100.00","JPY","5.20","个人垫付","张三","均摊"',
      ),
    );
    expect(csv, contains('张三 50.00 JPY；李四 50.00 JPY'));
    expect(csv, contains('"便利店, ""早餐"""'));
    expect(csv, contains('"陈希萌"'));
  });

  test('结清 rows use settlement labels and omit participant shares', () {
    final settlement = TransactionRecord()
      ..uuid = 'tx-2'
      ..ledgerUuid = 'ledger-1'
      ..type = 2
      ..payerPersonUuid = 'a'
      ..amount = 50
      ..currencyCode = 'JPY'
      ..category = '结清'
      ..personUuids = ['b']
      ..note = '已结清'
      ..createdAt = DateTime(2026, 11, 30, 15);

    final csv = utf8.decode(
      LedgerCsvExporter.buildBytes(
        ledger: ledger,
        transactions: [settlement],
        people: [person('a', '张三'), person('b', '李四')],
      ),
    );
    expect(
      csv,
      contains('"结清","结清","50.00","JPY","2.60","结清","张三","—","—","已结清"'),
    );
  });

  test('纯记账 rows mark the mode and list names without fake shares', () {
    final recordOnly = TransactionRecord()
      ..uuid = 'tx-3'
      ..ledgerUuid = 'ledger-1'
      ..type = 0
      ..accountingMode = TransactionRecord.accountingModeRecordOnly
      ..amount = 80
      ..currencyCode = 'JPY'
      ..category = '餐饮'
      ..personUuids = ['a', 'b']
      ..note = '只记账'
      ..createdAt = DateTime(2026, 11, 30, 16);

    final csv = utf8.decode(
      LedgerCsvExporter.buildBytes(
        ledger: ledger,
        transactions: [recordOnly],
        people: [person('a', '张三'), person('b', '李四')],
      ),
    );

    expect(
      csv,
      contains('"支出","餐饮","80.00","JPY","4.16","纯记账","—","—","张三；李四","只记账"'),
    );
    expect(csv, isNot(contains('张三 40.00')));
  });
}
