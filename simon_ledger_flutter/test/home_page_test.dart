import 'package:flutter/gestures.dart';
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
import 'package:simon_ledger_flutter/features/transactions/presentation/widgets/bookkeeping_tab.dart';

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

  testWidgets('pager raises horizontal slop while pages keep platform slop', (
    tester,
  ) async {
    await pumpSwipeHome(tester);

    final pagerSlop = MediaQuery.maybeGestureSettingsOf(
      tester.element(find.byKey(const ValueKey('home-tab-pager'))),
    )?.touchSlop;
    expect(pagerSlop, 30);

    final pageSlop = MediaQuery.maybeGestureSettingsOf(
      tester.element(find.byType(BookkeepingTab).first),
    )?.touchSlop;
    expect(pageSlop ?? kTouchSlop, lessThan(30));
  });

  testWidgets('pager snaps with the short page spring', (tester) async {
    await pumpSwipeHome(tester);

    final scrollable = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byKey(const ValueKey('home-tab-pager')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    final spring = scrollable.position.physics.spring;
    expect(spring.mass, 1.0);
    expect(spring.stiffness, greaterThanOrEqualTo(700));
  });

  testWidgets('a diagonal flick meant for scrolling does not page', (
    tester,
  ) async {
    await pumpSwipeHome(tester);

    final pagerFinder = find.byKey(const ValueKey('home-tab-pager'));
    final pager = tester.widget<PageView>(pagerFinder);
    expect(pager.controller?.page, 0);

    // 横向只漂移 24dp、纵向快滑 400dp：阈值 18dp 时翻页会先抢走手势。
    await tester.fling(
      find.byKey(const ValueKey('home-tab-pager')),
      const Offset(-24, -400),
      1500,
    );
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

  testWidgets('bookkeeping save tray follows the collapsing tab bar', (
    tester,
  ) async {
    await pumpSwipeHome(tester, size: const Size(390, 700));

    final saveButton = find.byKey(const ValueKey('save-enabled'));
    final tabBar = find.byKey(const ValueKey('home-navigation-bar'));
    final scrollable = find
        .descendant(
          of: find.byType(BookkeepingTab),
          matching: find.byType(SingleChildScrollView),
        )
        .first;

    expect(tester.widget<AppFloatingTabBar>(tabBar).visible, isTrue);
    final visibleBottom = tester.getBottomLeft(saveButton).dy;

    await tester.drag(scrollable, const Offset(0, -320));
    await tester.pumpAndSettle();

    expect(tester.widget<AppFloatingTabBar>(tabBar).visible, isFalse);
    final hiddenBottom = tester.getBottomLeft(saveButton).dy;
    expect(
      hiddenBottom - visibleBottom,
      closeTo(AppTheme.floatingNavigationHeight, 0.5),
    );

    await tester.drag(scrollable, const Offset(0, 200));
    await tester.pump(const Duration(milliseconds: 90));
    await tester.drag(scrollable, const Offset(0, 200));
    await tester.pumpAndSettle();

    expect(tester.widget<AppFloatingTabBar>(tabBar).visible, isTrue);
    expect(tester.getBottomLeft(saveButton).dy, closeTo(visibleBottom, 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('bookkeeping save tray clears the system inset', (tester) async {
    tester.view.padding = const FakeViewPadding(bottom: 34);
    addTearDown(tester.view.resetPadding);

    await pumpSwipeHome(tester, size: const Size(390, 700));

    final saveButton = find.byKey(const ValueKey('save-enabled'));
    final saveAndNext = find.byKey(const ValueKey('save-and-next'));
    final tabBar = find.byKey(const ValueKey('home-navigation-bar'));
    final scrollable = find
        .descendant(
          of: find.byType(BookkeepingTab),
          matching: find.byType(SingleChildScrollView),
        )
        .first;
    final systemInset = MediaQuery.paddingOf(
      tester.element(find.byType(HomePage)),
    ).bottom;

    expect(systemInset, greaterThan(0));
    final visibleBottom = tester.getBottomLeft(saveButton).dy;

    await tester.drag(scrollable, const Offset(0, -320));
    await tester.pumpAndSettle();

    expect(tester.widget<AppFloatingTabBar>(tabBar).visible, isFalse);
    final hiddenBottom = tester.getBottomLeft(saveButton).dy;
    expect(hiddenBottom, greaterThan(visibleBottom));
    expect(hiddenBottom, lessThanOrEqualTo(700 - systemInset));
    expect(
      tester.getBottomLeft(saveAndNext).dy,
      lessThanOrEqualTo(700 - systemInset),
    );
    expect(saveButton.hitTestable(), findsOneWidget);
    expect(saveAndNext.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('bookkeeping save tray stays above the keyboard', (tester) async {
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);

    await pumpSwipeHome(tester, size: const Size(390, 700));

    final saveButton = find.byKey(const ValueKey('save-enabled'));
    final mediaQuery = MediaQuery.of(
      tester.element(find.byType(BookkeepingTab)),
    );
    final keyboardTop = mediaQuery.size.height - mediaQuery.viewInsets.bottom;

    expect(
      keyboardTop - tester.getBottomLeft(saveButton).dy,
      lessThanOrEqualTo(24),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'bookkeeping tray holds its collapse in a viewport with little scroll',
    (tester) async {
      await pumpSwipeHome(tester, size: const Size(390, 700));

      final saveButton = find.byKey(const ValueKey('save-enabled'));
      final tabBar = find.byKey(const ValueKey('home-navigation-bar'));
      final scrollable = find
          .descendant(
            of: find.byType(BookkeepingTab),
            matching: find.byType(SingleChildScrollView),
          )
          .first;

      ScrollPosition scrollPosition() => tester
          .state<ScrollableState>(
            find
                .descendant(of: scrollable, matching: find.byType(Scrollable))
                .first,
          )
          .position;

      // Resize to the band where only 60–80px of content can scroll: the
      // range that used to clamp the offset back to zero while the tray
      // animated, locking the page with the tab bar already hidden.
      final initialExtent = scrollPosition().maxScrollExtent;
      await tester.binding.setSurfaceSize(Size(390, 700 + initialExtent - 70));
      await tester.pumpAndSettle();

      final extent = scrollPosition().maxScrollExtent;
      expect(extent, greaterThan(60));
      expect(extent, lessThanOrEqualTo(80));
      expect(tester.widget<AppFloatingTabBar>(tabBar).visible, isTrue);
      final visibleBottom = tester.getBottomLeft(saveButton).dy;

      await tester.timedDrag(
        scrollable,
        const Offset(0, -220),
        const Duration(milliseconds: 300),
      );
      await tester.pump(const Duration(milliseconds: 120));

      expect(tester.widget<AppFloatingTabBar>(tabBar).visible, isFalse);
      expect(scrollPosition().maxScrollExtent, closeTo(extent, 0.5));
      expect(scrollPosition().pixels, closeTo(extent, 0.5));

      await tester.pumpAndSettle();

      expect(tester.widget<AppFloatingTabBar>(tabBar).visible, isFalse);
      expect(
        tester.getBottomLeft(saveButton).dy - visibleBottom,
        closeTo(AppTheme.floatingNavigationHeight, 0.5),
      );
      expect(scrollPosition().pixels, closeTo(extent, 0.5));

      // Scrolling back up must not be blocked by a collapsed extent.
      await tester.drag(scrollable, const Offset(0, 160));
      await tester.pumpAndSettle();

      expect(tester.widget<AppFloatingTabBar>(tabBar).visible, isTrue);
      expect(tester.getBottomLeft(saveButton).dy, closeTo(visibleBottom, 0.5));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'bookkeeping tray keeps the bottom inset on the keyboard close frame',
    (tester) async {
      tester.view.padding = const FakeViewPadding(bottom: 34);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewInsets);

      await pumpSwipeHome(tester, size: const Size(390, 700));

      const height = 700.0;
      final safeInset = MediaQuery.paddingOf(
        tester.element(find.byType(HomePage)),
      ).bottom;
      expect(safeInset, greaterThan(0));
      final saveButton = find.byKey(const ValueKey('save-enabled'));
      final saveAndNext = find.byKey(const ValueKey('save-and-next'));
      final tabBar = find.byKey(const ValueKey('home-navigation-bar'));
      final scrollable = find
          .descendant(
            of: find.byType(BookkeepingTab),
            matching: find.byType(SingleChildScrollView),
          )
          .first;
      final tabBarTop = tester.getTopLeft(tabBar).dy;
      final visibleRestBottom = tester.getBottomLeft(saveButton).dy;

      expect(tester.widget<AppFloatingTabBar>(tabBar).visible, isTrue);
      expect(
        visibleRestBottom,
        closeTo(
          height - safeInset - AppTheme.floatingNavigationHeight - AppSpace.md,
          0.5,
        ),
      );
      expect(visibleRestBottom, lessThanOrEqualTo(tabBarTop));

      // A phone keyboard consumes the bottom inset while it is open.
      tester.view.padding = FakeViewPadding.zero;
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      final keyboardInset = MediaQuery.viewInsetsOf(
        tester.element(find.byType(BookkeepingTab)),
      ).bottom;
      expect(keyboardInset, greaterThan(0));
      expect(
        tester.getBottomLeft(saveButton).dy,
        closeTo(height - keyboardInset - AppSpace.md, 0.5),
      );

      await tester.drag(scrollable, const Offset(0, -320));
      await tester.pumpAndSettle();
      expect(tester.widget<AppFloatingTabBar>(tabBar).visible, isFalse);
      expect(
        tester.getBottomLeft(saveButton).dy,
        closeTo(height - keyboardInset - AppSpace.md, 0.5),
      );

      // Closing the keyboard restores the inset immediately, so the tray must
      // already sit above the gesture area on the first frame instead of
      // dipping into it while the old reserve animates away.
      tester.view.viewInsets = FakeViewPadding.zero;
      tester.view.padding = const FakeViewPadding(bottom: 34);
      await tester.pump();
      expect(
        tester.getBottomLeft(saveButton).dy,
        lessThanOrEqualTo(height - safeInset),
      );
      expect(
        tester.getBottomLeft(saveButton).dy,
        closeTo(height - safeInset - AppSpace.md, 0.5),
      );
      expect(saveButton.hitTestable(), findsOneWidget);
      expect(saveAndNext.hitTestable(), findsOneWidget);

      // Same close with the bar back on screen: no overlap with the tab bar.
      await tester.drag(scrollable, const Offset(0, 160));
      await tester.pumpAndSettle();
      expect(tester.widget<AppFloatingTabBar>(tabBar).visible, isTrue);

      tester.view.padding = FakeViewPadding.zero;
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      expect(
        tester.getBottomLeft(saveButton).dy,
        closeTo(height - keyboardInset - AppSpace.md, 0.5),
      );

      tester.view.viewInsets = FakeViewPadding.zero;
      tester.view.padding = const FakeViewPadding(bottom: 34);
      await tester.pump();
      expect(
        tester.getBottomLeft(saveButton).dy,
        closeTo(visibleRestBottom, 0.5),
      );
      expect(tester.getBottomLeft(saveButton).dy, lessThanOrEqualTo(tabBarTop));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('switching tabs restores the bookkeeping save tray', (
    tester,
  ) async {
    await pumpSwipeHome(tester, size: const Size(390, 700));

    final saveButton = find.byKey(const ValueKey('save-enabled'));
    final tabBar = find.byKey(const ValueKey('home-navigation-bar'));
    final scrollable = find
        .descendant(
          of: find.byType(BookkeepingTab),
          matching: find.byType(SingleChildScrollView),
        )
        .first;
    final originalBottom = tester.getBottomLeft(saveButton).dy;

    await tester.drag(scrollable, const Offset(0, -320));
    await tester.pumpAndSettle();
    expect(tester.widget<AppFloatingTabBar>(tabBar).visible, isFalse);

    await tester.fling(
      find.byKey(const ValueKey('home-tab-pager')),
      const Offset(-320, 0),
      900,
    );
    await tester.pumpAndSettle();
    expect(tester.widget<AppFloatingTabBar>(tabBar).visible, isTrue);

    await tester.fling(
      find.byKey(const ValueKey('home-tab-pager')),
      const Offset(320, 0),
      900,
    );
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(saveButton).dy, closeTo(originalBottom, 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone tab swipe wins over ledger card swipe action', (
    tester,
  ) async {
    await pumpSwipeHome(tester, initialIndex: 1);

    // 用连续的小步拖动模拟真实手指；tester.drag 的两段式合成手势会在
    // 识别器接受时整段丢弃位移，不适合验证 30dp 阈值。
    await tester.timedDrag(
      find.text('滑动账本'),
      const Offset(-320, 0),
      const Duration(milliseconds: 300),
    );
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
