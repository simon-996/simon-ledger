import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/di/providers.dart';
import '../../../../core/models/person.dart';
import '../../../../core/models/person_lookup.dart';
import '../../../../core/models/ledger.dart';
import '../../../../core/models/money.dart';
import '../../../../core/models/transaction_date_precision.dart';
import '../../../../core/models/transaction_record.dart';
import '../../../../core/models/person_transaction_stats.dart';
import '../../../../core/network/friendly_error.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_components.dart';
import '../providers/transaction_provider.dart';
import 'edit_transaction_sheet.dart';

class TransactionDetailSheet extends ConsumerStatefulWidget {
  const TransactionDetailSheet({
    super.key,
    required this.transaction,
    required this.peoplePool,
    required this.ledger,
  });

  final TransactionRecord transaction;
  final List<Person> peoplePool;
  final Ledger ledger;

  @override
  ConsumerState<TransactionDetailSheet> createState() =>
      _TransactionDetailSheetState();
}

class _TransactionDetailSheetState
    extends ConsumerState<TransactionDetailSheet> {
  bool _deleting = false;

  @override
  Widget build(BuildContext context) {
    final transaction = widget.transaction;
    final ledger = widget.ledger;
    final peoplePool = widget.peoplePool;
    final local = transaction.createdAt.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    final dateStr = TransactionDatePrecision.isDay(transaction.datePrecision)
        ? '${local.year}-${two(local.month)}-${two(local.day)}'
        : '${local.year}-${two(local.month)}-${two(local.day)} ${two(local.hour)}:${two(local.minute)}';
    final colorScheme = Theme.of(context).colorScheme;
    final accent = AppColors.of(context).transaction(transaction.type);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.82;
    final convertedAmount = formatTransactionConvertedAmount(
      transaction,
      ledger,
    );
    final currentAccountUuid = ref.watch(authAccountUuidProvider).value;
    final canEditAnyTransaction =
        !ledger.isCloudManaged ||
        ledger.normalizedRole == 'owner' ||
        ledger.normalizedRole == 'admin';
    final ownsTransaction =
        currentAccountUuid != null &&
        transaction.createdByUserUuid == currentAccountUuid;
    // Older pending rows were saved while `me()` was offline, so their creator
    // UUID is null. A pending row in the current local account scope is still
    // owned by this account and remains editable until the first sync fills it.
    final pendingOwnTransaction =
        transaction.pendingSync &&
        transaction.createdByUserUuid == null &&
        currentAccountUuid != null &&
        transaction.localAccountUuid == currentAccountUuid;
    final canEditTransaction =
        canEditAnyTransaction ||
        (ledger.canRecordTransactions &&
            (ownsTransaction || pendingOwnTransaction));

    final personMap = peopleByUuid(peoplePool);
    final recordOnly = transaction.isRecordOnly;
    var shares = <String, int>{};
    String? splitError;
    try {
      if (recordOnly) {
        shares = const {};
      } else if (transaction.type == 2) {
        final recipient = transaction.personUuids.isEmpty
            ? null
            : transaction.personUuids.first;
        shares = recipient == null
            ? {}
            : {
                canonicalPersonUuidFor(personMap[recipient], recipient):
                    moneyMinorUnits(transaction.amount),
              };
      } else {
        shares = splitTransactionMinorUnits(
          transaction,
          transaction.amount,
          canonicalPersonUuidOf: (uuid) =>
              canonicalPersonUuidFor(personMap[uuid], uuid),
        );
      }
    } on FormatException catch (error) {
      splitError = error.message;
    }
    final payer = transaction.payerPersonUuid == null
        ? null
        : personOrFallback(personMap, transaction.payerPersonUuid!);

    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppRadius.card),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(
          AppSpace.modal,
          AppSpace.compactInset,
          AppSpace.modal,
          AppSpace.modal,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: AppSpace.md),
                  decoration: BoxDecoration(
                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.35),
                    borderRadius: AppBorderRadius.hairline,
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          switch (transaction.type) {
                            0 => '支出明细',
                            1 => '收入明细',
                            _ => '结清明细',
                          },
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(color: colorScheme.onSurfaceVariant),
                        ),
                        const SizedBox(height: AppSpace.xs),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            formatMoney(
                              transaction.currencyCode,
                              transaction.amount,
                            ),
                            style: Theme.of(context).textTheme.headlineMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: accent,
                                ),
                          ),
                        ),
                        if (convertedAmount != null) ...[
                          const SizedBox(height: AppSpace.xs),
                          Text(
                            convertedAmount,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (canEditTransaction) ...[
                    if (transaction.type != 2)
                      AppIconButton(
                        tooltip: '编辑',
                        icon: Icons.edit_outlined,
                        onPressed: () async {
                          final updated = await showModalBottomSheet<bool>(
                            context: context,
                            isScrollControlled: true,
                            useSafeArea: true,
                            showDragHandle: true,
                            builder: (context) => EditTransactionSheet(
                              transaction: transaction,
                              ledger: ledger,
                            ),
                          );
                          if (updated == true && context.mounted) {
                            Navigator.pop(context);
                          }
                        },
                      ),
                    IconButton(
                      tooltip: _deleting ? '删除中' : '删除',
                      icon: _deleting
                          ? const SizedBox(
                              width: AppSpace.lgPlus,
                              height: AppSpace.modal,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              Icons.delete_outline_rounded,
                              color: colorScheme.error,
                            ),
                      onPressed: _deleting ? null : _deleteTransaction,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: AppSpace.lg),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppSectionCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildDetailRow(
                              context,
                              Icons.book_outlined,
                              '账本',
                              ledger.displayNameWithCode,
                            ),
                            const Padding(
                              padding: EdgeInsets.symmetric(
                                vertical: AppSpace.compactInset,
                              ),
                              child: Divider(height: 1),
                            ),
                            _buildDetailRow(
                              context,
                              Icons.access_time_rounded,
                              '时间',
                              dateStr,
                            ),
                            if (transaction.createdByNickname != null &&
                                transaction.createdByNickname!
                                    .trim()
                                    .isNotEmpty) ...[
                              const Padding(
                                padding: EdgeInsets.symmetric(
                                  vertical: AppSpace.compactInset,
                                ),
                                child: Divider(height: 1),
                              ),
                              _buildDetailRow(
                                context,
                                Icons.person_outline_rounded,
                                '添加人',
                                '${transaction.createdByAvatar ?? ''} ${transaction.createdByNickname}'
                                    .trim(),
                              ),
                            ],
                            const Padding(
                              padding: EdgeInsets.symmetric(
                                vertical: AppSpace.compactInset,
                              ),
                              child: Divider(height: 1),
                            ),
                            _buildDetailRow(
                              context,
                              Icons.category_outlined,
                              '分类',
                              transaction.category,
                            ),
                            if (transaction.type == 0) ...[
                              const Padding(
                                padding: EdgeInsets.symmetric(
                                  vertical: AppSpace.compactInset,
                                ),
                                child: Divider(height: 1),
                              ),
                              _buildDetailRow(
                                context,
                                recordOnly
                                    ? Icons.receipt_long_outlined
                                    : payer == null
                                    ? Icons.account_balance_wallet_outlined
                                    : Icons.person_outline_rounded,
                                '支出方式',
                                recordOnly
                                    ? '纯记账'
                                    : payer == null
                                    ? '共同支出'
                                    : '${payer.avatar} ${payer.name} 垫付',
                              ),
                            ],
                            if (transaction.type == 1 && recordOnly) ...[
                              const Padding(
                                padding: EdgeInsets.symmetric(
                                  vertical: AppSpace.compactInset,
                                ),
                                child: Divider(height: 1),
                              ),
                              _buildDetailRow(
                                context,
                                Icons.receipt_long_outlined,
                                '收入方式',
                                '纯记账',
                              ),
                            ],
                            if (recordOnly) ...[
                              const Padding(
                                padding: EdgeInsets.symmetric(
                                  vertical: AppSpace.compactInset,
                                ),
                                child: Divider(height: 1),
                              ),
                              _buildDetailRow(
                                context,
                                Icons.info_outline_rounded,
                                '统计口径',
                                '计入总${transaction.type == 1 ? '收入' : '支出'}与分类统计，'
                                    '不参与成员余额与共同钱包',
                              ),
                            ],
                            if (transaction.type == 2) ...[
                              const Padding(
                                padding: EdgeInsets.symmetric(
                                  vertical: AppSpace.compactInset,
                                ),
                                child: Divider(height: 1),
                              ),
                              _buildDetailRow(
                                context,
                                Icons.handshake_outlined,
                                '结清方向',
                                '${payer?.name ?? '成员'} 还给 ${transaction.isWalletSettlement
                                    ? '共同钱包'
                                    : transaction.personUuids.isEmpty
                                    ? '成员'
                                    : personOrFallback(personMap, transaction.personUuids.first).name}',
                              ),
                              const Padding(
                                padding: EdgeInsets.symmetric(
                                  vertical: AppSpace.compactInset,
                                ),
                                child: Divider(height: 1),
                              ),
                              _buildDetailRow(
                                context,
                                Icons.info_outline_rounded,
                                '统计口径',
                                '仅冲抵欠款，不计入支出与收入',
                              ),
                            ],
                            if (transaction.note.isNotEmpty) ...[
                              const Padding(
                                padding: EdgeInsets.symmetric(
                                  vertical: AppSpace.compactInset,
                                ),
                                child: Divider(height: 1),
                              ),
                              _buildDetailRow(
                                context,
                                Icons.notes_outlined,
                                '备注',
                                transaction.note,
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpace.lg),
                      AppSectionHeader(
                        title: transaction.isWalletSettlement
                            ? '收款方 · 共同钱包'
                            : transaction.type == 2
                            ? '收款人 (${transaction.personUuids.length}人)'
                            : recordOnly
                            ? '关联成员 (${transaction.personUuids.length}人)'
                            : '参与人 (${transaction.personUuids.length}人)'
                                  '${transaction.splitMode == 'EXACT'
                                      ? ' · 按金额分摊'
                                      : transaction.splitMode == 'SHARES'
                                      ? ' · 按份数分摊'
                                      : ''}',
                      ),
                      const SizedBox(height: AppSpace.compactInset),
                      if (splitError != null) Text(splitError),
                      ...transaction.personUuids.map((pid) {
                        final person = personOrFallback(personMap, pid);

                        return Padding(
                          padding: const EdgeInsets.only(bottom: AppSpace.sm),
                          child: AppSectionCard(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpace.controlInset,
                              vertical: AppSpace.md,
                            ),
                            child: Row(
                              children: [
                                Text(
                                  person.avatar,
                                  style: const TextStyle(
                                    fontSize: AppAvatarSize.md,
                                    height: 1,
                                  ),
                                ),
                                const SizedBox(width: AppSpace.md),
                                Expanded(
                                  child: Text(
                                    person.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleSmall,
                                  ),
                                ),
                                const SizedBox(width: AppSpace.md),
                                if (!recordOnly)
                                  Text(
                                    formatMoney(
                                      transaction.currencyCode,
                                      shares[pid] == null
                                          ? double.nan
                                          : shares[pid]! / 100,
                                    ),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(
                                          color: accent,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _deleteTransaction() async {
    if (_deleting) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AppAlertDialog(
        title: const Text('删除明细'),
        content: const Text('确定要删除这条记账明细吗？'),
        actions: [
          AppButton.text(
            label: '取消',
            onPressed: () => Navigator.pop(context, false),
          ),
          AppButton.destructive(
            label: '删除',
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    setState(() => _deleting = true);
    try {
      await ref
          .read(transactionProvider(widget.ledger.uuid).notifier)
          .deleteTransaction(widget.transaction.uuid);
      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _deleting = false);
      AppNotice.error(
        context,
        FriendlyError.message(error, fallback: '删除失败，请稍后重试。'),
      );
    }
  }

  Widget _buildDetailRow(
    BuildContext context,
    IconData icon,
    String label,
    String value,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          size: 20,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: AppSpace.md),
        Text(
          label,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(width: AppSpace.lg),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(fontWeight: FontWeight.w500),
          ),
        ),
      ],
    );
  }
}
