import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

import '../database/database_service.dart';
import '../database/local_data_scope.dart';
import '../models/ledger.dart';
import '../models/money.dart';
import '../models/person.dart';
import '../models/person_lookup.dart';
import '../models/person_transaction_stats.dart';
import '../models/transaction_record.dart';
import '../network/cache_session.dart';
import '../network/token_store.dart';

typedef _Row = Map<String, dynamic>;

class BackupPreview {
  BackupPreview._(
    this._scope,
    this._revision,
    this._books,
    this._people,
    this._rows,
  );
  final LocalDataScope _scope;
  final int _revision;
  final List<Ledger> _books;
  final List<Person> _people;
  final List<TransactionRecord> _rows;
  bool _used = false;
  int get ledgerCount => _books.length;
  int get transactionCount => _rows.length;
}

/// Portable data only. Never serialize credentials, cloud ownership, membership,
/// operation IDs, sync queues or the locally persisted account identifiers.
class LedgerBackup {
  LedgerBackup(this._db);
  final DatabaseService _db;
  static const maxBytes = 20 * 1024 * 1024;
  static const _format = 'simon-ledger/2';
  // v1 files predate accountingMode; their rows settle exactly as before.
  static const _legacyFormat = 'simon-ledger/1';

  Future<Uint8List> exportBytes() => CacheSession.run(
    () => _db.exclusive(() async {
      final books = await _db.getAllLedgers();
      if (books.isEmpty) throw const FormatException('没有可备份的账本');
      final rows = await _db.getTransactionsForLedgers(
        books.map((b) => b.uuid).toList(),
      );
      final people = peopleByUuid(await _db.getAllPeople(includeDeleted: true));
      String identity(String id) => canonicalPersonUuidFor(people[id], id);
      final refs = <String>{
        for (final book in books) ...book.personUuids,
        for (final t in rows) ...t.personUuids,
        for (final t in rows) ?t.payerPersonUuid,
      };
      final ids = refs.map(identity).toSet().toList()..sort();
      final byId = {for (final id in refs) identity(id): people[id]};
      final indexes = {for (var i = 0; i < ids.length; i++) ids[i]: i};
      int person(String uuid) => indexes[identity(uuid)]!;
      final bookIndex = {
        for (var i = 0; i < books.length; i++) books[i].uuid: i,
      };
      final payload = {
        'format': _format,
        'people': [
          for (final id in ids)
            {
              'name': byId[id]?.name ?? '未知成员',
              'avatar': byId[id]?.avatar ?? '🧑',
              'deleted': byId[id]?.isDeleted ?? false,
            },
        ],
        'books': [
          for (final b in books)
            {
              'name': b.name,
              'currency': b.baseCurrencyCode,
              'rates': b.effectiveCurrencyRatesToCny,
              'categories': b.customCategories,
              'people': b.personUuids.map(person).toSet().toList(),
            },
        ],
        'rows': [
          for (final t in rows)
            {
              'book': bookIndex[t.ledgerUuid],
              'amount': t.amount,
              'currency': t.currencyCode,
              'type': t.type,
              'category': t.category,
              'note': t.note,
              'date': t.createdAt.toIso8601String(),
              'precision': t.datePrecision,
              'payer': t.payerPersonUuid == null
                  ? null
                  : person(t.payerPersonUuid!),
              'mode': t.splitMode,
              'accounting': t.accountingMode,
              'people': t.personUuids.map(person).toList(),
              'amounts': _shares(t.personShareAmounts, person),
              'ratios': _shares(t.personShareRatios, person),
            },
        ],
      };
      // Verify the original text, since web and native can serialize the
      // same number differently (e.g. 100 vs 100.0).
      final encoded = jsonEncode(payload);
      final bytes = Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'payload': encoded,
            'sha256': sha256.convert(utf8.encode(encoded)).toString(),
          }),
        ),
      );
      preview(bytes); // Do not hand out a file this version cannot restore.
      await CacheSession.ensureCurrent();
      return bytes;
    }),
  );

  _Row? _shares(Map<String, double>? values, int Function(String) person) =>
      values == null
      ? null
      : {for (final e in values.entries) person(e.key).toString(): e.value};

  BackupPreview preview(Uint8List bytes) {
    if (bytes.length > maxBytes) throw const FormatException('备份文件超过 20 MiB');
    try {
      final envelope = jsonDecode(utf8.decode(bytes)) as _Row;
      final encoded = envelope['payload'] as String;
      if (sha256.convert(utf8.encode(encoded)).toString() !=
          envelope['sha256']) {
        throw const FormatException('备份校验失败，文件可能已损坏');
      }
      final data = jsonDecode(encoded) as _Row;
      final format = data['format'];
      if (format != _format && format != _legacyFormat) {
        throw const FormatException('不支持该备份版本');
      }
      return _parse(data);
    } on FormatException {
      rethrow;
    } on Object {
      throw const FormatException('备份结构或关联数据无效');
    }
  }

  BackupPreview _parse(_Row data) {
    const uuid = Uuid();
    final prefix = uuid.v4();
    String text(Object? raw) {
      if (raw is! String || raw.trim().isEmpty) {
        throw const FormatException('备份字段为空');
      }
      return raw;
    }

    final people = <Person>[];
    for (final p in (data['people'] as List).cast<_Row>()) {
      people.add(
        Person()
          ..uuid = '$prefix-p${people.length.toString().padLeft(8, "0")}'
          ..name = text(p['name'])
          ..avatar = p['avatar'] as String
          ..isDeleted = p['deleted'] as bool,
      );
    }
    String person(Object? i) => people[i as int].uuid;
    List<String> members(_Row row) =>
        (row['people'] as List).map(person).toList();
    Map<String, double>? shares(Object? raw) => raw == null
        ? null
        : {
            for (final e in (raw as _Row).entries)
              person(int.parse(e.key)): (e.value as num).toDouble(),
          };
    final books = <Ledger>[];
    for (final b in (data['books'] as List).cast<_Row>()) {
      final currency = text(b['currency']);
      final rates = Ledger.decodeCurrencyRates(b['rates']);
      if (rates.length != (b['rates'] as Map).length ||
          rates[currency] == null) {
        throw const FormatException('备份汇率无效');
      }
      books.add(
        Ledger()
          ..uuid = uuid.v4()
          ..name = '${text(b['name'])}（恢复）'
          ..baseCurrencyCode = currency
          ..exchangeRateToCNY = rates[currency]!
          ..currencyRatesToCny = rates
          ..customCategories = Ledger.decodeCustomCategories(b['categories'])
          ..personUuids = members(b),
      );
    }
    if (books.isEmpty) throw const FormatException('备份中没有账本');
    final rows = <TransactionRecord>[];
    for (final row in (data['rows'] as List).cast<_Row>()) {
      final rawAccounting = row['accounting'];
      final normalizedAccounting = rawAccounting == null
          ? TransactionRecord.accountingModeSettle
          : text(rawAccounting).toUpperCase();
      final t = TransactionRecord()
        ..uuid = uuid.v4()
        ..ledgerUuid = books[row['book'] as int].uuid
        ..amount = (row['amount'] as num).toDouble()
        ..type = row['type'] as int
        ..currencyCode = text(row['currency'])
        ..category = row['category'] as String
        ..note = row['note'] as String
        ..createdAt = DateTime.parse(text(row['date']))
        ..datePrecision = text(row['precision'])
        ..payerPersonUuid = row['payer'] == null ? null : person(row['payer'])
        ..personUuids = members(row)
        ..splitMode = text(row['mode'])
        ..accountingMode = normalizedAccounting
        ..personShareAmounts = shares(row['amounts'])
        ..personShareRatios = shares(row['ratios']);
      if (transactionAmountError(t.amount) != null ||
          !const [0, 1, 2].contains(t.type) ||
          !const ['EQUAL', 'EXACT', 'SHARES'].contains(t.splitMode) ||
          !const [
            TransactionRecord.accountingModeSettle,
            TransactionRecord.accountingModeRecordOnly,
          ].contains(t.accountingMode) ||
          !const ['DAY', 'TIME'].contains(t.datePrecision) ||
          (t.isRecordOnly &&
              (t.type == 2 ||
                  t.payerPersonUuid != null ||
                  t.splitMode != 'EQUAL' ||
                  (t.personShareAmounts?.isNotEmpty ?? false) ||
                  (t.personShareRatios?.isNotEmpty ?? false) ||
                  t.personUuids.isEmpty)) ||
          t.personUuids.toSet().length != t.personUuids.length ||
          (t.type == 2 &&
              (t.payerPersonUuid == null ||
                  (t.category == TransactionRecord.walletSettlementCategory
                      ? !t.isWalletSettlement ||
                            (t.personShareAmounts?.isNotEmpty ?? false) ||
                            (t.personShareRatios?.isNotEmpty ?? false)
                      : t.personUuids.length != 1 ||
                            t.personUuids.single == t.payerPersonUuid) ||
                  t.splitMode != 'EQUAL'))) {
        throw const FormatException('备份流水数据无效');
      }
      splitTransactionMinorUnits(t, t.amount);
      rows.add(t);
    }
    return BackupPreview._(
      _db.scope,
      TokenStore.sessionRevision,
      books,
      people,
      rows,
    );
  }

  Future<void> restore(BackupPreview preview) => CacheSession.run(() async {
    if (preview._used ||
        preview._scope != _db.scope ||
        preview._revision != TokenStore.sessionRevision) {
      throw StateError('请在当前账号下重新选择备份');
    }
    preview._used = true;
    await _db.appendLocalCopies(preview._books, preview._people, preview._rows);
  });
}
