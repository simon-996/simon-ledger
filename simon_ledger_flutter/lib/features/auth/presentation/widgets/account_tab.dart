import 'package:flutter/material.dart';
import 'package:simon_ledger_flutter/core/widgets/app_buttons.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/config/avatar_config.dart';
import '../../../../core/di/providers.dart';
import '../../../../core/models/local_profile.dart';
import '../../../../core/network/friendly_error.dart';
import '../../../../core/preferences/auth_welcome_preference.dart';
import '../../../../core/preferences/theme_mode_preference.dart';
import '../../../../core/services/cloud_import_service.dart';
import '../../../../core/services/profile_sync_service.dart';
import '../../../../core/services/sync_overview_service.dart';
import '../../../../core/services/invite_link_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_components.dart';
import '../../../../core/widgets/app_inputs.dart';
import '../../../../core/widgets/app_floating_tab_bar.dart';
import '../../../conflicts/presentation/screens/conflict_center_page.dart';
import '../../../ledgers/presentation/providers/ledger_provider.dart';
import '../../../ledgers/presentation/providers/ledger_stats_provider.dart';
import '../../../ledgers/presentation/widgets/ledger_invite_widgets.dart';
import '../../../people_pool/presentation/providers/person_provider.dart';
import '../../../transactions/presentation/providers/transaction_provider.dart';
import '../providers/auth_provider.dart';
import '../screens/account_security_page.dart';
import '../screens/appearance_settings_page.dart';
import 'ledger_backup_card.dart';

part 'account_auth_panel.dart';
part 'account_profile_dialog.dart';

class AccountTab extends ConsumerWidget {
  const AccountTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokenAsync = ref.watch(authTokenProvider);
    final userAsync = ref.watch(currentUserProvider);

    return tokenAsync.when(
      loading: () => const AppLoadingState(
        title: '账户',
        icon: Icons.account_circle_outlined,
      ),
      error: (error, stackTrace) => AuthPanel(
        errorText: FriendlyError.message(error, fallback: '暂时无法读取登录状态，请稍后重试。'),
        maxWidth: AppTheme.contentWidthCompact,
        showHeader: false,
        showAppearanceCard: true,
        showSyncBoundaryIntro: true,
      ),
      data: (token) {
        final isSignedIn = token != null && token.isValid;
        if (!isSignedIn) {
          return const AuthPanel(
            maxWidth: AppTheme.contentWidthCompact,
            showHeader: false,
            showAppearanceCard: true,
            showSyncBoundaryIntro: true,
          );
        }

        final user = userAsync.value;
        return _SignedInPanel(
          account: user?.email ?? user?.phone ?? user?.uuid,
          syncingProfile: userAsync.isLoading,
        );
      },
    );
  }
}

class _SignedInPanel extends ConsumerWidget {
  const _SignedInPanel({this.account, required this.syncingProfile});

  final String? account;
  final bool syncingProfile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wide =
        MediaQuery.sizeOf(context).width >= AppTheme.navigationBreakpoint;
    final bottomPadding = wide
        ? 24.0
        : AppFloatingTabBar.occupiedHeight(context) + 16;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        AppSpace.page,
        AppSpace.page,
        AppSpace.page,
        bottomPadding,
      ),
      children: [
        _UnifiedProfileCard(
          isSignedIn: true,
          account: account,
          syncingProfile: syncingProfile,
        ),
        const SizedBox(height: AppSpace.lg),
        const _AppearanceSettingsCard(),
        const SizedBox(height: AppSpace.lg),
        const LedgerBackupCard(),
        const SizedBox(height: AppSpace.lg),
        const _SyncCenterCard(),
        const SizedBox(height: AppSpace.lg),
        const _JoinInviteCard(),
        const _CloudImportCard(),
        const SizedBox(height: AppSpace.lg),
        const _AccountSecurityCard(),
        const SizedBox(height: AppSpace.lg),
        const _AccountActionsSection(),
      ],
    );
  }
}

