import '../../../../core/widgets/app_selection.dart';
import 'package:flutter/material.dart';
import 'package:simon_ledger_flutter/core/theme/app_tokens.dart';

import '../../../../core/widgets/app_components.dart';
import 'transaction_split_draft.dart';
import '../../../../core/widgets/app_inputs.dart';

class TransactionSplitEditor extends StatelessWidget {
  const TransactionSplitEditor({
    super.key,
    required this.splitMode,
    required this.people,
    required this.amounts,
    required this.ratios,
    required this.totalAmount,
    required this.currencyCode,
    required this.onModeChanged,
    required this.onAmountChanged,
    required this.onRatioChanged,
    this.errorText,
    this.selectionOrder,
    this.enabled = true,
  });

  final String splitMode;
  final List<AppPersonChoiceItem> people;
  final Map<String, String> amounts;
  final Map<String, String> ratios;
  final double? totalAmount;
  final String currencyCode;
  final ValueChanged<String> onModeChanged;
  final void Function(String personUuid, String value) onAmountChanged;
  final void Function(String personUuid, String value) onRatioChanged;
  final String? errorText;
  final List<String>? selectionOrder;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (people.length < 2) return const SizedBox.shrink();
    final preview = splitMode == 'SHARES'
        ? TransactionSplitDraft.preview(
            selectionOrder ?? people.map((p) => p.id),
            ratios,
            totalAmount,
          )
        : null;
    final message = errorText ?? preview?.error;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.only(top: AppSpace.md),
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: AppBorderRadius.control,
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('分摊方式', style: theme.textTheme.titleSmall),
          const SizedBox(height: AppSpace.sm),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _modeChip(context, 'EQUAL', '均摊'),
              _modeChip(context, 'EXACT', '按金额'),
              _modeChip(context, 'SHARES', '按份数'),
            ],
          ),
          if (splitMode != 'EQUAL') ...[
            const SizedBox(height: AppSpace.md),
            for (final person in people)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.sm),
                child: AppTextField(
                  fieldKey: ValueKey('split-$splitMode-${person.id}'),
                  initialValue: splitMode == 'EXACT'
                      ? amounts[person.id] ?? ''
                      : ratios[person.id] ?? '',
                  enabled: enabled,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  label: person.name,
                  helperText: preview?.cents[person.id] == null
                      ? null
                      : '应分金额 $currencyCode ${(preview!.cents[person.id]! / 100).toStringAsFixed(2)}',
                  helperMaxLines: 2,
                  isDense: true,
                  suffixText: splitMode == 'EXACT' ? currencyCode : '份',
                  onChanged: (value) => splitMode == 'EXACT'
                      ? onAmountChanged(person.id, value)
                      : onRatioChanged(person.id, value),
                ),
              ),
            if (splitMode == 'EXACT' ||
                (message == null && preview?.cents.isEmpty == true))
              _allocationHint(context),
            if (message != null)
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.xsPlus),
                child: Text(
                  message,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.error,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _allocationHint(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    if (splitMode == 'EXACT') {
      final allocated = people.fold<double>(
        0,
        (sum, person) => sum + (double.tryParse(amounts[person.id] ?? '') ?? 0),
      );
      final total = totalAmount;
      final difference = (total ?? 0) - allocated;
      final differenceText = total == null
          ? ''
          : difference.abs() < 0.005
          ? ' · 已对齐'
          : difference > 0
          ? ' · 还差 $currencyCode ${difference.toStringAsFixed(2)}'
          : ' · 超出 $currencyCode ${(-difference).toStringAsFixed(2)}';
      return Text(
        '已分配 $currencyCode ${allocated.toStringAsFixed(2)}'
        ' / 总额 $currencyCode ${(total ?? 0).toStringAsFixed(2)}$differenceText',
        key: const ValueKey('split-exact-hint'),
        style: theme.textTheme.bodySmall?.copyWith(
          color: colorSchemeForBalance(allocated, total, colors),
        ),
      );
    }
    return Text(
      '份数越多承担越多，系统按比例自动换算金额',
      style: theme.textTheme.bodySmall?.copyWith(
        color: colors.onSurfaceVariant,
      ),
    );
  }

  Color colorSchemeForBalance(
    double allocated,
    double? total,
    ColorScheme colors,
  ) {
    if (total == null) return colors.onSurfaceVariant;
    return (allocated - total).abs() < 0.005 ? colors.primary : colors.error;
  }

  Widget _modeChip(BuildContext context, String mode, String label) {
    return AppSelectionChip(
      optionKey: ValueKey('split-mode-$mode'),
      label: label,
      selected: splitMode == mode,
      onTap: enabled && splitMode != mode ? () => onModeChanged(mode) : null,
    );
  }
}
