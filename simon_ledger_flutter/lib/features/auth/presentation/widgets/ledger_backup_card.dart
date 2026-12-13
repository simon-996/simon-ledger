import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/di/providers.dart';
import '../../../../core/network/friendly_error.dart';
import '../../../../core/services/ledger_backup.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_components.dart';
import '../../../../core/widgets/app_glass.dart';
import '../../../ledgers/presentation/providers/ledger_provider.dart';
import '../../../ledgers/presentation/providers/ledger_stats_provider.dart';
import '../../../people_pool/presentation/providers/person_provider.dart';
import '../../../transactions/presentation/providers/transaction_provider.dart';

/// Account-page entry for the local ledger backup and restore page.
///
/// Shared by the guest and signed-in account tabs so both keep the same
/// card style and position next to the appearance entry.
class LedgerBackupCard extends StatelessWidget {
  const LedgerBackupCard({super.key});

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
          key: const ValueKey('account-ledger-backup-entry'),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpace.lg,
            vertical: AppSpace.sm - AppSpace.xxs,
          ),
          leading: Icon(Icons.backup_outlined, color: colorScheme.primary),
          title: const Text(
            '备份与恢复',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: const Text('导出 / 导入本机账本快照'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (context) => const LedgerBackupPage(),
            ),
          ),
        ),
      ),
    );
  }
}

/// Local snapshot export and restore page.
///
/// The body is keyed by the active local data scope, so switching accounts
/// while the page is open rebuilds it and abandons any half-finished restore
/// instead of writing into the newly selected account.
class LedgerBackupPage extends ConsumerWidget {
  const LedgerBackupPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scope = ref.watch(activeLocalDataScopeProvider);
    return AppBackdrop(
      child: Scaffold(
        backgroundColor: AppPalette.transparent,
        appBar: AppBar(title: const Text('备份与恢复')),
        body: AppContentFrame(
          maxWidth: AppTheme.contentWidthCompact,
          child: _LedgerBackupBody(
            key: ValueKey('ledger-backup-${scope.storageKey}'),
            isGuest: scope.isGuest,
          ),
        ),
      ),
    );
  }
}

class _LedgerBackupBody extends ConsumerStatefulWidget {
  const _LedgerBackupBody({super.key, required this.isGuest});

  final bool isGuest;

  @override
  ConsumerState<_LedgerBackupBody> createState() => _LedgerBackupBodyState();
}

class _LedgerBackupBodyState extends ConsumerState<_LedgerBackupBody> {
  static const int _maxBackupBytes = LedgerBackup.maxBytes;
  static const XTypeGroup _jsonTypeGroup = XTypeGroup(
    label: 'Simon Ledger 备份',
    extensions: ['json'],
    mimeTypes: ['application/json'],
    uniformTypeIdentifiers: ['public.json'],
    webWildCards: ['application/json'],
  );

  final GlobalKey _exportButtonKey = GlobalKey();
  bool _exporting = false;
  bool _reading = false;
  bool _restoring = false;

  bool get _busy => _exporting || _reading || _restoring;

