import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/navigation/app_route_observer.dart';
import 'package:simon_ledger_flutter/core/preferences/feature_tip_preference.dart';
import 'package:simon_ledger_flutter/core/preferences/onboarding_preference.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';
import 'package:simon_ledger_flutter/core/widgets/app_feature_tip.dart';

void main() {
  Future<void> pumpTip(
    WidgetTester tester, {
    required VoidCallback onPressed,
    bool enabled = true,
    bool requireOnboardingCompleted = false,
    Alignment alignment = Alignment.center,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        navigatorObservers: [AppRouteObserver.instance],
        home: Scaffold(
          body: Align(
            alignment: alignment,
            child: AppFeatureTip(
              tipId: 'add_transaction',
              message: '填好金额和分类，就能记下这一笔。',
              enabled: enabled,
              requireOnboardingCompleted: requireOnboardingCompleted,
              child: FilledButton(
                onPressed: onPressed,
                child: const Text('目标按钮'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('tip shows once, and tapping the real button dismisses it', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    var taps = 0;
    await pumpTip(tester, onPressed: () => taps++);

    expect(find.text('填好金额和分类，就能记下这一笔。'), findsOneWidget);
    expect(find.text('知道了'), findsOneWidget);

    await tester.tap(find.text('目标按钮'));
    await tester.pumpAndSettle();

    expect(taps, 1);
    expect(find.text('填好金额和分类，就能记下这一笔。'), findsNothing);
    expect(await FeatureTipPreference.hasSeen(null, 'add_transaction'), isTrue);
  });

  testWidgets('acknowledging the tip keeps it from returning', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await pumpTip(tester, onPressed: () {});

    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    expect(find.text('知道了'), findsNothing);
    expect(await FeatureTipPreference.hasSeen(null, 'add_transaction'), isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await pumpTip(tester, onPressed: () {});
    expect(find.text('填好金额和分类，就能记下这一笔。'), findsNothing);
  });

  testWidgets('disabling the host removes the overlay without leaks', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await pumpTip(tester, onPressed: () {});

    expect(find.text('知道了'), findsOneWidget);
    await pumpTip(tester, onPressed: () {}, enabled: false);

    expect(find.text('知道了'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'narrow screens clamp a left-anchored bubble inside the viewport',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      SharedPreferences.setMockInitialValues({});
      await pumpTip(tester, onPressed: () {}, alignment: Alignment.centerLeft);

      final bubble = find
          .ancestor(
            of: find.text('填好金额和分类，就能记下这一笔。'),
            matching: find.byType(Container),
          )
          .first;
      final rect = tester.getRect(bubble);
      expect(rect.left, greaterThanOrEqualTo(18));
      expect(rect.right, lessThanOrEqualTo(342));
      expect(tester.getRect(find.text('知道了')).right, lessThanOrEqualTo(342));
    },
  );

  testWidgets('opening a dialog hides the bubble and popping restores it', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        navigatorObservers: [AppRouteObserver.instance],
        home: Scaffold(
          body: Column(
            children: [
              AppFeatureTip(
                tipId: 'add_transaction',
                message: '填好金额和分类，就能记下这一笔。',
                child: FilledButton(
                  onPressed: () {},
                  child: const Text('目标按钮'),
                ),
              ),
              const Spacer(),
              Builder(
                builder: (context) => TextButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('测试弹窗'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('关闭弹窗'),
                        ),
                      ],
                    ),
                  ),
                  child: const Text('打开弹窗'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('填好金额和分类，就能记下这一笔。'), findsOneWidget);

    await tester.tap(find.text('打开弹窗'));
    await tester.pumpAndSettle();
    expect(find.text('测试弹窗'), findsOneWidget);
    expect(find.text('填好金额和分类，就能记下这一笔。'), findsNothing);
    expect(find.text('知道了'), findsNothing);

    await tester.tap(find.text('关闭弹窗'));
    await tester.pumpAndSettle();
    expect(find.text('填好金额和分类，就能记下这一笔。'), findsOneWidget);
  });

  testWidgets('completing onboarding immediately unlocks a gated tip', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await pumpTip(tester, onPressed: () {}, requireOnboardingCompleted: true);
    expect(find.text('填好金额和分类，就能记下这一笔。'), findsNothing);

    await OnboardingPreference.markCompleted();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('填好金额和分类，就能记下这一笔。'), findsOneWidget);
  });
}
