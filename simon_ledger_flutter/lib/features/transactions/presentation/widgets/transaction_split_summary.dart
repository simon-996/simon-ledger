import 'package:flutter/material.dart';

import '../../../../core/models/ledger.dart';
import '../../../../core/models/money.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/currency_widgets.dart';

bool _hasShareRemainder(double? total, int count) {
  if (total == null || count <= 0) return false;
  try {
    return moneyMinorUnits(total) % count != 0;
  } on FormatException {
    return false;
  }
}

class TransactionSplitSummary extends StatelessWidget {
  const TransactionSplitSummary({
    super.key,
    required this.type,
    required this.amount,
    required this.currency,
    required this.participantCount,
    this.payerName,
    this.ledger,
    this.compact = false,
    this.paymentConfirmed = true,
    this.peopleConfirmed = true,
    this.showAverage = true,
  });

  final int type;
  final double? amount;
  final String currency;
  final int participantCount;
  final String? payerName;
  final Ledger? ledger;
  final bool compact;
  final bool paymentConfirmed;
  final bool peopleConfirmed;
  final bool showAverage;

  double? _totalFor(String target, String source) {
    final value = amount;
    if (value == null || !value.isFinite || value <= 0) return null;
    if (target == source) return value;
    final book = ledger;
    if (book == null) return null;
    try {
      final converted = convertCurrencyAmount(value, source, target, book);
      return converted > 0 ? converted : null;
    } on FormatException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final source = currency.trim().toUpperCase();
    final currencies = <String>{
      source,
      if (ledger != null) ...supportedCurrenciesForLedger(ledger!),
    };
    final colors = Theme.of(context).colorScheme;
    final payer = type == 1 ? '收入分配' : '${payerName ?? '共同支出'}付款';
    final valid = amount != null && amount!.isFinite && amount! > 0;
    final missingConversion =
        valid &&
        currencies.any(
          (code) => code != source && _totalFor(code, source) == null,
        );
    if (compact) {
      final total = _totalFor(source, source);
      return Padding(
        padding: const EdgeInsets.only(top: AppSpace.md),
        child: Semantics(
          liveRegion: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${type == 1 ? '收入' : '支出'} $source ${total?.toStringAsFixed(2) ?? '—'}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              for (final code in currencies.where((code) => code != source))
                if (_totalFor(code, source) case final double converted)
                  Text(
                    '按账本汇率约合 $code ${converted.toStringAsFixed(2)}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
              const SizedBox(height: AppSpace.sm),
              if (participantCount == 0) Text(type == 1 ? '请选择收款人' : '请选择分摊成员'),
              if (type == 0 && !paymentConfirmed) const Text('付款方式待确认'),
              if (!peopleConfirmed) const Text('人员待确认，确认后显示分摊金额'),
              if (peopleConfirmed &&
                  participantCount > 0 &&
                  (type == 1 || paymentConfirmed)) ...[
                Text('$payer · $participantCount 人${type == 1 ? '收款' : '均摊'}'),
                if (total != null && showAverage)
                  Text(
                    '每人 ${_hasShareRemainder(total, participantCount) ? '≈ ' : ''}$source ${(total / participantCount).toStringAsFixed(2)}',
                  ),
              ],
              if (missingConversion) const Text('当前汇率或金额无法换算，换算金额暂不显示'),
            ],
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.compactInset),
      child: Semantics(
        liveRegion: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '$payer · $participantCount 人${type == 1 ? '收款' : '分摊'}',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
            ),
            for (final code in currencies)
              _SplitCurrencyRow(
                currency: code,
                total: _totalFor(code, source),
                participantCount: participantCount,
                converted: code != source,
                showAverage: showAverage,
              ),
            if (missingConversion)
              Text(
                '当前汇率或金额无法换算，换算金额暂不显示',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
              ),
          ],
        ),
      ),
    );
  }
}

class _SplitCurrencyRow extends StatelessWidget {
  const _SplitCurrencyRow({
    required this.currency,
    required this.total,
    required this.participantCount,
    required this.converted,
    required this.showAverage,
  });

  final String currency;
  final double? total;
  final int participantCount;
  final bool converted;
  final bool showAverage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final prefix = converted ? '≈ ' : '';
    final sharePrefix = converted || _hasShareRemainder(total, participantCount)
        ? '≈ '
        : '';
    final totalLabel =
        '总额 $prefix$currency ${total?.toStringAsFixed(2) ?? '—'}';
    final splitLabel =
        '每人 $sharePrefix$currency ${total != null && participantCount > 0 ? (total! / participantCount).toStringAsFixed(2) : '—'}';
    return Container(
      key: ValueKey('split-currency-$currency'),
      margin: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: AppBorderRadius.control,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CurrencyLabel(
            code: currency,
            showName: false,
            style: theme.textTheme.labelMedium,
          ),
          const SizedBox(height: AppSpace.sm),
          DefaultTextStyle(
            style: theme.textTheme.bodySmall!,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final totalText = Text(totalLabel);
                if (!showAverage) return totalText;
                final splitText = Text(splitLabel);
                final scaledWidth =
                    constraints.maxWidth /
                    MediaQuery.textScalerOf(context).scale(1);
                if (scaledWidth < 280) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      totalText,
                      const SizedBox(height: AppSpace.xs),
                      splitText,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: totalText),
                    const SizedBox(width: AppSpace.md),
                    Expanded(child: splitText),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
