import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_components.dart';
import '../../../../core/widgets/app_glass.dart';

enum OnboardingAction { done, createLedger, account }

Future<OnboardingAction?> showOnboardingFlow(BuildContext context) {
  return showGeneralDialog<OnboardingAction>(
    context: context,
    barrierDismissible: false,
    barrierLabel: '新用户引导',
    barrierColor: Theme.of(context).colorScheme.scrim.withValues(alpha: 0.12),
    transitionDuration: AppMotion.normal,
    pageBuilder: (context, animation, secondaryAnimation) {
      return const SimonOnboardingFlow();
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: AppMotion.emphasized,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.02),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class SimonOnboardingFlow extends StatefulWidget {
  const SimonOnboardingFlow({super.key});

  @override
  State<SimonOnboardingFlow> createState() => _SimonOnboardingFlowState();
}

class _SimonOnboardingFlowState extends State<SimonOnboardingFlow> {
  final _controller = PageController();
  int _index = 0;

  static const _steps = [
    _OnboardingStep(
      icon: Icons.account_balance_wallet_outlined,
      title: '建立第一本账',
      message: '选好币种，开始记录。',
    ),
    _OnboardingStep(
      icon: Icons.receipt_long_outlined,
      title: '每笔都清楚',
      message: '金额、分类、参与人，随时可改。',
    ),
    _OnboardingStep(
      icon: Icons.cloud_done_outlined,
      title: '需要时再共享',
      message: '登录后邀请成员，自动同步。',
    ),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _index == _steps.length - 1;

    return Scaffold(
      backgroundColor: Theme.of(context).canvasColor,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTheme.pagePadding,
            AppSpace.md,
            AppTheme.pagePadding,
            AppTheme.pagePadding,
          ),
          child: AppContentFrame(
            maxWidth: AppTheme.contentWidthNarrow,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Simon Ledger',
                        style: context.text.appBarTitle,
                      ),
                    ),
                    AppPressable(
                      child: TextButton(
                        onPressed: () => _finish(OnboardingAction.done),
                        child: const Text('跳过'),
                      ),
                    ),
                  ],
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _controller,
                    onPageChanged: (index) => setState(() => _index = index),
                    itemCount: _steps.length,
                    itemBuilder: (context, index) {
                      return _OnboardingStepView(
                        step: _steps[index],
                        selected: index == _index,
                      );
                    },
                  ),
                ),
                _OnboardingDots(count: _steps.length, index: _index),
                const SizedBox(height: 20),
                AppPressable(
                  pressedScale: 0.98,
                  child: FilledButton.icon(
                    onPressed: () {
                      if (isLast) {
                        _finish(OnboardingAction.createLedger);
                      } else {
                        _controller.nextPage(
                          duration: AppMotion.normal,
                          curve: AppMotion.emphasized,
                        );
                      }
                    },
                    icon: Icon(
                      isLast ? Icons.add_rounded : Icons.arrow_forward,
                    ),
                    label: Text(isLast ? '创建账本' : '继续'),
                  ),
                ),
                const SizedBox(height: AppTheme.spacingSmall),
                // Keep the secondary entry slot on every page so the first two
                // pages reserve the same height and the centered artwork never
                // jumps when the last page adds "先登录同步".
                SizedBox(
                  height: AppTheme.minTapTarget,
                  child: Visibility(
                    visible: isLast,
                    maintainSize: true,
                    maintainAnimation: true,
                    maintainState: true,
                    child: IgnorePointer(
                      ignoring: !isLast,
                      child: AnimatedOpacity(
                        duration: AppMotion.fast,
                        curve: AppMotion.standard,
                        opacity: isLast ? 1 : 0,
                        child: TextButton.icon(
                          onPressed: () => _finish(OnboardingAction.account),
                          icon: const Icon(Icons.login_rounded),
                          label: const Text('先登录同步'),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _finish(OnboardingAction action) {
    Navigator.of(context).pop(action);
  }
}

class _OnboardingStepView extends StatelessWidget {
  const _OnboardingStepView({required this.step, required this.selected});

  final _OnboardingStep step;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return AnimatedOpacity(
      duration: AppMotion.normal,
      curve: AppMotion.standard,
      opacity: selected ? 1 : 0.58,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Small screens and 1.5x text scaling get a tighter visual block so
          // the title and actions always stay on screen.
          final compact = constraints.maxHeight < 460;
          final visualSize = compact ? 88.0 : 128.0;
          final glyphSize = compact ? 40.0 : 56.0;
          final visualGap = compact ? AppTheme.spacingMedium : 30.0;
          final minHeight = math.max(
            0.0,
            constraints.maxHeight - AppTheme.spacingMedium,
          );

          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              vertical: AppTheme.spacingSmall,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: minHeight),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppTheme.contentWidthNarrow,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AnimatedScale(
                        scale: selected ? 1 : 0.96,
                        duration: AppMotion.slow,
                        curve: AppMotion.emphasized,
                        child: AppGlassSurface(
                          borderRadius: AppRadius.sheet,
                          padding: EdgeInsets.zero,
                          child: SizedBox(
                            width: visualSize,
                            height: visualSize,
                            child: Icon(
                              step.icon,
                              size: glyphSize,
                              color: colorScheme.primary,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: visualGap),
                      Text(
                        step.title,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        step.message,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _OnboardingDots extends StatelessWidget {
  const _OnboardingDots({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++) ...[
          AnimatedContainer(
            duration: AppMotion.fast,
            curve: AppMotion.standard,
            width: i == index ? 22 : 7,
            height: 7,
            decoration: BoxDecoration(
              color: i == index
                  ? colorScheme.primary
                  : colorScheme.outlineVariant,
              borderRadius: AppBorderRadius.pill,
            ),
          ),
          if (i != count - 1) const SizedBox(width: 7),
        ],
      ],
    );
  }
}

class _OnboardingStep {
  const _OnboardingStep({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;
}
