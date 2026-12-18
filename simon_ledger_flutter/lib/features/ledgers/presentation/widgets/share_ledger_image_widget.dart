import 'package:flutter/material.dart';

import '../../../../core/models/ledger.dart';
import '../../../../core/models/money.dart';
import '../../../../core/models/person.dart';
import '../../../../core/models/person_lookup.dart';
import '../../../../core/models/person_transaction_stats.dart';
import '../../../../core/models/transaction_date_precision.dart';
import '../../../../core/models/transaction_record.dart';
import '../../../../core/theme/app_theme.dart';

class ShareLedgerImageWidget extends StatelessWidget {
  const ShareLedgerImageWidget({
    super.key,
    required this.ledger,
    required this.transactions,
    this.summaryTransactions,
    required this.peoplePool,
    this.includeTransactions = true,
    this.displayCurrency = 'CNY',
    this.filterSummary,
    this.rateSummary,
    this.pageIndex,
    this.totalPages,
    this.minimumSettlements = true,
  });

  final Ledger ledger;
  final List<TransactionRecord> transactions;
  final List<TransactionRecord>? summaryTransactions;
  final List<Person> peoplePool;
  final bool includeTransactions;
  final String displayCurrency;
  final String? filterSummary;
  final String? rateSummary;
  final int? pageIndex;
  final int? totalPages;
  final bool minimumSettlements;

  @override
  Widget build(BuildContext context) {
    final summary = summaryTransactions ?? transactions;
    final personMap = peopleByUuid(peoplePool);
    double amountOf(TransactionRecord transaction) =>
        transactionAmountForDisplay(transaction, ledger, displayCurrency);

    final totalExpense = summary
        .where((t) => t.type == 0)
        .fold(0.0, (sum, t) => sum + amountOf(t));
    final totalIncome = summary
        .where((t) => t.type == 1)
        .fold(0.0, (sum, t) => sum + amountOf(t));
    final balance = totalIncome - totalExpense;
    final stats = calculatePersonTransactionStats(
      summary,
      canonicalPersonUuidOf: (uuid) =>
          canonicalPersonUuidFor(personMap[uuid], uuid),
      amountOf: amountOf,
    );
    final personBalances = stats.personBalances;
    final peopleInImage = personBalances.keys.map((pid) {
      return personOrFallback(personMap, pid);
    }).toList();

    return _ShareLedgerImageContent(
      ledger: ledger,
      transactions: transactions,
      includeTransactions: includeTransactions,
      displayCurrency: displayCurrency,
      filterSummary: filterSummary,
      rateSummary: rateSummary,
      pageIndex: pageIndex,
      totalPages: totalPages,
      personMap: personMap,
      totalExpense: totalExpense,
      totalIncome: totalIncome,
      balance: balance,
      personBalances: personBalances,
      settlements: minimumSettlements
          ? stats.minimumSettlements
          : stats.settlements,
      settlementsAreMinimum: minimumSettlements,
      peopleInImage: peopleInImage,
    );
  }
}

class _ShareLedgerImageContent extends StatelessWidget {
  const _ShareLedgerImageContent({
    required this.ledger,
    required this.transactions,
    required this.includeTransactions,
    required this.displayCurrency,
    required this.filterSummary,
    required this.rateSummary,
    required this.pageIndex,
    required this.totalPages,
    required this.personMap,
    required this.totalExpense,
    required this.totalIncome,
    required this.balance,
    required this.personBalances,
    required this.settlements,
    required this.settlementsAreMinimum,
    required this.peopleInImage,
  });

  final Ledger ledger;
  final List<TransactionRecord> transactions;
  final bool includeTransactions;
  final String displayCurrency;
  final String? filterSummary;
  final String? rateSummary;
  final int? pageIndex;
  final int? totalPages;
  final Map<String, Person> personMap;
  final double totalExpense;
  final double totalIncome;
  final double balance;
  final Map<String, double> personBalances;
  final List<PersonSettlement> settlements;
  final bool settlementsAreMinimum;
  final List<Person> peopleInImage;

  bool get _isContinuation => pageIndex != null && pageIndex! > 1;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = AppColors.of(context);
    final balanceColor = colors.amount(balance >= 0);

