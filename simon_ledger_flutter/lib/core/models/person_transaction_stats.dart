import 'dart:math' as math;

import 'transaction_record.dart';
import 'money.dart';

class PersonTransactionStats {
  PersonTransactionStats({
    required this.personBalances,
    this.walletDebts = const {},
    required this.settlements,
    required this.minimumSettlements,
  });

  final Map<String, double> personBalances;

  /// Positive amounts are owed to the shared wallet, separate from personal advances.
  final Map<String, double> walletDebts;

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
  final orderedPeople = transaction.personUuids.toSet().toList();
  if (orderedPeople.isEmpty) return {};
  final sortedPeople = [...orderedPeople]
    ..sort(_personOrder(canonicalPersonUuidOf));
  if (cents == 0) {
    return {for (final personUuid in sortedPeople) personUuid: 0};
  }

  final mode = transaction.splitMode;
  if (mode != 'EXACT' && mode != 'SHARES') {
    return splitMoneyMinorUnits(
      amount,
      sortedPeople,
      canonicalPersonUuidOf: canonicalPersonUuidOf,
    );
  }

  // The API stores each participant's share in the transaction currency.
  // Re-using those weights keeps the same split after the user switches the
  // display currency, instead of comparing them with the converted total.
  if (mode == 'EXACT') {
    if (transaction.personShareAmounts == null ||
        transaction.personShareAmounts!.isEmpty) {
      throw const FormatException('每个参与人都必须填写分摊值');
    }
    final weights = _shareWeights(
      transaction.personShareAmounts,
      orderedPeople,
      canonicalPersonUuidOf,
      transaction.amount,
      requireSumMatch: true,
    )!;
    return _allocateByWeights(cents, sortedPeople, weights);
  }

  final storedWeights = _shareWeights(
    transaction.personShareAmounts,
    orderedPeople,
    canonicalPersonUuidOf,
    transaction.amount,
    requireSumMatch: false,
  );
  if (storedWeights != null) {
    return _allocateByWeights(cents, sortedPeople, storedWeights);
  }

  final ratios = transaction.personShareRatios;
  if (ratios == null || ratios.isEmpty) {
    throw const FormatException('每个参与人都必须填写分摊值');
  }
  final ratioWeights = _ratioWeights(
    ratios,
    orderedPeople,
    canonicalPersonUuidOf,
  );
  // The server persists the rounded shares in the original currency. Convert
  // that same plan offline, including when the display total is only one cent.
  final original = _allocateSequentialHalfUp(
    moneyMinorUnits(transaction.amount),
    orderedPeople,
    ratioWeights,
  );
  if (cents == moneyMinorUnits(transaction.amount)) return original;
  return _allocateByWeights(
    cents,
    sortedPeople,
    original.map((key, value) => MapEntry(key, BigInt.from(value))),
  );
}

/// Share amounts persisted by the API, expressed in original-currency minor
/// units. Returns `null` when the values are absent or cannot be trusted so
/// the caller can fall back to ratios; throws for EXACT rows because silently
/// switching them to an equal split would change what each person owes.
Map<String, BigInt>? _shareWeights(
  Map<String, double>? amounts,
  List<String> people,
  String Function(String uuid)? canonicalPersonUuidOf,
  double originalAmount, {
  required bool requireSumMatch,
}) {
  if (amounts == null || amounts.isEmpty) return null;
  final weights = <String, BigInt>{};
  var total = BigInt.zero;
  for (final personUuid in people) {
    final value = _shareValueOf(amounts, personUuid, canonicalPersonUuidOf);
    if (value == null || !value.isFinite || value <= 0) {
      if (requireSumMatch) {
        throw const FormatException('按金额分摊时每人金额必须大于 0');
      }
      return null;
    }
    final minorUnits = BigInt.from(moneyMinorUnits(value));
    weights[personUuid] = minorUnits;
    total += minorUnits;
  }
  if (total != BigInt.from(moneyMinorUnits(originalAmount))) {
    if (requireSumMatch) {
      throw const FormatException('分摊金额之和必须等于总金额');
    }
    return null;
  }
  return weights;
}

double? _shareValueOf(
  Map<String, double> values,
  String personUuid,
  String Function(String uuid)? canonicalPersonUuidOf,
) {
  final direct = values[personUuid];
  if (direct != null && direct > 0) return direct;
  if (canonicalPersonUuidOf == null) return direct;
  final canonicalId = canonicalPersonUuidOf(personUuid);
  var total = 0.0;
  var found = false;
  for (final entry in values.entries) {
    if (canonicalPersonUuidOf(entry.key) != canonicalId) continue;
    total += entry.value;
    found = true;
  }
  return found ? total : direct;
}

