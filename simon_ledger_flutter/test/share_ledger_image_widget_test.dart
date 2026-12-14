import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';
import 'package:simon_ledger_flutter/core/models/person.dart';
import 'package:simon_ledger_flutter/core/models/transaction_record.dart';
import 'package:simon_ledger_flutter/features/ledgers/presentation/widgets/share_ledger_image_widget.dart';

void main() {
  testWidgets('share ledger image renders without bottom overflow', (
    tester,
  ) async {
    final ledger = Ledger()
      ..uuid = 'ledger-share-image'
      ..name = '端午旅行共享账本'
      ..baseCurrencyCode = 'USD'
      ..exchangeRateToCNY = 7.2
      ..personUuids = List.generate(8, (index) => 'person-$index');

    final people = List.generate(8, (index) {
      return Person()
        ..uuid = 'person-$index'
        ..name = '成员${index + 1}'
        ..avatar = index.isEven ? '🙂' : '😎';
    });

    final transactions = List.generate(18, (index) {
      return TransactionRecord()
        ..uuid = 'transaction-$index'
        ..ledgerUuid = ledger.uuid
        ..type = index.isEven ? 0 : 1
        ..amount = 123456.78 + index
        ..currencyCode = index.isEven ? 'USD' : 'CNY'
        ..category = index.isEven ? '餐饮' : '红包'
        ..note = index % 3 == 0
            ? '这是一条比较长的备注，用来验证导出图片在底部和右侧都不会出现 overflow 提示。'
            : ''
        ..personUuids = ['person-${index % people.length}']
        ..createdAt = DateTime(2026, 6, 4, 10, index);
    });

    await tester.binding.setSurfaceSize(const Size(420, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Center(
              child: SizedBox(
                width: 400,
                child: ShareLedgerImageWidget(
                  ledger: ledger,
                  transactions: transactions,
                  summaryTransactions: transactions,
                  peoplePool: people,
                  pageIndex: 2,
                  totalPages: 3,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.textContaining('Simon Ledger'), findsOneWidget);
    expect(find.textContaining('流水明细 · 第 2/3 页'), findsOneWidget);
    expect(find.textContaining('结余 ('), findsNothing);
  });

  testWidgets('share image includes settlement, display currency and filters', (
    tester,
  ) async {
    final ledger = Ledger()
      ..uuid = 'ledger-settlement'
      ..name = '川西自驾'
      ..baseCurrencyCode = 'USD'
      ..exchangeRateToCNY = 7.2
      ..personUuids = ['person-a', 'person-b'];
    final people = [
      Person()
        ..uuid = 'person-a'
        ..name = '阿甲'
        ..avatar = '🙂',
      Person()
        ..uuid = 'person-b'
        ..name = '阿乙'
        ..avatar = '😎',
    ];
    final transaction = TransactionRecord()
      ..uuid = 'tx-settlement'
      ..ledgerUuid = ledger.uuid
      ..type = 0
      ..amount = 72
      ..currencyCode = 'CNY'
      ..category = '加油'
      ..note = ''
      ..payerPersonUuid = 'person-a'
      ..personUuids = ['person-b']
      ..createdAt = DateTime(2026, 6, 4, 10);

    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Center(
              child: SizedBox(
                width: 400,
                child: ShareLedgerImageWidget(
                  ledger: ledger,
                  transactions: [transaction],
                  peoplePool: people,
                  displayCurrency: 'USD',
                  filterSummary: '筛选：本月 · 2 人',
                  rateSummary: '1 USD = 7.20 CNY',
                  pageIndex: 1,
                  totalPages: 1,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.textContaining('代付结算'), findsOneWidget);
    expect(find.textContaining('阿甲'), findsWidgets);
    expect(find.textContaining('→'), findsWidgets);
    expect(find.text('结余 (USD)'), findsOneWidget);
    expect(find.textContaining('筛选：本月'), findsOneWidget);
    expect(find.textContaining('1 USD = 7.20 CNY'), findsOneWidget);
  });

  testWidgets('record-only rows keep totals but skip settlement', (
    tester,
  ) async {
    final ledger = Ledger()
      ..uuid = 'ledger-record-only'
      ..name = '只记一笔'
      ..baseCurrencyCode = 'CNY'
      ..personUuids = ['person-a', 'person-b'];
    final people = [
      Person()
        ..uuid = 'person-a'
        ..name = '阿甲'
        ..avatar = '🙂',
      Person()
        ..uuid = 'person-b'
        ..name = '阿乙'
        ..avatar = '😎',
    ];
    final transaction = TransactionRecord()
      ..uuid = 'tx-record-only'
      ..ledgerUuid = ledger.uuid
      ..type = 0
      ..accountingMode = TransactionRecord.accountingModeRecordOnly
      ..amount = 66
      ..currencyCode = 'CNY'
      ..category = '房租'
      ..note = ''
      ..personUuids = ['person-a', 'person-b']
      ..createdAt = DateTime(2026, 6, 4, 10);

    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Center(
              child: SizedBox(
                width: 400,
                child: ShareLedgerImageWidget(
                  ledger: ledger,
                  transactions: [transaction],
                  peoplePool: people,
                  pageIndex: 1,
                  totalPages: 1,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('纯记账'), findsOneWidget);
    expect(find.text('66.00'), findsWidgets);
    expect(find.textContaining('代付结算'), findsNothing);
  });
}