  LedgerBackup get _backup => LedgerBackup(ref.read(databaseProvider));

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        AppSpace.page,
        AppSpace.md,
        AppSpace.page,
        bottomInset + AppSpace.xxl,
      ),
      children: [
        const _BackupNotice(
          key: ValueKey('ledger-backup-plaintext-notice'),
          title: '备份文件是明文 JSON',
          message: '文件里包含账本、成员、流水金额和备注，请只保存在自己信任的位置，不要发给不信任的人。',
        ),
        const SizedBox(height: AppSpace.md),
        AppSectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppSectionHeader(
                title: '导出本机快照',
                trailing: Icon(
                  Icons.file_download_outlined,
                  color: colorScheme.primary,
                ),
              ),
              const SizedBox(height: AppSpace.sm),
              Text(
                widget.isGuest
                    ? '只导出本机当前可见、未删除的账本（本地模式）。'
                    : '只导出当前账号在本机可见、未删除的账本。',
                style: _secondaryBodyStyle(context),
              ),
              const SizedBox(height: AppSpace.xs),
              Text(
                '生成 .json 文件，可保存到「文件」或分享到其他 App。',
                style: _captionStyle(context),
              ),
              const SizedBox(height: AppSpace.md),
              AppButton.primary(
                key: _exportButtonKey,
                label: '导出 .json',
                icon: Icons.ios_share_rounded,
                loading: _exporting,
                loadingLabel: '导出中',
                onPressed: _busy ? null : _export,
                expand: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.md),
        AppSectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppSectionHeader(
                title: '导入备份',
                trailing: Icon(
                  Icons.settings_backup_restore_rounded,
                  color: colorScheme.primary,
                ),
              ),
              const SizedBox(height: AppSpace.sm),
              Text(
                '选择由 Simon Ledger 导出的 .json 文件（最大 20 MiB）。'
                '导入前会先预览账本和流水数量，确认后才会写入。',
                style: _secondaryBodyStyle(context),
              ),
              const SizedBox(height: AppSpace.md),
              const _RestoreBoundaryNote(
                message: '恢复会创建独立的本机副本：不覆盖现有账本，也不会自动同步。',
              ),
              const SizedBox(height: AppSpace.md),
              AppButton.secondary(
                key: const ValueKey('ledger-backup-import'),
                label: '选择 JSON 文件',
                icon: Icons.file_open_outlined,
                loading: _reading || _restoring,
                loadingLabel: _restoring ? '恢复中' : '读取中',
                onPressed: _busy ? null : _pickAndRestore,
                expand: true,
              ),
              if (_reading || _restoring) ...[
                const SizedBox(height: AppSpace.sm),
                const LinearProgressIndicator(minHeight: 2),
                const SizedBox(height: AppSpace.xs),
                Text(
                  _restoring ? '正在写入本机账本…' : '正在读取备份文件…',
                  style: _captionStyle(context),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpace.md),
        Text('建议在换机或大改数据前导出一份，并把文件保存在安全的位置。', style: _captionStyle(context)),
      ],
    );
  }

  Future<void> _export() async {
    if (_busy) return;
    setState(() => _exporting = true);
    try {
      final bytes = await _backup.exportBytes();
      if (!mounted) return;
      final fileName = _backupFileName();
      final result = await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(bytes, mimeType: 'application/json', name: fileName),
          ],
          fileNameOverrides: [fileName],
          subject: 'Simon Ledger · 本机账本备份',
          title: '导出账本备份',
          sharePositionOrigin: _shareOrigin(),
          downloadFallbackEnabled: true,
        ),
      );
      if (!mounted) return;
      // Web downloads and platforms without share feedback still report
      // `unavailable` after the file was handed to the system.
      if (result.status == ShareResultStatus.dismissed) {
        AppNotice.info(context, '已取消导出');
      } else {
        AppNotice.info(context, '已交给系统处理，请确认文件已保存。');
      }
    } catch (error) {
      if (!mounted) return;
      AppNotice.error(
        context,
        _backupErrorMessage(error, fallback: '导出备份失败，请稍后重试。'),
      );
    } finally {
      if (mounted) {
        setState(() => _exporting = false);
      }
    }
  }

  Future<void> _pickAndRestore() async {
    if (_busy) return;
    final scopeKey = ref.read(activeLocalDataScopeProvider).storageKey;
    setState(() => _reading = true);
    try {
      final file = await openFile(
        acceptedTypeGroups: const [_jsonTypeGroup],
        confirmButtonText: '选择备份',
      );
      // Cancelling the system picker is not an error.
      if (file == null) return;

      final length = await file.length();
      if (length > _maxBackupBytes) {
        if (!mounted) return;
        AppNotice.error(context, '备份文件超过 20 MiB，请选择更小的文件。');
        return;
      }

      final bytes = await file.readAsBytes();
      if (!mounted) return;
      final preview = _backup.preview(bytes);
      if (preview.ledgerCount == 0) {
        AppNotice.info(context, '这份备份里没有可恢复的账本。');
        return;
      }

      setState(() => _reading = false);
      final confirmed = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (context) =>
            _RestoreConfirmDialog(fileName: file.name, preview: preview),
      );
      if (confirmed != true) return;
      if (!mounted) return;
      // A restore must land in the account that produced the preview.
      if (ref.read(activeLocalDataScopeProvider).storageKey != scopeKey) {
        AppNotice.info(context, '账号已切换，请重新选择备份文件。');
        return;
      }

      setState(() => _restoring = true);
      await _backup.restore(preview);
      if (!mounted) return;
      _refreshRestoredProviders();
      AppNotice.success(context, '已恢复 ${preview.ledgerCount} 个账本，仅保存在本机');
    } catch (error) {
      if (!mounted) return;
      AppNotice.error(
        context,
        _backupErrorMessage(error, fallback: '导入备份失败，请确认文件完整后重试。'),
      );
    } finally {
      if (mounted) {
        setState(() {
          _reading = false;
          _restoring = false;
        });
      }
    }
  }

  void _refreshRestoredProviders() {
    ref.invalidate(ledgerProvider);
    ref.invalidate(ledgerStatsProvider);
    ref.invalidate(personProvider);
    ref.invalidate(cachedPeopleProvider);
    ref.invalidate(transactionProvider);
    ref.invalidate(syncOverviewProvider);
  }

  Rect? _shareOrigin() {
    final box = _exportButtonKey.currentContext?.findRenderObject();
    if (box is RenderBox && box.hasSize) {
      return box.localToGlobal(Offset.zero) & box.size;
    }
    // iPad requires a non-empty origin; fall back to the whole page.
    final page = context.findRenderObject();
    if (page is RenderBox && page.hasSize) {
      return page.localToGlobal(Offset.zero) & page.size;
    }
    return null;
  }

  String _backupFileName() {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return 'SimonLedger_backup_${now.year}${two(now.month)}${two(now.day)}_'
        '${two(now.hour)}${two(now.minute)}.json';
  }
}

