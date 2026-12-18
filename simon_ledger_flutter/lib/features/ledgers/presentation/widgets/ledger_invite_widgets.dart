import 'package:flutter/material.dart';
import 'package:simon_ledger_flutter/core/widgets/app_buttons.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/config/avatar_config.dart';
import '../../../../core/di/providers.dart';
import '../../../../core/network/friendly_error.dart';
import '../../../../core/repositories/invite_repository.dart';
import '../../../../core/services/invite_link_service.dart';
import '../../../../core/widgets/app_components.dart';
import '../../../../core/widgets/app_glass.dart';
import '../../presentation/providers/ledger_provider.dart';
import '../../presentation/providers/ledger_stats_provider.dart';
import '../../../auth/presentation/screens/auth_gate_page.dart';
import '../../../people_pool/presentation/providers/person_provider.dart';

Future<void> showLedgerInviteShareSheet({
  required BuildContext context,
  required String ledgerUuid,
  LedgerInvite? initialInvite,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => LedgerInviteShareSheet(
      ledgerUuid: ledgerUuid,
      initialInvite: initialInvite,
    ),
  );
}

class LedgerInviteShareSheet extends ConsumerStatefulWidget {
  const LedgerInviteShareSheet({
    super.key,
    required this.ledgerUuid,
    this.initialInvite,
    this.onRegenerate,
  });

  final String ledgerUuid;
  final LedgerInvite? initialInvite;
  final Future<LedgerInvite> Function(int days, int maxUses, String role)?
  onRegenerate;

  @override
  ConsumerState<LedgerInviteShareSheet> createState() =>
      _LedgerInviteShareSheetState();
}

