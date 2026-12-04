import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/di/providers.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';
import 'package:simon_ledger_flutter/core/network/api_client.dart';
import 'package:simon_ledger_flutter/core/network/token_store.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';
import 'package:simon_ledger_flutter/core/repositories/auth_repository.dart';
import 'package:simon_ledger_flutter/core/repositories/member_repository.dart';
import 'package:simon_ledger_flutter/features/auth/presentation/providers/auth_provider.dart';
import 'package:simon_ledger_flutter/features/ledgers/presentation/screens/ledger_members_page.dart';

void main() {
  testWidgets('owner sees member roles and can change an editor role', (
    tester,
  ) async {
    final repository = _FakeMemberRepository([
      const LedgerMemberSummary(
        uuid: 'member-owner',
        userUuid: 'user-owner',
        nickname: 'Simon',
        role: 'owner',
        version: 2,
      ),
      const LedgerMemberSummary(
        uuid: 'member-editor',
        userUuid: 'user-editor',
        nickname: '小林',
        role: 'editor',
        version: 3,
      ),
    ]);
    final ledger = _ledger(role: 'owner');

    await tester.pumpWidget(
      _shell(
        ledger: ledger,
        repository: repository,
        currentUser: _user('user-owner', 'Simon'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('2 位成员'), findsOneWidget);
    expect(find.text('群主 · 我'), findsOneWidget);
    expect(find.text('可记账'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('member-menu-member-owner')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('member-menu-member-editor')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('member-menu-member-editor')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('设为管理员'));
    await tester.pumpAndSettle();

    expect(repository.updatedRole, 'admin');
    expect(repository.updatedMemberUuid, 'member-editor');
  });

  testWidgets('admin cannot manage another admin or transfer ownership', (
    tester,
  ) async {
    final repository = _FakeMemberRepository([
      const LedgerMemberSummary(
        uuid: 'member-owner',
        userUuid: 'user-owner',
        nickname: 'Simon',
        role: 'owner',
        version: 2,
      ),
      const LedgerMemberSummary(
        uuid: 'member-admin',
        userUuid: 'user-admin',
        nickname: '阿杰',
        role: 'admin',
        version: 2,
      ),
      const LedgerMemberSummary(
        uuid: 'member-self',
        userUuid: 'user-self',
        nickname: '我',
        role: 'admin',
        version: 2,
      ),
    ]);

    await tester.pumpWidget(
      _shell(
        ledger: _ledger(role: 'admin'),
        repository: repository,
        currentUser: _user('user-self', '我'),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('member-menu-member-admin')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('member-menu-member-self')), findsNothing);
    expect(find.text('转让群主'), findsNothing);
    expect(find.text('邀请成员加入'), findsOneWidget);
  });

  testWidgets('role badges use semantic container pairs', (tester) async {
    final repository = _FakeMemberRepository([
      const LedgerMemberSummary(
        uuid: 'member-owner',
        userUuid: 'user-owner',
        nickname: 'Simon',
        role: 'owner',
        version: 2,
      ),
      const LedgerMemberSummary(
        uuid: 'member-admin',
        userUuid: 'user-admin',
        nickname: '阿杰',
        role: 'admin',
        version: 2,
      ),
      const LedgerMemberSummary(
        uuid: 'member-editor',
        userUuid: 'user-editor',
        nickname: '小林',
        role: 'editor',
        version: 2,
      ),
      const LedgerMemberSummary(
        uuid: 'member-viewer',
        userUuid: 'user-viewer',
        nickname: '小周',
        role: 'viewer',
        version: 2,
      ),
    ]);

    await tester.pumpWidget(
      _shell(
        ledger: _ledger(role: 'owner'),
        repository: repository,
        currentUser: _user('user-owner', 'Simon'),
      ),
    );
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(LedgerMembersPage));
    final theme = Theme.of(context);
    final colors = AppColors.of(context);

    void expectBadge(String label, Color background, Color foreground) {
      final pill = tester.widget<Container>(
        find
            .ancestor(of: find.text(label), matching: find.byType(Container))
            .first,
      );
      expect(
        (pill.decoration! as BoxDecoration).color,
        background,
        reason: label,
      );
      final text = tester.widget<Text>(find.text(label));
      expect(text.style?.color, foreground, reason: label);
    }

    expectBadge(
      '群主 · 我',
      theme.colorScheme.tertiaryContainer,
      theme.colorScheme.onTertiaryContainer,
    );
    expectBadge(
      '管理员',
      theme.colorScheme.primaryContainer,
      theme.colorScheme.onPrimaryContainer,
    );
    expectBadge('可记账', colors.successContainer, colors.onSuccessContainer);
    expectBadge(
      '仅查看',
      theme.colorScheme.surfaceContainerHighest,
      theme.colorScheme.onSurfaceVariant,
    );
  });
}

Widget _shell({
  required Ledger ledger,
  required _FakeMemberRepository repository,
  required AuthUser currentUser,
}) {
  return ProviderScope(
    overrides: [
      memberRepositoryProvider.overrideWithValue(repository),
      currentUserProvider.overrideWith((ref) async => currentUser),
    ],
    child: MaterialApp(home: LedgerMembersPage(ledger: ledger)),
  );
}

Ledger _ledger({required String role}) {
  return Ledger()
    ..uuid = '00000000000000000000000012345678'
    ..name = '旅行账本'
    ..baseCurrencyCode = 'CNY'
    ..role = role
    ..version = 7;
}

AuthUser _user(String uuid, String nickname) {
  return AuthUser(uuid: uuid, nickname: nickname);
}

class _FakeMemberRepository extends MemberRepository {
  _FakeMemberRepository(this.members)
    : super(ApiClient(tokenStore: TokenStore()));

  final List<LedgerMemberSummary> members;
  String? updatedMemberUuid;
  String? updatedRole;

  @override
  Future<List<LedgerMemberSummary>> list(String ledgerUuid) async {
    return List<LedgerMemberSummary>.of(members);
  }

  @override
  Future<LedgerMemberSummary> updateRole(
    String ledgerUuid,
    String memberUuid, {
    required String role,
    required int version,
  }) async {
    updatedMemberUuid = memberUuid;
    updatedRole = role;
    final index = members.indexWhere((member) => member.uuid == memberUuid);
    final updated = LedgerMemberSummary(
      uuid: members[index].uuid,
      userUuid: members[index].userUuid,
      nickname: members[index].nickname,
      avatar: members[index].avatar,
      role: role,
      version: version + 1,
    );
    members[index] = updated;
    return updated;
  }
}
