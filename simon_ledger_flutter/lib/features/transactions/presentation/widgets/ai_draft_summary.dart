import 'package:flutter/material.dart';
import 'package:simon_ledger_flutter/core/widgets/app_buttons.dart';
import 'package:simon_ledger_flutter/core/theme/app_tokens.dart';

import '../../../../core/models/ai_draft.dart';
import '../../../../core/models/ledger.dart';
import '../../../../core/models/money.dart';
import '../../../../core/models/person.dart';
import '../../../../core/services/ai_draft_queue.dart';
import '../../../../core/services/ai_draft_readiness.dart';
import '../../../../core/widgets/app_components.dart';

class AiDraftSummary extends StatefulWidget {
  const AiDraftSummary({
    super.key,
    required this.item,
    required this.ledger,
    required this.people,
    required this.expenseCategories,
    required this.incomeCategories,
    required this.busy,
    required this.onEdit,
    required this.onConfirm,
    required this.onSkip,
  });

  final AiDraftItem item;
  final Ledger ledger;
  final List<Person> people;
  final List<String> expenseCategories;
  final List<String> incomeCategories;
  final bool busy;
  final ValueChanged<String> onEdit;
  final Future<void> Function() onConfirm;
  final VoidCallback onSkip;

  @override
  State<AiDraftSummary> createState() => _AiDraftSummaryState();
}

class _AiDraftSummaryState extends State<AiDraftSummary> {
  bool _showOriginal = false;

  AiDraft get _draft => widget.item.draft;

  List<String> get _categories =>
      _draft.type == 1 ? widget.incomeCategories : widget.expenseCategories;

  List<String> get _blockers => aiDraftBlockingFields(
    _draft,
    activePersonIds: widget.people.map((person) => person.uuid).toSet(),
    categories: _categories,
    supportedCurrencies: supportedCurrenciesForLedger(widget.ledger),
    today: DateTime.now(),
    amountInput: widget.item.amountInput,
  );

  String get _amountLabel {
    final raw = widget.item.amountInput?.trim();
    if (aiDraftAmountError(_draft.amount, amountInput: raw) != null) {
      return '金额待核对';
    }
    final amount = raw == null ? _draft.amount : double.tryParse(raw);
    if (amount == null || !amount.isFinite || amount <= 0) return '金额待核对';
    return formatMoney(_draft.currencyCode, amount);
  }

  String get _dateLabel {
    final date = _draft.happenedAt;
    if (date == null) return '待选择日期';
    final local = date.toLocal();
    final day = DateUtils.dateOnly(local);
    final ymd =
        '${day.year.toString().padLeft(4, '0')}-'
        '${day.month.toString().padLeft(2, '0')}-'
        '${day.day.toString().padLeft(2, '0')}';
    final formatted = _draft.datePrecision != 'TIME'
        ? ymd
        : '$ymd ${local.hour.toString().padLeft(2, '0')}:'
              '${local.minute.toString().padLeft(2, '0')}';
    return _draft.fieldSources['happenedAt'] == 'DEFAULT'
        ? '$formatted · 默认日期'
        : formatted;
  }

  String get _typeLabel => switch (_draft.type) {
    0 => '支出',
    1 => '收入',
    _ => '待确认收支类型',
  };

  String get _payerLabel {
    if (_draft.type == 1) return '无需付款';
    if (_draft.paymentMode == 'SHARED_POOL') return '共同支出';
    if (_draft.paymentMode != 'PERSON_PAID') return '待选择付款方式';
    final payer = widget.people
        .where((person) => person.uuid == _draft.payerPersonUuid)
        .firstOrNull;
    return payer == null ? '待选择付款人' : '${payer.name}垫付';
  }

  String get _participantsLabel {
    if (_draft.participantScope == 'UNKNOWN') return '待确认分摊成员';
    final names = _draft.personUuids
        .map(
          (uuid) => widget.people
              .where((person) => person.uuid == uuid)
              .firstOrNull
              ?.name,
        )
        .whereType<String>()
        .toList();
    if (_draft.participantScope == 'ALL') {
      final allPeopleCount = widget.people.length;
      return names.length == allPeopleCount
          ? '全体 $allPeopleCount 人分摊'
          : '全体 $allPeopleCount 人中 ${names.length} 人分摊';
    }
    if (names.isEmpty) return '待选择分摊成员';
    return names.length == 1 ? '${names.single}分摊' : '${names.join('、')}分摊';
  }

  String? get _splitLabel {
    if (_draft.splitMode != 'EQUAL') return '原文包含非均摊 · 需处理';
    if (_draft.personUuids.isEmpty) return null;
    final raw = widget.item.amountInput?.trim();
    if (aiDraftAmountError(_draft.amount, amountInput: raw) != null) {
      return null;
    }
    final amount = raw == null ? _draft.amount : double.tryParse(raw);
    if (amount == null || !amount.isFinite || amount <= 0) return null;
    final perPerson = formatMoney(
      _draft.currencyCode,
      amount / _draft.personUuids.length,
    );
    final prefix = _draft.fieldSources['splitMode'] == 'USER' ? '' : '默认';
    return '$prefix均摊 · 约 $perPerson/人';
  }

  String _blockerLabel(String field) => aiDraftFieldLabel(field);