class _AppearanceSettingsCard extends ConsumerWidget {
  const _AppearanceSettingsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    final label = switch (mode) {
      ThemeMode.light => '浅色',
      ThemeMode.dark => '深色',
      ThemeMode.system => '跟随系统',
    };
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('account-appearance-card'),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: AppBorderRadius.md,
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Material(
        color: AppPalette.transparent,
        child: ListTile(
          key: const ValueKey('account-appearance-entry'),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpace.lg,
            vertical: AppSpace.xsPlus,
          ),
          leading: Icon(Icons.contrast_rounded, color: colorScheme.primary),
          title: const Text(
            '外观设置',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text('深色模式 · 当前$label'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (context) => const AppearanceSettingsPage(),
            ),
          ),
        ),
      ),
    );
  }
}

class _AccountSecurityCard extends StatelessWidget {
  const _AccountSecurityCard();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: AppBorderRadius.md,
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Material(
        color: AppPalette.transparent,
        child: ListTile(
          key: const ValueKey('account-security-entry'),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpace.lg,
            vertical: AppSpace.xsPlus,
          ),
          leading: Icon(Icons.shield_outlined, color: colorScheme.primary),
          title: const Text(
            '账号与安全',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: const Text('修改密码、注销账号'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (context) => const AccountSecurityPage(),
            ),
          ),
        ),
      ),
    );
  }
}

class _AccountActionsSection extends ConsumerWidget {
  const _AccountActionsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Center(
      child: AppButton.subtleDestructive(
        label: '退出登录',
        icon: Icons.logout_rounded,
        onPressed: () => _confirmLogout(context, ref),
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final pendingCount =
        ref.read(syncOverviewProvider).value?.pendingCount ?? 0;
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (context) => _LogoutConfirmSheet(pendingCount: pendingCount),
    );
    if (confirmed != true || !context.mounted) return;

    try {
      await ref.read(authRepositoryProvider).logout();
    } catch (_) {
      await ref.read(tokenStoreProvider).clear();
    }
    ref.invalidate(authTokenProvider);
    ref.invalidate(authAccountUuidProvider);
    ref.invalidate(conflictRecordsProvider);
    ref.invalidate(currentUserProvider);
    ref.invalidate(ledgerProvider);
    ref.invalidate(ledgerStatsProvider);
  }
}

class _LogoutConfirmSheet extends StatelessWidget {
  const _LogoutConfirmSheet({required this.pendingCount});

