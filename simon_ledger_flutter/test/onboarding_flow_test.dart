import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';
import 'package:simon_ledger_flutter/core/widgets/app_glass.dart';
import 'package:simon_ledger_flutter/features/onboarding/presentation/widgets/onboarding_flow.dart';

void main() {
  Future<void> pumpOnboarding(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double textScale = 1.0,
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) {
          final data = MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale));
          return MediaQuery(data: data, child: child!);
        },
        home: Builder(
          builder: (context) {
            return Scaffold(
              body: FilledButton(
                onPressed: () => showOnboardingFlow(context),
                child: const Text('打开引导'),
              ),
            );
          },
        ),
      ),
    );
    await tester.tap(find.text('打开引导'));
    await tester.pumpAndSettle();
  }

  testWidgets('onboarding flow advances and returns create ledger action', (
    tester,
  ) async {
    OnboardingAction? result;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Builder(
          builder: (context) {
            return Scaffold(
              body: FilledButton(
                onPressed: () async {
                  result = await showOnboardingFlow(context);
                },
                child: const Text('打开引导'),
              ),
            );
          },
        ),
      ),
    );

    await tester.tap(find.text('打开引导'));
    await tester.pumpAndSettle();

    expect(find.text('建立第一本账'), findsOneWidget);
    final flowScaffold = tester.widget<Scaffold>(
      find.descendant(
        of: find.byType(SimonOnboardingFlow),
        matching: find.byType(Scaffold),
      ),
    );
    expect(flowScaffold.backgroundColor, AppPalette.background);

    await tester.tap(find.text('继续'));
    await tester.pumpAndSettle();
    expect(find.text('每笔都清楚'), findsOneWidget);

    await tester.tap(find.text('继续'));
    await tester.pumpAndSettle();
    expect(find.text('需要时再共享'), findsOneWidget);

    await tester.tap(find.text('创建账本'));
    await tester.pumpAndSettle();

    expect(result, OnboardingAction.createLedger);
  });

  testWidgets('artwork and titles keep the same baseline on every page', (
    tester,
  ) async {
    await pumpOnboarding(tester);

    const steps = [
      (Icons.account_balance_wallet_outlined, '建立第一本账'),
      (Icons.receipt_long_outlined, '每笔都清楚'),
      (Icons.cloud_done_outlined, '需要时再共享'),
    ];
    final iconTops = <double>[];
    final titleTops = <double>[];
    for (var index = 0; index < steps.length; index++) {
      final (icon, title) = steps[index];
      iconTops.add(tester.getRect(find.byIcon(icon)).top);
      titleTops.add(tester.getRect(find.text(title)).top);
      if (index < steps.length - 1) {
        await tester.tap(find.text('继续'));
        await tester.pumpAndSettle();
      }
    }

    for (final top in iconTops) {
      expect(top, moreOrLessEquals(iconTops.first, epsilon: 0.5));
    }
    for (final top in titleTops) {
      expect(top, moreOrLessEquals(titleTops.first, epsilon: 0.5));
    }
    expect(find.text('先登录同步'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact screen at 1.5x text keeps every action usable', (
    tester,
  ) async {
    await pumpOnboarding(tester, size: const Size(360, 640), textScale: 1.5);

    expect(find.text('跳过'), findsOneWidget);
    expect(find.text('继续'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('继续'));
    await tester.pumpAndSettle();
    expect(find.text('每笔都清楚'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('继续'));
    await tester.pumpAndSettle();
    expect(find.text('创建账本'), findsOneWidget);
    expect(find.text('先登录同步'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('onboarding uses the themed scrim and sheet radius', (
    tester,
  ) async {
    final sentinel = const Color(0xFF123456);
    final theme = AppTheme.lightTheme.copyWith(
      colorScheme: AppTheme.lightTheme.colorScheme.copyWith(scrim: sentinel),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Builder(
          builder: (context) => Scaffold(
            body: FilledButton(
              onPressed: () => showOnboardingFlow(context),
              child: const Text('打开引导'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开引导'));
    await tester.pumpAndSettle();

    final barrier = tester.widget<ModalBarrier>(find.byType(ModalBarrier).last);
    expect(barrier.color, sentinel.withValues(alpha: 0.12));
    final glass = tester.widget<AppGlassSurface>(
      find.byType(AppGlassSurface).first,
    );
    expect(glass.borderRadius, AppRadius.sheet);
  });
}
