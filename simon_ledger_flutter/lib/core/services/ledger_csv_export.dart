import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:share_plus/share_plus.dart';

import '../models/ledger.dart';
import '../models/money.dart';
import '../models/person.dart';
import '../models/person_lookup.dart';
import '../models/person_transaction_stats.dart';
import '../models/transaction_date_precision.dart';
import '../models/transaction_record.dart';

abstract final class LedgerCsvExporter {
  static const headers = [
    '发生日期',
    '类型',
    '分类',
    '原始金额',
    '币种',
    '换算人民币',
    '付款方式',
    '垫付人',
    '分摊方式',
    '参与人与各自分摊额',
    '备注',
    '添加人',
  ];

  static Uint8List buildBytes({
    required Ledger ledger,
    required List<TransactionRecord> transactions,
    required List<Person> people,
  }) {
    final peopleMap = peopleByUuid(people);
    final rows = <List<String>>[headers];
    for (final transaction in transactions) {
      rows.add(_row(transaction, ledger, peopleMap));
    }
    final text = '\uFEFF${rows.map(_encodeRow).join('\r\n')}\r\n';
    return Uint8List.fromList(utf8.encode(text));
  }

  static Future<ShareResult> share({
    required Ledger ledger,
    required List<TransactionRecord> transactions,
    required List<Person> people,
    String? subject,
    Rect? sharePositionOrigin,
  }) {
    final bytes = buildBytes(
      ledger: ledger,
      transactions: transactions,
      people: people,
    );
    final fileName = '${_safeName(ledger.name)}_流水_${_dateStamp()}.csv';
    return SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: 'text/csv', name: fileName)],
        fileNameOverrides: [fileName],
        subject: subject ?? 'Simon Ledger · ${ledger.name} 流水',
        title: '导出账本流水',
        sharePositionOrigin: sharePositionOrigin,
        downloadFallbackEnabled: true,
      ),
    );
  }

  static List<String> _row(
    TransactionRecord transaction,
    Ledger ledger,
    Map<String, Person> peopleMap,
  ) {
    final currency = transaction.currencyCode.trim().toUpperCase();
    final rate = ledger.rateToCny(currency);
    final converted = rate == null
        ? '—'
        : transactionAmountInCny(transaction, ledger).toStringAsFixed(2);
    final recordOnly = transaction.isRecordOnly;
    // A malformed split must not abort the whole export; fall back to names.
    var splitShares = const <String, int>{};
    if (!recordOnly) {
      try {
        splitShares = splitTransactionMinorUnits(
          transaction,
          transaction.amount,
          canonicalPersonUuidOf: (uuid) =>
              canonicalPersonUuidFor(peopleMap[uuid], uuid),
        );
      } on FormatException {
        splitShares = const <String, int>{};
      }
    }
    final participants = <String>[];
    for (final uuid in transaction.personUuids) {
      final name = peopleMap[uuid]?.name ?? '未知成员';
      final share = splitShares[uuid];
      // Record-only rows list who the entry belongs to, never a made-up split.
      if (recordOnly || share == null) {
        participants.add(name);
      } else {
        participants.add('$name ${(share / 100).toStringAsFixed(2)} $currency');
      }
    }
    final payer = transaction.payerPersonUuid == null
        ? null
        : peopleMap[transaction.payerPersonUuid!]?.name ?? '未知成员';
    final paymentMethod = recordOnly
        ? '纯记账'
        : transaction.type == 2
        ? '结清'
        : transaction.type == 1
        ? '收入'
        : payer == null
        ? '共同钱包'
        : '个人垫付';
    final splitMode = recordOnly
        ? '—'
        : transaction.type == 2
        ? '—'
        : switch (transaction.splitMode) {
            'EXACT' => '按金额',
            'SHARES' => '按份数',
            _ => '均摊',
          };
    final date = _date(transaction);
    return [
      date,
      switch (transaction.type) {
        1 => '收入',
        2 => '结清',
        _ => '支出',
      },
      transaction.category,
      transaction.amount.toStringAsFixed(2),
      currency,
      converted,
      paymentMethod,
      payer ?? '—',
      splitMode,
      transaction.type == 2 ? '—' : participants.join('；'),
      transaction.note,
      transaction.createdByNickname?.trim().isNotEmpty == true
          ? transaction.createdByNickname!.trim()
          : '—',
    ];
  }

  static String _date(TransactionRecord transaction) {
    final local = transaction.createdAt.toLocal();
    final date =
        '${local.year.toString().padLeft(4, '0')}-'
        '${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')}';
    if (TransactionDatePrecision.isDay(transaction.datePrecision)) {
      return date;
    }
    return '$date ${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }

  static String _encodeRow(List<String> fields) =>
      fields.map((field) => '"${field.replaceAll('"', '""')}"').join(',');

  static String _safeName(String name) {
    final cleaned = name
        .trim()
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
        .replaceAll(RegExp(r'\s+'), ' ');
    return cleaned.isEmpty ? 'SimonLedger' : cleaned;
  }

  static String _dateStamp() {
    final now = DateTime.now();
    return '${now.year}${now.month.toString().padLeft(2, '0')}'
        '${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}'
        '${now.minute.toString().padLeft(2, '0')}';
  }
}
