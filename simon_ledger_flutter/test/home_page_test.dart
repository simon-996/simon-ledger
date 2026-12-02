import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/database/database_service.dart';
import 'package:simon_ledger_flutter/core/di/providers.dart';
import 'package:simon_ledger_flutter/core/models/conflict_record.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';
import 'package:simon_ledger_flutter/core/preferences/onboarding_preference.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';
import 'package:simon_ledger_flutter/core/widgets/app_floating_tab_bar.dart';
import 'package:simon_ledger_flutter/app.dart';
import 'package:simon_ledger_flutter/features/home/presentation/screens/home_page.dart';

void main() {
  Future<void> pumpSwipeHome(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    int initialIndex = 0,
  }) async {
    SharedPreferences.setMockInitialValues({
      OnboardingPreference.completedKey: true,
    });
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final database = DatabaseService();
    await database.saveLedger(
      Ledger()
        ..uuid = 'ledger-swipe'
        ..name = '滑动账本'
        ..baseCurrencyCode = 'CNY',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: HomePage(initialIndex: initialIndex),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('horizontal page swipe advances the tab bar and can go back', (
    tester,
  ) async {
    await pumpSwipeHome(tester);

    final pagerFinder = find.byKey(const ValueKey('home-tab-pager'));
    final pager = tester.widget<PageView>(pagerFinder);
    expect(pager.controller?.page, 0);

    await tester.fling(pagerFinder, const Offset(-320, 0), 900);
    await tester.pumpAndSettle();

    expect(pager.controller?.page, 1);
    expect(
      tester
          .widget<AppFloatingTabBar>(
            find.byKey(const ValueKey('home-navigation-bar')),
          )
          .selectedIndex,
      1,
    );

    await tester.fling(pagerFinder, const Offset(320, 0), 900);
    await tester.pumpAndSettle();

    expect(pager.controller?.page, 0);
    expect(
      tester
          .widget<AppFloatingTabBar>(
            find.byKey(const ValueKey('home-navigation-bar')),
          )
          .selectedIndex,
      0,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('tab capsule follows partial page progress', (tester) async {
    final progress = ValueNotifier<double>(0);
    addTearDown(progress.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: AppFloatingTabBar(
              selectedIndex: 0,
              selectionProgress: progress,
              destinations: const [
                AppTabDestination(icon: Icons.edit_note, label: '记账'),
                AppTabDestination(icon: Icons.book, label: '账本'),
                AppTabDestination(icon: Icons.bar_chart, label: '统计'),
                AppTabDestination(icon: Icons.person, label: '我的'),
              ],
              onSelected: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final capsule = find.byKey(const ValueKey('floating-tab-selection'));
    final capsulePosition = find
        .ancestor(of: capsule, matching: find.byType(Positioned))
        .first;
    final startLeft = tester.widget<Positioned>(capsulePosition).left!;

    progress.value = 0.6;
    await tester.pump();

    expect(
      tester.widget<Positioned>(capsulePosition).left!,
      greaterThan(startLeft + 20),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('page swipe keeps bookkeeping draft state alive', (tester) async {
    await pumpSwipeHome(tester);

    final amountField = find.byKey(const ValueKey('bookkeeping-amount-input'));
    await tester.enterText(amountField, '12.34');
    await tester.pump();

    final pagerFinder = find.byKey(const ValueKey('home-tab-pager'));
    await tester.fling(pagerFinder, const Offset(-320, 0), 900);
    await tester.pumpAndSettle();
    await tester.fling(pagerFinder, const Offset(320, 0), 900);
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(amountField).controller?.text, '12.34');
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone tab swipe wins over ledger card swipe action', (
    tester,
  ) async {
    await pumpSwipeHome(tester, initialIndex: 1);

    await tester.drag(find.text('滑动账本'), const Offset(-320, 0));
    await tester.pumpAndSettle();

    final pager = tester.widget<PageView>(
      find.byKey(const ValueKey('home-tab-pager')),
    );
    expect(pager.controller?.page, 2);
    expect(find.text('删除账本'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide sidebar jumps the pager to the chosen tab', (tester) async {
    await pumpSwipeHome(tester, size: const Size(1100, 844));

    await tester.tap(find.text('统计'));
    await tester.pumpAndSettle();

    final pager = tester.widget<PageView>(
      find.byKey(const ValueKey('home-tab-pager')),
    );
    expect(pager.controller?.page, 2);
    expect(
      tester
          .widget<AppGlassSidebar>(
            find.byKey(const ValueKey('home-navigation-rail')),
          )
          .selectedIndex,
      2,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('ledger statistics and account tabs do not show top titles', (
    tester,
  ) async {
    for (final index in [1, 2, 3]) {
      SharedPreferences.setMockInitialValues({});
      final database = DatabaseService();
      await database.saveLedger(
        Ledger()
          ..uuid = 'ledger-$index'
          ..name = '旅行账本'
          ..baseCurrencyCode = 'CNY',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(database),
            authTokenProvider.overrideWith((ref) async => null),
          ],
          child: MaterialApp(home: HomePage(initialIndex: index)),
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.byType(AppBar), findsNothing);
    }
  });

  testWidgets(
    'switching from account to non-bookkeeping tabs keeps keyboard hidden',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final database = DatabaseService();
      await database.saveLedger(
        Ledger()
          ..uuid = 'ledger-keyboard'
          ..name = '旅行账本'
          ..baseCurrencyCode = 'CNY',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(database),
            authTokenProvider.overrideWith((ref) async => null),
          ],
          child: const MaterialApp(home: HomePage(initialIndex: 3)),
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle();

      expect(tester.testTextInput.isVisible, isFalse);

      await tester.tap(find.text('账本'));
      await tester.pump();
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('bookkeeping-amount-input')),
        findsNothing,
      );
      expect(find.text('旅行账本'), findsWidgets);
      expect(tester.testTextInput.isVisible, isFalse);
    },
  );

  testWidgets('account keyboard hides bottom navigation', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    addTearDown(tester.view.resetViewInsets);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [authTokenProvider.overrideWith((ref) async => null)],
        child: const MaterialApp(home: HomePage(initialIndex: 3)),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('home-navigation-bar')), findsNothing);
  });

  testWidgets('home shows a compact conflict notice that opens the center', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    final record = ConflictRecord(
      id: 'profile-conflict',
      accountUuid: 'account-a',
      entityType: ConflictEntityType.profile,
      ledgerUuid: null,
      localUuid: 'profile-local',
      remoteUuid: 'profile-remote',
      operation: ConflictOperation.update,
      baseVersion: 1,
      remoteVersion: 2,
      localSnapshot: const {'nickname': '本地昵称'},
      remoteSnapshot: const {'nickname': '云端昵称'},
      remoteDeleted: false,
      detectedAt: DateTime.utc(2026, 8, 30),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
          conflictRecordsProvider.overrideWith((ref) async => [record]),
          conflictLedgerNamesProvider.overrideWith((ref) async => const {}),
        ],
        child: const MaterialApp(home: HomePage(initialIndex: 3)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1 项待确认'), findsOneWidget);
    await tester.tap(find.text('1 项待确认'));
    await tester.pumpAndSettle();

    expect(find.text('待核对'), findsOneWidget);
    expect(find.text('账户资料'), findsWidgets);
  });

  testWidgets('expired session navigates to the account login panel', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: const SimonLedgerApp(),
      ),
    );
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(SimonLedgerApp)),
    );
    container.read(authSessionExpiredProvider.notifier).markExpired();
    await tester.pumpAndSettle();

    expect(find.text('邮箱或手机号'), findsOneWidget);
    expect(find.byType(SegmentedButton<bool>), findsOneWidget);
  });
}
