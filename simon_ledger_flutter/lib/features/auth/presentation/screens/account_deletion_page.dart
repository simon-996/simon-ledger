import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/di/providers.dart';
import '../../../../core/models/account_deletion.dart';
import '../../../../core/network/friendly_error.dart';
import '../../../../core/repositories/auth_repository.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_components.dart';
import '../../../../core/widgets/app_inputs.dart';
import '../../../../core/widgets/app_glass.dart';
import '../../../ledgers/presentation/providers/ledger_provider.dart';
import '../../../ledgers/presentation/providers/ledger_stats_provider.dart';
import '../providers/auth_provider.dart';

class AccountDeletionPage extends ConsumerStatefulWidget {
  const AccountDeletionPage({super.key});

  @override
  ConsumerState<AccountDeletionPage> createState() =>
      _AccountDeletionPageState();
}

class _AccountDeletionPageState extends ConsumerState<AccountDeletionPage> {
  AccountDeletionPreview? _preview;
  String? _loadError;
  bool _loading = true;
  bool _submitting = false;
  bool _confirmed = false;
  final _passwordController = TextEditingController();
  final _successors = <String, String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final preview = await ref
          .read(authRepositoryProvider)
          .accountDeletionPreview();
      if (!mounted) return;
      setState(() {
        _preview = preview;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = FriendlyError.message(error, fallback: '注销预览加载失败，请稍后重试。');
      });
    }
  }

  bool get _canSubmit {
    final preview = _preview;
    if (preview == null || _submitting || !_confirmed) return false;
    if (_passwordController.text.isEmpty) return false;
    for (final ledger in preview.ownedLedgers.where(
      (ledger) => ledger.transfersOwnership,
    )) {
      if (!_successors.containsKey(ledger.uuid)) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return AppBackdrop(
      child: Scaffold(
        backgroundColor: AppPalette.transparent,
        appBar: AppBar(title: const Text('注销账号')),
        body: AppContentFrame(
          child: _loading
              ? const AppLoadingState(
                  title: '注销影响预览',
                  icon: Icons.person_off_outlined,
                )
              : _loadError != null
              ? AppEmptyState(
                  icon: Icons.error_outline_rounded,
                  title: '预览加载失败',
                  message: _loadError!,
                  action: AppButton.secondary(
                    label: '重试',
                    onPressed: _load,
                  ),
                )
              : _buildBody(context, colorScheme),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, ColorScheme colorScheme) {
    final preview = _preview!;
    final ownedTransfers = preview.ownedLedgers
        .where((ledger) => ledger.transfersOwnership)
        .toList();
    final ownedDeletes = preview.ownedLedgers
        .where((ledger) => ledger.deletesLedger)
        .toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.page,
        AppSpace.page,
        AppSpace.page,
        AppSpace.xxl,
      ),
      children: [
        Container(
          padding: AppSpace.card,
          decoration: BoxDecoration(
            color: colorScheme.errorContainer.withValues(alpha: 0.08),
            borderRadius: AppBorderRadius.md,
            border: Border.all(color: colorScheme.error.withValues(alpha: 0.2)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '这是不可撤销的操作',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppSpace.xsPlus),
              Text(
                '账号 ${preview.account.isEmpty ? preview.nickname : preview.account} 将被永久删除。与你有关的独享账本会被清理；'
                '共享账本会转交给指定成员或保留历史流水后移除你的成员身份。',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.controlInset),
        _SummaryGrid(summary: preview.summary),
        if (preview.ownedLedgers.isNotEmpty ||
            preview.joinedLedgers.isNotEmpty) ...[
          const SizedBox(height: AppSpace.lgPlus),
          Text(
            '账本影响',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: AppSpace.sm),
          for (final ledger in ownedTransfers) ...[
            _TransferCard(
              ledger: ledger,
              selectedUuid: _successors[ledger.uuid],
              onSelected: (uuid) =>
                  setState(() => _successors[ledger.uuid] = uuid),
            ),
            const SizedBox(height: AppSpace.compactInset),
          ],
          for (final ledger in ownedDeletes) ...[
            _ImpactCard(
              ledger: ledger,
              icon: Icons.delete_forever_outlined,
              color: colorScheme.error,
              title: '${ledger.name} · 将删除账本',
              description:
                  '共 ${ledger.memberCount} 位成员、${ledger.transactionCount} 笔流水，独享账本会随账号一起删除。',
            ),
            const SizedBox(height: AppSpace.compactInset),
          ],
          for (final ledger in preview.joinedLedgers) ...[
            _ImpactCard(
              ledger: ledger,
              icon: Icons.history_rounded,
              color: colorScheme.tertiary,
              title: '${ledger.name} · 保留历史流水',
              description:
                  '你将被移除成员身份，${ledger.transactionCount} 笔历史流水仍保留，昵称会匿名为“已注销用户”。',
            ),
            const SizedBox(height: AppSpace.compactInset),
          ],
        ],
        const SizedBox(height: AppSpace.page),
        Text(
          '安全确认',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: AppSpace.sm),
        AppTextField(
          key: const ValueKey('account-deletion-password'),
          controller: _passwordController,
          label: '当前登录密码',
          helperText: '注销前会再次校验密码',
          prefixIcon: Icons.lock_outline_rounded,
          obscureText: true,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: AppSpace.sm),
        CheckboxListTile(
          key: const ValueKey('account-deletion-confirm-check'),
          value: _confirmed,
          onChanged: (value) => setState(() => _confirmed = value ?? false),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text('我已了解上述影响，确认永久注销账号'),
        ),
        const SizedBox(height: AppSpace.compactInset),
        AppButton.destructive(
          buttonKey: const ValueKey('account-deletion-submit'),
          label: _submitting ? '注销中…' : '永久注销账号',
          onPressed: _canSubmit ? _deleteAccount : null,
        ),
      ],
    );
  }

  Future<void> _deleteAccount() async {
    final preview = _preview;
    if (preview == null) return;
    setState(() => _submitting = true);
    try {
      final successors = preview.ownedLedgers
          .where((ledger) => ledger.transfersOwnership)
          .map(
            (ledger) => AccountDeletionSuccessor(
              ledgerUuid: ledger.uuid,
              userUuid: _successors[ledger.uuid]!,
            ),
          )
          .toList();
      await ref
          .read(authRepositoryProvider)
          .deleteAccount(
            fingerprint: preview.fingerprint,
            confirmUuid: preview.userUuid,
            successors: successors,
            password: _passwordController.text,
          );
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
      ref.invalidate(authTokenProvider);
      ref.invalidate(authAccountUuidProvider);
      ref.invalidate(conflictRecordsProvider);
      ref.invalidate(currentUserProvider);
      ref.invalidate(ledgerProvider);
      ref.invalidate(ledgerStatsProvider);
      AppNotice.success(context, '账号已注销，本机已回到游客态');
    } catch (error) {
      if (!mounted) return;
      setState(() => _submitting = false);
      AppNotice.error(
        context,
        FriendlyError.message(error, fallback: '注销失败，请检查密码或稍后重试。'),
      );
    }
  }
}

class _SummaryGrid extends StatelessWidget {
  const _SummaryGrid({required this.summary});

  final AccountDeletionSummary summary;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: AppSpace.card,
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: AppBorderRadius.md,
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Wrap(
        spacing: 22,
        runSpacing: 16,
        children: [
          _SummaryItem(label: '待转交账本', value: summary.ledgersToTransfer),
          _SummaryItem(label: '待删除账本', value: summary.ledgersToDelete),
          _SummaryItem(label: '其他参与账本', value: summary.otherLedgers),
          _SummaryItem(label: '保留流水', value: summary.transactionsToKeep),
          _SummaryItem(label: '删除流水', value: summary.transactionsToDelete),
        ],
      ),
    );
  }
}

class _SummaryItem extends StatelessWidget {
  const _SummaryItem({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 90,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$value',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: AppSpace.xxs),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _TransferCard extends StatelessWidget {
  const _TransferCard({
    required this.ledger,
    required this.selectedUuid,
    required this.onSelected,
  });

  final AccountDeletionLedger ledger;
  final String? selectedUuid;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      key: ValueKey('account-deletion-transfer-${ledger.uuid}'),
      padding: AppSpace.card,
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: AppBorderRadius.md,
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.swap_horiz_rounded, color: colorScheme.primary),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Text(
                  '${ledger.name} · 需指定接手人',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.xsPlus),
          Text(
            '你是群主，账本中有 ${ledger.transactionCount} 笔历史流水。'
            '注销前必须把群主转交给一位有效成员。',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          const SizedBox(height: AppSpace.md),
          DropdownButtonFormField<String>(
            key: ValueKey('account-deletion-successor-${ledger.uuid}'),
            initialValue: selectedUuid,
            isExpanded: true,
            decoration: const InputDecoration(labelText: '接手人'),
            items: [
              for (final member in ledger.successors)
                DropdownMenuItem(
                  value: member.userUuid,
                  child: Text(
                    member.account == null || member.account!.isEmpty
                        ? member.nickname
                        : '${member.nickname} · ${member.account}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (value) {
              if (value != null) onSelected(value);
            },
          ),
        ],
      ),
    );
  }
}

class _ImpactCard extends StatelessWidget {
  const _ImpactCard({
    required this.ledger,
    required this.icon,
    required this.color,
    required this.title,
    required this.description,
  });

  final AccountDeletionLedger ledger;
  final IconData icon;
  final Color color;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: ValueKey('account-deletion-impact-${ledger.uuid}'),
      padding: const EdgeInsets.all(AppSpace.controlInset),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: AppBorderRadius.control,
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color),
          const SizedBox(width: AppSpace.compactInset),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: AppSpace.xs),
                Text(
                  description,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