/// Exact decimal ratios expanded to integer weights, in the participant order
/// the transaction was created with. Keeping that order makes the remainder
/// land on the same person as `SplitRules.resolve` on the API.
Map<String, BigInt> _ratioWeights(
  Map<String, double> ratios,
  List<String> people,
  String Function(String uuid)? canonicalPersonUuidOf,
) {
  final decimals = <String, ({BigInt numerator, BigInt denominator})>{};
  for (final personUuid in people) {
    final value = _shareValueOf(ratios, personUuid, canonicalPersonUuidOf);
    if (value == null || !value.isFinite || value <= 0) {
      throw const FormatException('按份数分摊时每人份数必须大于 0');
    }
    decimals[personUuid] = exactDecimalRatio(value);
  }
  var denominator = BigInt.one;
  for (final value in decimals.values) {
    // Decimal denominators are powers of ten.
    if (value.denominator > denominator) denominator = value.denominator;
  }
  return {
    for (final entry in decimals.entries)
      entry.key:
          entry.value.numerator * (denominator ~/ entry.value.denominator),
  };
}

/// Distributes [cents] by weight with the largest-remainder method. Ties are
/// broken by the canonical participant order, so the result is deterministic.
Map<String, int> _allocateByWeights(
  int cents,
  List<String> people,
  Map<String, BigInt> weights,
) {
  final total = weights.values.fold(BigInt.zero, (sum, value) => sum + value);
  if (total <= BigInt.zero) {
    throw const FormatException('分摊后每人金额必须大于 0');
  }
  final result = <String, int>{};
  final remainders = <String, BigInt>{};
  final positions = <String, int>{};
  var allocated = 0;
  for (var index = 0; index < people.length; index++) {
    final personUuid = people[index];
    positions[personUuid] = index;
    final scaled = BigInt.from(cents) * weights[personUuid]!;
    final base = scaled ~/ total;
    result[personUuid] = base.toInt();
    remainders[personUuid] = scaled.remainder(total);
    allocated += base.toInt();
  }
  final leftover = cents - allocated;
  if (leftover > 0) {
    final order = [...people]
      ..sort((left, right) {
        final byRemainder = remainders[right]!.compareTo(remainders[left]!);
        return byRemainder != 0
            ? byRemainder
            : positions[left]!.compareTo(positions[right]!);
      });
    for (var index = 0; index < leftover && index < order.length; index++) {
      final personUuid = order[index];
      result[personUuid] = result[personUuid]! + 1;
    }
  }
  return result;
}

/// Mirrors `SplitRules.resolve` for SHARES: every non-final row is rounded
/// HALF_UP and the final row takes what is left. A non-positive row means the
/// total is too small for the requested shares and must be reported, not
/// silently changed into an equal split.
Map<String, int> _allocateSequentialHalfUp(
  int cents,
  List<String> people,
  Map<String, BigInt> weights,
) {
  final total = weights.values.fold(BigInt.zero, (sum, value) => sum + value);
  if (total <= BigInt.zero) {
    throw const FormatException('按份数分摊时每人份数必须大于 0');
  }
  final result = <String, int>{};
  var allocated = 0;
  for (var index = 0; index < people.length; index++) {
    final personUuid = people[index];
    final int share;
    if (index == people.length - 1) {
      share = cents - allocated;
    } else {
      share = _roundHalfUp(BigInt.from(cents) * weights[personUuid]!, total);
    }
    if (share <= 0) {
      throw const FormatException('分摊后每人金额必须大于 0');
    }
    result[personUuid] = share;
    allocated += share;
  }
  return result;
}

int _roundHalfUp(BigInt numerator, BigInt denominator) {
  final quotient = numerator ~/ denominator;
  final remainder = numerator.remainder(denominator);
  return (remainder * BigInt.two >= denominator
          ? quotient + BigInt.one
          : quotient)
      .toInt();
}

int Function(String left, String right) _personOrder(
  String Function(String uuid)? canonicalPersonUuidOf,
) {
  return (left, right) {
    final order = (canonicalPersonUuidOf?.call(left) ?? left).compareTo(
      canonicalPersonUuidOf?.call(right) ?? right,
    );
    return order == 0 ? left.compareTo(right) : order;
  };
}

