import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/database/database_service.dart';
import 'package:simon_ledger_flutter/core/di/providers.dart';
import 'package:simon_ledger_flutter/core/models/account_deletion.dart';
import 'package:simon_ledger_flutter/core/models/local_profile.dart';
import 'package:simon_ledger_flutter/core/network/token_store.dart';
import 'package:simon_ledger_flutter/core/preferences/auth_welcome_preference.dart';
import 'package:simon_ledger_flutter/core/repositories/auth_repository.dart';
import 'package:simon_ledger_flutter/core/services/sync_overview_service.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';
import 'package:simon_ledger_flutter/core/widgets/app_components.dart';
import 'package:simon_ledger_flutter/features/auth/presentation/providers/auth_provider.dart';
import 'package:simon_ledger_flutter/features/auth/presentation/widgets/account_tab.dart';

void main() {
  const overview = SyncOverview(
    ledgerPendingCount: 1,
    personPendingCount: 2,
    transactionPendingCount: 3,
    failedCount: 0,
    localOnlyLedgerCount: 1,
  );
  const failedOverview = SyncOverview(
    ledgerPendingCount: 0,
    personPendingCount: 0,
    transactionPendingCount: 1,
    failedCount: 1,
    localOnlyLedgerCount: 0,
    failures: [
      SyncFailureItem(
        type: SyncFailureType.transaction,
        title: '流水 · 餐饮',
        errorText: 'SocketException: offline',
      ),
    ],
  );
  const emptyOverview = SyncOverview(
    ledgerPendingCount: 0,
    personPendingCount: 0,
    transactionPendingCount: 0,
    failedCount: 0,
    localOnlyLedgerCount: 0,
  );

  testWidgets('sync center shows progress and disables actions while syncing', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AccountSyncCenterContent(
            overview: overview,
            syncing: true,
            onRefresh: () {},
            onSync: () {},
          ),
        ),
      ),
    );

    expect(find.text('同步中'), findsNWidgets(2));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byTooltip('刷新同步状态'), findsNothing);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
  });

  testWidgets('sync center exposes refresh and sync actions when idle', (
    tester,
  ) async {
    var syncCalls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AccountSyncCenterContent(
            overview: overview,
            syncing: false,
            onRefresh: () {},
            onSync: () => syncCalls += 1,
          ),
        ),
      ),
    );

    expect(find.byTooltip('刷新同步状态'), findsNothing);
    await tester.tap(find.text('同步'));

    expect(syncCalls, 1);
  });

  testWidgets('sync center groups status in an Apple panel', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AccountSyncCenterContent(
            overview: overview,
            syncing: false,
            onRefresh: () {},
            onSync: () {},
          ),
        ),
      ),
    );

    final context = tester.element(find.byType(AccountSyncCenterContent));
    final colorScheme = Theme.of(context).colorScheme;
    final panel = tester.widget<Container>(
      find.byKey(const ValueKey('sync-center-status-panel')),
    );
    final decoration = panel.decoration! as BoxDecoration;
    final borderRadius = decoration.borderRadius! as BorderRadius;
    final border = decoration.border! as Border;

    expect(
      decoration.color,
      colorScheme.surfaceContainerLow.withValues(alpha: 0.58),
    );
    expect(borderRadius.topLeft.x, AppRadius.md);
    expect(
      border.top.color,
      colorScheme.outlineVariant.withValues(alpha: 0.52),
    );
  });

  testWidgets('sync center keeps empty state visually quiet', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AccountSyncCenterContent(
            overview: emptyOverview,
            syncing: false,
            onRefresh: () {},
            onSync: () {},
          ),
        ),
      ),
    );

    expect(find.text('本机没有待同步数据'), findsNothing);
    expect(find.text('已同步'), findsOneWidget);
    expect(find.text('还没有同步记录'), findsOneWidget);
  });

  testWidgets('sync center exposes conflicts as a separate action', (
    tester,
  ) async {
    var openCalls = 0;
    const conflictOverview = SyncOverview(
      ledgerPendingCount: 0,
      personPendingCount: 0,
      transactionPendingCount: 0,
      failedCount: 0,
      localOnlyLedgerCount: 0,
      conflictCount: 2,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AccountSyncCenterContent(
            overview: conflictOverview,
            syncing: false,
            onRefresh: () {},
            onSync: () {},
            onOpenConflicts: () => openCalls += 1,
          ),
        ),
      ),
    );

    expect(find.text('待核对 2 条'), findsOneWidget);
    expect(find.text('处理'), findsOneWidget);
    expect(find.text('已同步'), findsOneWidget);

    await tester.tap(find.text('处理'));
    expect(openCalls, 1);
  });

  testWidgets(
    'sync center hides the conflict entry when nothing awaits review',
    (tester) async {
      const clear = SyncOverview(
        ledgerPendingCount: 1,
        personPendingCount: 0,
        transactionPendingCount: 0,
        failedCount: 0,
        localOnlyLedgerCount: 0,
      );
      const reviewable = SyncOverview(
        ledgerPendingCount: 1,
        personPendingCount: 0,
        transactionPendingCount: 0,
        failedCount: 0,
        localOnlyLedgerCount: 0,
        conflictCount: 1,
      );

      Future<double> panelHeight(SyncOverview overview) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: AccountSyncCenterContent(
                overview: overview,
                syncing: false,
                onRefresh: () {},
                onSync: () {},
                onOpenConflicts: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        return tester
            .getRect(find.byKey(const ValueKey('sync-center-status-panel')))
            .height;
      }

      final clearHeight = await panelHeight(clear);
      expect(
        find.byKey(const ValueKey('sync-center-conflict-entry')),
        findsNothing,
      );
      expect(find.textContaining('待核对'), findsNothing);

      final reviewableHeight = await panelHeight(reviewable);
      expect(
        find.byKey(const ValueKey('sync-center-conflict-entry')),
        findsOneWidget,
      );
      expect(find.text('待核对 1 条'), findsOneWidget);
      // Entry plus the gap above it: nothing is left behind when it is hidden.
      expect(reviewableHeight - clearHeight, greaterThan(30));
    },
  );

  testWidgets('sync center shows friendly failure details', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AccountSyncCenterContent(
            overview: failedOverview,
            syncing: false,
            onRefresh: () {},
            onSync: () {},
          ),
        ),
      ),
    );

    await tester.tap(find.text('失败详情'));
    await tester.pumpAndSettle();

    expect(find.text('同步失败详情'), findsOneWidget);
    expect(find.text('流水 · 餐饮'), findsOneWidget);
    expect(find.text('网络恢复后会自动重试。'), findsOneWidget);
    expect(find.textContaining('SocketException'), findsNothing);
  });

  testWidgets(
    'sync center ignores stale pending state when local queue is empty',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final database = DatabaseService();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(database),
            authTokenProvider.overrideWith(
              (ref) async => const AuthToken(name: 'satoken', value: 'token'),
            ),
            currentUserProvider.overrideWith((ref) async => null),
            syncOverviewProvider.overrideWith((ref) async => overview),
          ],
          child: const MaterialApp(home: Scaffold(body: AccountTab())),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('同步'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('暂无需要同步的数据'), findsOneWidget);
      expect(find.text('同步完成'), findsNothing);
      await tester.pump(const Duration(seconds: 2));
    },
  );

  testWidgets(
    'no import candidates leaves only the regular gap before security',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(const Size(390, 1800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(DatabaseService()),
            authTokenProvider.overrideWith(
              (ref) async => const AuthToken(name: 'satoken', value: 'token'),
            ),
            currentUserProvider.overrideWith((ref) async => null),
            syncOverviewProvider.overrideWith((ref) async => emptyOverview),
          ],
          child: const MaterialApp(home: Scaffold(body: AccountTab())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('导入到多端'), findsNothing);
      expect(
        tester.widget<AppSectionCard>(
          find.byKey(const ValueKey('account-appearance-card')),
        ),
        isA<AppSectionCard>(),
      );
      expect(
        find.ancestor(
          of: find.byKey(const ValueKey('account-security-entry')),
          matching: find.byType(AppSectionCard),
        ),
        findsOneWidget,
      );
      final invite = find.ancestor(
        of: find.text('加入账本'),
        matching: find.byType(AppSectionCard),
      );
      final security = find.byKey(const ValueKey('account-security-entry'));
      expect(
        tester.getTopLeft(security).dy - tester.getBottomLeft(invite).dy,
        closeTo(16, 1),
      );
    },
  );

  testWidgets('account profile card emphasizes nickname over account', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith(
            (ref) async => const AuthToken(name: 'satoken', value: 'token'),
          ),
          currentUserProvider.overrideWith(
            (ref) async => const AuthUser(
              uuid: 'user-1',
              nickname: 'Simon',
              email: 'simon@example.com',
            ),
          ),
          localProfileProvider.overrideWith(
            (ref) async =>
                const LocalProfile(nickname: 'Simon', avatarIcon: 'person'),
          ),
          syncOverviewProvider.overrideWith((ref) async => emptyOverview),
        ],
        child: const MaterialApp(home: Scaffold(body: AccountTab())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('账户昵称和头像'), findsNothing);
    expect(find.text('修改'), findsNothing);
    expect(find.text('Simon'), findsOneWidget);
    expect(find.text('simon@example.com'), findsOneWidget);

    final nicknameStyle = tester.widget<Text>(find.text('Simon')).style;
    final accountStyle = tester
        .widget<Text>(find.text('simon@example.com'))
        .style;
    expect(nicknameStyle?.fontSize, greaterThan(accountStyle?.fontSize ?? 0));
    expect(nicknameStyle?.fontWeight?.value, FontWeight.w600.value);
    final profileHeader = find.byKey(const ValueKey('account-profile-header'));
    expect(profileHeader, findsOneWidget);
    expect(
      find.descendant(
        of: profileHeader,
        matching: find.byIcon(Icons.chevron_right_rounded),
      ),
      findsNothing,
    );
    expect(
      find.ancestor(
        of: find.text('Simon'),
        matching: find.byType(AppSectionCard),
      ),
      findsNothing,
    );
    expect(
      tester.widget<Material>(profileHeader).color,
      AppPalette.transparent,
    );
    expect(
      tester.getTopLeft(find.byType(CircleAvatar).first).dx,
      closeTo(
        tester
            .getTopLeft(find.byKey(const ValueKey('account-appearance-card')))
            .dx,
        0.1,
      ),
    );
  });

  testWidgets('account profile header uses a transparent iOS style entry', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith(
            (ref) async => const AuthToken(name: 'satoken', value: 'token'),
          ),
          currentUserProvider.overrideWith(
            (ref) async => const AuthUser(
              uuid: 'user-1',
              nickname: 'Simon',
              email: 'simon@example.com',
            ),
          ),
          localProfileProvider.overrideWith(
            (ref) async =>
                const LocalProfile(nickname: 'Simon', avatarIcon: 'person'),
          ),
          syncOverviewProvider.overrideWith((ref) async => emptyOverview),
        ],
        child: const MaterialApp(home: Scaffold(body: AccountTab())),
      ),
    );
    await tester.pumpAndSettle();

    final profileHeader = find.byKey(const ValueKey('account-profile-header'));
    expect(profileHeader, findsOneWidget);
    expect(
      tester.widget<Material>(profileHeader).color,
      AppPalette.transparent,
    );
    expect(
      find.ancestor(
        of: find.text('Simon'),
        matching: find.byType(AppSectionCard),
      ),
      findsNothing,
    );
    final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar).first);

    expect(avatar.radius, 34);
    expect(find.byTooltip('编辑账户资料'), findsOneWidget);
  });

  testWidgets(
    'account section icons align and invite paste sits inside the field',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(const Size(390, 1800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final database = DatabaseService();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(database),
            authTokenProvider.overrideWith(
              (ref) async => const AuthToken(name: 'satoken', value: 'token'),
            ),
            currentUserProvider.overrideWith(
              (ref) async => const AuthUser(
                uuid: 'user-1',
                nickname: 'Simon',
                email: 'simon@example.com',
              ),
            ),
            localProfileProvider.overrideWith(
              (ref) async =>
                  const LocalProfile(nickname: 'Simon', avatarIcon: 'person'),
            ),
            syncOverviewProvider.overrideWith((ref) async => emptyOverview),
          ],
          child: const MaterialApp(home: Scaffold(body: AccountTab())),
        ),
      );
      await tester.pumpAndSettle();

      final syncHeader = find.ancestor(
        of: find.text('同步中心'),
        matching: find.byType(AppSectionHeader),
      );
      final syncIcon = find.descendant(
        of: syncHeader,
        matching: find.byIcon(Icons.cloud_done_outlined),
      );
      expect(syncHeader, findsOneWidget);
      expect(syncIcon, findsOneWidget);
      expect(
        tester.getRect(syncIcon).right,
        lessThanOrEqualTo(tester.getRect(find.text('同步中心')).left),
      );

      final joinHeader = find.ancestor(
        of: find.text('加入账本'),
        matching: find.byType(AppSectionHeader),
      );
      final joinIcon = find.descendant(
        of: joinHeader,
        matching: find.byIcon(Icons.menu_book_outlined),
      );
      expect(joinHeader, findsOneWidget);
      expect(joinIcon, findsOneWidget);
      expect(
        tester.getRect(joinIcon).left,
        closeTo(tester.getRect(syncIcon).left, 0.1),
      );
      expect(tester.getRect(joinIcon).width, tester.getRect(syncIcon).width);

      final field = find.byKey(const ValueKey('invite-code-field'));
      final paste = find.byKey(const ValueKey('invite-code-paste'));
      expect(field, findsOneWidget);
      expect(paste, findsOneWidget);
      expect(find.descendant(of: field, matching: paste), findsOneWidget);
      final fieldRect = tester.getRect(field);
      final pasteRect = tester.getRect(paste);
      expect(pasteRect.left, greaterThan(fieldRect.left));
      expect(pasteRect.right, lessThanOrEqualTo(fieldRect.right));
      expect(pasteRect.top, greaterThanOrEqualTo(fieldRect.top));
      expect(pasteRect.bottom, lessThanOrEqualTo(fieldRect.bottom));

      final openButton = find.byKey(const ValueKey('invite-code-open'));
      expect(openButton, findsOneWidget);
      expect(
        find.descendant(
          of: openButton,
          matching: find.byIcon(Icons.search_rounded),
        ),
        findsOneWidget,
      );
      expect(tester.getRect(openButton).top, greaterThan(fieldRect.bottom));

      await tester.binding.setSurfaceSize(const Size(280, 1800));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final narrowFieldRect = tester.getRect(field);
      final narrowPasteRect = tester.getRect(paste);
      expect(narrowPasteRect.right, lessThanOrEqualTo(narrowFieldRect.right));
      expect(narrowPasteRect.left, greaterThan(narrowFieldRect.left));
    },
  );

  testWidgets('account profile dialog uses preview first layout', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith(
            (ref) async => const AuthToken(name: 'satoken', value: 'token'),
          ),
          currentUserProvider.overrideWith(
            (ref) async => const AuthUser(
              uuid: 'user-1',
              nickname: 'Simon',
              email: 'simon@example.com',
            ),
          ),
          localProfileProvider.overrideWith(
            (ref) async =>
                const LocalProfile(nickname: 'Simon', avatarIcon: 'person'),
          ),
          syncOverviewProvider.overrideWith((ref) async => emptyOverview),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(body: AccountTab()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('编辑账户资料'));
    await tester.pumpAndSettle();

    expect(find.text('编辑资料'), findsOneWidget);
    expect(find.text('账户资料'), findsNothing);
    expect(
      find.byKey(const ValueKey('profile-dialog-avatar-preview')),
      findsOneWidget,
    );
    expect(find.text('选择头像'), findsOneWidget);
    expect(tester.widget<Text>(find.text('编辑资料')).textAlign, TextAlign.center);
    expect(tester.widget<Text>(find.text('选择头像')).textAlign, TextAlign.center);
    expect(
      find.byKey(const ValueKey('profile-avatar-page-view')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('profile-dialog-content')),
      findsOneWidget,
    );
    expect(
      tester
          .widget<SizedBox>(
            find.byKey(const ValueKey('profile-dialog-content')),
          )
          .width,
      greaterThanOrEqualTo(400),
    );
    expect(
      find.byKey(const ValueKey('profile-avatar-option-face')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('profile-avatar-option-avatar_01')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('profile-avatar-option-face')));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byKey(const ValueKey('profile-dialog-avatar-preview')),
        matching: find.text('🙂'),
      ),
      findsOneWidget,
    );
    expect(find.widgetWithText(FilledButton, '保存'), findsOneWidget);
  });

  testWidgets('password field can toggle visibility', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final database = DatabaseService();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
          localProfileProvider.overrideWith(
            (ref) async =>
                const LocalProfile(nickname: 'Simon', avatarIcon: 'person'),
          ),
          syncOverviewProvider.overrideWith((ref) async => emptyOverview),
        ],
        child: const MaterialApp(home: Scaffold(body: AccountTab())),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      tester.widget<TextField>(find.byType(TextField).last).obscureText,
      isTrue,
    );
    await tester.tap(find.byKey(const ValueKey('password-visibility-toggle')));
    await tester.pump();

    expect(
      tester.widget<TextField>(find.byType(TextField).last).obscureText,
      isFalse,
    );
    expect(find.byTooltip('隐藏密码'), findsOneWidget);
  });

  testWidgets('first login shows account welcome bottom sheet', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final database = DatabaseService();
    final authRepository = _FakeAuthRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authRepositoryProvider.overrideWithValue(authRepository),
          authTokenProvider.overrideWith((ref) async => null),
          localProfileProvider.overrideWith(
            (ref) async =>
                const LocalProfile(nickname: 'Simon', avatarIcon: 'person'),
          ),
          syncOverviewProvider.overrideWith((ref) async => emptyOverview),
        ],
        child: const MaterialApp(home: Scaffold(body: AccountTab())),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'simon@example.com');
    await tester.enterText(find.byType(TextField).last, 'password');
    await tester.tap(find.widgetWithText(FilledButton, '登录'));
    await tester.pumpAndSettle();

    expect(authRepository.loginCalls, 1);
    expect(find.text('登录成功'), findsOneWidget);
    expect(find.text('导入本地账本'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '知道了'));
    await tester.pumpAndSettle();

    expect(await AuthWelcomePreference.hasShown(null), isTrue);
  });

  testWidgets('account logout uses quiet danger action with confirmation', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final database = DatabaseService();
    final authRepository = _FakeAuthRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authRepositoryProvider.overrideWithValue(authRepository),
          authTokenProvider.overrideWith(
            (ref) async => const AuthToken(name: 'satoken', value: 'token'),
          ),
          currentUserProvider.overrideWith(
            (ref) async => const AuthUser(
              uuid: 'user-1',
              nickname: 'Simon',
              email: 'simon@example.com',
            ),
          ),
          localProfileProvider.overrideWith(
            (ref) async =>
                const LocalProfile(nickname: 'Simon', avatarIcon: 'person'),
          ),
          syncOverviewProvider.overrideWith((ref) async => emptyOverview),
        ],
        child: const MaterialApp(home: Scaffold(body: AccountTab())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('退出登录'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(find.text('账号操作'), findsNothing);
    final logoutButton = find.widgetWithText(OutlinedButton, '退出登录');
    expect(logoutButton, findsOneWidget);
    expect(
      find.ancestor(of: logoutButton, matching: find.byType(AppSectionCard)),
      findsNothing,
    );
    final logoutStyle = tester.widget<OutlinedButton>(logoutButton).style!;
    expect(logoutStyle.side?.resolve(<WidgetState>{}), BorderSide.none);

    await tester.tap(logoutButton);
    await tester.pumpAndSettle();

    expect(find.text('退出登录？'), findsOneWidget);
    expect(find.text('本机数据会保留。'), findsOneWidget);
    expect(authRepository.logoutCalls, 0);

    await tester.tap(find.widgetWithText(FilledButton, '退出登录'));
    await tester.pumpAndSettle();

    expect(authRepository.logoutCalls, 1);
  });
}

class _FakeAuthRepository implements AuthRepository {
  int logoutCalls = 0;
  int loginCalls = 0;

  @override
  Future<AuthUser> register({
    String? email,
    String? phone,
    required String password,
    required String nickname,
    String? avatar,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<AuthLoginResult> login({
    required String account,
    required String password,
  }) async {
    loginCalls += 1;
    return const AuthLoginResult(
      token: AuthToken(name: 'satoken', value: 'token'),
      user: AuthUser(
        uuid: 'user-1',
        nickname: 'Simon',
        email: 'simon@example.com',
      ),
    );
  }

  @override
  Future<AuthUser> me() {
    throw UnimplementedError();
  }

  @override
  Future<AuthUser> updateProfile({
    required String nickname,
    String? avatar,
    required int version,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<void> logout() async {
    logoutCalls += 1;
  }

  @override
  Future<void> changePassword({
    required String oldPassword,
    required String newPassword,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<AccountDeletionPreview> accountDeletionPreview() {
    throw UnimplementedError();
  }

  @override
  Future<void> deleteAccount({
    required String fingerprint,
    required String confirmUuid,
    required List<AccountDeletionSuccessor> successors,
    required String password,
  }) {
    throw UnimplementedError();
  }
}