  @override
  Widget build(BuildContext context) {
    final blockers = _blockers;
    final colorScheme = Theme.of(context).colorScheme;
    final source = _draft.sourceText?.trim();
    final canConfirm = blockers.isEmpty && !widget.busy;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.modal,
            AppSpace.sm,
            AppSpace.modal,
            AppSpace.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '第 ${widget.item.position}/${widget.item.total} 笔',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: AppSpace.compactInset),
              LinearProgressIndicator(
                value: (widget.item.position / widget.item.total).clamp(
                  0.0,
                  1.0,
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.modal,
              AppSpace.lg,
              AppSpace.modal,
              AppSpace.xl,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InkWell(
                  key: const ValueKey('ai-summary-edit-category'),
                  onTap: widget.busy ? null : () => widget.onEdit('category'),
                  borderRadius: AppBorderRadius.sm,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpace.xxs),
                    child: Text(
                      _draft.categorySuggestion ?? '待选择分类',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.xs),
                Text(_typeLabel),
                const SizedBox(height: AppSpace.sm),
                InkWell(
                  key: const ValueKey('ai-summary-edit-amount'),
                  onTap: widget.busy ? null : () => widget.onEdit('amount'),
                  borderRadius: AppBorderRadius.sm,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpace.xxs),
                    child: Text(
                      _amountLabel,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: _amountLabel == '金额待核对'
                                ? colorScheme.error
                                : colorScheme.onSurface,
                          ),
                    ),
                  ),
                ),
                if (_draft.categoryOriginalSuggestion?.isNotEmpty == true &&
                    _draft.categoryOriginalSuggestion !=
                        _draft.categorySuggestion) ...[
                  const SizedBox(height: AppSpace.xs),
                  Text(
                    '根据“${_draft.categoryOriginalSuggestion}”建议',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: AppSpace.controlInset),
                _summaryField(
                  context,
                  field: 'happenedAt',
                  label: '日期',
                  value: _dateLabel,
                ),
                _summaryField(
                  context,
                  field: _draft.type == 0 ? 'paymentMode' : 'participants',
                  label: _draft.type == 0 ? '付款方式' : '收入归属',
                  value: _draft.type == 0 ? _payerLabel : _participantsLabel,
                ),
                if (_draft.type == 0) ...[
                  _summaryField(
                    context,
                    field: 'participants',
                    label: '分摊成员',
                    value: _participantsLabel,
                  ),
                  if (_splitLabel != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpace.md,
                        0,
                        AppSpace.md,
                        AppSpace.compactInset,
                      ),
                      child: Text(
                        _splitLabel!,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                ],
                if (_draft.note?.trim().isNotEmpty == true)
                  _summaryField(
                    context,
                    field: 'note',
                    label: '备注',
                    value: _draft.note!.trim(),
                    multiline: true,
                  )
                else
                  InkWell(
                    key: const ValueKey('ai-summary-edit-note'),
                    onTap: widget.busy ? null : () => widget.onEdit('note'),
                    borderRadius: AppBorderRadius.sm,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.md,
                        vertical: AppSpace.compactInset,
                      ),
                      child: Row(
                        children: [
                          Text(
                            '备注',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                                ),
                          ),
                          const SizedBox(width: AppSpace.md),
                          Text(
                            '添加备注 >',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (source != null && source.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.xsPlus),
                  AppButton.text(
                    label: _showOriginal ? '收起原文' : '查看原文',
                    icon: _showOriginal
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    alignment: Alignment.centerLeft,
                    onPressed: () =>
                        setState(() => _showOriginal = !_showOriginal),
                  ),
                  if (_showOriginal)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpace.md,
                        0,
                        AppSpace.md,
                        AppSpace.md,
                      ),
                      child: Text(source),
                    ),
                ],
                if (blockers.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.sm),
                  Container(
                    decoration: BoxDecoration(
                      color: colorScheme.errorContainer,
                      borderRadius: AppBorderRadius.sm,
                      border: Border.all(
                        color: colorScheme.error.withValues(alpha: 0.22),
                      ),
                    ),
                    padding: const EdgeInsets.all(AppSpace.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '还有 ${blockers.length} 项待确认',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        for (final field in blockers)
                          AppButton.text(
                            key: ValueKey('ai-summary-issue-$field'),
                            label: _blockerLabel(field),
                            icon: Icons.edit_outlined,
                            alignment: Alignment.centerLeft,
                            onPressed: widget.busy
                                ? null
                                : () => widget.onEdit(field),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.modal,
            AppSpace.compactInset,
            AppSpace.modal,
            AppSpace.md,
          ),
          child: Row(
            children: [
              AppButton.text(
                label: '跳过此笔',
                onPressed: widget.busy ? null : widget.onSkip,
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: AppButton.primary(
                  label: '确认记账',
                  loadingLabel: '保存中',
                  loading: widget.busy,
                  onPressed: canConfirm ? widget.onConfirm : null,
                  expand: true,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _summaryField(
    BuildContext context, {
    required String field,
    required String label,
    required String value,
    bool multiline = false,
  }) {
    final blocked = _blockers.contains(field);
    final colorScheme = Theme.of(context).colorScheme;
    return AppSectionCard(
      key: ValueKey('ai-summary-card-$field'),
      margin: const EdgeInsets.only(bottom: AppSpace.sm),
      padding: EdgeInsets.zero,
      color: blocked ? colorScheme.errorContainer : null,
      borderColor: blocked ? colorScheme.error.withValues(alpha: 0.34) : null,
      child: InkWell(
        key: ValueKey('ai-summary-edit-$field'),
        onTap: widget.busy ? null : () => widget.onEdit(field),
        borderRadius: AppBorderRadius.sm,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.md,
              vertical: AppSpace.md,
            ),
            child: Row(
              crossAxisAlignment: multiline
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: 76,
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: blocked
                          ? colorScheme.onErrorContainer
                          : colorScheme.onSurfaceVariant,
                      fontWeight: blocked ? FontWeight.w600 : null,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    value,
                    style: TextStyle(
                      color: blocked ? colorScheme.onErrorContainer : null,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                Icon(
                  Icons.edit_outlined,
                  size: 16,
                  color: blocked
                      ? colorScheme.onErrorContainer
                      : colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