class _LedgerInviteShareSheetState
    extends ConsumerState<LedgerInviteShareSheet> {
  static const _dayOptions = [1, 3, 5, 7];
  static const _maxUseLimit = 99;

  late LedgerInvite? _invite;
  late bool _configuring;
  int _days = 1;
  int _maxUses = 5;
  String _role = 'editor';
  bool _generating = false;
  String? _errorText;
  String? _regenerateOperationId;

  @override
  void initState() {
    super.initState();
    _invite = widget.initialInvite;
    _configuring = widget.initialInvite == null;
    _role = widget.initialInvite?.role == 'viewer' ? 'viewer' : 'editor';
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.bottomCenter,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SizedBox(
            width: double.infinity,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.modal,
                AppSpace.page,
                AppSpace.modal,
                AppSpace.lg,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _configuring
                    ? _buildConfigView(context, colorScheme)
                    : _buildShareView(context, colorScheme, _invite!),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildShareView(
    BuildContext context,
    ColorScheme colorScheme,
    LedgerInvite invite,
  ) {
    final text = InviteLinks.shareText(
      ledgerName: invite.ledgerName,
      code: invite.code,
    );
    return [
      _SheetHeader(
        title: '邀请好友加入',
        subtitle: invite.ledgerName,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppButton.text(
              label: '重新生成',
              onPressed: _generating
                  ? null
                  : () => setState(() {
                      _configuring = true;
                      _errorText = null;
                    }),
            ),
            IconButton(
              key: const ValueKey('invite-revoke-current'),
              tooltip: '撤销当前链接',
              onPressed: _generating ? null : _revoke,
              icon: const Icon(Icons.link_off_rounded, size: 19),
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpace.controlInset),
      Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.lg,
          vertical: AppSpace.controlInset,
        ),
        decoration: BoxDecoration(
          color: colorScheme.primaryContainer.withValues(alpha: 0.72),
          borderRadius: AppBorderRadius.control,
          border: Border.all(
            color: colorScheme.primary.withValues(alpha: 0.18),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '邀请码',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: colorScheme.onPrimaryContainer,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpace.xsPlus),
            SelectableText(
              invite.code,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                color: colorScheme.onPrimaryContainer,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpace.xsPlus),
            Text(
              _inviteStatusText(invite),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colorScheme.onPrimaryContainer.withValues(alpha: 0.78),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpace.controlInset),
      AppButton.primary(
        label: '复制邀请链接',
        icon: Icons.link_rounded,
        onPressed: () => _copy(
          context,
          invite.code,
          InviteLinks.urlForCode(invite.code),
          '邀请链接已复制',
        ),
      ),
      const SizedBox(height: AppSpace.sm),
      _InviteCopyActions(
        onShare: () => _systemShare(invite, text),
        onCopyCode: () => _copy(context, invite.code, invite.code, '邀请码已复制'),
        onCopyText: () => _copy(context, invite.code, text, '邀请文本已复制'),
      ),
    ];
  }

  Future<void> _systemShare(LedgerInvite invite, String text) async {
    final box = context.findRenderObject();
    final origin = box is RenderBox
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: text,
          title: '邀请加入 ${invite.ledgerName}',
          subject: 'Simon Ledger 邀请链接',
          sharePositionOrigin: origin,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      AppNotice.error(
        context,
        FriendlyError.message(error, fallback: '系统分享失败，请复制链接后重试。'),
      );
    }
  }

  List<Widget> _buildConfigView(BuildContext context, ColorScheme colorScheme) {
    final hasExistingInvite = _invite != null;
    return [
      _SheetHeader(
        title: hasExistingInvite ? '重新生成邀请码' : '生成邀请码',
        subtitle: hasExistingInvite ? '新邀请码生成后，旧邀请码会失效。' : '设置有效期和可使用次数。',
      ),
      const SizedBox(height: AppSpace.lg),
      Text(
        '有效期',
        style: Theme.of(
          context,
        ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: AppSpace.sm),
      SegmentedButton<int>(
        segments: [
          for (final day in _dayOptions)
            ButtonSegment<int>(value: day, label: Text('$day 天')),
        ],
        selected: {_days},
        onSelectionChanged: _generating
            ? null
            : (values) => setState(() {
                _days = values.single;
                _regenerateOperationId = null;
              }),
      ),
      const SizedBox(height: AppSpace.lg),
      Text(
        '加入后权限',
        style: Theme.of(
          context,
        ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: AppSpace.sm),
      SegmentedButton<String>(
        segments: const [
          ButtonSegment<String>(value: 'editor', label: Text('可记账')),
          ButtonSegment<String>(value: 'viewer', label: Text('仅查看')),
        ],
        selected: {_role},
        onSelectionChanged: _generating
            ? null
            : (values) => setState(() {
                _role = values.single;
                _regenerateOperationId = null;
              }),
      ),
      const SizedBox(height: AppSpace.lg),
      Text(
        '使用次数',
        style: Theme.of(
          context,
        ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: AppSpace.sm),
      Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.compactInset,
          vertical: AppSpace.sm,
        ),
        decoration: BoxDecoration(
          borderRadius: AppBorderRadius.control,
          border: Border.all(color: colorScheme.outlineVariant),
        ),
        child: Row(
          children: [
            IconButton.filledTonal(
              onPressed: _generating || _maxUses <= 1
                  ? null
                  : () => setState(() {
                      _maxUses -= 1;
                      _regenerateOperationId = null;
                    }),
              icon: const Icon(Icons.remove_rounded),
              tooltip: '减少次数',
            ),
            Expanded(
              child: Text(
                '$_maxUses 次',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            IconButton.filledTonal(
              onPressed: _generating || _maxUses >= _maxUseLimit
                  ? null
                  : () => setState(() {
                      _maxUses += 1;
                      _regenerateOperationId = null;
                    }),
              icon: const Icon(Icons.add_rounded),
              tooltip: '增加次数',
            ),
          ],
        ),
      ),
      if (_errorText != null) ...[
        const SizedBox(height: AppSpace.md),
        _InviteMessage(
          icon: Icons.info_outline_rounded,
          message: _errorText!,
          color: colorScheme.error,
        ),
      ],
      const SizedBox(height: AppSpace.lg),
      Row(
        children: [
          if (hasExistingInvite) ...[
            Expanded(
              child: AppButton.secondary(
                label: '取消',
                expand: true,
                onPressed: _generating
                    ? null
                    : () => setState(() {
                        _configuring = false;
                        _errorText = null;
                      }),
              ),
            ),
            const SizedBox(width: AppSpace.compactInset),
          ],
          Expanded(
            flex: hasExistingInvite ? 2 : 1,
            child: AppButton.primary(
              label: _generating ? '生成中' : '生成邀请码',
              icon: Icons.check_rounded,
              loading: _generating,
              expand: true,
              onPressed: _generating ? null : _regenerate,
            ),
          ),
        ],
      ),
    ];
  }

  Future<void> _copy(
    BuildContext context,
    String code,
    String text,
    String notice,
  ) async {
    InviteClipboardMemory.ignore(code);
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    AppNotice.success(context, notice);
  }

  Future<void> _regenerate() async {
    if (_generating) return;
    setState(() {
      _generating = true;
      _errorText = null;
    });
    try {
      final operationId = _regenerateOperationId ??=
          'regenerate-invite-${widget.ledgerUuid}-${DateTime.now().microsecondsSinceEpoch}';
      final invite =
          await (widget.onRegenerate?.call(_days, _maxUses, _role) ??
              ref
                  .read(inviteRepositoryProvider)
                  .regenerateInvite(
                    widget.ledgerUuid,
                    days: _days,
                    maxUses: _maxUses,
                    role: _role,
                    operationId: operationId,
                  ));
      if (!mounted) return;
      _regenerateOperationId = null;
      setState(() {
        _invite = invite;
        _configuring = false;
        _generating = false;
      });
      AppNotice.success(context, '邀请码已生成');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _generating = false;
        _errorText = FriendlyError.message(error, fallback: '生成邀请码失败，请稍后重试。');
      });
    }
  }

  Future<void> _revoke() async {
    final invite = _invite;
    if (invite == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AppAlertDialog(
        title: const Text('撤销当前邀请链接？'),
        content: const Text('撤销后，已发出的链接和邀请码会立刻失效。'),
        actions: [
          AppButton.text(
            label: '取消',
            onPressed: () => Navigator.pop(context, false),
          ),
          AppButton.destructive(
            label: '确认撤销',
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _generating = true);
    try {
      await ref
          .read(inviteRepositoryProvider)
          .revokeInvite(widget.ledgerUuid, invite.uuid);
      if (!mounted) return;
      setState(() {
        _invite = null;
        _configuring = true;
        _generating = false;
      });
      AppNotice.success(context, '邀请链接已撤销');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _generating = false;
        _errorText = FriendlyError.message(error, fallback: '撤销失败，请稍后重试。');
      });
    }
  }

  String _inviteStatusText(LedgerInvite invite) {
    final remainingUses = invite.remainingUses;
    final usage = remainingUses == null ? '不限次数' : '剩余 $remainingUses 次';
    final duration = invite.expiresAt.difference(DateTime.now());
    final expires = duration.isNegative
        ? '已过期'
        : duration.inHours < 24
        ? '今天过期'
        : '${(duration.inHours / 24).ceil()} 天后过期';
    return '$usage · $expires';
  }
}

class _InviteCopyActions extends StatelessWidget {
  const _InviteCopyActions({
    required this.onShare,
    required this.onCopyCode,
    required this.onCopyText,
  });

  final VoidCallback onShare;
  final VoidCallback onCopyCode;
  final VoidCallback onCopyText;

  @override
  Widget build(BuildContext context) {
    final shareButton = Tooltip(
      message: '系统分享邀请链接',
      child: AppButton.secondary(
        key: const ValueKey('invite-system-share'),
        label: '系统分享',
        icon: Icons.ios_share_rounded,
        onPressed: onShare,
      ),
    );
    final codeButton = AppButton.secondary(
      label: '复制邀请码',
      icon: Icons.key_rounded,
      onPressed: onCopyCode,
    );
    final textButton = AppButton.secondary(
      label: '复制全部信息',
      icon: Icons.copy_rounded,
      onPressed: onCopyText,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 300) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              shareButton,
              const SizedBox(height: AppSpace.sm),
              codeButton,
              const SizedBox(height: AppSpace.sm),
              textButton,
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: shareButton),
            const SizedBox(width: AppSpace.sm),
            Expanded(child: codeButton),
            const SizedBox(width: AppSpace.sm),
            Expanded(child: textButton),
          ],
        );
      },
    );
  }
}

