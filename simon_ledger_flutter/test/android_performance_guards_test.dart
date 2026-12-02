import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/database/database_service.dart';
import 'package:simon_ledger_flutter/core/di/providers.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';
import 'package:simon_ledger_flutter/core/preferences/onboarding_preference.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';
import 'package:simon_ledger_flutter/core/widgets/app_floating_tab_bar.dart';
import 'package:simon_ledger_flutter/core/widgets/app_glass.dart';
import 'package:simon_ledger_flutter/features/home/presentation/screens/home_page.dart';
import 'package:simon_ledger_flutter/features/ledgers/presentation/screens/ledger_dashboard_page.dart';

void main() {
  test('light and dark themes use opaque scaffold backgrounds', () {
    expect(AppTheme.lightTheme.scaffoldBackgroundColor, AppPalette.backdrop);
    expect(AppTheme.darkTheme.scaffoldBackgroundColor, AppPalette.darkBackdrop);
    expect(AppTheme.lightTheme.scaffoldBackgroundColor.a, 1.0);
    expect(AppTheme.darkTheme.scaffoldBackgroundColor.a, 1.0);
  });

  testWidgets('LedgerDashboardPage paints inside its own opaque AppBackdrop', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = 'opaque-ledger'
      ..name = '透明防重影测试'
      ..baseCurrencyCode = 'CNY';

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: LedgerDashboardPage(ledger: ledger),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final backdropFinder = find.ancestor(
      of: find.byType(Scaffold),
      matching: find.byType(AppBackdrop),
    );
    expect(backdropFinder, findsOneWidget);

    final coloredBox = tester.widget<ColoredBox>(
      find.descendant(
        of: backdropFinder,
        matching: find.byType(ColoredBox),
      ).first,
    );
    expect(coloredBox.color, AppPalette.backdrop);
    expect(coloredBox.color.a, 1.0);
  });

  testWidgets(
    'AppGlassSurface disables BackdropFilter by default and AppFloatingTabBar bounds and pauses blur',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: Center(
              child: AppGlassSurface(
                blurSigma: 24,
                child: Text('轻量化磨砂'),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(BackdropFilter), findsNothing);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  onPressed: () {
                    showModalBottomSheet<void>(
                      context: context,
                      builder: (_) => const SizedBox(height: 180),
                    );
                  },
                  child: const Text('打开弹窗'),
                ),
              ),
            ),
            bottomNavigationBar: AppFloatingTabBar(
              selectedIndex: 0,
              visible: true,
              destinations: const [
                AppTabDestination(icon: CupertinoIcons.square_list, label: '记账'),
                AppTabDestination(icon: CupertinoIcons.book, label: '账本'),
              ],
              onSelected: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final filterFinder = find.descendant(
        of: find.byType(AppFloatingTabBar),
        matching: find.byType(BackdropFilter),
      );
      expect(filterFinder, findsOneWidget);
      final backdropFilter = tester.widget<BackdropFilter>(filterFinder);
      expect(
        backdropFilter.filter,
        ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
      );

      // Opening a modal route disables live blur underneath the barrier.
      await tester.tap(find.text('打开弹窗'));
      await tester.pumpAndSettle();
      expect(filterFinder, findsNothing);

      Navigator.of(tester.element(find.text('打开弹窗'))).pop();
      await tester.pumpAndSettle();
      expect(filterFinder, findsOneWidget);

      // Hiding the floating tab bar removes BackdropFilter.
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: const SizedBox.expand(),
            bottomNavigationBar: AppFloatingTabBar(
              selectedIndex: 0,
              visible: false,
              destinations: const [
                AppTabDestination(icon: CupertinoIcons.square_list, label: '记账'),
                AppTabDestination(icon: CupertinoIcons.book, label: '账本'),
              ],
              onSelected: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(AppFloatingTabBar),
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
      );
    },
  );

  testWidgets(
    'scrolling updates AppFloatingTabBar visibility without rebuilding HomePage',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        OnboardingPreference.completedKey: true,
      });
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final database = DatabaseService();
      for (var i = 0; i < 12; i++) {
        await database.saveLedger(
          Ledger()
            ..uuid = 'scroll-ledger-$i'
            ..name = '账本 $i'
            ..baseCurrencyCode = 'CNY',
        );
      }

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(database),
            authTokenProvider.overrideWith((ref) async => null),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const HomePage(initialIndex: 1),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<AppFloatingTabBar>(
              find.byKey(const ValueKey('home-navigation-bar')),
            )
            .visible,
        isTrue,
      );

      await tester.drag(
        find.byType(ReorderableListView),
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<AppFloatingTabBar>(
              find.byKey(const ValueKey('home-navigation-bar')),
            )
            .visible,
        isFalse,
      );

      await tester.drag(
        find.byType(ReorderableListView),
        const Offset(0, 300),
      );
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<AppFloatingTabBar>(
              find.byKey(const ValueKey('home-navigation-bar')),
            )
            .visible,
        isTrue,
      );
    },
  );

  test('DatabaseService JSON cache stays accurate across writes and resets', () async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    final first = Ledger()
      ..uuid = 'cache-1'
      ..name = '缓存测试 1'
      ..baseCurrencyCode = 'CNY';
    await database.saveLedger(first);
    expect((await database.getAllLedgers()).map((l) => l.name), ['缓存测试 1']);

    final updated = Ledger()
      ..uuid = 'cache-1'
      ..name = '缓存测试 1-已更新'
      ..baseCurrencyCode = 'CNY';
    await database.saveLedger(updated);
    expect((await database.getAllLedgers()).map((l) => l.name), [
      '缓存测试 1-已更新',
    ]);

    // Resetting mock SharedPreferences must invalidate cached raw references.
    SharedPreferences.setMockInitialValues({});
    expect(await database.getAllLedgers(), isEmpty);
  });
}