class _BackupNotice extends StatelessWidget {
  const _BackupNotice({super.key, required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: colorScheme.tertiaryContainer.withValues(alpha: 0.46),
        borderRadius: AppBorderRadius.md,
        border: Border.all(color: colorScheme.tertiary.withValues(alpha: 0.2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: AppIconSize.md,
            color: colorScheme.onTertiaryContainer,
          ),
          const SizedBox(width: AppSpace.sm + AppSpace.xxs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: colorScheme.onTertiaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpace.xxs),
                Text(
                  message,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colorScheme.onTertiaryContainer,
                    height: 1.45,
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

class _RestoreBoundaryNote extends StatelessWidget {
  const _RestoreBoundaryNote({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow.withValues(alpha: 0.58),
        borderRadius: AppBorderRadius.control,
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.52),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.layers_outlined,
            size: AppIconSize.sm,
            color: colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RestoreConfirmDialog extends StatelessWidget {
  const _RestoreConfirmDialog({required this.fileName, required this.preview});

  final String fileName;
  final BackupPreview preview;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('确认恢复备份'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (fileName.trim().isNotEmpty) ...[
              Text(
                '文件：$fileName',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: _captionStyle(context),
              ),
              const SizedBox(height: AppSpace.sm),
            ],
            Row(
              children: [
                Expanded(
                  child: _PreviewStatTile(
                    value: '${preview.ledgerCount}',
                    label: '账本',
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: _PreviewStatTile(
                    value: '${preview.transactionCount}',
                    label: '流水',
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            Text(
              '恢复会在这台设备上创建独立副本，不覆盖现有账本，也不会自动同步到云端。',
              style: _secondaryBodyStyle(context),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const ValueKey('ledger-backup-confirm-restore'),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('恢复备份'),
        ),
      ],
    );
  }
}

class _PreviewStatTile extends StatelessWidget {
  const _PreviewStatTile({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.controlInset,
        vertical: AppSpace.compactInset,
      ),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow.withValues(alpha: 0.6),
        borderRadius: AppBorderRadius.control,
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: AppSpace.xxs),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

String _backupErrorMessage(Object error, {required String fallback}) {
  // The service uses StateError for "select the file again in the current
  // account"; its message is already user-facing.
  if (error is StateError) return error.message;
  return FriendlyError.message(error, fallback: fallback);
}

TextStyle? _secondaryBodyStyle(BuildContext context) {
  final colorScheme = Theme.of(context).colorScheme;
  return Theme.of(context).textTheme.bodyMedium?.copyWith(
    color: colorScheme.onSurfaceVariant,
    height: 1.45,
  );
}

TextStyle? _captionStyle(BuildContext context) {
  final colorScheme = Theme.of(context).colorScheme;
  return Theme.of(context).textTheme.bodySmall?.copyWith(
    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.82),
    height: 1.4,
  );
}