  final int pendingCount;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.modal,
          0,
          AppSpace.modal,
          AppSpace.modal,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '退出登录？',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: AppSpace.sm),
            Text(
              '本机数据会保留。',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            if (pendingCount > 0) ...[
              const SizedBox(height: AppSpace.md),
              Container(
                key: const ValueKey('logout-pending-warning'),
                padding: const EdgeInsets.all(AppSpace.md),
                decoration: BoxDecoration(
                  color: colorScheme.errorContainer.withValues(alpha: 0.28),
                  borderRadius: AppBorderRadius.control,
                  border: Border.all(
                    color: colorScheme.error.withValues(alpha: 0.28),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.sync_problem_rounded,
                      size: 18,
                      color: colorScheme.error,
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Text(
                        '还有 $pendingCount 项数据未同步。退出后需重新登录并联网才能继续上传。',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpace.page),
            Row(
              children: [
                Expanded(
                  child: AppButton.secondary(
                    onPressed: () => Navigator.pop(context, false),
                    label: '取消',
                    expand: true,
                  ),
                ),
                const SizedBox(width: AppSpace.compactInset),
                Expanded(
                  child: AppButton.destructive(
                    onPressed: () => Navigator.pop(context, true),
                    icon: Icons.logout_rounded,
                    label: '退出登录',
                    expand: true,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SyncCenterCard extends ConsumerStatefulWidget {
  const _SyncCenterCard();

  @override
  ConsumerState<_SyncCenterCard> createState() => _SyncCenterCardState();
}

class _SyncCenterCardState extends ConsumerState<_SyncCenterCard> {
  bool _syncing = false;

  @override
  Widget build(BuildContext context) {
    final overview = ref.watch(syncOverviewProvider);
    return AppSectionCard(
      child: overview.when(
        loading: () => const _AccountInlineLoadingRow(message: '同步状态'),
        error: (error, stackTrace) =>
            Text(FriendlyError.message(error, fallback: '暂时无法读取同步状态。')),
        data: (overview) {
          return AccountSyncCenterContent(
            overview: overview,
            syncing: _syncing,
            onRefresh: _refreshOverview,
            onSync: _retry,
            onOpenConflicts: _openConflicts,
          );
        },
      ),
    );
  }

  Future<void> _retry() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    try {
      final overviewService = ref.read(syncOverviewServiceProvider);
      final beforeSync = await overviewService.read();
      if (!mounted) return;
      if (beforeSync.pendingCount == 0) {
        AppNotice.info(context, '暂无需要同步的数据');
        return;
      }

      final synced = await ref
          .read(syncCoordinatorProvider)
          .syncAllPendingResult(force: true);
      final afterSync = await overviewService.read();
      if (!mounted) return;
      if (afterSync.failedCount > 0 || synced.hasError) {
        AppNotice.error(context, '部分数据暂时无法同步，已保存在本机，联网后会继续同步');
      } else if (afterSync.pendingCount > 0) {
        AppNotice.info(context, '部分数据仍在等待同步，联网后会自动重试');
      } else {
        AppNotice.success(context, '同步完成');
      }
    } catch (error) {
      if (!mounted) return;
      AppNotice.error(
        context,
        FriendlyError.message(error, fallback: '同步失败，请稍后重试。'),
      );
    } finally {
      ref.invalidate(localProfileProvider);
      ref.invalidate(currentUserProvider);
      ref.invalidate(syncOverviewProvider);
      ref.invalidate(ledgerProvider);
      ref.invalidate(cachedPeopleProvider);
      ref.invalidate(personProvider);
      ref.invalidate(transactionProvider);
      ref.invalidate(ledgerStatsProvider);
      if (mounted) setState(() => _syncing = false);
    }
  }

  void _refreshOverview() {
    ref.invalidate(syncOverviewProvider);
  }

  Future<void> _openConflicts() async {
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => const ConflictCenterPage()));
    ref.invalidate(conflictRecordsProvider);
    ref.invalidate(syncOverviewProvider);
  }
}

class AccountSyncCenterContent extends StatelessWidget {
  const AccountSyncCenterContent({
    super.key,
    required this.overview,
    required this.syncing,
    required this.onRefresh,
    required this.onSync,
    this.onOpenConflicts,
  });

  final SyncOverview overview;
  final bool syncing;
  final VoidCallback onRefresh;
  final VoidCallback onSync;
  final VoidCallback? onOpenConflicts;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final hasPending = overview.pendingCount > 0;
    final hasFailures = overview.failedCount > 0;
    final statusText = hasFailures
        ? '${overview.failedCount} 项失败，点下方重试'
        : hasPending
        ? '已在本机，联网后自动同步'
        : '已同步';
    final statusStyle = hasPending || hasFailures
        ? Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: colorScheme.onSurfaceVariant)
        : Theme.of(context).textTheme.labelSmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w500,
          );
    final statusColor = hasFailures
        ? colorScheme.error
        : hasPending
        ? colorScheme.tertiary
        : colorScheme.primary;
    final statusIcon = hasFailures
        ? Icons.error_outline_rounded
        : hasPending
        ? Icons.sync_problem_rounded
        : Icons.cloud_done_outlined;
    return _AccountLoadingOverlay(
      loading: syncing,
      message: '同步中',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSectionHeader(
            title: '同步中心',
            leading: Icon(statusIcon, color: statusColor, size: AppIconSize.md),
          ),
          const SizedBox(height: AppSpace.md),
          Container(
            key: const ValueKey('sync-center-status-panel'),
            padding: const EdgeInsets.all(AppSpace.controlInset),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerLow.withValues(alpha: 0.58),
              borderRadius: AppBorderRadius.md,
              border: Border.all(
                color: colorScheme.outlineVariant.withValues(alpha: 0.52),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.1),
                        borderRadius: AppBorderRadius.control,
                      ),
                      child: Icon(statusIcon, color: statusColor, size: 22),
                    ),
                    const SizedBox(width: AppSpace.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(statusText, style: statusStyle),
                          const SizedBox(height: AppSpace.xs),
                          Text(
                            _lastSyncText(overview.lastSuccessfulSyncAt),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: hasPending || hasFailures
                                      ? colorScheme.onSurfaceVariant
                                      : colorScheme.onSurfaceVariant.withValues(
                                          alpha: 0.52,
                                        ),
                                ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.md),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _SyncCountChip(
                      label: '账本',
                      count: overview.ledgerPendingCount,
                    ),
                    _SyncCountChip(
                      label: '人员',
                      count: overview.personPendingCount,
                    ),
                    _SyncCountChip(
                      label: '流水',
                      count: overview.transactionPendingCount,
                    ),
                    _SyncCountChip(
                      label: '仅本地账本',
                      count: overview.localOnlyLedgerCount,
                    ),
                  ],
                ),
                if (overview.conflictCount > 0) ...[
                  const SizedBox(height: AppSpace.compactInset),
                  _ConflictCenterAction(
                    key: const ValueKey('sync-center-conflict-entry'),
                    count: overview.conflictCount,
                    onTap: syncing ? null : onOpenConflicts,
                  ),
                ],
                if (overview.failures.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.sm),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: AppButton.text(
                      label: '失败详情',
                      icon: Icons.error_outline_rounded,
                      onPressed: syncing
                          ? null
                          : () => _showSyncFailures(context, overview.failures),
                    ),
                  ),
                ],
                if (hasPending) ...[
                  const SizedBox(height: AppSpace.md),
                  AppButton.primary(
                    label: syncing ? '同步中' : '同步',
                    icon: Icons.sync_rounded,
                    onPressed: syncing ? null : onSync,
                    expand: true,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _lastSyncText(DateTime? time) {
    if (time == null) return '还没有同步记录';
    final local = time.toLocal();
    final date =
        '${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
    final clock =
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    return '上次同步 $date $clock';
  }

  Future<void> _showSyncFailures(
    BuildContext context,
    List<SyncFailureItem> failures,
  ) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(
              AppSpace.lg,
              0,
              AppSpace.lg,
              AppSpace.modal,
            ),
            children: [
              Text('同步失败详情', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: AppSpace.xs),
              Text(
                '数据仍保存在本机，联网后可以再次同步。',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpace.md),
              for (final failure in failures)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(_failureIcon(failure.type)),
                  title: Text(failure.title),
                  subtitle: Text(FriendlyError.syncMessage(failure.errorText)),
                ),
            ],
          ),
        );
      },
    );
  }

  IconData _failureIcon(SyncFailureType type) {
    return switch (type) {
      SyncFailureType.ledger => Icons.account_balance_wallet_outlined,
      SyncFailureType.person => Icons.person_outline_rounded,
      SyncFailureType.transaction => Icons.receipt_long_outlined,
    };
  }
}

