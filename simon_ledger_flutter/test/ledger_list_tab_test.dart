import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/database/database_service.dart';
import 'package:simon_ledger_flutter/core/di/providers.dart';
import 'package:simon_ledger_flutter/core/models/conflict_record.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';
import 'package:simon_ledger_flutter/core/models/person.dart';
import 'package:simon_ledger_flutter/core/models/transaction_record.dart';
import 'package:simon_ledger_flutter/core/network/token_store.dart';
import 'package:simon_ledger_flutter/core/preferences/feature_tip_preference.dart';
import 'package:simon_ledger_flutter/core/preferences/onboarding_preference.dart';
import 'package:simon_ledger_flutter/features/ledgers/presentation/widgets/ledger_list_tab.dart';
import 'package:simon_ledger_flutter/core/theme/app_surfaces.dart';

void main() {
  testWidgets('ledger sync button shows progress and blocks repeated taps', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = 'local-ledger'
      ..name = '待同步账本'
      ..baseCurrencyCode = 'CNY'
      ..cloudPolicy = LedgerCloudPolicy.uploadRequested
      ..pendingSync = true;
    await database.saveLedger(ledger);
    final releaseSync = Completer<void>();
    var syncCalls = 0;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith(
            (ref) async => const AuthToken(name: 'satoken', value: 'token'),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: LedgerListTab(
              ledgers: [ledger],
              ledgerStats: const {},
              onTap: (_) {},
              onEdit: (_) {},
              onShare: (_) async {},
              onDelete: (_) async {},
              onCreate: () {},
              onSync: (_) async {
                syncCalls += 1;
                await releaseSync.future;
              },
              autoSyncEnabled: false,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final syncButtonFinder = find.byTooltip('同步');
    expect(
      tester.getTopLeft(syncButtonFinder).dx,
      lessThan(tester.getTopLeft(find.byTooltip('账本操作')).dx),
    );

    await tester.tap(syncButtonFinder);
    await tester.pump();

    expect(find.text('同步中'), findsOneWidget);
    expect(find.byTooltip('同步中'), findsOneWidget);
    final syncingButton = tester.widget<IconButton>(
      find.byWidgetPredicate(
        (widget) => widget is IconButton && widget.tooltip == '同步中',
      ),
    );
    expect(syncingButton.onPressed, isNull);
    expect(syncCalls, 1);

    releaseSync.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('同步中'), findsNothing);
    expect(find.byTooltip('同步'), findsOneWidget);
  });

  testWidgets('logged-in guest ledger offers explicit account sync', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = 'guest-ledger'
      ..name = '游客账本'
      ..baseCurrencyCode = 'CNY';
    await database.saveLedger(ledger);
    var syncCalls = 0;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith(
            (ref) async => const AuthToken(name: 'satoken', value: 'token'),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: LedgerListTab(
              ledgers: [ledger],
              ledgerStats: const {},
              onTap: (_) {},
              onEdit: (_) {},
              onShare: (_) async {},
              onDelete: (_) async {},
              onCreate: () {},
              onSync: (_) async => syncCalls += 1,
              autoSyncEnabled: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final syncButton = find.byTooltip('同步到当前账号');
    expect(syncButton, findsOneWidget);
    await tester.tap(syncButton);
    await tester.pump();
    expect(syncCalls, 1);
  });

  testWidgets('synced local ledger matches cloud card and exposes sharing', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = 'local-ledger'
      ..syncedRemoteUuid = '0123456789abcdef0123456789abcdef'
      ..name = '已同步账本'
      ..baseCurrencyCode = 'CNY'
      ..cloudPolicy = LedgerCloudPolicy.cloudManaged
      ..role = 'owner';
    await database.saveLedger(ledger);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith(
            (ref) async => const AuthToken(name: 'satoken', value: 'token'),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: LedgerListTab(
              ledgers: [ledger],
              ledgerStats: const {},
              onTap: (_) {},
              onEdit: (_) {},
              onShare: (_) async {},
              onDelete: (_) async {},
              onCreate: () {},
              onSync: (_) async {},
              autoSyncEnabled: false,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text(ledger.displayCode), findsNothing);
    await tester.tap(find.byTooltip('账本操作'));
    await tester.pumpAndSettle();
    expect(find.text('分享邀请'), findsOneWidget);
    await tester.tap(find.text('账本信息'));
    await tester.pumpAndSettle();
    expect(find.text(ledger.displayCode), findsOneWidget);
    expect(find.text('本地已同步'), findsNothing);
    expect(find.text('本机'), findsNothing);
    expect(find.text('待同步'), findsNothing);
    expect(find.text('已同步'), findsOneWidget);
  });

  testWidgets('ledger card shows expense before income', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = 'stats-ledger'
      ..name = '旅行账本'
      ..baseCurrencyCode = 'CNY';
    await database.saveLedger(ledger);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: LedgerListTab(
              ledgers: [ledger],
              ledgerStats: const {
                'stats-ledger': {'expense': 45, 'income': 88, 'balance': 43},
              },
              onTap: (_) {},
              onEdit: (_) {},
              onShare: (_) async {},
              onDelete: (_) async {},
              onCreate: () {},
              onSync: (_) async {},
              autoSyncEnabled: false,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      tester.getTopLeft(find.text('支出')).dx,
      lessThan(tester.getTopLeft(find.text('收入')).dx),
    );
  });

  testWidgets('viewer ledger hides management actions', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = '0123456789abcdef0123456789abcdef'
      ..name = '只读共享账本'
      ..baseCurrencyCode = 'CNY'
      ..cloudPolicy = LedgerCloudPolicy.cloudManaged
      ..role = 'viewer'
      ..memberCount = 2;
    await database.saveLedger(ledger);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith(
            (ref) async => const AuthToken(name: 'satoken', value: 'token'),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: LedgerListTab(
              ledgers: [ledger],
              ledgerStats: const {},
              onTap: (_) {},
              onEdit: (_) {},
              onShare: (_) async {},
              onDelete: (_) async {},
              onCreate: () {},
              onSync: (_) async {},
              autoSyncEnabled: false,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('只读共享账本'), findsOneWidget);
    expect(find.byTooltip('编辑'), findsNothing);
    expect(find.byTooltip('分享邀请'), findsNothing);
  });

  testWidgets('ledger share action animates card and blocks repeated taps', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = 'remote-ledger'
      ..name = '共享账本'
      ..baseCurrencyCode = 'CNY'
      ..cloudPolicy = LedgerCloudPolicy.cloudManaged
      ..role = 'owner';
    await database.saveLedger(ledger);
    final releaseShare = Completer<void>();
    var shareCalls = 0;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith(
            (ref) async => const AuthToken(name: 'satoken', value: 'token'),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: LedgerListTab(
              ledgers: [ledger],
              ledgerStats: const {},
              onTap: (_) {},
              onEdit: (_) {},
              onShare: (_) async {
                shareCalls += 1;
                await releaseShare.future;
              },
              onDelete: (_) async {},
              onCreate: () {},
              onSync: (_) async {},
              autoSyncEnabled: false,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.byTooltip('账本操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('分享邀请'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('生成邀请'), findsOneWidget);
    expect(shareCalls, 1);
    final actions = tester.widget<PopupMenuButton>(
      find.byWidgetPredicate((w) => w is PopupMenuButton).first,
    );
    expect(actions.enabled, isFalse);

    releaseShare.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('生成邀请'), findsNothing);
  });

  testWidgets('ledger list filters cached ledgers locally by name', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    final travelLedger = Ledger()
      ..uuid = 'travel-ledger'
      ..name = '旅行账本'
      ..baseCurrencyCode = 'CNY';
    final homeLedger = Ledger()
      ..uuid = 'home-ledger'
      ..name = '家庭账本'
      ..baseCurrencyCode = 'CNY';
    await database.saveLedger(travelLedger);
    await database.saveLedger(homeLedger);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(database)],
        child: MaterialApp(
          home: Scaffold(
            body: LedgerListTab(
              ledgers: [travelLedger, homeLedger],
              ledgerStats: const {},
              onTap: (_) {},
              onEdit: (_) {},
              onShare: (_) async {},
              onDelete: (_) async {},
              onCreate: () {},
              onSync: (_) async {},
              autoSyncEnabled: false,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('搜索账本 · 2 本'), findsOneWidget);
    expect(find.text('旅行账本'), findsOneWidget);
    expect(find.text('家庭账本'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '旅行');
    await tester.pump();

    expect(find.text('旅行账本'), findsOneWidget);
    expect(find.text('家庭账本'), findsNothing);
    expect(find.text('1/2'), findsOneWidget);
    expect(find.byTooltip('排序'), findsNothing);

    await tester.enterText(find.byType(TextField), '不存在');
    await tester.pump();

    expect(find.text('没有匹配的账本'), findsOneWidget);
    expect(find.text('清除搜索'), findsOneWidget);

    await tester.tap(find.byTooltip('清除搜索'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('旅行账本'), findsOneWidget);
    expect(find.text('家庭账本'), findsOneWidget);
  });

  testWidgets('ledger search field uses the shared pill with result count', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = 'search-ledger'
      ..name = '旅行账本'
      ..baseCurrencyCode = 'CNY';
    await database.saveLedger(ledger);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(database)],
        child: MaterialApp(
          home: Scaffold(
            body: LedgerListTab(
              ledgers: [ledger],
              ledgerStats: const {},
              onTap: (_) {},
              onEdit: (_) {},
              onShare: (_) async {},
              onDelete: (_) async {},
              onCreate: () {},
              onSync: (_) async {},
              autoSyncEnabled: false,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byKey(const ValueKey('ledger-search-surface')), findsOneWidget);
    expect(find.text('搜索账本 · 1 本'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '旅行');
    await tester.pump();
    expect(find.text('1/1'), findsOneWidget);
    expect(find.byTooltip('清除搜索'), findsOneWidget);

    await tester.tap(find.byTooltip('清除搜索'));
    await tester.pump();
    expect(find.text('1/1'), findsNothing);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
  });

  testWidgets('ledger search suffix and clear stay usable at 280dp and 1.8x', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final database = DatabaseService();
    for (final (uuid, name) in [('narrow-a', '旅行账本'), ('narrow-b', '家庭账本')]) {
      await database.saveLedger(
        Ledger()
          ..uuid = uuid
          ..name = name
          ..baseCurrencyCode = 'CNY',
      );
    }

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(database)],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.8)),
            child: child!,
          ),
          home: Scaffold(
            body: LedgerListTab(
              ledgers: [
                Ledger()
                  ..uuid = 'narrow-a'
                  ..name = '旅行账本'
                  ..baseCurrencyCode = 'CNY',
                Ledger()
                  ..uuid = 'narrow-b'
                  ..name = '家庭账本'
                  ..baseCurrencyCode = 'CNY',
              ],
              ledgerStats: const {},
              onTap: (_) {},
              onEdit: (_) {},
              onShare: (_) async {},
              onDelete: (_) async {},
              onCreate: () {},
              onSync: (_) async {},
              autoSyncEnabled: false,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);

    await tester.enterText(find.byType(TextField), '旅行');
    await tester.pump();
    expect(find.text('1/2'), findsOneWidget);
    expect(tester.getRect(find.text('1/2')).right, lessThanOrEqualTo(280));
    expect(find.byTooltip('清除搜索').hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('清除搜索'));
    await tester.pump();
    expect(find.text('1/2'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ledger card uses an Apple floating surface', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = 'apple-ledger'
      ..name = '旅行账本'
      ..baseCurrencyCode = 'CNY';
    await database.saveLedger(ledger);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(database)],
        child: MaterialApp(
          home: Scaffold(
            body: LedgerListTab(
              ledgers: [ledger],
              ledgerStats: const {},
              onTap: (_) {},
              onEdit: (_) {},
              onShare: (_) async {},
              onDelete: (_) async {},
              onCreate: () {},
              onSync: (_) async {},
              autoSyncEnabled: false,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final card = tester.widget<AnimatedContainer>(
      find.byKey(const ValueKey('ledger-card-surface-apple-ledger')),
    );
    final decoration = card.decoration! as BoxDecoration;
    final borderRadius = decoration.borderRadius! as BorderRadius;
    final border = decoration.border! as Border;

    expect(decoration.color, isNull);
    expect(decoration.gradient, isNotNull);
    expect(borderRadius.topLeft.x, 28);
    final context = tester.element(
      find.byKey(const ValueKey('ledger-card-surface-apple-ledger')),
    );
    expect(border.top.color, Theme.of(context).colorScheme.borderSubtle);
    expect(decoration.boxShadow, isNotEmpty);
  });

  testWidgets(
    'ledger card shows one compact people list without group labels',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final database = DatabaseService();
      final manualPerson = Person()
        ..uuid = 'manual-person'
        ..name = '小李'
        ..avatar = '🙂';
      final ledger = Ledger()
        ..uuid = 'local-ledger'
        ..name = '家庭账本'
        ..baseCurrencyCode = 'CNY'
        ..personUuids = [manualPerson.uuid]
        ..members = [
          LedgerMemberSummary(
            uuid: 'shared-person',
            nickname: '小王',
            avatar: '😀',
            role: 'editor',
          ),
        ]
        ..memberCount = 2;
      await database.savePerson(manualPerson);
      await database.saveLedger(ledger);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(database)],
          child: MaterialApp(
            home: Scaffold(
              body: LedgerListTab(
                ledgers: [ledger],
                ledgerStats: const {},
                onTap: (_) {},
                onEdit: (_) {},
                onShare: (_) async {},
                onDelete: (_) async {},
                onCreate: () {},
                onSync: (_) async {},
                autoSyncEnabled: false,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('小王'), findsOneWidget);
      expect(find.text('小李'), findsOneWidget);
      expect(find.text('共享成员'), findsNothing);
      expect(find.text('账本人员'), findsNothing);
      expect(find.byTooltip('小王 · 可记账 · 共享成员'), findsOneWidget);
      final sharedOffset = tester.getTopLeft(find.text('小王'));
      final manualOffset = tester.getTopLeft(find.text('小李'));
      final sharedBeforeManual =
          sharedOffset.dy < manualOffset.dy ||
          (sharedOffset.dy == manualOffset.dy &&
              sharedOffset.dx < manualOffset.dx);
      expect(sharedBeforeManual, isTrue);
    },
  );

  testWidgets('ledger card prefers local linked user profile display', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    final selfPerson = Person()
      ..uuid = 'self'
      ..name = '新昵称'
      ..avatar = '⭐'
      ..linkedUserUuid = 'user-1';
    final ledger = Ledger()
      ..uuid = 'remote-ledger'
      ..name = '共享账本'
      ..baseCurrencyCode = 'CNY'
      ..members = [
        LedgerMemberSummary(
          uuid: 'member-self',
          userUuid: 'user-1',
          nickname: '旧昵称',
          avatar: '🙂',
          role: 'owner',
        ),
      ]
      ..memberCount = 1;
    await database.savePerson(selfPerson);
    await database.saveLedger(ledger);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(database)],
        child: MaterialApp(
          home: Scaffold(
            body: LedgerListTab(
              ledgers: [ledger],
              ledgerStats: const {},
              onTap: (_) {},
              onEdit: (_) {},
              onShare: (_) async {},
              onDelete: (_) async {},
              onCreate: () {},
              onSync: (_) async {},
              autoSyncEnabled: false,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('新昵称'), findsOneWidget);
    expect(find.text('旧昵称'), findsNothing);
    expect(find.byTooltip('新昵称 · 所有者 · 共享成员'), findsOneWidget);
  });

  testWidgets(
    'ledger delete sheet shows details and waits for local deletion',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final database = DatabaseService();
      final ledger = Ledger()
        ..uuid = 'trip-ledger'
        ..name = '旅行账本'
        ..baseCurrencyCode = 'CNY';
      await database.saveLedger(ledger);
      for (var index = 0; index < 2; index += 1) {
        await database.saveTransaction(
          TransactionRecord()
            ..uuid = 'tx-$index'
            ..ledgerUuid = ledger.uuid
            ..amount = 20
            ..currencyCode = 'CNY'
            ..category = '餐饮'
            ..note = ''
            ..createdAt = DateTime(2026, 6, index + 1),
        );
      }
      final releaseDelete = Completer<void>();
      var deleteCalls = 0;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(database),
            authTokenProvider.overrideWith((ref) async => null),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: LedgerListTab(
                ledgers: [ledger],
                ledgerStats: const {},
                onTap: (_) {},
                onEdit: (_) {},
                onShare: (_) async {},
                onDelete: (_) async {
                  deleteCalls += 1;
                  await releaseDelete.future;
                },
                onCreate: () {},
                onSync: (_) async {},
                autoSyncEnabled: false,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.text('旅行账本'), const Offset(-420, 0));
      await tester.pumpAndSettle();

      expect(find.text('删除账本'), findsOneWidget);
      expect(find.text('旅行账本'), findsWidgets);
      expect(find.text(ledger.displayCode), findsWidgets);
      expect(find.text('本机账本'), findsNWidgets(2));
      expect(find.text('该账本包含 2 条流水，删除后无法恢复。'), findsOneWidget);

      await tester.tap(find.text('删除'));
      await tester.pump();

      expect(find.text('正在删除'), findsOneWidget);
      expect(deleteCalls, 1);

      releaseDelete.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('账本已删除'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
    },
  );

  testWidgets(
    'phone layout exposes delete and leave from the ledger menu when swipe is disabled',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final database = DatabaseService();
      final ledger = Ledger()
        ..uuid = 'phone-ledger'
        ..name = '手机账本'
        ..baseCurrencyCode = 'CNY';
      await database.saveLedger(ledger);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(database),
            authTokenProvider.overrideWith((ref) async => null),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: LedgerListTab(
                ledgers: [ledger],
                ledgerStats: const {},
                onTap: (_) {},
                onEdit: (_) {},
                onShare: (_) async {},
                onDelete: (_) async {},
                onCreate: () {},
                onSync: (_) async {},
                autoSyncEnabled: false,
                enableSwipeActions: false,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('账本操作'));
      await tester.pumpAndSettle();
      expect(find.text('删除账本'), findsOneWidget);

      await tester.tap(find.text('删除账本'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('删除后，本机中的账本和流水会立即移除。'), findsOneWidget);
    },
  );

  testWidgets('shared non-owner ledger uses leave wording', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = '0123456789abcdef0123456789abcdef'
      ..name = '共享旅行'
      ..baseCurrencyCode = 'CNY'
      ..role = 'editor'
      ..memberCount = 2;
    await database.saveLedger(ledger);
    await database.saveTransaction(
      TransactionRecord()
        ..uuid = 'shared-tx'
        ..ledgerUuid = ledger.uuid
        ..amount = 20
        ..currencyCode = 'CNY'
        ..category = '餐饮'
        ..note = ''
        ..createdAt = DateTime(2026, 6, 1),
    );
    final releaseDelete = Completer<void>();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith(
            (ref) async => const AuthToken(name: 'satoken', value: 'token'),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: LedgerListTab(
              ledgers: [ledger],
              ledgerStats: const {},
              onTap: (_) {},
              onEdit: (_) {},
              onShare: (_) async {},
              onDelete: (_) => releaseDelete.future,
              onCreate: () {},
              onSync: (_) async {},
              autoSyncEnabled: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.drag(find.text('共享旅行'), const Offset(-420, 0));
    await tester.pumpAndSettle();

    expect(find.text('退出账本'), findsOneWidget);
    expect(find.text('仅从你的列表移除'), findsOneWidget);
    expect(find.text('共享账本'), findsOneWidget);
    expect(find.text('该账本包含 1 条流水，退出后仅从你的列表移除，不会删除共享账本数据。'), findsOneWidget);
    expect(find.text('删除账本'), findsNothing);

    await tester.tap(find.text('退出'));
    await tester.pump();

    expect(find.text('正在退出'), findsOneWidget);
    expect(find.text('退出中'), findsOneWidget);

    releaseDelete.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('已退出账本，将同步到多端'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('wide ledger delete dialog keeps title away from top edge', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = 'wide-ledger'
      ..name = '宽屏账本'
      ..baseCurrencyCode = 'CNY';
    await database.saveLedger(ledger);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: LedgerListTab(
              ledgers: [ledger],
              ledgerStats: const {},
              onTap: (_) {},
              onEdit: (_) {},
              onShare: (_) async {},
              onDelete: (_) async {},
              onCreate: () {},
              onSync: (_) async {},
              autoSyncEnabled: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.drag(find.text('宽屏账本'), const Offset(-420, 0));
    await tester.pumpAndSettle();

    final dialogTop = tester.getTopLeft(find.byType(Dialog)).dy;
    final titleTop = tester.getTopLeft(find.text('删除账本')).dy;
    expect(titleTop - dialogTop, greaterThanOrEqualTo(20));
  });

  testWidgets('ledger card keeps conflict count separate from sync status', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = 'conflict-ledger'
      ..name = '家庭账本'
      ..baseCurrencyCode = 'CNY';
    await database.saveLedger(ledger);
    final record = ConflictRecord(
      id: 'transaction-conflict',
      accountUuid: 'account-a',
      entityType: ConflictEntityType.transaction,
      ledgerUuid: ledger.uuid,
      localUuid: 'transaction-local',
      remoteUuid: 'transaction-remote',
      operation: ConflictOperation.update,
      baseVersion: 1,
      remoteVersion: 2,
      localSnapshot: const {'category': '早餐'},
      remoteSnapshot: const {'category': '午餐'},
      remoteDeleted: false,
      detectedAt: DateTime.utc(2026, 8, 30),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith(
            (ref) async => const AuthToken(name: 'satoken', value: 'token'),
          ),
          conflictRecordsProvider.overrideWith((ref) async => [record]),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: LedgerListTab(
              ledgers: [ledger],
              ledgerStats: const {},
              onTap: (_) {},
              onEdit: (_) {},
              onShare: (_) async {},
              onDelete: (_) async {},
              onCreate: () {},
              onSync: (_) async {},
              autoSyncEnabled: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('本机账本'), findsOneWidget);
    expect(find.text('待核对 1 项'), findsOneWidget);
  });

  testWidgets('empty ledger list shows the create tip and remembers it', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      OnboardingPreference.completedKey: true,
    });
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final database = DatabaseService();
    var createCalls = 0;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: LedgerListTab(
              ledgers: const [],
              ledgerStats: const {},
              isActive: true,
              onTap: (_) {},
              onEdit: (_) {},
              onShare: (_) async {},
              onDelete: (_) async {},
              onCreate: () => createCalls++,
              onSync: (_) async {},
              autoSyncEnabled: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('先建一个账本，记下第一笔开销。'), findsOneWidget);
    await tester.tap(find.text('新建账本'));
    await tester.pumpAndSettle();

    expect(createCalls, 1);
    expect(find.text('先建一个账本，记下第一笔开销。'), findsNothing);
    expect(await FeatureTipPreference.hasSeen(null, 'create_ledger'), isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: LedgerListTab(
              ledgers: const [],
              ledgerStats: const {},
              isActive: true,
              onTap: (_) {},
              onEdit: (_) {},
              onShare: (_) async {},
              onDelete: (_) async {},
              onCreate: () {},
              onSync: (_) async {},
              autoSyncEnabled: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('先建一个账本，记下第一笔开销。'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rate chip shares a full-width row with the sync chip', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = 'thai-ledger'
      ..syncedRemoteUuid = 'fedcba9876543210fedcba9876543210'
      ..name = '泰国旅行'
      ..baseCurrencyCode = 'THB'
      ..exchangeRateToCNY = 0.2
      ..cloudPolicy = LedgerCloudPolicy.cloudManaged
      ..role = 'owner';
    await database.saveLedger(ledger);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith(
            (ref) async => const AuthToken(name: 'satoken', value: 'token'),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: LedgerListTab(
              ledgers: [ledger],
              ledgerStats: const {},
              onTap: (_) {},
              onEdit: (_) {},
              onShare: (_) async {},
              onDelete: (_) async {},
              onCreate: () {},
              onSync: (_) async {},
              autoSyncEnabled: false,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('THB'), findsOneWidget);
    expect(find.text('汇率 0.2000'), findsOneWidget);
    expect(find.text('已同步'), findsOneWidget);

    // The three chips used to be squeezed by the title row buttons; on a phone
    // width they only fit on one line when the row owns the full card width.
    final chipTop = tester.getTopLeft(find.text('汇率 0.2000')).dy;
    expect(tester.getTopLeft(find.text('THB')).dy, chipTop);
    expect(tester.getTopLeft(find.text('已同步')).dy, chipTop);
    expect(chipTop, greaterThan(tester.getBottomLeft(find.text('泰国旅行')).dy));

    final card = tester.getRect(
      find.byKey(const ValueKey('ledger-card-surface-thai-ledger')),
    );
    final chips = tester.getRect(
      find.byKey(const ValueKey('ledger-meta-chips-thai-ledger')),
    );
    // The meta row starts where the title starts and stays inside the card.
    expect(chips.left, closeTo(tester.getTopLeft(find.text('泰国旅行')).dx, 0.01));
    expect(chips.right, lessThanOrEqualTo(card.right));
    expect(tester.takeException(), isNull);
  });

  testWidgets('meta chips wrap on a narrow card and fit the wide grid', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(304, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = 'thai-ledger'
      ..syncedRemoteUuid = 'fedcba9876543210fedcba9876543210'
      ..name = '泰国旅行'
      ..baseCurrencyCode = 'THB'
      ..exchangeRateToCNY = 0.2
      ..cloudPolicy = LedgerCloudPolicy.cloudManaged
      ..role = 'editor'
      ..memberCount = 3;
    await database.saveLedger(ledger);

    Widget host() => ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(database),
        authTokenProvider.overrideWith(
          (ref) async => const AuthToken(name: 'satoken', value: 'token'),
        ),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: LedgerListTab(
            ledgers: [ledger],
            ledgerStats: const {},
            onTap: (_) {},
            onEdit: (_) {},
            onShare: (_) async {},
            onDelete: (_) async {},
            onCreate: () {},
            onSync: (_) async {},
            autoSyncEnabled: false,
          ),
        ),
      ),
    );

    await tester.pumpWidget(host());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final card = tester.getRect(
      find.byKey(const ValueKey('ledger-card-surface-thai-ledger')),
    );
    for (final label in ['THB', '汇率 0.2000', '3 人共享', '已同步']) {
      final rect = tester.getRect(find.text(label));
      expect(rect.left, greaterThanOrEqualTo(card.left), reason: label);
      expect(rect.right, lessThanOrEqualTo(card.right), reason: label);
    }
    // A 304 dp card cannot keep four chips on one line: the row wraps instead
    // of spilling past the card edge.
    expect(
      tester.getTopLeft(find.text('已同步')).dy,
      greaterThan(tester.getTopLeft(find.text('THB')).dy),
    );
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(1024, 768);
    await tester.pumpWidget(host());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byKey(const ValueKey('ledger-wide-grid')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
