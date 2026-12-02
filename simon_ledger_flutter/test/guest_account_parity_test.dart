import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/database/database_service.dart';
import 'package:simon_ledger_flutter/core/di/providers.dart';
import 'package:simon_ledger_flutter/core/models/local_profile.dart';
import 'package:simon_ledger_flutter/core/network/token_store.dart';
import 'package:simon_ledger_flutter/core/preferences/theme_mode_preference.dart';
import 'package:simon_ledger_flutter/core/repositories/auth_repository.dart';
import 'package:simon_ledger_flutter/core/services/sync_overview_service.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';
import 'package:simon_ledger_flutter/features/auth/presentation/providers/auth_provider.dart';
import 'package:simon_ledger_flutter/features/auth/presentation/screens/appearance_settings_page.dart';
import 'package:simon_ledger_flutter/features/auth/presentation/screens/auth_gate_page.dart';
import 'package:simon_ledger_flutter/features/auth/presentation/widgets/account_tab.dart';

final _authTokenStateProvider = NotifierProvider<_AuthTokenState, AuthToken?>(
  _AuthTokenState.new,
);

class _AuthTokenState extends Notifier<AuthToken?> {
  @override
  AuthToken? build() => null;

  void setToken(AuthToken? token) => state = token;
}

const _profile = LocalProfile(nickname: 'Simon', avatarIcon: 'person');
const _user = AuthUser(
  uuid: 'user-1',
  nickname: 'Simon',
  email: 'simon@example.com',
);
const _overview = SyncOverview(
  ledgerPendingCount: 0,
  personPendingCount: 0,
  transactionPendingCount: 0,
  failedCount: 0,
  localOnlyLedgerCount: 0,
);

ProviderContainer _container() {
  final container = ProviderContainer(
    overrides: [
      databaseProvider.overrideWithValue(DatabaseService()),
      authTokenProvider.overrideWith(
        (ref) => ref.watch(_authTokenStateProvider),
      ),
      currentUserProvider.overrideWith((ref) async => _user),
      localProfileProvider.overrideWith((ref) async => _profile),
      syncOverviewProvider.overrideWith((ref) async => _overview),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

Widget _accountApp(ProviderContainer container) {
  return UncontrolledProviderScope(
    container: container,
    child: Consumer(
      builder: (context, ref, child) {
        return MaterialApp(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: ref.watch(themeModeProvider),
          home: const Scaffold(body: AccountTab()),
        );
      },
    ),
  );
}

void main() {
  testWidgets('guest account tab shares profile and appearance entry', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final container = _container();
    await tester.pumpWidget(_accountApp(container));
    await tester.pumpAndSettle();

    expect(find.text('Simon'), findsOneWidget);
    expect(find.text('本地模式'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('account-appearance-entry')),
      findsOneWidget,
    );
    expect(find.text('多端同步'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('account-appearance-entry')));
    await tester.pumpAndSettle();
    expect(find.byType(AppearanceSettingsPage), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('appearance-mode-dark')));
    await tester.pumpAndSettle();
    expect(container.read(themeModeProvider), ThemeMode.dark);
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(themeModePreferenceKey), 'dark');

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('account-appearance-entry')),
      findsOneWidget,
    );
  });

  testWidgets('theme survives signing in and signing out', (tester) async {
    SharedPreferences.setMockInitialValues({themeModePreferenceKey: 'dark'});
    final container = _container();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: Consumer(
          builder: (context, ref, child) {
            return MaterialApp(
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              themeMode: ref.watch(themeModeProvider),
              home: const Scaffold(body: AccountTab()),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(container.read(themeModeProvider), ThemeMode.dark);
    expect(
      find.byKey(const ValueKey('account-appearance-entry')),
      findsOneWidget,
    );
    expect(find.text('本地模式'), findsOneWidget);
    final guestEntryTop = tester
        .getTopLeft(find.byKey(const ValueKey('account-appearance-entry')))
        .dy;

    container
        .read(_authTokenStateProvider.notifier)
        .setToken(const AuthToken(name: 'satoken', value: 'token'));
    await tester.pumpAndSettle();
    expect(find.text('simon@example.com'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('account-appearance-entry')),
      findsOneWidget,
    );
    expect(
      tester
          .getTopLeft(find.byKey(const ValueKey('account-appearance-entry')))
          .dy,
      closeTo(guestEntryTop, 0.1),
    );
    expect(container.read(themeModeProvider), ThemeMode.dark);

    container.read(_authTokenStateProvider.notifier).setToken(null);
    await tester.pumpAndSettle();
    expect(find.text('本地模式'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('account-appearance-entry')),
      findsOneWidget,
    );
    expect(
      tester
          .getTopLeft(find.byKey(const ValueKey('account-appearance-entry')))
          .dy,
      closeTo(guestEntryTop, 0.1),
    );
    expect(container.read(themeModeProvider), ThemeMode.dark);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(themeModePreferenceKey), 'dark');
  });

  testWidgets('standalone auth gate stays free of appearance settings', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(DatabaseService()),
          authTokenProvider.overrideWith((ref) async => null),
          currentUserProvider.overrideWith((ref) async => null),
          localProfileProvider.overrideWith((ref) async => _profile),
        ],
        child: const MaterialApp(home: AuthGatePage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('登录后加入账本'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('account-appearance-entry')),
      findsNothing,
    );
    expect(find.text('多端同步'), findsNothing);
    expect(find.byType(AuthPanel), findsOneWidget);
  });
}
