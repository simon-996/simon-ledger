part of 'account_tab.dart';

class _AuthPageHeader extends StatelessWidget {
  const _AuthPageHeader({required this.isRegister});

  final bool isRegister;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: colorScheme.primaryContainer.withValues(alpha: 0.55),
            borderRadius: AppBorderRadius.md,
          ),
          child: Icon(
            Icons.lock_person_outlined,
            size: 28,
            color: colorScheme.primary,
          ),
        ),
        const SizedBox(height: AppSpace.md),
        Text(
          isRegister ? '创建账号' : '登录 Simon Ledger',
          textAlign: TextAlign.center,
          style: AppTheme.onboardingTitleStyle.copyWith(
            color: colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: AppSpace.xsPlus),
        Text(
          '登录后即可在多台设备同步账本。',
          textAlign: TextAlign.center,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class AuthPanel extends ConsumerStatefulWidget {
  const AuthPanel({
    super.key,
    this.errorText,
    this.onSignedIn,
    this.reserveBottomBarSpace = true,
    this.showHeader = true,
    this.showAppearanceCard = false,
    this.showSyncBoundaryIntro = false,
    this.maxWidth = AppTheme.contentWidthNarrow,
  });

  final String? errorText;
  final VoidCallback? onSignedIn;
  final bool reserveBottomBarSpace;
  final bool showHeader;
  final bool showAppearanceCard;
  final bool showSyncBoundaryIntro;
  final double maxWidth;

  @override
  ConsumerState<AuthPanel> createState() => _AuthPanelState();
}

class _AuthPanelState extends ConsumerState<AuthPanel> {
  final _accountController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nicknameController = TextEditingController();
  bool _isRegister = false;
  bool _submitting = false;
  String? _errorText;
  bool _appliedLocalProfile = false;

  @override
  void initState() {
    super.initState();
    _errorText = widget.errorText;
  }

  @override
  void dispose() {
    _accountController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _nicknameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final wide =
        MediaQuery.sizeOf(context).width >= AppTheme.navigationBreakpoint;
    final bottomPadding = wide
        ? AppSpace.page
        : widget.reserveBottomBarSpace
        ? AppFloatingTabBar.occupiedHeight(context) + AppSpace.lg
        : AppSpace.page;
    final topPadding = widget.showAppearanceCard
        ? AppSpace.page
        : AppTheme.spacingMedium;

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: widget.maxWidth),
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            AppTheme.pagePadding,
            topPadding,
            AppTheme.pagePadding,
            bottomInset + bottomPadding,
          ),
          children: [
            if (widget.showHeader) ...[
              _AuthPageHeader(isRegister: _isRegister),
              const SizedBox(height: AppTheme.spacingMedium),
            ],
            const _UnifiedProfileCard(isSignedIn: false),
            if (widget.showAppearanceCard) ...[
              const SizedBox(height: AppSpace.lg),
              const _AppearanceSettingsCard(),
              const SizedBox(height: AppSpace.lg),
              const LedgerBackupCard(),
            ],
            const SizedBox(height: AppTheme.spacingMedium),
            if (widget.showSyncBoundaryIntro) ...[
              const AppSectionHeader(title: '多端同步'),
              const SizedBox(height: AppSpace.xs),
              Text(
                '登录后可开启多端同步、加入共享账本与导入本机账本。本机资料、记账和外观设置始终可用。',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpace.md),
            ],
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: false, label: Text('登录')),
                ButtonSegment(value: true, label: Text('注册')),
              ],
              selected: {_isRegister},
              onSelectionChanged: _submitting
                  ? null
                  : (value) {
                      setState(() {
                        _isRegister = value.first;
                        _errorText = null;
                      });
                      if (_isRegister) {
                        _applyLocalProfileToRegister();
                      }
                    },
            ),
            const SizedBox(height: AppTheme.spacingMedium),
            AppSectionCard(
              child: _AccountLoadingOverlay(
                loading: _submitting,
                message: _isRegister ? '注册中' : '登录中',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_isRegister) ...[
                      AppTextField(
                        controller: _nicknameController,
                        label: '昵称',
                        prefixIcon: Icons.badge_outlined,
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: AppSpace.md),
                      AppTextField(
                        controller: _emailController,
                        label: '邮箱',
                        prefixIcon: Icons.mail_outline_rounded,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: AppSpace.md),
                      AppTextField(
                        controller: _phoneController,
                        label: '手机号',
                        prefixIcon: Icons.phone_outlined,
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.next,
                      ),
                    ] else
                      AppTextField(
                        controller: _accountController,
                        label: '邮箱或手机号',
                        prefixIcon: Icons.person_outline_rounded,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                      ),
                    const SizedBox(height: AppSpace.md),
                    AppTextField(
                      controller: _passwordController,
                      label: '密码',
                      prefixIcon: Icons.lock_outline_rounded,
                      obscureText: true,
                      showPasswordToggle: true,
                      passwordToggleKey: const ValueKey(
                        'password-visibility-toggle',
                      ),
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _submit(),
                    ),
                    if (_errorText != null) ...[
                      const SizedBox(height: AppSpace.md),
                      Text(
                        _errorText!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppTheme.spacingMedium),
            AppButton.primary(
              buttonKey: const ValueKey('auth-submit'),
              onPressed: _submitting ? null : _submit,
              icon: _isRegister ? Icons.person_add_alt_rounded : Icons.login,
              label: _submitting
                  ? (_isRegister ? '注册中' : '登录中')
                  : (_isRegister ? '注册' : '登录'),
              expand: true,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (_submitting) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _errorText = null;
    });

    try {
      final authRepository = ref.read(authRepositoryProvider);
      final password = _passwordController.text;
      if (_isRegister) {
        final localProfile = await ref.read(localProfileProvider.future);
        final email = _emailController.text.trim();
        final phone = _phoneController.text.trim();
        final nickname = _nicknameController.text.trim().isEmpty
            ? localProfile.normalizedNickname
            : _nicknameController.text.trim();
        if (nickname.isEmpty) {
          throw const FormatException('请输入昵称');
        }
        if (email.isEmpty && phone.isEmpty) {
          throw const FormatException('邮箱和手机号至少填写一个');
        }
        if (password.isEmpty) {
          throw const FormatException('请输入密码');
        }
        await authRepository.register(
          email: email.isEmpty ? null : email,
          phone: phone.isEmpty ? null : phone,
          password: password,
          nickname: nickname,
          avatar: localProfile.personAvatar,
        );
        await authRepository.login(
          account: email.isNotEmpty ? email : phone,
          password: password,
        );
      } else {
        final account = _accountController.text.trim();
        if (account.isEmpty) {
          throw const FormatException('请输入邮箱或手机号');
        }
        if (password.isEmpty) {
          throw const FormatException('请输入密码');
        }
        await authRepository.login(account: account, password: password);
      }

      if (!mounted) return;
      setState(() => _submitting = false);
      if (widget.onSignedIn == null) {
        await _showFirstAuthWelcomePrompt(isRegister: _isRegister);
      }

      ref.invalidate(authTokenProvider);
      ref.invalidate(authAccountUuidProvider);
      ref.invalidate(conflictRecordsProvider);
      ref.invalidate(currentUserProvider);
      ref.invalidate(ledgerProvider);
      ref.invalidate(ledgerStatsProvider);
      widget.onSignedIn?.call();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorText = error is FormatException
            ? error.message
            : FriendlyError.message(error, fallback: '登录失败，请检查账号和密码。');
      });
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  Future<void> _applyLocalProfileToRegister() async {
    if (_appliedLocalProfile || _nicknameController.text.trim().isNotEmpty) {
      return;
    }
    final profile = await ref.read(localProfileProvider.future);
    if (!mounted || !_isRegister) return;
    _appliedLocalProfile = true;
    _nicknameController.text = profile.normalizedNickname;
  }

  Future<void> _showFirstAuthWelcomePrompt({required bool isRegister}) async {
    final accountUuid = await ref.read(tokenStoreProvider).readAccountUuid();
    final shown = await AuthWelcomePreference.hasShown(accountUuid);
    if (shown || !mounted) return;

    await AuthWelcomePreference.markShown(accountUuid);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => _AuthWelcomeSheet(isRegister: isRegister),
    );
  }
}

