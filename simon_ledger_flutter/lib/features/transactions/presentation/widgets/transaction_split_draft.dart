import '../../../../core/models/money.dart';
import '../../../../core/models/person_transaction_stats.dart';
import '../../../../core/models/transaction_record.dart';

typedef SplitPreview = ({String? error, Map<String, int> cents});

/// A single draft is shared by the amount field, participant selection and
/// split editor. Preserve selection order for the server's final remainder.
class TransactionSplitDraft {
  String mode = 'EQUAL';
  final amounts = <String, String>{};
  final ratios = <String, String>{};

  void reset() {
    mode = 'EQUAL';
    amounts.clear();
    ratios.clear();
  }

  void restore(TransactionRecord row) {
    reset();
    if (row.type == 2 || row.personUuids.length < 2) return;
    mode = row.splitMode;
    for (final entry in (row.personShareAmounts ?? {}).entries) {
      amounts[entry.key] = entry.value.toStringAsFixed(2);
    }
    for (final entry in (row.personShareRatios ?? {}).entries) {
      ratios[entry.key] = entry.value.toString();
    }
  }

  void select(String next, Set<String> ids, double? total) {
    mode = next;
    sync(ids, total);
  }

  void sync(Set<String> ids, double? total) {
    amounts.removeWhere((id, _) => !ids.contains(id));
    ratios.removeWhere((id, _) => !ids.contains(id));
    if (ids.length < 2) return;
    if (mode == 'SHARES') {
      for (final id in ids) {
        ratios.putIfAbsent(id, () => '1');
      }
    } else if (mode == 'EXACT' &&
        amounts.isEmpty &&
        total != null &&
        transactionAmountError(total) == null) {
      final cents = moneyMinorUnits(total);
      var i = 0;
      for (final id in ids) {
        final share = cents ~/ ids.length + (i++ < cents % ids.length ? 1 : 0);
        amounts[id] = (share / 100).toStringAsFixed(2);
      }
    }
  }

  String? inferredTotal(Iterable<String> ids) {
    if (mode != 'EXACT') return null;
    var cents = 0;
    for (final id in ids) {
      final value = double.tryParse(amounts[id] ?? '');
      if (value == null || transactionAmountError(value) != null) return null;
      cents += moneyMinorUnits(value);
    }
    return cents > 0 ? (cents / 100).toStringAsFixed(2) : null;
  }

  void apply(TransactionRecord row) {
    final ids = row.personUuids;
    row.splitMode = row.type == 2 || ids.length < 2 ? 'EQUAL' : mode;
    row.personShareAmounts = row.splitMode == 'EXACT'
        ? {for (final id in ids) id: double.parse(amounts[id]!)}
        : null;
    row.personShareRatios = row.splitMode == 'SHARES'
        ? {for (final id in ids) id: double.parse(ratios[id]!)}
        : null;
  }

  String? error(Set<String> ids, double? total) {
    if (mode == 'EQUAL' || ids.length < 2) return null;
    if (mode == 'EXACT') {
      final sum = inferredTotal(ids);
      if (sum == null) return '请为每位成员填写有效的分摊金额';
      if (total == null ||
          transactionAmountError(total) != null ||
          moneyMinorUnits(double.parse(sum)) != moneyMinorUnits(total)) {
        return '分摊金额之和必须等于总金额';
      }
      return null;
    }
    return preview(ids, ratios, total).error;
  }

  static SplitPreview preview(
    Iterable<String> ids,
    Map<String, String> ratios,
    double? total,
  ) {
    final weights = <String, double>{};
    for (final id in ids) {
      final text = ratios[id]?.trim() ?? '';
      final value = double.tryParse(text);
      if (value == null || !value.isFinite || value <= 0) {
        return (error: '请为每位成员填写大于 0 的份数', cents: const {});
      }
      if (value >= 1e16 ||
          value < 0.000001 ||
          value != double.parse(value.toStringAsFixed(6))) {
        return (error: '份数最多 16 位整数、6 位小数', cents: const {});
      }
      weights[id] = value;
    }
    if (total == null || transactionAmountError(total) != null) {
      return (error: null, cents: const {});
    }
    final row = TransactionRecord()
      ..amount = total
      ..personUuids = ids.toList()
      ..splitMode = 'SHARES'
      ..personShareRatios = weights;
    try {
      return (error: null, cents: splitTransactionMinorUnits(row, total));
    } on FormatException catch (e) {
      return (error: e.message, cents: const {});
    }
  }
}
