import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/preferences/theme_mode_preference.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_components.dart';
import '../../../../core/widgets/app_floating_tab_bar.dart';
import '../../../../core/widgets/app_glass.dart';

class AppearanceSettingsPage extends ConsumerWidget {
  const AppearanceSettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(themeModeProvider);
    final colorScheme = Theme.of(context).colorScheme;
    return AppBackdrop(
      child: Scaffold(
        backgroundColor: AppPalette.transparent,
        appBar: AppBar(title: const Text('外观设置')),
        body: AppContentFrame(
          maxWidth: AppLayout.compactWidth,
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              AppTheme.pagePadding,
              AppSpace.md,
              AppTheme.pagePadding,
              AppFloatingTabBar.occupiedHeight(context) +
                  AppSpace.modal,
            ),
            children: [
              AppSectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const AppSectionHeader(title: '深色模式'),
                    const SizedBox(height: AppSpace.sm),
                    Text(
                      '选择界面的明暗外观。默认跟随系统，切换后立即生效并保存在本机。',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpace.compactInset),
                    _ThemeModeOption(
                      key: const ValueKey('appearance-mode-system'),
                      title: '跟随系统',
                      subtitle: '根据设备的浅色 / 深色设置自动切换',
                      icon: Icons.brightness_auto_rounded,
                      selected: selected == ThemeMode.system,
                      onTap: () => ref
                          .read(themeModeProvider.notifier)
                          .setMode(ThemeMode.system),
                    ),
                    _ThemeModeOption(
                      key: const ValueKey('appearance-mode-light'),
                      title: '浅色',
                      subtitle: '始终使用明亮界面',
                      icon: Icons.light_mode_rounded,
                      selected: selected == ThemeMode.light,
                      onTap: () => ref
                          .read(themeModeProvider.notifier)
                          .setMode(ThemeMode.light),
                    ),
                    _ThemeModeOption(
                      key: const ValueKey('appearance-mode-dark'),
                      title: '深色',
                      subtitle: '始终使用深色界面，夜间旅行记账更护眼',
                      icon: Icons.dark_mode_rounded,
                      selected: selected == ThemeMode.dark,
                      onTap: () => ref
                          .read(themeModeProvider.notifier)
                          .setMode(ThemeMode.dark),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpace.md),
              Text(
                '提示：使用「跟随系统」时，系统切换深色会自动同步，无需回到这里。',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThemeModeOption extends StatelessWidget {
  const _ThemeModeOption({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.sm),
      child: Material(
        color: selected
            ? colorScheme.primaryContainer.withValues(alpha: 0.36)
            : colorScheme.surfaceContainerLow.withValues(alpha: 0.32),
        borderRadius: AppBorderRadius.control,
        child: InkWell(
          borderRadius: AppBorderRadius.control,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.controlInset,
              vertical: AppSpace.md,
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  color: selected
                      ? colorScheme.primary
                      : colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: AppSpace.xxs),
                      Text(
                        subtitle,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                  color: selected
                      ? colorScheme.primary
                      : colorScheme.outlineVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