    return Container(
      width: double.infinity,
      color: colorScheme.surface,
      padding: const EdgeInsets.all(18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_isContinuation)
            _ShareContinuationHeader(
              ledgerName: ledger.name,
              pageIndex: pageIndex,
              totalPages: totalPages,
            )
          else ...[
            _ShareCard(
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
              child: Column(
                children: [
                  Text(
                    ledger.name,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: colorScheme.onSurface,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(height: AppSpace.xs),
                  Text(
                    ledger.displayCode,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: colorScheme.onSurfaceVariant,
                      letterSpacing: 0,
                    ),
                  ),
                  if (filterSummary != null &&
                      filterSummary!.trim().isNotEmpty) ...[
                    const SizedBox(height: AppSpace.compactInset),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        filterSummary!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          height: 1.3,
                          fontWeight: FontWeight.w700,
                          color: colorScheme.primary,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpace.md),
                  Text(
                    '结余 ($displayCurrency)',
                    style: TextStyle(
                      fontSize: 13,
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(height: AppSpace.xs),
                  Text(
                    balance.toStringAsFixed(2),
                    style: TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.w900,
                      color: balanceColor,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(height: AppSpace.page),
                  Row(
                    children: [
                      Expanded(
                        child: _ShareSummaryItem(
                          label: '总收入',
                          amount: totalIncome,
                          currency: displayCurrency,
                          color: colors.income,
                        ),
                      ),
                      const SizedBox(width: AppSpace.compactInset),
                      Expanded(
                        child: _ShareSummaryItem(
                          label: '总支出',
                          amount: totalExpense,
                          currency: displayCurrency,
                          color: colors.expense,
                        ),
                      ),
                    ],
                  ),
                  if (rateSummary != null &&
                      rateSummary!.trim().isNotEmpty) ...[
                    const SizedBox(height: AppSpace.md),
                    Text(
                      rateSummary!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.4,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpace.md),
            if (peopleInImage.isNotEmpty)
              _ShareCard(
                padding: const EdgeInsets.all(12),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: peopleInImage.map((p) {
                    final pBalance = personBalanceAmount(personBalances, p);
                    final amountColor = colors.amount(pBalance >= 0);
                    return Container(
                      width: 104,
                      padding: const EdgeInsets.symmetric(
                        vertical: 9,
                        horizontal: 7,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: colorScheme.outlineVariant),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(p.avatar, style: const TextStyle(fontSize: 21)),
                          const SizedBox(height: AppSpace.xs),
                          Text(
                            p.name,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: colorScheme.onSurface,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: AppSpace.xs),
                          Text(
                            formatMoney(
                              displayCurrency,
                              pBalance,
                              signed: true,
                            ),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: amountColor,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            if (settlements.isNotEmpty) ...[
              const SizedBox(height: AppSpace.md),
              _ShareSettlementCard(
                settlements: settlements,
                personMap: personMap,
                currency: displayCurrency,
                minimum: settlementsAreMinimum,
              ),
            ],
          ],
          if (includeTransactions) ...[
            const SizedBox(height: AppSpace.controlInset),
            _ShareTransactionsCard(
              transactions: transactions,
              personMap: personMap,
            ),
          ],
          const SizedBox(height: AppSpace.lgPlus),
          _ShareFooter(pageIndex: pageIndex, totalPages: totalPages),
          const SizedBox(height: AppSpace.sm),
        ],
      ),
    );
  }
}

class _ShareContinuationHeader extends StatelessWidget {
  const _ShareContinuationHeader({
    required this.ledgerName,
    required this.pageIndex,
    required this.totalPages,
  });

  final String ledgerName;
  final int? pageIndex;
  final int? totalPages;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final pageText = totalPages == null
        ? ''
        : ' · 第 ${pageIndex ?? 1}/${totalPages!} 页';
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              ledgerName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: colorScheme.onSurface,
              ),
            ),
          ),
          Text(
            '流水明细$pageText',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _ShareSettlementCard extends StatelessWidget {
  const _ShareSettlementCard({
    required this.settlements,
    required this.personMap,
    required this.currency,
    required this.minimum,
  });

  final List<PersonSettlement> settlements;
  final Map<String, Person> personMap;
  final String currency;
  final bool minimum;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = AppColors.of(context);
    return _ShareCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.swap_horiz_rounded, size: 18, color: colors.info),
              const SizedBox(width: AppSpace.xsPlus),
              Text(
                '代付结算 · ${minimum ? '最少转账' : '按代付明细'}',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: colors.info,
                ),
              ),
              const Spacer(),
              Text(
                '谁付给谁',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          ...settlements.map((settlement) {
            final from = personOrFallback(personMap, settlement.fromPersonUuid);
            final to = personOrFallback(personMap, settlement.toPersonUuid);
            return Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${from.avatar} ${from.name} → ${to.avatar} ${to.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: colorScheme.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Text(
                    formatMoney(currency, settlement.amount),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      color: colors.info,
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _ShareTransactionsCard extends StatelessWidget {
  const _ShareTransactionsCard({
    required this.transactions,
    required this.personMap,
  });

  final List<TransactionRecord> transactions;
  final Map<String, Person> personMap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = AppColors.of(context);
    return _ShareCard(
      padding: EdgeInsets.zero,
      child: transactions.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(18),
              child: Center(
                child: Text(
                  '暂无流水明细',
                  style: TextStyle(
                    fontSize: 14,
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            )
          : Column(
              children: transactions.map((t) {
                final displayDate = TransactionDatePrecision.apply(
                  t.createdAt.toLocal(),
                  t.datePrecision,
                );
                final dateStr =
                    '${displayDate.year}-${displayDate.month.toString().padLeft(2, '0')}-${displayDate.day.toString().padLeft(2, '0')}${TransactionDatePrecision.isDay(t.datePrecision) ? '' : ' ${displayDate.hour.toString().padLeft(2, '0')}:${displayDate.minute.toString().padLeft(2, '0')}'}';
                final peopleAvatars = avatarsForPeople(
                  personMap,
                  t.personUuids,
                  fallbackAvatar: '?',
                );
                final amountColor = colors.transaction(t.type);

                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: colorScheme.outlineVariant,
                        width: 1,
                      ),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    t.category,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15,
                                      color: colorScheme.onSurface,
                                    ),
                                  ),
                                ),
                                if (t.isRecordOnly) ...[
                                  const SizedBox(width: AppSpace.xsPlus),
                                  Text(
                                    '纯记账',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: colorScheme.onSecondaryContainer,
                                      backgroundColor:
                                          colorScheme.secondaryContainer,
                                    ),
                                  ),
                                ],
                                if (peopleAvatars.isNotEmpty) ...[
                                  const SizedBox(width: AppSpace.sm),
                                  Expanded(
                                    child: Text(
                                      peopleAvatars,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: AppSpace.xs),
                            Text(
                              dateStr,
                              style: TextStyle(
                                fontSize: 12,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                            if (t.note.isNotEmpty) ...[
                              const SizedBox(height: AppSpace.xs),
                              Text(
                                t.note,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpace.md),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 112),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            formatTransactionPrimaryAmount(t),
                            maxLines: 1,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                              color: amountColor,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
    );
  }
}

class _ShareSummaryItem extends StatelessWidget {
  const _ShareSummaryItem({
    required this.label,
    required this.amount,
    required this.currency,
    required this.color,
  });

  final String label;
  final double amount;
  final String currency;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Text(
            '$label · $currency',
            style: TextStyle(
              fontSize: 11,
              color: color,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: AppSpace.xs),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              amount.toStringAsFixed(2),
              maxLines: 1,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w900,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ShareFooter extends StatelessWidget {
  const _ShareFooter({required this.pageIndex, required this.totalPages});

  final int? pageIndex;
  final int? totalPages;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final pageText = (totalPages ?? 1) > 1
        ? ' · 第 ${pageIndex ?? 1}/${totalPages ?? 1} 页'
        : '';

    return Center(
      child: Text(
        'Simon Ledger$pageText',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: colorScheme.onSurfaceVariant,
          fontSize: 13,
          fontWeight: FontWeight.w800,
          letterSpacing: 0,
        ),
      ),
    );
  }
}

class _ShareCard extends StatelessWidget {
  const _ShareCard({required this.child, required this.padding});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: child,
    );
  }
}
