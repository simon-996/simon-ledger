import 'transaction_record.dart';
import 'money.dart';

class PersonTransactionStats {
  PersonTransactionStats({
    required this.personBalances,
    required this.settlements,
    required this.minimumSettlements,
  });

  final Map<String, double> personBalances;

  /// Pairwise debts derived from original payments ("按代付明细").
  final List<PersonSettlement> settlements;

  /// Deterministic minimum-transfer list ("最少转账").
  final List<PersonSettlement> minimumSettlements;
}

class PersonSettlement {
  const PersonSettlement({
    required this.fromPersonUuid,
    required this.toPersonUuid,
    required this.amount,
  });

  final String fromPersonUuid;
  final String toPersonUuid;
  final double amount;
}

Map<String, int> splitMoneyMinorUnits(
  double amount,
  Iterable<String> personUuids, {
  String Function(String uuid)? canonicalPersonUuidOf,
}) {
  final cents = moneyMinorUnits(amount);
  final people = personUuids.toSet().toList()
    ..sort((left, right) {
      final order = (canonicalPersonUuidOf?.call(left) ?? left).compareTo(
        canonicalPersonUuidOf?.call(right) ?? right,
      );
      return order == 0 ? left.compareTo(right) : order;
    });
  return {
    for (var index = 0; index < people.length; index++)
      people[index]:
          cents ~/ people.length + (index < cents % people.length ? 1 : 0),
  };
}

Map<String, int> splitTransactionMinorUnits(
  TransactionRecord transaction,
  double amount, {
  String Function(String uuid)? canonicalPersonUuidOf,
}) {
  final cents = moneyMinorUnits(amount);
  final people = transaction.personUuids.toSet().toList()
    ..sort((left, right) {
      final order = (canonicalPersonUuidOf?.call(left) ?? left).compareTo(
        canonicalPersonUuidOf?.call(right) ?? right,
      );
      return order == 0 ? left.compareTo(right) : order;
    });
  if (people.isEmpty) return {};

  if (transaction.splitMode == 'EXACT') {
    final amounts = transaction.personShareAmounts;
    if (amounts != null && amounts.isNotEmpty) {
      final result = <String, int>{};
      var total = 0;
      for (final personUuid in people) {
        final value = amounts[personUuid];
        if (value == null || value <= 0) {
          result.clear();
          total = -1;
          break;
        }
        final share = moneyMinorUnits(value);
        result[personUuid] = share;
        total += share;
      }
      if (total == cents) return result;
    }
  }

  if (transaction.splitMode == 'SHARES') {
    final ratios = transaction.personShareRatios;
    if (ratios != null && ratios.isNotEmpty) {
      final weights = <String, double>{};
      var weightTotal = 0.0;
      for (final personUuid in people) {
        final value = ratios[personUuid];
        if (value == null || value <= 0) {
          weights.clear();
          break;
        }
        weights[personUuid] = value;
        weightTotal += value;
      }
      if (weights.isNotEmpty && weightTotal > 0) {
        final result = <String, int>{};
        var allocated = 0;
        for (var index = 0; index < people.length; index++) {
          final personUuid = people[index];
          final share = index == people.length - 1
              ? cents - allocated
              : (cents * weights[personUuid]! / weightTotal).floor();
          result[personUuid] = share;
          allocated += share;
        }
        return result;
      }
    }
  }

  return splitMoneyMinorUnits(
    amount,
    people,
    canonicalPersonUuidOf: canonicalPersonUuidOf,
  );
}

