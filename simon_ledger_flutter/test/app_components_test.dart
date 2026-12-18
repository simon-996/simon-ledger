import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';
import 'package:simon_ledger_flutter/core/widgets/app_glass.dart';
import 'package:simon_ledger_flutter/core/widgets/app_components.dart';

void main() {
  testWidgets('AppSectionCard uses the Alpine glass content surface', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: AppSectionCard(child: Text('内容'))),
      ),
    );

    final container = tester.widget<Container>(
      find.descendant(
        of: find.byType(AppSectionCard),
        matching: find.byType(Container),
      ),
    );
    final decoration = container.decoration! as BoxDecoration;
    final borderRadius = decoration.borderRadius! as BorderRadius;
    final border = decoration.border! as Border;

    expect(decoration.color, isNull);
    expect(decoration.gradient, isNotNull);
    expect(borderRadius.topLeft.x, AppTheme.radiusLarge);
    expect(border.top.color, AppPalette.cardBorder);
    expect(decoration.boxShadow, isNotEmpty);
  });

  testWidgets(
    'AppSectionCard clips to the full card bounds, not the padded inner box',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AppSectionCard(
              padding: EdgeInsets.all(20),
              child: SizedBox(height: 120, child: Text('内容')),
            ),
          ),
        ),
      );

      final card = find.byType(AppSectionCard);
      final containerFinder = find.descendant(
        of: card,
        matching: find.byType(Container),
      );
      final materialFinder = find.descendant(
        of: card,
        matching: find.byType(Material),
      );
      final material = tester.widget<Material>(materialFinder);

      expect(material.clipBehavior, Clip.antiAlias);
      expect(material.child, isA<Padding>());
      expect((material.child! as Padding).padding, const EdgeInsets.all(20));
      expect(
        tester.getRect(materialFinder),
        rectMoreOrLessEquals(
          tester.getRect(containerFinder.first).deflate(0.8),
          epsilon: 0.01,
        ),
      );
    },
  );

  testWidgets('AppLiquidLens renders a crystal selection without a tint fill', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: AppLiquidLens(
              key: ValueKey('lens'),
              child: SizedBox(width: 80, height: 44),
            ),
          ),
        ),
      ),
    );

    final lens = tester.widget<AnimatedContainer>(
      find.descendant(
        of: find.byKey(const ValueKey('lens')),
        matching: find.byType(AnimatedContainer),
      ),
    );
    final decoration = lens.decoration! as BoxDecoration;
    expect(decoration.color, isNull);
    expect(decoration.gradient, isA<RadialGradient>());
    expect(decoration.border, isNotNull);
    expect(
      (decoration.border! as Border).top.color,
      Colors.white.withValues(alpha: 0.96),
    );
    expect(decoration.boxShadow, isNotEmpty);
  });

  testWidgets('AppLoadingState uses a compact Apple status panel', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AppLoadingState(title: '正在加载', message: '请稍候'),
        ),
      ),
    );

    expect(
      find.descendant(
        of: find.byType(AppLoadingState),
        matching: find.byType(AppSectionCard),
      ),
      findsOneWidget,
    );
    expect(
      tester
          .widget<CircularProgressIndicator>(
            find.byType(CircularProgressIndicator),
          )
          .strokeWidth,
      2.4,
    );
  });

  testWidgets('AppPersonChoiceGrid uses tonal person options without borders', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: AppPersonChoiceGrid(
            items: const [
              AppPersonChoiceItem(id: 'p1', name: 'Simon', avatar: '😎'),
              AppPersonChoiceItem(id: 'p2', name: '朋友', avatar: '🙂'),
            ],
            selectedIds: const {'p1'},
            onToggle: (_, _) {},
          ),
        ),
      ),
    );

    for (final key in const [
      ValueKey('person-choice-tile-p1'),
      ValueKey('person-choice-tile-p2'),
    ]) {
      final tile = tester.widget<AnimatedContainer>(
        find
            .descendant(
              of: find.byKey(key),
              matching: find.byType(AnimatedContainer),
            )
            .first,
      );
      final decoration = tile.decoration! as BoxDecoration;
      expect(decoration.border, isNull);
    }
  });

  testWidgets(
    'AppPressable scales down while pressed and restores on release',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(child: AppPressable(child: Text('保存'))),
          ),
        ),
      );

      expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);

      final gesture = await tester.startGesture(
        tester.getCenter(find.text('保存')),
      );
      await tester.pump();

      expect(
        tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale,
        lessThan(1),
      );

      await gesture.up();
      await tester.pump();

      expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
    },
  );
  testWidgets('reduced motion keeps press feedback stationary', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: Center(child: AppPressable(child: Text('保存'))),
          ),
        ),
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('保存')),
    );
    await tester.pump();
    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
    await gesture.up();
    await tester.pump();
  });
  testWidgets(
    'narrow transaction keeps category readable beside a long amount',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: Center(
              child: SizedBox(
                width: 280,
                child: AppTransactionTile(
                  category: '餐饮',
                  date: '10-01 10:00',
                  people: 'SA',
                  amount: '- JPY 360000.00',
                  convertedAmount: '≈ CNY 18000.00',
                  isExpense: true,
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.getSize(find.text('餐饮')).width, greaterThanOrEqualTo(30));
      expect(tester.takeException(), isNull);
    },
  );
}