PersonTransactionStats calculatePersonTransactionStats(
  Iterable<TransactionRecord> transactions, {
  double Function(TransactionRecord transaction)? amountOf,
  String Function(String uuid)? canonicalPersonUuidOf,
}) {
  String canonical(String uuid) => canonicalPersonUuidOf?.call(uuid) ?? uuid;

  final personBalances = <String, int>{};
  final obligations = _Obligations();
  final payments = _Obligations();
  final walletDebts = <String, int>{};

  void applyWalletShare(String person, int cents) {
    walletDebts[person] = (walletDebts[person] ?? 0) + cents;
    personBalances[person] = (personBalances[person] ?? 0) - cents;
  }

  for (final transaction in transactions) {
    // Record-only rows feed the ledger totals and category stats only; they
    // never move member balances, wallet debt or pairwise settlements.
    if (transaction.isRecordOnly) continue;
    if (transaction.personUuids.isEmpty) {
      final payer = transaction.payerPersonUuid;
      if (transaction.isWalletSettlement && payer != null && payer.isNotEmpty) {
        applyWalletShare(
          canonical(payer),
          -moneyMinorUnits(amountOf?.call(transaction) ?? transaction.amount),
        );
      }
      continue;
    }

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
      payments.add(payerPersonUuid, recipient, cents);
      continue;
    }

    if (transaction.type == 1) {
      for (final personUuid in people) {
        applyWalletShare(personUuid, -shares[personUuid]!);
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
        applyWalletShare(personUuid, shares[personUuid]!);
      }
      continue;
    }

    personBalances[payerPersonUuid] =
        (personBalances[payerPersonUuid] ?? 0) + cents;
    for (final personUuid in people) {
      personBalances[personUuid] =
          (personBalances[personUuid] ?? 0) - shares[personUuid]!;
      if (personUuid == payerPersonUuid) continue;
      obligations.add(personUuid, payerPersonUuid, shares[personUuid]!);
    }
  }

  // The wallet has no person UUID. Include it only while clearing indirect
  // payments so a transfer covered by shared income also clears wallet debt.
  const wallet = '';
  for (final entry in walletDebts.entries) {
    obligations.add(entry.key, wallet, entry.value);
  }
  obligations.apply(payments);
  final settlements = <PersonSettlement>[];
  for (final person in walletDebts.keys.toList()) {
    walletDebts[person] = 0;
  }
  for (final entry in obligations.edges.entries) {
    final (from, to) = entry.key;
    if (from == wallet || to == wallet) {
      walletDebts[from == wallet ? to : from] = from == wallet
          ? -entry.value
          : entry.value;
    } else {
      settlements.add(
        PersonSettlement(
          fromPersonUuid: from,
          toPersonUuid: to,
          amount: entry.value / 100,
        ),
      );
    }
  }
  settlements.sort((a, b) => b.amount.compareTo(a.amount));

  return PersonTransactionStats(
    personBalances: personBalances.map(
      (key, value) => MapEntry(key, value / 100),
    ),
    walletDebts: walletDebts.map((key, value) => MapEntry(key, value / 100)),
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

typedef _Edge = (String, String);

/// Debts in minor units. Each pair has at most one positive direction.
class _Obligations {
  final edges = <_Edge, int>{};

  void add(String from, String to, int amount) {
    if (from == to || amount == 0) return;
    final net = (edges[(from, to)] ?? 0) - (edges[(to, from)] ?? 0) + amount;
    if (net <= 0) edges.remove((from, to));
    if (net >= 0) edges.remove((to, from));
    if (net > 0) edges[(from, to)] = net;
    if (net < 0) edges[(to, from)] = -net;
  }

  void apply(_Obligations payments) {
    // Match direct repayments first, independently of the order of synced rows.
    final indirect = <_Edge, int>{};
    for (final entry in payments.edges.entries) {
      final (payer, recipient) = entry.key;
      final direct = math.min(entry.value, edges[entry.key] ?? 0);
      add(payer, recipient, -direct);
      if (direct < entry.value) indirect[entry.key] = entry.value - direct;
    }
    for (final edge in _ordered(indirect.keys)) {
      _applyIndirect(edge.$1, edge.$2, indirect[edge]!);
    }
  }

  List<_Edge> _ordered(Iterable<_Edge> keys) => keys.toList()
    ..sort((a, b) {
      final order = a.$1.compareTo(b.$1);
      return order == 0 ? a.$2.compareTo(b.$2) : order;
    });

  void _applyIndirect(String payer, String recipient, int remaining) {
    while (remaining > 0) {
      final ordered = _ordered(edges.keys);
      final path = _path(ordered, payer, recipient);
      // A owes B and B owes C. A paying C clears both legs, without
      // introducing a new C-to-A debt.
      if (path.isNotEmpty) {
        final paid = path.fold<int>(
          remaining,
          (n, edge) => math.min(n, edges[edge]!),
        );
        for (final (from, to) in path) {
          add(from, to, -paid);
        }
        remaining -= paid;
        continue;
      }
      // Minimum transfers may also match two disjoint pairs. If A owes B
      // and C owes D, A paying D leaves C owing B for the matched portion.
      final outgoing = ordered.where((e) => e.$1 == payer).firstOrNull;
      final incoming = ordered.where((e) => e.$2 == recipient).firstOrNull;
      if (outgoing == null || incoming == null) {
        // Preserve actual unmatched transfers in historical data.
        add(recipient, payer, remaining);
        return;
      }
      final paid = math.min(
        remaining,
        math.min(edges[outgoing]!, edges[incoming]!),
      );
      add(payer, outgoing.$2, -paid);
      add(incoming.$1, recipient, -paid);
      add(incoming.$1, outgoing.$2, paid);
      remaining -= paid;
    }
  }

  List<_Edge> _path(List<_Edge> ordered, String start, String end) {
    final next = <String, List<String>>{};
    for (final (from, to) in ordered) {
      (next[from] ??= []).add(to);
    }
    final queue = [start];
    final previous = {start: start};
    for (var i = 0; i < queue.length; i++) {
      final from = queue[i];
      for (final to in next[from] ?? const <String>[]) {
        if (previous.containsKey(to)) continue;
        previous[to] = from;
        if (to == end) {
          return [
            for (var node = end; node != start; node = previous[node]!)
              (previous[node]!, node),
          ];
        }
        queue.add(to);
      }
    }
    return const [];
  }
}
