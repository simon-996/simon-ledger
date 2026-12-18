import 'package:flutter/material.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/di/providers.dart';
import '../../../../core/network/friendly_error.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_components.dart';
import '../../../../core/widgets/app_glass.dart';
import '../providers/auth_provider.dart';
import 'account_deletion_page.dart';

class AccountSecurityPage extends ConsumerWidget {
  const AccountSecurityPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    return AppBackdrop(
      child: Scaffold(
        backgroundColor: AppPalette.transparent,
        appBar: AppBar(title: const Text('账号与安全')),
        body: AppContentFrame(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.page,
              AppSpace.page,
              AppSpace.page,
              AppSpace.xxl,
            ),
            children: [
              _SecurityCard(
                icon: Icons.lock_reset_rounded,
                title: '修改密码',
                description: '修改后当前设备立即生效；如发现异常登录，请尽快更换密码。',
                actionLabel: '修改',
                onAction: () => _changePassword(context, ref),
              ),
              const SizedBox(height: AppSpace.controlInset),
              _SecurityCard(
                icon: Icons.manage_accounts_outlined,
                title: '登录账号',
                description:
                    ref.watch(currentUserProvider).value?.email ??
                    ref.watch(currentUserProvider).value?.phone ??
                    '当前账号',
                actionLabel: null,
                onAction: null,
              ),
              const SizedBox(height: AppSpace.xl),
              Text(
                '危险区',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppSpace.sm),
              Container(
                decoration: BoxDecoration(
                  color: colorScheme.errorContainer.withValues(alpha: 0.06),
                  borderRadius: AppBorderRadius.md,
                  border: Border.all(
                    color: colorScheme.error.withValues(alpha: 0.18),
                  ),
                ),
                child: Material(
                  color: AppPalette.transparent,
                  child: ListTile(
                    key: const ValueKey('account-deletion-entry'),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.lg,
                      vertical: AppSpace.sm,
                    ),
                    leading: Icon(
                      Icons.person_off_outlined,
                      color: colorScheme.error,
                    ),
                    title: Text(
                      '注销账号',
                      style: TextStyle(
                        color: colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: const Text('永久删除账号与数据，请先查看影响预览'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (context) => const AccountDeletionPage(),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _changePassword(BuildContext context, WidgetRef ref) async {
    final changed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const _PasswordChangeDialog(),
    );
    if (changed == true && context.mounted) {
      AppNotice.success(context, '密码已更新');
    }
  }
}

class _SecurityCard extends StatelessWidget {
  const _SecurityCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String description;
  final String? actionLabel;
  final VoidCallback? onAction;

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
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpace.lg,
            vertical: AppSpace.sm,
          ),
          leading: Icon(icon, color: colorScheme.primary),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(description),
          trailing: actionLabel == null
              ? null
              : AppButton.text(label: actionLabel!, onPressed: onAction),
          onTap: onAction,
        ),
      ),
    );
  }
}

class _PasswordChangeDialog extends ConsumerStatefulWidget {
  const _PasswordChangeDialog();

  @override
  ConsumerState<_PasswordChangeDialog> createState() =>
      _PasswordChangeDialogState();
}

class _PasswordChangeDialogState extends ConsumerState<_PasswordChangeDialog> {
  final _formKey = GlobalKey<FormState>();
  final _oldController = TextEditingController();
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _submitting = false;
  String? _errorText;

  @override
  void dispose() {
    _oldController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppAlertDialog(
      title: const Text('修改密码'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              key: const ValueKey('password-old-field'),
              controller: _oldController,
              obscureText: true,
              autofillHints: const [AutofillHints.password],
              decoration: const InputDecoration(labelText: '当前密码'),
              validator: (value) =>
                  value == null || value.isEmpty ? '请输入当前密码' : null,
            ),
            const SizedBox(height: AppSpace.md),
            TextFormField(
              key: const ValueKey('password-new-field'),
              controller: _newController,
              obscureText: true,
              autofillHints: const [AutofillHints.newPassword],
              decoration: const InputDecoration(
                labelText: '新密码',
                helperText: '至少 8 位，且不能与当前密码相同',
              ),
              validator: (value) {
                if (value == null || value.length < 8) return '新密码至少 8 位';
                if (value == _oldController.text) return '新密码不能与当前密码相同';
                return null;
              },
            ),
            const SizedBox(height: AppSpace.md),
            TextFormField(
              key: const ValueKey('password-confirm-field'),
              controller: _confirmController,
              obscureText: true,
              decoration: const InputDecoration(labelText: '确认新密码'),
              validator: (value) =>
                  value != _newController.text ? '两次输入的新密码不一致' : null,
            ),
            if (_errorText != null) ...[
              const SizedBox(height: AppSpace.compactInset),
              Text(
                _errorText!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        AppButton.text(
          label: '取消',
          onPressed: _submitting ? null : () => Navigator.pop(context, false),
        ),
        AppButton.primary(
          label: _submitting ? '提交中…' : '确认修改',
          onPressed: _submitting ? null : _submit,
        ),
      ],
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      await ref
          .read(authRepositoryProvider)
          .changePassword(
            oldPassword: _oldController.text,
            newPassword: _newController.text,
          );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorText = FriendlyError.message(error, fallback: '密码修改失败，请稍后重试。');
      });
    }
  }
}