class _ConflictCenterAction extends StatelessWidget {
  const _ConflictCenterAction({
    super.key,
    required this.count,
    required this.onTap,
  });

  final int count;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final radius = AppBorderRadius.control;
    return Material(
      color: colorScheme.tertiaryContainer.withValues(alpha: 0.42),
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md,
            vertical: AppSpace.compactInset,
          ),
          child: Row(
            children: [
              Icon(
                Icons.compare_arrows_rounded,
                size: 20,
                color: colorScheme.onTertiaryContainer,
              ),
              const SizedBox(width: AppSpace.compactInset),
              Expanded(
                child: Text(
                  '待核对 $count 条',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onTertiaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '处理',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: colorScheme.onTertiaryContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 19,
                color: colorScheme.onTertiaryContainer,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SyncCountChip extends StatelessWidget {
  const _SyncCountChip({required this.label, required this.count});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.compactInset,
        vertical: AppSpace.xsPlus,
      ),
      decoration: BoxDecoration(
        color: colorScheme.surface.withValues(alpha: 0.58),
        borderRadius: AppBorderRadius.pill,
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.62),
        ),
      ),
      child: Text(
        '$label $count',
        style: Theme.of(
          context,
        ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _AccountLoadingOverlay extends StatelessWidget {
  const _AccountLoadingOverlay({
    super.key,
    required this.loading,
    required this.message,
    required this.child,
  });

  final bool loading;
  final String message;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Stack(
      children: [
        AnimatedOpacity(
          duration: AppMotion.normal,
          curve: AppMotion.standard,
          opacity: loading ? 0.34 : 1,
          child: IgnorePointer(ignoring: loading, child: child),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedSwitcher(
              duration: AppMotion.normal,
              switchInCurve: AppMotion.emphasized,
              switchOutCurve: AppMotion.standard,
              transitionBuilder: (child, animation) {
                return FadeTransition(
                  opacity: animation,
                  child: ScaleTransition(
                    scale: Tween<double>(
                      begin: 0.96,
                      end: 1,
                    ).animate(animation),
                    child: child,
                  ),
                );
              },
              child: loading
                  ? ColoredBox(
                      key: ValueKey(message),
                      color: colorScheme.surface.withValues(alpha: 0.5),
                      child: Center(
                        child: Semantics(
                          liveRegion: true,
                          label: message,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: colorScheme.surfaceContainerLowest,
                              borderRadius: AppBorderRadius.pill,
                              border: Border.all(
                                color: colorScheme.primary.withValues(
                                  alpha: 0.2,
                                ),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: colorScheme.shadow.withValues(
                                    alpha: 0.08,
                                  ),
                                  blurRadius: 16,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpace.lg,
                                vertical: AppSpace.md,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SizedBox(
                                    width: AppSpace.lg,
                                    height: AppSpace.lg,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      color: colorScheme.primary,
                                    ),
                                  ),
                                  const SizedBox(width: AppSpace.sm),
                                  Text(
                                    message,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelLarge
                                        ?.copyWith(
                                          color: colorScheme.onSurface,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(key: ValueKey('account-idle')),
            ),
          ),
        ),
      ],
    );
  }
}

class _AccountInlineLoadingRow extends StatelessWidget {
  const _AccountInlineLoadingRow({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
      child: Row(
        children: [
          SizedBox.square(
            dimension: AppSpace.page,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              color: colorScheme.primary,
            ),
          ),
          const SizedBox(width: AppSpace.compactInset),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _JoinInviteCard extends ConsumerStatefulWidget {
  const _JoinInviteCard();

  @override
  ConsumerState<_JoinInviteCard> createState() => _JoinInviteCardState();
}

class _JoinInviteCardState extends ConsumerState<_JoinInviteCard> {
  final _codeController = TextEditingController();
  bool _previewing = false;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return AppSectionCard(
      child: _AccountLoadingOverlay(
        loading: _previewing,
        message: '读取中',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppSectionHeader(
              title: '加入账本',
              leading: Icon(
                Icons.menu_book_outlined,
                color: colorScheme.primary,
                size: AppIconSize.md,
              ),
            ),
            const SizedBox(height: AppSpace.md),
            AppSearchField(
              key: const ValueKey('invite-code-field'),
              controller: _codeController,
              hint: '邀请码',
              leadingIcon: Icons.key_outlined,
              showClear: false,
              textCapitalization: TextCapitalization.characters,
              onSubmitted: (_) => _preview(),
              trailing: TextButton.icon(
                key: const ValueKey('invite-code-paste'),
                onPressed: _previewing ? null : _pasteAndPreview,
                icon: const Icon(
                  Icons.content_paste_rounded,
                  size: AppIconSize.sm,
                ),
                label: const Text('粘贴'),
              ),
            ),
            const SizedBox(height: AppSpace.md),
            AppButton.primary(
              buttonKey: const ValueKey('invite-code-open'),
              label: _previewing ? '读取中' : '打开',
              icon: Icons.search_rounded,
              onPressed: _previewing ? null : _preview,
              expand: true,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _preview() async {
    if (_previewing) return;
    final code = _codeController.text.trim().toUpperCase();
    if (code.isEmpty) {
      AppNotice.error(context, '请输入邀请码');
      return;
    }

    setState(() => _previewing = true);
    try {
      setState(() => _previewing = false);
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (context) => LedgerInviteJoinPage(code: code),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      AppNotice.error(
        context,
        FriendlyError.message(error, fallback: '读取邀请失败，请检查邀请码后重试。'),
      );
    } finally {
      if (mounted) {
        setState(() => _previewing = false);
      }
    }
  }

  Future<void> _pasteAndPreview() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final code = InviteLinks.codeFromText(data?.text ?? '');
    if (code == null) {
      AppNotice.info(context, '剪贴板中没有可识别的账本邀请');
      return;
    }
    _codeController.text = code;
    await _preview();
  }
}

class _UnifiedProfileCard extends ConsumerStatefulWidget {
  const _UnifiedProfileCard({
    required this.isSignedIn,
    this.account,
    this.syncingProfile = false,
  });

  final bool isSignedIn;
  final String? account;
  final bool syncingProfile;

  @override
  ConsumerState<_UnifiedProfileCard> createState() =>
      _UnifiedProfileCardState();
}

class _UnifiedProfileCardState extends ConsumerState<_UnifiedProfileCard> {
  int _syncingRequests = 0;
  bool _skipNextSyncedNotice = false;

  bool get _syncing => _syncingRequests > 0;

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<LocalProfile>>(localProfileProvider, (
      previous,
      next,
    ) {
      final wasPending = previous?.value?.pendingSync ?? false;
      final isPending = next.value?.pendingSync ?? false;
      if (!widget.isSignedIn || !wasPending || isPending) {
        return;
      }

      if (_skipNextSyncedNotice) {
        _skipNextSyncedNotice = false;
        return;
      }

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        AppNotice.success(context, '账户资料已同步');
      });
    });

    final profileAsync = ref.watch(localProfileProvider);
    final colorScheme = Theme.of(context).colorScheme;

    return profileAsync.when(
      loading: () => const AppInlineLoadingCard(message: '账户资料'),
      error: (error, stackTrace) => AppSectionCard(
        child: Text(FriendlyError.message(error, fallback: '账户资料加载失败，请稍后重试。')),
      ),
      data: (profile) {
        final syncing =
            _syncing || (widget.syncingProfile && profile.pendingSync);

        return AppAnimatedSwitcher(
          child: _AccountLoadingOverlay(
            key: ValueKey(
              '${profile.normalizedNickname}-${profile.personAvatar}-${profile.pendingSync}-$syncing',
            ),
            loading: syncing,
            message: '同步中',
            child: Tooltip(
              message: '编辑账户资料',
              child: Material(
                key: const ValueKey('account-profile-header'),
                color: AppPalette.transparent,
                child: InkWell(
                  borderRadius: AppBorderRadius.card,
                  onTap: () => _editProfile(profile),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 34,
                            backgroundColor: colorScheme.primaryContainer
                                .withValues(alpha: 0.72),
                            child: Text(
                              profile.personAvatar,
                              style: Theme.of(context).textTheme.headlineMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          const SizedBox(width: AppSpace.lg),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  profile.normalizedNickname,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall
                                      ?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        height: 1.06,
                                      ),
                                ),
                                const SizedBox(height: AppSpace.xs),
                                Text(
                                  widget.account ??
                                      (widget.isSignedIn ? '已登录' : '本地模式'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: colorScheme.onSurfaceVariant,
                                        fontWeight: FontWeight.w500,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (profile.pendingSync && !syncing) ...[
                        const SizedBox(height: AppSpace.controlInset),
                        _ProfileSyncBanner(
                          errorText: profile.syncError,
                          onRetry: widget.isSignedIn ? _retrySyncProfile : null,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _editProfile(LocalProfile profile) async {
    final result = await showDialog<LocalProfile>(
      context: context,
      builder: (context) => _ProfileDialog(profile: profile),
    );
    if (result == null) return;

    if (widget.isSignedIn) {
      _beginSync();
    }

    try {
      final syncResult = await ref
          .read(profileSyncServiceProvider)
          .saveProfile(result, onLocalSaved: _refreshProfileDependents);
      if (!mounted) return;
      _showSyncResult(syncResult);
    } catch (error) {
      if (!mounted) return;
      AppNotice.error(
        context,
        FriendlyError.message(error, fallback: '账户资料保存失败，请稍后重试。'),
      );
    } finally {
      if (widget.isSignedIn) {
        _endSync();
      }
    }
  }

  Future<void> _retrySyncProfile() async {
    _beginSync();

    try {
      final syncResult = await ref
          .read(profileSyncServiceProvider)
          .syncPendingProfile();
      if (syncResult.status == ProfileSyncStatus.synced) {
        _skipNextSyncedNotice = true;
      }
      _refreshProfileDependents();
      if (!mounted) return;
      _showSyncResult(syncResult);
    } finally {
      _endSync();
    }
  }

  void _beginSync() {
    if (!mounted) return;
    setState(() => _syncingRequests += 1);
  }

  void _endSync() {
    if (!mounted) return;
    setState(() {
      if (_syncingRequests > 0) {
        _syncingRequests -= 1;
      }
    });
  }

  void _refreshProfileDependents() {
    ref.invalidate(localProfileProvider);
    ref.invalidate(currentUserProvider);
    ref.invalidate(cachedPeopleProvider);
    ref.invalidate(personProvider);
    ref.invalidate(ledgerProvider);
    ref.invalidate(ledgerStatsProvider);
  }

  void _showSyncResult(ProfileSyncResult result) {
    switch (result.status) {
      case ProfileSyncStatus.synced:
        AppNotice.success(context, '账户资料已同步');
      case ProfileSyncStatus.queued:
        AppNotice.info(context, '账户资料已保存，联网后会继续同步');
      case ProfileSyncStatus.localOnly:
        AppNotice.success(context, '账户资料已保存');
      case ProfileSyncStatus.skipped:
        AppNotice.info(context, '暂无需要同步的资料');
      case ProfileSyncStatus.stale:
        break;
      case ProfileSyncStatus.conflict:
        AppNotice.info(context, '检测到账户资料待核对，请到多端同步中心逐项处理');
    }
  }
}

class _ProfileSyncBanner extends StatelessWidget {
  const _ProfileSyncBanner({required this.errorText, required this.onRetry});

  final String? errorText;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: colorScheme.tertiaryContainer.withValues(alpha: 0.46),
        borderRadius: AppBorderRadius.control,
        border: Border.all(color: colorScheme.tertiary.withValues(alpha: 0.18)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.cloud_off_outlined,
            size: 20,
            color: colorScheme.onTertiaryContainer,
          ),
          const SizedBox(width: AppSpace.compactInset),
          Expanded(
            child: Text(
              errorText == null || errorText!.isEmpty
                  ? '账户资料已在本机保存，尚未同步到多端。'
                  : '账户资料已在本机保存，尚未同步到多端，${FriendlyError.syncMessage(errorText)}',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colorScheme.onTertiaryContainer,
              ),
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(width: AppSpace.sm),
            AppButton.text(label: '重试', onPressed: onRetry),
          ],
        ],
      ),
    );
  }
}

class _CloudImportCard extends ConsumerStatefulWidget {
  const _CloudImportCard();

  @override
  ConsumerState<_CloudImportCard> createState() => _CloudImportCardState();
}

class _CloudImportCardState extends ConsumerState<_CloudImportCard> {
  late Future<List<LocalLedgerImportCandidate>> _scanFuture;

  @override
  void initState() {
    super.initState();
    _scanFuture = _scan();
  }

  Future<List<LocalLedgerImportCandidate>> _scan() {
    return ref.read(cloudImportServiceProvider).scanLocalLedgers();
  }

  void _reload() {
    setState(() {
      _scanFuture = _scan();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<LocalLedgerImportCandidate>>(
      future: _scanFuture,
      builder: (context, snapshot) {
        final candidates = snapshot.data ?? const [];
        final pendingCount = candidates.where((item) => !item.imported).length;
        if (snapshot.connectionState != ConnectionState.waiting &&
            !snapshot.hasError &&
            pendingCount == 0) {
          return const SizedBox.shrink();
        }

        return AppSectionCard(
          margin: const EdgeInsets.only(top: AppSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppSectionHeader(
                title: '导入到多端',
                trailing: IconButton(
                  tooltip: '刷新',
                  onPressed: _reload,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ),
              const SizedBox(height: AppSpace.sm),
              if (snapshot.connectionState == ConnectionState.waiting)
                const _AccountInlineLoadingRow(message: '扫描中')
              else if (snapshot.hasError)
                const Text('扫描失败，请稍后重试。')
              else ...[
                Text('$pendingCount 本可导入'),
                const SizedBox(height: AppSpace.md),
                AppButton.primary(
                  label: '导入',
                  icon: Icons.cloud_upload_outlined,
                  onPressed: pendingCount == 0
                      ? null
                      : () => _openImportDialog(candidates),
                  expand: true,
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Future<void> _openImportDialog(
    List<LocalLedgerImportCandidate> candidates,
  ) async {
    final pending = candidates.where((item) => !item.imported).toList();
    final imported = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _CloudImportDialog(candidates: pending),
    );

    if (!mounted || imported != true) return;
    _reload();
    ref.invalidate(ledgerProvider);
    ref.invalidate(personProvider);
    ref.invalidate(transactionProvider);
    ref.invalidate(ledgerStatsProvider);
    ref.invalidate(syncOverviewProvider);
    AppNotice.success(context, '已导入');
  }
}

class _CloudImportDialog extends ConsumerStatefulWidget {
  const _CloudImportDialog({required this.candidates});

  final List<LocalLedgerImportCandidate> candidates;

  @override
  ConsumerState<_CloudImportDialog> createState() => _CloudImportDialogState();
}

class _CloudImportDialogState extends ConsumerState<_CloudImportDialog> {
  late final Set<String> _selectedLedgerUuids;
  bool _importing = false;
  CloudImportProgress? _progress;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _selectedLedgerUuids = {
      for (final candidate in widget.candidates) candidate.ledger.uuid,
    };
  }

  @override
  Widget build(BuildContext context) {
    return AppAlertDialog(
      title: const Text('导入本地账本'),
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.58,
        ),
        child: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: widget.candidates.length,
                  itemBuilder: (context, index) {
                    final candidate = widget.candidates[index];
                    final ledger = candidate.ledger;
                    return CheckboxListTile(
                      value: _selectedLedgerUuids.contains(ledger.uuid),
                      onChanged: _importing
                          ? null
                          : (selected) {
                              setState(() {
                                if (selected == true) {
                                  _selectedLedgerUuids.add(ledger.uuid);
                                } else {
                                  _selectedLedgerUuids.remove(ledger.uuid);
                                }
                              });
                            },
                      title: Text(
                        ledger.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${candidate.transactionCount} 条流水 · ${ledger.displayCode}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  },
                ),
              ),
              if (_progress != null) ...[
                const SizedBox(height: AppSpace.md),
                LinearProgressIndicator(
                  value: _progress!.total == 0
                      ? null
                      : _progress!.done / _progress!.total,
                ),
                const SizedBox(height: AppSpace.sm),
                Text(_progress!.message),
              ],
              if (_errorText != null) ...[
                const SizedBox(height: AppSpace.md),
                Text(
                  _errorText!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        AppButton.text(
          label: '取消',
          onPressed: _importing ? null : () => Navigator.pop(context, false),
        ),
        AppButton.primary(
          label: _importing ? '导入中' : '导入',
          onPressed: _importing || _selectedLedgerUuids.isEmpty
              ? null
              : _startImport,
        ),
      ],
    );
  }

  Future<void> _startImport() async {
    setState(() {
      _importing = true;
      _errorText = null;
    });

    try {
      await ref
          .read(cloudImportServiceProvider)
          .importLedgers(
            _selectedLedgerUuids.toList(),
            onProgress: (progress) {
              if (!mounted) return;
              setState(() => _progress = progress);
            },
          );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorText = FriendlyError.message(error, fallback: '导入失败，请稍后重试。');
        _importing = false;
      });
    }
  }
}
