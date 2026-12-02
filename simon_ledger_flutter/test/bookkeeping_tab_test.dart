import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/database/database_service.dart';
import 'package:simon_ledger_flutter/core/database/local_data_scope.dart';
import 'package:simon_ledger_flutter/core/di/providers.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';
import 'package:simon_ledger_flutter/core/models/person.dart';
import 'package:simon_ledger_flutter/core/models/transaction_record.dart';
import 'package:simon_ledger_flutter/core/network/token_store.dart';
import 'package:simon_ledger_flutter/core/repositories/transaction_repository.dart';
import 'package:simon_ledger_flutter/core/repositories/ai_bookkeeping_repository.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';
import 'package:simon_ledger_flutter/core/widgets/app_components.dart';
import 'package:simon_ledger_flutter/features/transactions/presentation/widgets/bookkeeping_tab.dart';

void main() {
  for (final refreshEvent in [
    'returning to bookkeeping',
    'app resume',
    'remounting bookkeeping',
  ]) {
    testWidgets('AI availability refreshes after $refreshEvent', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final database = DatabaseService();
      final ledger = await _saveLedgerFixture(database);
      ledger.cloudPolicy = LedgerCloudPolicy.cloudManaged;
      ledger.role = 'owner';
      await database.saveLedger(ledger);
      var isActive = true;
      var showTab = true;
      var granted = false;
      var requests = 0;
      late StateSetter updateTab;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(database),
            authTokenProvider.overrideWith((ref) async => null),
            activeLocalDataScopeProvider.overrideWithValue(
              const LocalDataScope.account('ai-test-account'),
            ),
            aiCapabilityProvider.overrideWith((ref, uuid) async {
              requests++;
              return AiCapability(
                textAvailable: granted,
                voiceAvailable: false,
              );
            }),
            aiPendingDraftsProvider.overrideWith((ref, uuid) async => []),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  updateTab = setState;
                  if (!showTab) return const SizedBox.shrink();
                  return BookkeepingTab(ledgers: [ledger], isActive: isActive);
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('AI 记账'), findsNothing);
      final initialRequests = requests;
      granted = true;
      if (refreshEvent == 'app resume') {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
      } else if (refreshEvent == 'remounting bookkeeping') {
        updateTab(() => showTab = false);
        await tester.pumpAndSettle();
        updateTab(() => showTab = true);
      } else {
        updateTab(() => isActive = false);
        await tester.pumpAndSettle();
        updateTab(() => isActive = true);
      }
      await tester.pumpAndSettle();
      expect(find.text('AI 记账'), findsOneWidget);
      expect(requests, greaterThan(initialRequests));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('bookkeeping header keeps ledger selector visually quiet', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final database = DatabaseService();
    final ledger = await _saveLedgerFixture(database);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          home: Scaffold(
            resizeToAvoidBottomInset: false,
            body: BookkeepingTab(ledgers: [ledger]),
            bottomNavigationBar: const SizedBox(height: 70),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('旅行账本'), findsOneWidget);
    expect(find.textContaining(ledger.displayCode), findsNothing);
    expect(find.textContaining('本机'), findsWidgets);
    expect(find.byIcon(Icons.event_outlined), findsOneWidget);

    final context = tester.element(find.byType(BookkeepingTab));
    final colorScheme = Theme.of(context).colorScheme;
    final headerCards = find.ancestor(
      of: find.text('旅行账本'),
      matching: find.byType(AppSectionCard),
    );
    final headerCard = tester.widget<AppSectionCard>(headerCards.first);

    expect(
      headerCard.color,
      colorScheme.surfaceContainerLow.withValues(alpha: 0.46),
    );
    expect(
      headerCard.borderColor,
      colorScheme.outlineVariant.withValues(alpha: 0.46),
    );
  });

  testWidgets('bookkeeping page accent follows transaction type', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final database = DatabaseService();
    final ledger = await _saveLedgerFixture(database);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          home: Scaffold(body: BookkeepingTab(ledgers: [ledger])),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(_saveButtonScheme(tester).primary, AppColors.light.expense);

    await tester.tap(find.text('收入'));
    await tester.pumpAndSettle();

    expect(_saveButtonScheme(tester).primary, AppColors.light.income);

    await tester.tap(find.text('结清'));
    await tester.pumpAndSettle();
    expect(_saveButtonScheme(tester).primary, AppColors.light.settlement);
    expect(
      find.byKey(const ValueKey('settlement-payer-grid')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('settlement-recipient-grid')),
      findsOneWidget,
    );
  });

  testWidgets('bookkeeping amount controls keep a light input panel', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final database = DatabaseService();
    final ledger = await _saveLedgerFixture(database);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          home: Scaffold(body: BookkeepingTab(ledgers: [ledger])),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(BookkeepingTab));
    final colorScheme = Theme.of(context).colorScheme;
    final panel = tester.widget<DecoratedBox>(
      find.byKey(const ValueKey('bookkeeping-amount-panel')),
    );
    final decoration = panel.decoration as BoxDecoration;
    final borderRadius = decoration.borderRadius! as BorderRadius;
    final border = decoration.border! as Border;

    expect(decoration.color, colorScheme.surfaceContainerLowest);
    expect(borderRadius.topLeft.x, 20);
    expect(
      border.top.color,
      colorScheme.outlineVariant.withValues(alpha: 0.45),
    );
    expect(decoration.boxShadow, isNull);
  });

  testWidgets(
    'bookkeeping amount input does not autofocus and fits the keyboard bar',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final database = DatabaseService();
      final ledger = await _saveLedgerFixture(database);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(database),
            authTokenProvider.overrideWith((ref) async => null),
          ],
          child: MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(390, 844),
                viewInsets: EdgeInsets.only(bottom: 300),
              ),
              child: Scaffold(
                resizeToAvoidBottomInset: false,
                body: BookkeepingTab(ledgers: [ledger]),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final amountInput = find.byKey(
        const ValueKey('bookkeeping-amount-input'),
      );
      expect(amountInput, findsOneWidget);
      expect(
        tester.widget<TextField>(amountInput).focusNode?.hasFocus,
        isFalse,
      );
      expect(tester.testTextInput.isVisible, isFalse);

      await tester.tap(amountInput);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(amountInput).focusNode?.hasFocus,
        isTrue,
      );

      final mediaQuery = MediaQuery.of(
        tester.element(find.byType(BookkeepingTab)),
      );
      final keyboardTop = mediaQuery.size.height - mediaQuery.viewInsets.bottom;
      final saveButtonBottom = tester
          .getBottomLeft(find.byKey(const ValueKey('save-enabled')))
          .dy;
      expect(keyboardTop - saveButtonBottom, lessThanOrEqualTo(24));
    },
  );

  testWidgets('saving transaction keeps keyboard dismissed and exposes undo', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final database = DatabaseService();
    final ledger = await _saveLedgerFixture(database);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(390, 844),
              viewInsets: EdgeInsets.only(bottom: 300),
            ),
            child: Scaffold(
              resizeToAvoidBottomInset: false,
              body: BookkeepingTab(ledgers: [ledger]),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final amountInput = find.byKey(const ValueKey('bookkeeping-amount-input'));
    await tester.enterText(amountInput, '12.50');
    expect(tester.testTextInput.isVisible, isTrue);

    await tester.tap(find.text('保存记账'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.textContaining('支出已记下'), findsOneWidget);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(tester.widget<TextField>(amountInput).autofocus, isFalse);

    expect(find.text('撤销'), findsOneWidget);
    await tester.tap(find.text('收入'));
    await tester.pumpAndSettle();
    expect(_saveButtonScheme(tester).primary, AppColors.light.income);
    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(await database.getTransactionsForLedger(ledger.uuid), isEmpty);
    expect(find.text('12.50'), findsOneWidget);
    expect(_saveButtonScheme(tester).primary, AppColors.light.expense);

    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pumpAndSettle();
  });

  testWidgets('invalid amount stays beside amount and keeps input', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    final ledger = await _saveLedgerFixture(database);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          home: Scaffold(body: BookkeepingTab(ledgers: [ledger])),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final input = find.byKey(const ValueKey('bookkeeping-amount-input'));
    await tester.enterText(input, 'NaN');
    await tester.tap(find.text('保存记账'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(input).decoration?.errorText,
      '请输入大于 0 的有效金额',
    );
    expect(tester.widget<TextField>(input).controller?.text, 'NaN');
    expect(await database.getTransactionsForLedger(ledger.uuid), isEmpty);
  });

  testWidgets('calculator expression previews and saves the evaluated amount', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    final ledger = await _saveLedgerFixture(database);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          home: Scaffold(body: BookkeepingTab(ledgers: [ledger])),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final input = find.byKey(const ValueKey('bookkeeping-amount-input'));
    await tester.enterText(input, '120+45.5*2');
    await tester.pump();
    expect(find.text('120+45.5*2 = 211.00'), findsOneWidget);

    await tester.tap(find.text('保存记账'));
    await tester.pumpAndSettle();
    final saved = await database.getTransactionsForLedger(ledger.uuid);
    expect(saved, hasLength(1));
    expect(saved.single.amount, 211.00);
    expect(tester.widget<TextField>(input).controller?.text, isEmpty);
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpAndSettle();
  });

  testWidgets('save and next keeps the bookkeeping page ready for another entry', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final database = DatabaseService();
    final ledger = await _saveLedgerFixture(database);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          home: Scaffold(body: BookkeepingTab(ledgers: [ledger])),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('bookkeeping-amount-input')),
      '38+15+12',
    );
    await tester.tap(find.byKey(const ValueKey('save-and-next')));
    await tester.pumpAndSettle();
    final saved = await database.getTransactionsForLedger(ledger.uuid);
    expect(saved, hasLength(1));
    expect(saved.single.amount, 65.00);
    expect(find.text('保存记账'), findsOneWidget);
    expect(
      tester.widget<TextField>(
        find.byKey(const ValueKey('bookkeeping-amount-input')),
      ).controller?.text,
      isEmpty,
    );
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpAndSettle();
  });

  testWidgets(
    'locally saved transaction still shows success after post-save failure',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final database = DatabaseService();
      final ledger = await _saveLedgerFixture(database);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(database),
            transactionRepositoryProvider.overrideWithValue(
              _PostSaveFailureTransactionRepository(database),
            ),
            authTokenProvider.overrideWith((ref) async => null),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              resizeToAvoidBottomInset: false,
              body: BookkeepingTab(ledgers: [ledger]),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('bookkeeping-amount-input')),
        '12.50',
      );
      await tester.tap(find.text('保存记账'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));

      final transactions = await database.getTransactionsForLedger(ledger.uuid);
      expect(transactions, hasLength(1));
      expect(find.textContaining('支出已记下'), findsOneWidget);
      expect(find.textContaining('失败'), findsNothing);

      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'saving without selected ledger highlights selector and shows notice',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final database = DatabaseService();
      final firstLedger = await _saveLedgerFixture(database);
      final secondLedger = Ledger()
        ..uuid = 'ledger-2'
        ..name = '家庭账本'
        ..baseCurrencyCode = 'CNY'
        ..personUuids = ['person-1'];
      await database.saveLedger(secondLedger);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(database),
            authTokenProvider.overrideWith((ref) async => null),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: BookkeepingTab(ledgers: [firstLedger, secondLedger]),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('点击选择一个账本'), findsOneWidget);

      await tester.tap(find.text('保存记账'));
      await tester.pump();

      expect(find.text('请先选择一个所属账本'), findsOneWidget);

      final context = tester.element(find.byType(BookkeepingTab));
      final colorScheme = Theme.of(context).colorScheme;
      AppSectionCard headerCard() {
        final headerCards = find.ancestor(
          of: find.text('点击选择一个账本'),
          matching: find.byType(AppSectionCard),
        );
        return tester.widget<AppSectionCard>(headerCards.first);
      }

      expect(
        headerCard().borderColor,
        colorScheme.error.withValues(alpha: 0.72),
      );

      await tester.pump(const Duration(milliseconds: 800));

      expect(
        headerCard().borderColor,
        colorScheme.outlineVariant.withValues(alpha: 0.46),
      );
      await tester.pump(const Duration(seconds: 4));
    },
  );

  testWidgets('viewer ledgers are hidden from bookkeeping flow', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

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
          home: Scaffold(body: BookkeepingTab(ledgers: [ledger])),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('当前没有可记账的账本'), findsOneWidget);
    expect(find.text('只读共享账本'), findsNothing);
    expect(find.text('保存记账'), findsNothing);
  });
}