class _AuthWelcomeSheet extends StatelessWidget {
  const _AuthWelcomeSheet({required this.isRegister});

  final bool isRegister;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.lg,
          0,
          AppSpace.lg,
          AppSpace.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: AppSpace.xs),
            DecoratedBox(
              decoration: BoxDecoration(
                color: colorScheme.primary.withValues(alpha: 0.1),
                borderRadius: AppBorderRadius.card,
              ),
              child: Padding(
                padding: AppSpace.pageAll,
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isRegister ? '账户创建完成' : '登录成功',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: AppSpace.xs),
                          Text(
                            '本地数据会保留。',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpace.controlInset),
            const _AuthWelcomeItem(
              title: '导入本地账本',
              message: '把本机账本加入多端，已有记录不会丢失。',
            ),
            const _AuthWelcomeItem(
              title: '加入共享账本',
              message: '收到邀请后可以直接加入协作账本。',
            ),
            const _AuthWelcomeItem(
              title: '离线继续使用',
              message: '网络失败时先保存在本地，恢复后再同步。',
            ),
            const SizedBox(height: AppSpace.controlInset),
            AppButton.primary(
              label: '知道了',
              onPressed: () => Navigator.of(context).pop(),
              expand: true,
            ),
          ],
        ),
      ),
    );
  }
}

class _AuthWelcomeItem extends StatelessWidget {
  const _AuthWelcomeItem({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xsPlus),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: AppSpace.xxs),
                Text(
                  message,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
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
