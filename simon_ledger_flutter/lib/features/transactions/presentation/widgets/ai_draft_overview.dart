import 'package:flutter/material.dart';
import 'package:simon_ledger_flutter/core/theme/app_tokens.dart';

import '../../../../core/models/ledger.dart';
import '../../../../core/models/money.dart';
import '../../../../core/models/person.dart';
import '../../../../core/services/ai_draft_queue.dart';
import '../../../../core/services/ai_draft_readiness.dart';
import '../../../../core/widgets/app_buttons.dart';

class AiDraftOverview extends StatelessWidget {
  const AiDraftOverview({
    super.key,
    required this.items,
    required this.selectedUuid,
    required this.ledger,
    required this.people,
    required this.expenseCategories,
    required this.incomeCategories,
    required this.busy,
    required this.failedUuids,
    this.readyCount = 0,
    this.onConfirmAll,
    required this.onSelect,
  });

  final List<AiDraftItem> items;
  final String? selectedUuid;
  final Ledger ledger;
  final List<Person> people;
  final List<String> expenseCategories;
  final List<String> incomeCategories;
  final bool busy;
  final Set<String> failedUuids;
  final int readyCount;
  final VoidCallback? onConfirmAll;
  final ValueChanged<String> onSelect;

  String _status(AiDraftItem item) {
    if (busy && item.uuid == selectedUuid) return '保存中';
    if (failedUuids.contains(item.uuid)) return '保存失败';
    final draft = item.draft;
    final blockers = aiDraftBlockingFields(
      draft,
      activePersonIds: people.map((person) => person.uuid).toSet(),
      categories: draft.type == 1 ? incomeCategories : expenseCategories,
      supportedCurrencies: supportedCurrenciesForLedger(ledger),
      today: DateTime.now(),
      amountInput: item.amountInput,
    );
    return blockers.isEmpty ? '可确认' : '待补充';
  }

  String _amount(AiDraftItem item) {
    final raw = item.amountInput?.trim();
    if (aiDraftAmountError(item.draft.amount, amountInput: raw) != null) {
      return '金额待核对';
    }
    final amount = raw == null ? item.draft.amount : double.tryParse(raw);
    if (amount == null || !amount.isFinite || amount <= 0) return '金额待核对';
    return formatMoney(item.draft.currencyCode, amount);
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty || (items.length < 2 && items.first.total < 2)) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.modal,
            AppSpace.sm,
            AppSpace.modal,
            AppSpace.xsPlus,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '本批 ${items.first.total} 笔 · 剩余 ${items.length} 笔',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              if (onConfirmAll != null)
                AppButton.text(
                  buttonKey: const ValueKey('ai-confirm-all'),
                  label: '一键确认 $readyCount 笔',
                  icon: Icons.task_alt_rounded,
                  onPressed: readyCount > 0 && !busy ? onConfirmAll : null,
                ),
            ],
          ),
        ),
        SizedBox(
          height: 108,
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.modal,
              0,
              AppSpace.modal,
              AppSpace.compactInset,
            ),
            scrollDirection: Axis.horizontal,
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: AppSpace.sm),
            itemBuilder: (context, index) {
              final item = items[index];
              final selected = item.uuid == selectedUuid;
              final status = _status(item);
              final colorScheme = Theme.of(context).colorScheme;
              return Semantics(
                button: true,
                selected: selected,
                label:
                    '第 ${item.position} 笔，${item.draft.categorySuggestion ?? '未分类'}，${_amount(item)}，$status',
                child: Material(
                  color: selected
                      ? colorScheme.secondaryContainer
                      : colorScheme.surfaceContainerLow,
                  borderRadius: AppBorderRadius.sm,
                  child: InkWell(
                    key: ValueKey('ai-draft-overview-${item.uuid}'),
                    onTap: busy ? null : () => onSelect(item.uuid),
                    borderRadius: AppBorderRadius.sm,
                    child: Container(
                      width: 156,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.md,
                        vertical: AppSpace.compactInset,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: AppBorderRadius.sm,
                        border: Border.all(
                          color: selected
                              ? colorScheme.secondary
                              : colorScheme.outlineVariant,
                          width: selected ? 1.4 : 1,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '第 ${item.position} 笔',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.labelMedium,
                                ),
                              ),
                              Icon(
                                selected
                                    ? Icons.radio_button_checked_rounded
                                    : Icons.radio_button_unchecked_rounded,
                                size: 18,
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpace.xs),
                          Text(
                            item.draft.note?.trim().isNotEmpty == true
                                ? item.draft.note!.trim()
                                : item.draft.sourceText ??
                                      item.draft.categorySuggestion ??
                                      '未命名事项',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const Spacer(),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _amount(item),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                              ),
                              const SizedBox(width: AppSpace.xs),
                              Text(
                                status,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: status == '保存失败'
                                          ? colorScheme.error
                                          : colorScheme.onSurfaceVariant,
                                    ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
