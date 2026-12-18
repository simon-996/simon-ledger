import 'package:flutter/material.dart';
import 'package:simon_ledger_flutter/core/widgets/app_buttons.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/di/providers.dart';
import '../../../../core/models/ledger.dart';
import '../../../../core/network/friendly_error.dart';
import '../../../../core/widgets/app_components.dart';
import '../../../../core/widgets/app_glass.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../providers/ledger_provider.dart';
import '../widgets/ledger_invite_widgets.dart';

class LedgerMembersPage extends ConsumerStatefulWidget {
  const LedgerMembersPage({super.key, required this.ledger});

  final Ledger ledger;

  @override
  ConsumerState<LedgerMembersPage> createState() => _LedgerMembersPageState();
}

class _LedgerMembersPageState extends ConsumerState<LedgerMembersPage> {
  String? _busyMemberUuid;
  String? _operatorRole;

  Ledger get _ledger => widget.ledger;
  String get _ledgerUuid => _ledger.remoteSyncUuid;
  String get _role => _operatorRole ?? _ledger.normalizedRole ?? 'viewer';

  bool get _canManage => _role == 'owner' || _role == 'admin';

  @override
  void initState() {
    super.initState();
    _operatorRole = _ledger.normalizedRole;
  }

  @override
  Widget build(BuildContext context) {
    final membersAsync = ref.watch(ledgerMembersProvider(_ledgerUuid));
    final currentUser = ref.watch(currentUserProvider).value;
    return AppBackdrop(
      child: Scaffold(
        backgroundColor: AppPalette.transparent,
        appBar: AppBar(
          title: Text(_role == 'owner' ? '成员管理 · 群主' : '成员管理'),
          actions: [
            AppIconButton(
              tooltip: '刷新',
              icon: Icons.refresh_rounded,
              onPressed: () =>
                  ref.invalidate(ledgerMembersProvider(_ledgerUuid)),
            ),
          ],
        ),
        body: AppContentFrame(
          child: membersAsync.when(
            loading: () =>
                const AppLoadingState(title: '成员', icon: Icons.group_outlined),
            error: (error, _) => AppEmptyState(
              icon: Icons.error_outline_rounded,
              title: '成员加载失败',
              message: FriendlyError.message(error, fallback: '请检查网络后重试。'),
              action: AppButton.primary(
                label: '重试',
                onPressed: () =>
                    ref.invalidate(ledgerMembersProvider(_ledgerUuid)),
              ),
            ),
            data: (members) {
              final selfUuid = _findSelfMemberUuid(members, currentUser?.uuid);
              return RefreshIndicator(
                onRefresh: () async =>
                    ref.invalidate(ledgerMembersProvider(_ledgerUuid)),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpace.lg,
                    AppSpace.lg,
                    AppSpace.lg,
                    AppSpace.xl,
                  ),
                  children: [
                    _HeaderCard(
                      ledger: _ledger,
                      role: _role,
                      count: members.length,
                    ),
                    const SizedBox(height: AppSpace.controlInset),
                    for (final member in members) ...[
                      _MemberTile(
                        member: member,
                        isSelf: member.uuid == selfUuid,
                        canManage:
                            _canManage &&
                            member.uuid != selfUuid &&
                            member.role != 'owner' &&
                            (_role == 'owner' || member.role != 'admin'),
                        canTransfer:
                            _role == 'owner' &&
                            member.uuid != selfUuid &&
                            member.role != 'owner',
                        busy: _busyMemberUuid == member.uuid,
                        onRoleChanged: (role) =>
                            _changeRole(member, role: role),
                        onRemove: () => _removeMember(member),
                        onTransfer: () => _transferOwnership(member),
                      ),
                      const SizedBox(height: AppSpace.compactInset),
                    ],
                    if (_canManage) ...[
                      const SizedBox(height: AppSpace.sm),
                      AppButton.primary(
                        label: '邀请成员加入',
                        icon: Icons.person_add_alt_1_rounded,
                        onPressed: _openInvite,
                      ),
                      const SizedBox(height: AppSpace.sm),
                      Text(
                        '邀请码可设置为可记账或仅查看，随时可在分享弹层撤销。',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  String? _findSelfMemberUuid(
    List<LedgerMemberSummary> members,
    String? currentUserUuid,
  ) {
    if (currentUserUuid != null && currentUserUuid.isNotEmpty) {
      for (final member in members) {
        if (member.userUuid == currentUserUuid) return member.uuid;
      }
    }
    if (_role == 'owner') {
      for (final member in members) {
        if (member.role == 'owner') return member.uuid;
      }
    }
    return null;
  }

  Future<void> _openInvite() async {
    try {
      final invite = await ref
          .read(inviteRepositoryProvider)
          .getCurrentInvite(_ledgerUuid);
      if (!mounted) return;
      await showLedgerInviteShareSheet(
        context: context,
        ledgerUuid: _ledgerUuid,
        initialInvite: invite,
      );
    } catch (error) {
      if (!mounted) return;
      AppNotice.error(
        context,
        FriendlyError.message(error, fallback: '暂时无法打开邀请，请稍后重试。'),
      );
    }
  }

  Future<void> _changeRole(
    LedgerMemberSummary member, {
    required String role,
  }) async {
    if (_busyMemberUuid != null) return;
    setState(() => _busyMemberUuid = member.uuid);
    try {
      await ref
          .read(memberRepositoryProvider)
          .updateRole(
            _ledgerUuid,
            member.uuid,
            role: role,
            version: member.version,
          );
      if (!mounted) return;
      ref.invalidate(ledgerMembersProvider(_ledgerUuid));
      AppNotice.success(context, '角色已更新');
    } catch (error) {
      if (!mounted) return;
      AppNotice.error(
        context,
        FriendlyError.message(error, fallback: '角色更新失败，请刷新后重试。'),
      );
    } finally {
      if (mounted) setState(() => _busyMemberUuid = null);
    }
  }

  Future<void> _removeMember(LedgerMemberSummary member) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AppAlertDialog(
        title: Text('移除成员「${_memberName(member)}」？'),
        content: const Text('移除后当前邀请链接将自动失效，对方将不能再查看或记账本，历史流水会保留。'),
        actions: [
          AppButton.text(
            label: '取消',
            onPressed: () => Navigator.pop(context, false),
          ),
          AppButton.destructive(
            label: '确认移除',
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busyMemberUuid = member.uuid);
    try {
      await ref
          .read(memberRepositoryProvider)
          .remove(_ledgerUuid, member.uuid, version: member.version);
      if (!mounted) return;
      ref.invalidate(ledgerMembersProvider(_ledgerUuid));
      AppNotice.success(context, '成员已移除');
    } catch (error) {
      if (!mounted) return;
      AppNotice.error(
        context,
        FriendlyError.message(error, fallback: '移除失败，请刷新后重试。'),
      );
    } finally {
      if (mounted) setState(() => _busyMemberUuid = null);
    }
  }

  Future<void> _transferOwnership(LedgerMemberSummary member) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AppAlertDialog(
        icon: const Icon(Icons.warning_amber_rounded),
        title: const Text('转让群主？'),
        content: Text(
          '转让后，「${_memberName(member)}」成为群主，你降为管理员。'
          '群主可以管理所有成员、转让和删除账本，此操作不可撤销。',
        ),
        actions: [
          AppButton.text(
            label: '取消',
            onPressed: () => Navigator.pop(context, false),
          ),
          AppButton.destructive(
            label: '确认转让',
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busyMemberUuid = member.uuid);
    try {
      await ref
          .read(memberRepositoryProvider)
          .transferOwnership(
            _ledgerUuid,
            targetMemberUuid: member.uuid,
            version: _ledger.version,
          );
      if (!mounted) return;
      _operatorRole = 'admin';
      _ledger.role = 'admin';
      await ref.read(databaseProvider).saveLedger(_ledger);
      if (!mounted) return;
      ref.invalidate(ledgerMembersProvider(_ledgerUuid));
      ref.invalidate(ledgerProvider);
      AppNotice.success(context, '已转让群主，你现在的角色是管理员');
      setState(() => _busyMemberUuid = null);
    } catch (error) {
      if (!mounted) return;
      setState(() => _busyMemberUuid = null);
      AppNotice.error(
        context,
        FriendlyError.message(error, fallback: '转让失败，请刷新后重试。'),
      );
    }
  }

  String _memberName(LedgerMemberSummary member) {
    final name = member.nickname?.trim();
    return name == null || name.isEmpty ? '该成员' : name;
  }
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({
    required this.ledger,
    required this.role,
    required this.count,
  });

  final Ledger ledger;
  final String role;
  final int count;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: AppSpace.pageAll,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            colorScheme.primary.withValues(alpha: 0.14),
            colorScheme.primary.withValues(alpha: 0.04),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: AppBorderRadius.md,
        border: Border.all(color: colorScheme.primary.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            ledger.name,
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: AppSpace.sm),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _RoleBadge(role: role, isSelf: true),
              _RoleBadge(role: 'member-count', count: count),
            ],
          ),
          const SizedBox(height: AppSpace.compactInset),
          Text(
            role == 'owner'
                ? '你是群主，可管理成员、转让群主和撤销邀请。'
                : role == 'admin'
                ? '你是管理员，可管理普通成员和邀请。'
                : '只有群主和管理员可以管理成员。',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _MemberTile extends StatelessWidget {
  const _MemberTile({
    required this.member,
    required this.isSelf,
    required this.canManage,
    required this.canTransfer,
    required this.busy,
    required this.onRoleChanged,
    required this.onRemove,
    required this.onTransfer,
  });

  final LedgerMemberSummary member;
  final bool isSelf;
  final bool canManage;
  final bool canTransfer;
  final bool busy;
  final ValueChanged<String> onRoleChanged;
  final VoidCallback onRemove;
  final VoidCallback onTransfer;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final name = member.nickname?.trim();
    final displayName = name == null || name.isEmpty ? '未命名成员' : name;
    return Container(
      key: ValueKey('ledger-member-${member.uuid}'),
      padding: const EdgeInsets.fromLTRB(
        AppSpace.controlInset,
        AppSpace.md,
        AppSpace.sm,
        AppSpace.md,
      ),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: AppBorderRadius.md,
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: colorScheme.primaryContainer,
            child: Text(
              displayName.substring(0, 1),
              style: TextStyle(
                color: colorScheme.onPrimaryContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: AppSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (isSelf) ...[
                      const SizedBox(width: AppSpace.xsPlus),
                      Text(
                        '（我）',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colorScheme.primary,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: AppSpace.xs),
                _RoleBadge(role: member.role ?? 'viewer'),
              ],
            ),
          ),
          if (busy)
            const Padding(
              padding: EdgeInsets.all(AppSpace.compactInset),
              child: SizedBox.square(
                dimension: AppSpace.modal,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else if (canManage || canTransfer)
            PopupMenuButton<_MemberAction>(
              key: ValueKey('member-menu-${member.uuid}'),
              tooltip: '成员操作',
              onSelected: (action) {
                switch (action) {
                  case _MemberAction.admin:
                    onRoleChanged('admin');
                  case _MemberAction.editor:
                    onRoleChanged('editor');
                  case _MemberAction.viewer:
                    onRoleChanged('viewer');
                  case _MemberAction.transfer:
                    onTransfer();
                  case _MemberAction.remove:
                    onRemove();
                }
              },
              itemBuilder: (context) => [
                if (canManage && member.role != 'admin')
                  const PopupMenuItem(
                    value: _MemberAction.admin,
                    child: Text('设为管理员'),
                  ),
                if (canManage && member.role != 'editor')
                  const PopupMenuItem(
                    value: _MemberAction.editor,
                    child: Text('改为可记账'),
                  ),
                if (canManage && member.role != 'viewer')
                  const PopupMenuItem(
                    value: _MemberAction.viewer,
                    child: Text('改为仅查看'),
                  ),
                if (canTransfer)
                  const PopupMenuItem(
                    value: _MemberAction.transfer,
                    child: Text('转让群主'),
                  ),
                if (canManage)
                  PopupMenuItem(
                    value: _MemberAction.remove,
                    child: Text(
                      '移除成员',
                      style: TextStyle(color: colorScheme.error),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

enum _MemberAction { admin, editor, viewer, transfer, remove }

class _RoleBadge extends StatelessWidget {
  const _RoleBadge({required this.role, this.count, this.isSelf = false});

  final String role;
  final int? count;
  final bool isSelf;

  @override
  Widget build(BuildContext context) {
    if (role == 'member-count') {
      return _Pill(
        label: '$count 位成员',
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        background: Theme.of(context).colorScheme.surfaceContainerHighest,
      );
    }
    final colorScheme = Theme.of(context).colorScheme;
    final colors = AppColors.of(context);
    final (label, color, background) = switch (role) {
      'owner' => (
        '群主',
        colorScheme.onTertiaryContainer,
        colorScheme.tertiaryContainer,
      ),
      'admin' => (
        '管理员',
        colorScheme.onPrimaryContainer,
        colorScheme.primaryContainer,
      ),
      'editor' => ('可记账', colors.onSuccessContainer, colors.successContainer),
      _ => (
        '仅查看',
        colorScheme.onSurfaceVariant,
        colorScheme.surfaceContainerHighest,
      ),
    };
    return _Pill(
      label: isSelf ? '$label · 我' : label,
      color: color,
      background: background,
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.color,
    required this.background,
  });

  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.sm,
        vertical: AppSpace.xs,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: AppBorderRadius.pill,
      ),
      child: Text(
        label,
        style: context.text.micro.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
          height: 1,
        ),
      ),
    );
  }
}
