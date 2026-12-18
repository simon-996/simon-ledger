part of 'account_tab.dart';

class _ProfileDialog extends StatefulWidget {
  const _ProfileDialog({required this.profile});

  final LocalProfile profile;

  @override
  State<_ProfileDialog> createState() => _ProfileDialogState();
}

class _ProfileDialogState extends State<_ProfileDialog> {
  static const int _avatarOptionsPerPage = 10;

  late final TextEditingController _nicknameController;
  late final PageController _avatarPageController;
  late String _avatarIcon;
  late int _avatarPageIndex;

  @override
  void initState() {
    super.initState();
    _nicknameController = TextEditingController(
      text: widget.profile.normalizedNickname,
    );
    _avatarIcon = AvatarConfig.normalizeKey(widget.profile.avatarIcon);
    _avatarPageIndex = _pageIndexForAvatar(_avatarIcon);
    _avatarPageController = PageController(initialPage: _avatarPageIndex);
  }

  @override
  void dispose() {
    _avatarPageController.dispose();
    _nicknameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final avatar = AvatarConfig.avatarForKey(_avatarIcon);
    final avatarPages = _avatarPages();

    return AppAlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AppSpace.lg,
        vertical: AppSpace.xl,
      ),
      title: const Text('编辑资料', textAlign: TextAlign.center),
      contentPadding: const EdgeInsets.fromLTRB(
        AppSpace.modal,
        AppSpace.md,
        AppSpace.modal,
        AppSpace.md,
      ),
      content: SizedBox(
        key: const ValueKey('profile-dialog-content'),
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ProfileAvatarPreview(avatarKey: _avatarIcon, avatar: avatar),
            const SizedBox(height: AppSpace.page),
            AppTextField(
              controller: _nicknameController,
              label: '昵称',
              hint: '例如：我',
              prefixIcon: Icons.badge_outlined,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: AppSpace.page),
            Text(
              '选择头像',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: AppSpace.compactInset),
            SizedBox(
              height: 116,
              child: PageView.builder(
                key: const ValueKey('profile-avatar-page-view'),
                controller: _avatarPageController,
                onPageChanged: (index) =>
                    setState(() => _avatarPageIndex = index),
                itemCount: avatarPages.length,
                itemBuilder: (context, index) {
                  return _ProfileAvatarOptionPage(
                    options: avatarPages[index],
                    selectedKey: _avatarIcon,
                    onSelected: _selectAvatar,
                  );
                },
              ),
            ),
            if (avatarPages.length > 1) ...[
              const SizedBox(height: AppSpace.md),
              _ProfileAvatarPageIndicator(
                pageCount: avatarPages.length,
                currentPage: _avatarPageIndex,
              ),
              const SizedBox(height: AppSpace.xsPlus),
            ],
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(
        AppSpace.modal,
        AppSpace.xs,
        AppSpace.modal,
        AppSpace.modal,
      ),
      actions: [
        Row(
          children: [
            Expanded(
              child: AppButton.text(
                label: '取消',
                onPressed: () => Navigator.of(context).pop(),
                expand: true,
              ),
            ),
            const SizedBox(width: AppSpace.compactInset),
            Expanded(
              child: AppButton.primary(
                label: '保存',
                onPressed: _submit,
                expand: true,
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _submit() {
    final nickname = _nicknameController.text.trim();
    if (nickname.isEmpty) {
      AppNotice.error(context, '请输入昵称');
      return;
    }

    Navigator.of(
      context,
    ).pop(widget.profile.copyWith(nickname: nickname, avatarIcon: _avatarIcon));
  }

  void _selectAvatar(String key) {
    if (_avatarIcon == key) {
      return;
    }

    setState(() => _avatarIcon = key);
  }

  List<List<AvatarOption>> _avatarPages() {
    final pages = <List<AvatarOption>>[];
    for (
      var index = 0;
      index < AvatarConfig.options.length;
      index += _avatarOptionsPerPage
    ) {
      final end = index + _avatarOptionsPerPage;
      pages.add(
        AvatarConfig.options.sublist(
          index,
          end > AvatarConfig.options.length ? AvatarConfig.options.length : end,
        ),
      );
    }
    return pages;
  }

  static int _pageIndexForAvatar(String avatarKey) {
    final index = AvatarConfig.options.indexWhere(
      (option) => option.key == avatarKey,
    );
    if (index < 0) {
      return 0;
    }
    return index ~/ _avatarOptionsPerPage;
  }
}

class _ProfileAvatarPreview extends StatelessWidget {
  const _ProfileAvatarPreview({required this.avatarKey, required this.avatar});

  final String avatarKey;
  final String avatar;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Center(
      child: Container(
        key: const ValueKey('profile-dialog-avatar-preview'),
        width: 86,
        height: 86,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colorScheme.primary.withValues(alpha: 0.1),
          shape: BoxShape.circle,
        ),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 420),
          reverseDuration: AppMotion.normal,
          transitionBuilder: (child, animation) {
            final scale = Tween<double>(begin: 0.68, end: 1).animate(
              CurvedAnimation(
                parent: animation,
                curve: Curves.elasticOut,
                reverseCurve: Curves.easeInCubic,
              ),
            );
            final offset =
                Tween<Offset>(
                  begin: const Offset(0, 0.16),
                  end: Offset.zero,
                ).animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                    reverseCurve: Curves.easeInCubic,
                  ),
                );

            return FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: offset,
                child: ScaleTransition(scale: scale, child: child),
              ),
            );
          },
          child: Text(
            avatar,
            key: ValueKey('profile-avatar-preview-$avatarKey'),
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              fontSize: AppAvatarSize.hero,
              height: 1,
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileAvatarOptionPage extends StatelessWidget {
  const _ProfileAvatarOptionPage({
    required this.options,
    required this.selectedKey,
    required this.onSelected,
  });

  final List<AvatarOption> options;
  final String selectedKey;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      runAlignment: WrapAlignment.center,
      children: options.map((option) {
        return _ProfileAvatarChoice(
          option: option,
          selected: selectedKey == option.key,
          onSelected: onSelected,
        );
      }).toList(),
    );
  }
}

class _ProfileAvatarChoice extends StatelessWidget {
  const _ProfileAvatarChoice({
    required this.option,
    required this.selected,
    required this.onSelected,
  });

  final AvatarOption option;
  final bool selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final borderColor = selected
        ? colorScheme.primary.withValues(alpha: 0.42)
        : colorScheme.outlineVariant.withValues(alpha: 0.36);

    return SizedBox(
      width: 58,
      height: 54,
      child: Semantics(
        button: true,
        selected: selected,
        child: AnimatedContainer(
          duration: AppMotion.fast,
          curve: AppMotion.standard,
          decoration: BoxDecoration(
            color: selected
                ? colorScheme.primary.withValues(alpha: 0.12)
                : colorScheme.surfaceContainerHigh.withValues(alpha: 0.54),
            borderRadius: AppBorderRadius.control,
            border: Border.all(color: borderColor),
          ),
          child: Material(
            color: AppPalette.transparent,
            borderRadius: AppBorderRadius.control,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: ValueKey('profile-avatar-option-${option.key}'),
              onTap: () => onSelected(option.key),
              child: Center(
                child: Text(
                  option.avatar,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    fontSize: AppAvatarSize.md,
                    height: 1,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileAvatarPageIndicator extends StatelessWidget {
  const _ProfileAvatarPageIndicator({
    required this.pageCount,
    required this.currentPage,
  });

  final int pageCount;
  final int currentPage;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Row(
      key: const ValueKey('profile-avatar-page-indicator'),
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(pageCount, (index) {
        final selected = currentPage == index;
        return AnimatedContainer(
          duration: AppMotion.fast,
          curve: AppMotion.standard,
          width: selected ? 18 : 6,
          height: 6,
          margin: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
          decoration: BoxDecoration(
            color: selected
                ? colorScheme.primary.withValues(alpha: 0.62)
                : colorScheme.outlineVariant.withValues(alpha: 0.74),
            borderRadius: AppBorderRadius.pill,
          ),
        );
      }),
    );
  }
}