class _SheetHeader extends StatelessWidget {
  const _SheetHeader({
    required this.title,
    required this.subtitle,
    this.trailing,
  });

  final String title;
  final String subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: AppSpace.xxs),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: AppSpace.sm), trailing!],
      ],
    );
  }
}

class LedgerInviteJoinPage extends ConsumerStatefulWidget {
  const LedgerInviteJoinPage({
    super.key,
    required this.code,
    this.initialInvite,
    this.onJoin,
  });

  final String code;
  final LedgerInvite? initialInvite;
  final Future<void> Function(String? claimPersonUuid)? onJoin;

  @override
  ConsumerState<LedgerInviteJoinPage> createState() =>
      _LedgerInviteJoinPageState();
}

class _LedgerInviteJoinPageState extends ConsumerState<LedgerInviteJoinPage> {
  LedgerInvite? _invite;
  String? _loadErrorText;
  bool _loading = false;
  bool _joining = false;
  String? _joinErrorText;
  String? _claimPersonUuid;

  @override
  void initState() {
    super.initState();
    _invite = widget.initialInvite;
    if (_invite == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    }
  }

  @override
  Widget build(BuildContext context) {
    final invite = _invite;

    return AppBackdrop(
      child: Scaffold(
        backgroundColor: AppPalette.transparent,
        appBar: AppBar(title: const Text('账本邀请')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: _buildBody(context, invite),
            ),
          ),
        ),
        bottomNavigationBar: invite == null ? null : _buildBottomAction(invite),
      ),
    );
  }

  Widget _buildBody(BuildContext context, LedgerInvite? invite) {
    if (_loading || (invite == null && _loadErrorText == null)) {
      return const AppLoadingState(
        title: '邀请',
        message: '获取共享账本信息',
        icon: Icons.mark_email_read_outlined,
      );
    }
    if (invite == null) {
      return AppEmptyState(
        icon: Icons.link_off_rounded,
        title: '读取邀请失败',
        message: _loadErrorText ?? '请稍后重试。',
        action: AppButton.primary(
          label: '重新加载',
          icon: Icons.refresh_rounded,
          onPressed: _load,
        ),
      );
    }

    final colorScheme = Theme.of(context).colorScheme;
    final unavailableReason = invite.unavailableReason;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.modal,
        AppSpace.lg,
        AppSpace.modal,
        AppSpace.xxl,
      ),
      children: [
        Text(
          '确认加入共享账本',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: AppSpace.xs),
        Text(
          '请核对账本信息，确认后才会加入。',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: AppSpace.lgPlus),
        LedgerInviteOverview(invite: invite),
        if (invite.claimablePeople.isNotEmpty) ...[
          const SizedBox(height: AppSpace.lg),
          _ClaimablePeoplePicker(
            people: invite.claimablePeople,
            selectedUuid: _claimPersonUuid,
            onChanged: (uuid) => setState(() => _claimPersonUuid = uuid),
          ),
        ],
        if (unavailableReason != null) ...[
          const SizedBox(height: AppSpace.controlInset),
          _InviteMessage(
            icon: Icons.error_outline_rounded,
            message: unavailableReason,
            color: colorScheme.error,
          ),
        ],
        if (_joinErrorText != null) ...[
          const SizedBox(height: AppSpace.controlInset),
          _InviteMessage(
            icon: Icons.info_outline_rounded,
            message: _joinErrorText!,
            color: colorScheme.error,
          ),
        ],
      ],
    );
  }

  Widget _buildBottomAction(LedgerInvite invite) {
    final token = ref.watch(authTokenProvider).value;
    final isSignedIn = token != null && token.isValid;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.lg,
          AppSpace.sm,
          AppSpace.lg,
          AppSpace.md,
        ),
        child: AppButton.primary(
          onPressed: !invite.isUsable || _joining
              ? null
              : isSignedIn
              ? _join
              : _openLogin,
          icon: isSignedIn ? Icons.group_add_outlined : Icons.login_rounded,
          label: isSignedIn ? '确认加入' : '登录后加入',
          loadingLabel: '正在加入',
          loading: _joining,
          expand: true,
        ),
      ),
    );
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _loadErrorText = null;
    });
    try {
      final invite = await ref
          .read(inviteRepositoryProvider)
          .preview(widget.code);
      if (!mounted) return;
      setState(() => _invite = invite);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadErrorText = FriendlyError.message(
          error,
          fallback: '读取邀请失败，请检查网络或邀请码后重试。',
        );
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openLogin() async {
    AppNotice.info(context, '请先登录，完成后返回此页面继续加入');
    final signedIn = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const AuthGatePage()));
    if (signedIn == true && mounted) {
      await _load();
    }
  }

  Future<void> _join() async {
    if (_joining) return;
    setState(() {
      _joining = true;
      _joinErrorText = null;
    });
    try {
      await (widget.onJoin?.call(_claimPersonUuid) ??
          ref
              .read(inviteRepositoryProvider)
              .join(widget.code, claimPersonUuid: _claimPersonUuid));
      ref.invalidate(ledgerProvider);
      ref.invalidate(ledgerStatsProvider);
      ref.invalidate(syncOverviewProvider);
      ref.invalidate(cachedPeopleProvider);
      final joinedLedgerUuid = _invite?.ledgerUuid;
      if (joinedLedgerUuid != null && joinedLedgerUuid.isNotEmpty) {
        ref.invalidate(personProvider(ledgerUuid: joinedLedgerUuid));
        ref.invalidate(
          personProvider(includeDeleted: true, ledgerUuid: joinedLedgerUuid),
        );
      }
      if (!mounted) return;
      AppNotice.success(context, '已加入账本：${_invite?.ledgerName ?? ''}');
      final navigator = Navigator.of(context);
      if (navigator.canPop()) {
        navigator.pop(true);
      } else {
        navigator.pushReplacementNamed('/');
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _joining = false;
        _joinErrorText = FriendlyError.message(
          error,
          fallback: '加入账本失败，请稍后重试。',
        );
      });
    }
  }
}