Future<Ledger> _saveLedgerFixture(DatabaseService database) async {
  final ledger = Ledger()
    ..uuid = 'ledger-1'
    ..name = '旅行账本'
    ..baseCurrencyCode = 'USD'
    ..exchangeRateToCNY = 7.2
    ..personUuids = ['person-1', 'person-2'];
  await database.saveLedger(ledger);
  await database.savePerson(
    Person()
      ..uuid = 'person-1'
      ..name = 'Simon'
      ..avatar = '😎',
  );
  await database.savePerson(
    Person()
      ..uuid = 'person-2'
      ..name = '朋友'
      ..avatar = '🙂',
  );
  return ledger;
}

ColorScheme _saveButtonScheme(WidgetTester tester) {
  final saveButtonContext = tester.element(find.text('保存记账'));
  return Theme.of(saveButtonContext).colorScheme;
}

class _PostSaveFailureTransactionRepository implements TransactionRepository {
  const _PostSaveFailureTransactionRepository(this._database);

  final DatabaseService _database;

  @override
  Future<void> saveTransaction(TransactionRecord transaction) async {
    await _database.saveTransaction(transaction);
    throw StateError('post-save refresh failed');
  }

  @override
  Future<List<TransactionRecord>> getCachedTransactionsForLedger(
    String ledgerUuid, {
    bool includeDeleted = false,
  }) {
    return _database.getTransactionsForLedger(
      ledgerUuid,
      includeDeleted: includeDeleted,
    );
  }

  @override
  Future<List<TransactionRecord>> getTransactionsForLedger(
    String ledgerUuid, {
    bool includeDeleted = false,
  }) {
    return _database.getTransactionsForLedger(
      ledgerUuid,
      includeDeleted: includeDeleted,
    );
  }

  @override
  Future<List<TransactionRecord>> getTransactionsForLedgers(
    List<String> ledgerUuids, {
    bool includeDeleted = false,
  }) {
    return _database.getTransactionsForLedgers(
      ledgerUuids,
      includeDeleted: includeDeleted,
    );
  }

  @override
  Future<void> deleteTransaction(String ledgerUuid, String uuid) {
    return _database.deleteTransaction(uuid);
  }

  @override
  Future<TransactionSyncResult> syncPendingTransactions(
    String ledgerUuid,
  ) async {
    return const TransactionSyncResult(synced: 0);
  }
}
