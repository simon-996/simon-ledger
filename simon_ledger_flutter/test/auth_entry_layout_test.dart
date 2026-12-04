import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/database/database_service.dart';
import 'package:simon_ledger_flutter/core/di/providers.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';
import 'package:simon_ledger_flutter/features/auth/presentation/screens/auth_gate_page.dart';
import 'package:simon_ledger_flutter/features/auth/presentation/widgets/account_tab.dart';

void main() {
  testWidgets('auth entry centers a 520 column with a clear header', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(900, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(DatabaseService()),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const AuthGatePage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('登录后加入账本'), findsOneWidget);
    expect(find.text('登录 Simon Ledger'), findsNothing);
    expect(find.text('登录后即可在多台设备同步账本。'), findsNothing);

    final list = find.descendant(
      of: find.byType(AuthPanel),
      matching: find.byType(ListView),
    );
    expect(list, findsOneWidget);
    final rect = tester.getRect(list);
    expect(rect.width, 520);
    expect(rect.left, moreOrLessEquals((900 - 520) / 2));

    await tester.tap(find.byKey(const ValueKey('auth-submit')));
    await tester.pumpAndSettle();
    expect(find.text('请输入邮箱或手机号'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('auth entry stays usable at 280dp and 1.8x in both themes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(DatabaseService()),
            authTokenProvider.overrideWith((ref) async => null),
          ],
          child: MaterialApp(
            theme: theme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.8)),
              child: child!,
            ),
            home: const AuthGatePage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final submit = find.byKey(const ValueKey('auth-submit'));
      expect(submit, findsOneWidget);
      expect(tester.getRect(submit).right, lessThanOrEqualTo(280));
      expect(tester.getSize(submit).height, greaterThanOrEqualTo(48));
      expect(
        find.byKey(const ValueKey('password-visibility-toggle')),
        findsOneWidget,
      );
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('请输入邮箱或手机号'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