class _ClaimablePeoplePicker extends StatelessWidget {
  const _ClaimablePeoplePicker({
    required this.people,
    required this.selectedUuid,
    required this.onChanged,
  });

  final List<LedgerInviteClaimablePerson> people;
  final String? selectedUuid;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('invite-claimable-card'),
      padding: AppSpace.card,
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: AppBorderRadius.md,
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '账本中已有以下手动参与人，你是哪一位？',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: AppSpace.xs),
          Text(
            '认领后历史流水会合并到你的账号，不会重复出现。',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpace.compactInset),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                key: const ValueKey('invite-claim-new-member'),
                label: const Text('作为新成员加入'),
                selected: selectedUuid == null,
                onSelected: (_) => onChanged(null),
              ),
              for (final person in people)
                ChoiceChip(
                  key: ValueKey('invite-claim-${person.uuid}'),
                  avatar: CircleAvatar(
                    backgroundColor: colors.primaryContainer,
                    child: Text(
                      person.name.trim().isEmpty
                          ? '?'
                          : person.name.trim().substring(0, 1),
                      style: TextStyle(color: colors.onPrimaryContainer),
                    ),
                  ),
                  label: Text('我是 ${person.name}'),
                  selected: selectedUuid == person.uuid,
                  onSelected: (_) => onChanged(person.uuid),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class LedgerInviteOverview extends StatelessWidget {
  const LedgerInviteOverview({
    super.key,
    required this.invite,
    this.emphasizeCode = false,
  });

  final LedgerInvite invite;
  final bool emphasizeCode;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final members = invite.ledgerMembers.take(8).toList();
    final hiddenMemberCount = invite.ledgerMemberCount - members.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          invite.ledgerName,
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: AppSpace.xs),
        Text(
          invite.ledgerDisplayCode,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: AppSpace.controlInset),
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: AppSpace.lg,
            vertical: emphasizeCode ? AppSpace.lg : AppSpace.md,
          ),
          decoration: BoxDecoration(
            color: colorScheme.primaryContainer.withValues(alpha: 0.7),
            borderRadius: AppBorderRadius.control,
            border: Border.all(
              color: colorScheme.primary.withValues(alpha: 0.3),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '邀请码',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: colorScheme.onPrimaryContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpace.xs),
              SelectableText(
                invite.code,
                style:
                    (emphasizeCode
                            ? Theme.of(context).textTheme.headlineMedium
                            : Theme.of(context).textTheme.titleLarge)
                        ?.copyWith(
                          color: colorScheme.onPrimaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.controlInset),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _InviteInfoChip(
              icon: Icons.currency_exchange_rounded,
              label: _currencyLabel(invite.ledgerBaseCurrencyCode),
            ),
            _InviteInfoChip(
              icon: Icons.people_outline_rounded,
              label: '${invite.ledgerMemberCount} 位共享成员',
            ),
            _InviteInfoChip(
              icon: Icons.edit_note_rounded,
              label: _roleLabel(invite.role),
            ),
            _InviteInfoChip(
              icon: Icons.schedule_rounded,
              label: '有效期至 ${_formatDate(invite.expiresAt)}',
            ),
          ],
        ),
        const SizedBox(height: AppSpace.lg),
        Text(
          '当前共享成员',
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: AppSpace.sm),
        if (members.isEmpty)
          Text(
            '成员信息将在加入后同步',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final member in members) _InviteMemberChip(member: member),
              if (hiddenMemberCount > 0)
                Chip(label: Text('另有 $hiddenMemberCount 人')),
            ],
          ),
      ],
    );
  }

  String _currencyLabel(String code) {
    final normalized = code.trim().toUpperCase();
    final name = switch (normalized) {
      'CNY' => '人民币',
      'USD' => '美元',
      'EUR' => '欧元',
      'GBP' => '英镑',
      'JPY' => '日元',
      'HKD' => '港币',
      'TWD' => '新台币',
      'MOP' => '澳门元',
      'SGD' => '新加坡元',
      'THB' => '泰铢',
      'MYR' => '马来西亚林吉特',
      'KRW' => '韩元',
      'AUD' => '澳元',
      'CAD' => '加元',
      'NZD' => '新西兰元',
      'CHF' => '瑞士法郎',
      _ => normalized,
    };
    return name == normalized ? normalized : '$normalized $name';
  }

  String _roleLabel(String role) {
    return switch (role.trim().toLowerCase()) {
      'admin' => '可管理账本',
      'editor' => '可共同记账',
      'viewer' => '仅查看',
      _ => '共享账本',
    };
  }

  String _formatDate(DateTime dateTime) {
    final local = dateTime.toLocal();
    return '${local.month} 月 ${local.day} 日';
  }
}

class _InviteInfoChip extends StatelessWidget {
  const _InviteInfoChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Chip(
      avatar: Icon(icon, size: 17),
      label: Text(label),
      visualDensity: VisualDensity.compact,
    );
  }
}

class _InviteMemberChip extends StatelessWidget {
  const _InviteMemberChip({required this.member});

  final LedgerInviteMember member;

  @override
  Widget build(BuildContext context) {
    return Chip(
      avatar: CircleAvatar(
        child: Text(
          AvatarConfig.normalizeAvatar(member.displayAvatar),
          style: context.text.caption,
        ),
      ),
      label: Text(member.displayName),
      visualDensity: VisualDensity.compact,
    );
  }
}

class _InviteMessage extends StatelessWidget {
  const _InviteMessage({
    required this.icon,
    required this.message,
    required this.color,
  });

  final IconData icon;
  final String message;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: AppSpace.sm),
        Expanded(
          child: Text(message, style: TextStyle(color: color)),
        ),
      ],
    );
  }
}