PersonTransactionStats calculatePersonTransactionStats(
  Iterable<TransactionRecord> transactions, {
  double Function(TransactionRecord transaction)? amountOf,
  String Function(String uuid)? canonicalPersonUuidOf,
}) {
  String canonical(String uuid) => canonicalPersonUuidOf?.call(uuid) ?? uuid;

  final personBalances = <String, int>{};
  final netSettlementMap = <String, int>{};

  for (final transaction in transactions) {
    if (transaction.personUuids.isEmpty) continue;

    final amount = amountOf?.call(transaction) ?? transaction.amount;
    final cents = moneyMinorUnits(amount);
    final shares = <String, int>{};
    for (final entry in splitTransactionMinorUnits(
      transaction,
      amount,
      canonicalPersonUuidOf: canonicalPersonUuidOf,
    ).entries) {
      final personUuid = canonical(entry.key);
      shares[personUuid] = (shares[personUuid] ?? 0) + entry.value;
    }
    final people = shares.keys;

    if (transaction.type == 2) {
      final rawPayerPersonUuid = transaction.payerPersonUuid;
      final payerPersonUuid =
          rawPayerPersonUuid == null || rawPayerPersonUuid.isEmpty
          ? null
          : canonical(rawPayerPersonUuid);
      final recipient = people.length == 1 ? people.first : null;
      if (payerPersonUuid == null || recipient == null) {
        continue;
      }
      personBalances[payerPersonUuid] =
          (personBalances[payerPersonUuid] ?? 0) + cents;
      personBalances[recipient] = (personBalances[recipient] ?? 0) - cents;
      _addNetSettlement(
        netSettlementMap,
        fromPersonUuid: recipient,
        toPersonUuid: payerPersonUuid,
        amount: cents,
      );
      continue;
    }

    if (transaction.type == 1) {
      for (final personUuid in people) {
        personBalances[personUuid] =
            (personBalances[personUuid] ?? 0) + shares[personUuid]!;
      }
      continue;
    }

    final rawPayerPersonUuid = transaction.payerPersonUuid;
    final payerPersonUuid =
        rawPayerPersonUuid == null || rawPayerPersonUuid.isEmpty
        ? null
        : canonical(rawPayerPersonUuid);
    if (payerPersonUuid == null) {
      for (final personUuid in people) {
        personBalances[personUuid] =
            (personBalances[personUuid] ?? 0) - shares[personUuid]!;
      }
      continue;
    }

    personBalances[payerPersonUuid] =
        (personBalances[payerPersonUuid] ?? 0) + cents;
    for (final personUuid in people) {
      personBalances[personUuid] =
          (personBalances[personUuid] ?? 0) - shares[personUuid]!;
      if (personUuid == payerPersonUuid) continue;
      _addNetSettlement(
        netSettlementMap,
        fromPersonUuid: personUuid,
        toPersonUuid: payerPersonUuid,
        amount: shares[personUuid]!,
      );
    }
  }

  final settlements =
      netSettlementMap.entries.where((entry) => entry.value > 0).map((entry) {
        final parts = entry.key.split('->');
        return PersonSettlement(
          fromPersonUuid: parts[0],
          toPersonUuid: parts[1],
          amount: entry.value / 100,
        );
      }).toList()..sort((left, right) => right.amount.compareTo(left.amount));

  return PersonTransactionStats(
    personBalances: personBalances.map(
      (key, value) => MapEntry(key, value / 100),
    ),
    settlements: settlements,
    minimumSettlements: minimumSettlementsFromBalances(
      personBalances.map((key, value) => MapEntry(key, value / 100)),
    ),
  );
}

/// Greedy debt simplification: creditors and debtors are matched from
/// largest to smallest, with UUID as the deterministic tie-breaker.
List<PersonSettlement> minimumSettlementsFromBalances(
  Map<String, double> balances,
) {
  final cents = <String, int>{
    for (final entry in balances.entries)
      entry.key: moneyMinorUnits(entry.value),
  };
  final creditors = <_BalanceCursor>[
    for (final entry in cents.entries)
      if (entry.value > 0) _BalanceCursor(entry.key, entry.value),
  ]..sort(_descendingBalance);
  final debtors = <_BalanceCursor>[
    for (final entry in cents.entries)
      if (entry.value < 0) _BalanceCursor(entry.key, -entry.value),
  ]..sort(_descendingBalance);

  final result = <PersonSettlement>[];
  var creditorIndex = 0;
  var debtorIndex = 0;
  while (creditorIndex < creditors.length && debtorIndex < debtors.length) {
    final creditor = creditors[creditorIndex];
    final debtor = debtors[debtorIndex];
    final amount = creditor.remaining < debtor.remaining
        ? creditor.remaining
        : debtor.remaining;
    if (amount > 0) {
      result.add(
        PersonSettlement(
          fromPersonUuid: debtor.personUuid,
          toPersonUuid: creditor.personUuid,
          amount: amount / 100,
        ),
      );
      creditor.remaining -= amount;
      debtor.remaining -= amount;
    }
    if (creditor.remaining == 0) creditorIndex++;
    if (debtor.remaining == 0) debtorIndex++;
  }
  return result;
}

int _descendingBalance(_BalanceCursor left, _BalanceCursor right) {
  final byAmount = right.remaining.compareTo(left.remaining);
  return byAmount == 0 ? left.personUuid.compareTo(right.personUuid) : byAmount;
}

class _BalanceCursor {
  _BalanceCursor(this.personUuid, this.remaining);

  final String personUuid;
  int remaining;
}

void _addNetSettlement(
  Map<String, int> settlementMap, {
  required String fromPersonUuid,
  required String toPersonUuid,
  required int amount,
}) {
  final key = '$fromPersonUuid->$toPersonUuid';
  final reverseKey = '$toPersonUuid->$fromPersonUuid';
  final reverseAmount = settlementMap[reverseKey] ?? 0;

  if (reverseAmount >= amount) {
    final nextReverseAmount = reverseAmount - amount;
    if (nextReverseAmount <= 0) {
      settlementMap.remove(reverseKey);
    } else {
      settlementMap[reverseKey] = nextReverseAmount;
    }
    return;
  }

  settlementMap.remove(reverseKey);
  settlementMap[key] = (settlementMap[key] ?? 0) + amount - reverseAmount;
}
