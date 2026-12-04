import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/di/providers.dart';
import 'package:simon_ledger_flutter/core/models/account_deletion.dart';
import 'package:simon_ledger_flutter/core/repositories/auth_repository.dart';
import 'package:simon_ledger_flutter/features/auth/presentation/providers/auth_provider.dart';
import 'package:simon_ledger_flutter/features/auth/presentation/screens/account_security_page.dart';

void main() {
  testWidgets('password dialog validates and submits the new password', (
    tester,
  ) async {
    final repository = _FakeAuthRepository(_preview());
    await tester.pumpWidget(_shell(repository: repository));
    await tester.pumpAndSettle();

    await tester.tap(find.text('修改'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('password-old-field')),
      'old-pass-123',
    );
    await tester.enterText(
      find.byKey(const ValueKey('password-new-field')),
      'short',
    );
    await tester.enterText(
      find.byKey(const ValueKey('password-confirm-field')),
      'short',
    );
    await tester.tap(find.text('确认修改'));
    await tester.pumpAndSettle();
    expect(find.text('新密码至少 8 位'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('password-new-field')),
      'new-pass-123',
    );
    await tester.enterText(
      find.byKey(const ValueKey('password-confirm-field')),
      'new-pass-456',
    );
    await tester.tap(find.text('确认修改'));
    await tester.pumpAndSettle();
    expect(find.text('两次输入的新密码不一致'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('password-confirm-field')),
      'new-pass-123',
    );
    await tester.tap(find.text('确认修改'));
    await tester.pumpAndSettle();

    expect(repository.changedOldPassword, 'old-pass-123');
    expect(repository.changedNewPassword, 'new-pass-123');
    expect(find.text('密码已更新'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('deletion page requires successors, password and confirmation', (
    tester,
  ) async {
    final repository = _FakeAuthRepository(_preview());
    await tester.pumpWidget(_shell(repository: repository));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('account-deletion-entry')));
    await tester.pumpAndSettle();

    expect(find.text('注销账号'), findsOneWidget);
    expect(find.text('注销云端账号'), findsNothing);
    final historyIcon = tester.widget<Icon>(find.byIcon(Icons.history_rounded));
    final context = tester.element(find.text('注销账号'));
    expect(historyIcon.color, Theme.of(context).colorScheme.tertiary);
    expect(find.text('这是不可撤销的操作'), findsOneWidget);
    expect(find.textContaining('需指定接手人'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('account-deletion-impact-joined')),
      findsOneWidget,
    );

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('account-deletion-submit')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    FilledButton submit() => tester.widget<FilledButton>(
      find.byKey(const ValueKey('account-deletion-submit')),
    );
    expect(submit().onPressed, isNull);

    await tester.scrollUntilVisible(
      find
          .byKey(const ValueKey('account-deletion-successor-shared-owned'))
          .first,
      -300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(
      find
          .byKey(const ValueKey('account-deletion-successor-shared-owned'))
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('小林 · lin@example.test').last);
    await tester.pumpAndSettle();
    expect(submit().onPressed, isNull);

    await tester.ensureVisible(
      find.byKey(const ValueKey('account-deletion-password')),
    );
    await tester.enterText(
      find.byKey(const ValueKey('account-deletion-password')),
      'old-pass-123',
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('account-deletion-confirm-check')),
    );
    await tester.tap(
      find.byKey(const ValueKey('account-deletion-confirm-check')),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('account-deletion-submit')),
    );
    expect(submit().onPressed, isNotNull);

    await tester.tap(find.byKey(const ValueKey('account-deletion-submit')));
    await tester.pumpAndSettle();

    expect(repository.deletedFingerprint, 'fingerprint-1');
    expect(repository.deletedPassword, 'old-pass-123');
    expect(repository.deletedSuccessors.single.ledgerUuid, 'shared-owned');
    expect(repository.deletedSuccessors.single.userUuid, 'member-2');
  });
}

Widget _shell({required _FakeAuthRepository repository}) {
  return ProviderScope(
    overrides: [
      authRepositoryProvider.overrideWithValue(repository),
      currentUserProvider.overrideWith(
        (ref) async => const AuthUser(
          uuid: 'user-1',
          nickname: 'Simon',
          email: 'simon@example.test',
        ),
      ),
    ],
    child: const MaterialApp(home: AccountSecurityPage()),
  );
}

AccountDeletionPreview _preview() {
  return const AccountDeletionPreview(
    userUuid: 'user-1',
    nickname: 'Simon',
    account: 'simon@example.test',
    fingerprint: 'fingerprint-1',
    joinedLedgers: [
      AccountDeletionLedger(
        uuid: 'joined',
        name: '朋友旅行',
        deleted: false,
        action: 'DETACH',
        successors: [],
        memberCount: 3,
        personCount: 3,
        transactionCount: 8,
        retainedMemberCount: 2,
        deletedMemberCount: 1,
        retainedPersonCount: 3,
        deletedPersonCount: 0,
        retainedTransactionCount: 8,
        deletedTransactionCount: 0,
      ),
    ],
    ownedLedgers: [
      AccountDeletionLedger(
        uuid: 'shared-owned',
        name: '川西自驾',
        deleted: false,
        action: 'TRANSFER',
        successors: [
          AccountDeletionMember(
            userUuid: 'member-2',
            nickname: '小林',
            account: 'lin@example.test',
            role: 'editor',
          ),
        ],
        memberCount: 2,
        personCount: 2,
        transactionCount: 12,
        retainedMemberCount: 1,
        deletedMemberCount: 1,
        retainedPersonCount: 2,
        deletedPersonCount: 0,
        retainedTransactionCount: 12,
        deletedTransactionCount: 0,
      ),
    ],
    summary: AccountDeletionSummary(
      ledgersToTransfer: 1,
      ledgersToDelete: 0,
      otherLedgers: 1,
      peopleToKeep: 5,
      peopleToDelete: 0,
      transactionsToKeep: 20,
      transactionsToDelete: 0,
    ),
  );
}

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository(this.preview);

  final AccountDeletionPreview preview;
  String? changedOldPassword;
  String? changedNewPassword;
  String? deletedFingerprint;
  String? deletedPassword;
  List<AccountDeletionSuccessor> deletedSuccessors = [];

  @override
  Future<void> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    changedOldPassword = oldPassword;
    changedNewPassword = newPassword;
  }

  @override
  Future<AccountDeletionPreview> accountDeletionPreview() async => preview;

  @override
  Future<void> deleteAccount({
    required String fingerprint,
    required String confirmUuid,
    required List<AccountDeletionSuccessor> successors,
    required String password,
  }) async {
    deletedFingerprint = fingerprint;
    deletedPassword = password;
    deletedSuccessors = successors;
  }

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
  }) {
    throw UnimplementedError();
  }

  @override
  Future<void> logout() {
    throw UnimplementedError();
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
}
