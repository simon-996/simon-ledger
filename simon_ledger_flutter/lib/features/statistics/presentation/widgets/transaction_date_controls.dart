import 'package:flutter/material.dart';
import '../../../../core/utils/transaction_date.dart';

/// Shared date-range picker used by statistics and ledger-detail filters.
Future<TransactionDateRange?> showTransactionDateRangePicker(
  BuildContext context, {
  required DateTime month,
  TransactionDateRange? initialRange,
}) async {
  final range = await showDateRangePicker(
    context: context,
    firstDate: DateTime(1),
    lastDate: DateTime(9999, 12, 31),
    initialDateRange: DateTimeRange(
      start: initialRange?.start ?? TransactionDateRange.month(month).start,
      end: initialRange?.end ?? TransactionDateRange.month(month).end,
    ),
    helpText: '选择日期范围（含起止日）',
    saveText: '应用',
  );
  if (range == null) return null;
  return TransactionDateRange.custom(range.start, range.end);
}

/// Calendar browsing is independent of presets, so a concrete month can be
/// revisited without losing the selected transaction type or currency.
class TransactionDateControls extends StatelessWidget {
  const TransactionDateControls({
    super.key,
    required this.month,
    this.yearMode = false,
    this.customRange,
    this.showPeriodNavigation = true,
    required this.onMonthChanged,
    required this.onCustomChanged,
  });
  final DateTime month;
  final bool yearMode;
  final TransactionDateRange? customRange;
  final bool showPeriodNavigation;
  final ValueChanged<DateTime> onMonthChanged;
  final ValueChanged<TransactionDateRange> onCustomChanged;

  Future<void> _pickCustomRange(BuildContext context) async {
    final range = await showTransactionDateRangePicker(
      context,
      month: month,
      initialRange: customRange,
    );
    if (range != null) {
      onCustomChanged(range);
    }
  }

  @override
  Widget build(BuildContext context) {
    final customButton = TextButton.icon(
      icon: const Icon(Icons.date_range_outlined, size: 18),
      label: const Text('自定义日期'),
      onPressed: () => _pickCustomRange(context),
    );
    if (!showPeriodNavigation) {
      return Align(alignment: Alignment.centerRight, child: customButton);
    }
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: yearMode ? '上一年' : '上个月',
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              icon: const Icon(Icons.chevron_left),
              onPressed: () => onMonthChanged(
                yearMode
                    ? DateTime(month.year - 1)
                    : DateTime(month.year, month.month - 1),
              ),
            ),
            Text(
              yearMode ? '${month.year}年' : '${month.year}年${month.month}月',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            IconButton(
              tooltip: yearMode ? '下一年' : '下个月',
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              icon: const Icon(Icons.chevron_right),
              onPressed: () => onMonthChanged(
                yearMode
                    ? DateTime(month.year + 1)
                    : DateTime(month.year, month.month + 1),
              ),
            ),
          ],
        ),
        customButton,
      ],
    );
  }
}
