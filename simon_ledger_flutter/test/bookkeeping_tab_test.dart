import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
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
import 'package:simon_ledger_flutter/core/widgets/app_inputs.dart';
import 'package:simon_ledger_flutter/features/people_pool/presentation/providers/person_provider.dart';
import 'package:simon_ledger_flutter/features/transactions/presentation/providers/transaction_provider.dart';
import 'package:simon_ledger_flutter/features/transactions/presentation/widgets/bookkeeping_tab.dart';
import 'package:simon_ledger_flutter/features/transactions/presentation/widgets/ai_assistant_capsule.dart';
import 'package:simon_ledger_flutter/features/transactions/presentation/widgets/transaction_form_components.dart';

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
      expect(find.byType(AiAssistantCapsule), findsOneWidget);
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
      expect(find.byType(AiAssistantCapsule), findsOneWidget);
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
    expect(find.textContaining('本机'), findsNothing);
    expect(find.textContaining('CNY ·'), findsNothing);
    expect(find.byIcon(Icons.event_outlined), findsOneWidget);

    final context = tester.element(find.byType(BookkeepingTab));
    final colorScheme = Theme.of(context).colorScheme;
    final selector = find.byType(AppSelectField);
    expect(selector, findsOneWidget);
    expect(tester.widget<AppSelectField>(selector).label, '旅行账本');
    expect(tester.getSize(selector).height, AppLayout.minTapTarget);
    final shell = tester.widget<AnimatedContainer>(
      find.descendant(of: selector, matching: find.byType(AnimatedContainer)),
    );
    final decoration = shell.decoration! as BoxDecoration;
    final foreground = shell.foregroundDecoration! as BoxDecoration;
    expect(decoration.color, colorScheme.surfaceContainerLowest);
    expect(decoration.borderRadius, AppBorderRadius.pill);
    expect(
      (foreground.border! as Border).top.color,
      colorScheme.outlineVariant.withValues(alpha: 0.72),
    );
  });

  testWidgets('save bar keeps a full-width action before a ledger is chosen', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final database = DatabaseService();
    final first = await _saveLedgerFixture(database);
    final second = Ledger()
      ..uuid = 'ledger-2'
      ..name = '第二本账本'
      ..baseCurrencyCode = 'CNY';
    await database.saveLedger(second);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: BookkeepingTab(ledgers: [first, second]),
            bottomNavigationBar: const SizedBox(height: 70),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final save = find.byKey(const ValueKey('save-enabled'));
    expect(save, findsOneWidget);
    expect(
      tester.getSize(save).width,
      390 - AppTheme.pagePadding * 2,
      reason: 'the save action fills the bar before a ledger is chosen',
    );
  });

  testWidgets('save action keeps one stable button from cold start', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final database = DatabaseService();
    final ledger = await _saveLedgerFixture(database);
    final people = Completer<List<Person>>();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
          personProvider(
            includeDeleted: false,
            ledgerUuid: ledger.uuid,
          ).overrideWith(() => _PendingPeopleNotifier(people.future)),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            resizeToAvoidBottomInset: false,
            body: BookkeepingTab(ledgers: [ledger]),
            bottomNavigationBar: const SizedBox(height: 70),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final save = find.byKey(const ValueKey('save-enabled'));
    expect(save, findsOneWidget);
    expect(find.text('保存记账'), findsOneWidget);
    expect(find.text('准备中'), findsNothing);
    final coldStartRect = tester.getRect(save);
    expect(coldStartRect.width, 390 - AppTheme.pagePadding * 2);
    expect(find.byKey(const ValueKey('save-and-next')), findsNothing);

    people.complete(const <Person>[]);
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('save-enabled')), findsOneWidget);
    expect(tester.getRect(save), coldStartRect);
    expect(find.text('保存记账'), findsOneWidget);
    expect(find.byKey(const ValueKey('save-and-next')), findsNothing);
    expect(find.text('再记一笔'), findsNothing);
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
    expect(find.byKey(const ValueKey('settlement-payer-grid')), findsOneWidget);
    // Nothing is owed here, so only 已结清 shows and no recipient grid exists.
    _expectNoRecipientOptions(tester);
    expect(find.textContaining('已结清'), findsOneWidget);
  });

  testWidgets('bookkeeping accent theme keeps disabled buttons consistent', (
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

    final theme = Theme.of(tester.element(find.text('保存记账')));
    final textStyle = theme.textButtonTheme.style!;
    final outlinedStyle = theme.outlinedButtonTheme.style!;
    const enabled = <WidgetState>{};
    const disabled = <WidgetState>{WidgetState.disabled};

    expect(
      textStyle.foregroundColor!.resolve(enabled),
      theme.colorScheme.primary,
    );
    expect(
      textStyle.foregroundColor!.resolve(disabled),
      theme.colorScheme.onSurfaceVariant,
    );
    expect(
      outlinedStyle.foregroundColor!.resolve(enabled),
      theme.colorScheme.primary,
    );
    expect(
      outlinedStyle.foregroundColor!.resolve(disabled),
      theme.colorScheme.onSurfaceVariant,
    );
    expect(
      outlinedStyle.foregroundColor!.resolve(disabled)!.a,
      1,
      reason: 'disabled outlined foreground stays opaque',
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
    expect(borderRadius.topLeft.x, AppRadius.card);
    expect(borderRadius.topRight.x, AppRadius.card);
    expect(border.top.color, colorScheme.borderSubtle);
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
      expect(tester.widget<TextField>(amountInput).focusNode?.hasFocus, isTrue);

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

  testWidgets('saving transaction clears and refocuses the amount for undo', (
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
    expect(tester.testTextInput.isVisible, isTrue);
    expect(tester.widget<TextField>(amountInput).focusNode?.hasFocus, isTrue);
    expect(tester.widget<TextField>(amountInput).controller?.text, isEmpty);

    expect(find.text('撤销'), findsOneWidget);
    await tester.ensureVisible(find.text('收入'));
    await tester.pumpAndSettle();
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

  testWidgets('record-only expense saves without payer or custom split', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final database = DatabaseService();
    final ledger = await _saveLedgerFixture(database);
    await _pumpBookkeepingTab(tester, database, ledger);

    await tester.ensureVisible(find.text('朋友'));
    await tester.tap(find.text('朋友'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('个人垫付'));
    await tester.pumpAndSettle();
    expect(find.text('谁付款'), findsOneWidget);
    expect(find.text('均摊'), findsOneWidget);

    await tester.ensureVisible(find.text('纯记账'));
    await tester.tap(find.text('纯记账'));
    await tester.pumpAndSettle();

    expect(find.text('谁付款'), findsNothing);
    expect(find.text('均摊'), findsNothing);
    expect(find.text('按金额'), findsNothing);
    expect(find.text('按份数'), findsNothing);
    expect(find.text('关联成员'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('bookkeeping-amount-input')),
      '30',
    );
    await tester.ensureVisible(find.text('保存记账'));
    await tester.tap(find.text('保存记账'));
    await tester.pumpAndSettle();

    final saved = (await database.getTransactionsForLedger(ledger.uuid)).single;
    expect(saved.accountingMode, TransactionRecord.accountingModeRecordOnly);
    expect(saved.payerPersonUuid, isNull);
    expect(saved.splitMode, 'EQUAL');
    expect(saved.personShareAmounts, isNull);
    expect(saved.personShareRatios, isNull);
    expect(saved.personUuids, isNotEmpty);
    expect(saved.isRecordOnly, isTrue);
  });

  testWidgets('record-only income keeps two modes and records the income', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final database = DatabaseService();
    final ledger = await _saveLedgerFixture(database);
    await _pumpBookkeepingTab(tester, database, ledger);

    await tester.tap(find.text('收入'));
    await tester.pumpAndSettle();
    expect(find.text('共同收入'), findsOneWidget);
    expect(find.text('共同支出'), findsNothing);
    expect(find.text('个人垫付'), findsNothing);
    expect(find.text('纯记账'), findsOneWidget);

    await tester.ensureVisible(find.text('纯记账'));
    await tester.tap(find.text('纯记账'));
    await tester.pumpAndSettle();
    expect(find.text('计入总收入与分类统计，不参与成员余额、共同钱包与结清计算'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('bookkeeping-amount-input')),
      '88',
    );
    await tester.ensureVisible(find.text('保存记账'));
    await tester.tap(find.text('保存记账'));
    await tester.pumpAndSettle();

    final saved = (await database.getTransactionsForLedger(ledger.uuid)).single;
    expect(saved.type, 1);
    expect(saved.accountingMode, TransactionRecord.accountingModeRecordOnly);
    expect(saved.payerPersonUuid, isNull);
  });

  testWidgets('switching back from record-only restores payer and split', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final database = DatabaseService();
    final ledger = await _saveLedgerFixture(database);
    await _pumpBookkeepingTab(tester, database, ledger);

    await tester.ensureVisible(find.text('朋友'));
    await tester.tap(find.text('朋友'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('纯记账'));
    await tester.tap(find.text('纯记账'));
    await tester.pumpAndSettle();
    expect(find.text('关联成员'), findsOneWidget);

    await tester.tap(find.text('个人垫付'));
    await tester.pumpAndSettle();

    expect(find.text('谁付款'), findsOneWidget);
    expect(find.text('均摊'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('bookkeeping-amount-input')),
      '18',
    );
    await tester.ensureVisible(find.text('保存记账'));
    await tester.tap(find.text('保存记账'));
    await tester.pumpAndSettle();

    final saved = (await database.getTransactionsForLedger(ledger.uuid)).single;
    expect(saved.accountingMode, TransactionRecord.accountingModeSettle);
    expect(saved.payerPersonUuid, isNotNull);
    expect(saved.splitMode, 'EQUAL');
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

  testWidgets('saving clears and reveals the amount for the next entry', (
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
          home: Scaffold(
            resizeToAvoidBottomInset: false,
            body: BookkeepingTab(ledgers: [ledger]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final amountInput = find.byKey(const ValueKey('bookkeeping-amount-input'));
    await tester.enterText(amountInput, '38+15+12');
    await tester.drag(
      find
          .descendant(
            of: find.byType(BookkeepingTab),
            matching: find.byType(SingleChildScrollView),
          )
          .first,
      const Offset(0, -2000),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('保存记账'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    final saved = await database.getTransactionsForLedger(ledger.uuid);
    expect(saved, hasLength(1));
    expect(saved.single.amount, 65.00);
    expect(tester.widget<TextField>(amountInput).controller?.text, isEmpty);
    expect(tester.widget<TextField>(amountInput).focusNode?.hasFocus, isTrue);
    expect(tester.getRect(amountInput).top, greaterThanOrEqualTo(0));
    expect(tester.getRect(amountInput).bottom, lessThanOrEqualTo(844));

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
      Color headerBorderColor() {
        final shell = tester.widget<AnimatedContainer>(
          find.descendant(
            of: find.byType(AppSelectField),
            matching: find.byType(AnimatedContainer),
          ),
        );
        final foreground = shell.foregroundDecoration! as BoxDecoration;
        return (foreground.border! as Border).top.color;
      }

      expect(headerBorderColor(), colorScheme.error.withValues(alpha: 0.72));

      await tester.pump(const Duration(milliseconds: 800));

      expect(
        headerBorderColor(),
        colorScheme.outlineVariant.withValues(alpha: 0.72),
      );
      await tester.pump(const Duration(seconds: 4));
    },
  );

  testWidgets('save tray and last field stay reachable at 280dp and 1.8x', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(280, 800));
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
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.8)),
            child: child!,
          ),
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
    final saveButton = find.byKey(const ValueKey('save-enabled'));
    expect(saveButton, findsOneWidget);
    expect(tester.getSize(saveButton).height, greaterThanOrEqualTo(48));
    expect(tester.getRect(saveButton).right, lessThanOrEqualTo(280));

    final scrollable = find
        .descendant(
          of: find.byType(BookkeepingTab),
          matching: find.byType(Scrollable),
        )
        .first;
    final position = tester.state<ScrollableState>(scrollable).position;
    expect(position.maxScrollExtent, greaterThan(0));
    await tester.drag(
      find
          .descendant(
            of: find.byType(BookkeepingTab),
            matching: find.byType(SingleChildScrollView),
          )
          .first,
      const Offset(0, -2000),
    );
    await tester.pumpAndSettle();
    expect(position.pixels, closeTo(position.maxScrollExtent, 0.5));
    expect(
      tester.getBottomLeft(saveButton).dy,
      lessThanOrEqualTo(800 - 70 + 0.1),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'tapping outside inputs dismisses the keyboard and keeps the tap',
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
            theme: AppTheme.lightTheme,
            home: Scaffold(body: BookkeepingTab(ledgers: [ledger])),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('bookkeeping-amount-input')),
        '12',
      );
      expect(tester.testTextInput.isVisible, isTrue);

      await tester.tap(find.text('收入'));
      await tester.pumpAndSettle();

      expect(_saveButtonScheme(tester).primary, AppColors.light.income);
      expect(tester.testTextInput.isVisible, isFalse);
    },
  );

  testWidgets(
    'settlement defaults to the first payer without a recipient or amount',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(const Size(390, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final database = DatabaseService();
      final ledger = await _saveSettlementLedgerFixture(database);
      await _seedPairwiseSettlementDebts(database, ledger);
      await _pumpBookkeepingTab(tester, database, ledger);

      await tester.tap(find.text('结清'));
      await tester.pumpAndSettle();

      // The first payer is preselected; no recipient is chosen on entry.
      expect(
        _personGrid(tester, 'settlement-payer-grid').selectedId,
        'person-1',
      );
      expect(
        _personGrid(tester, 'settlement-recipient-grid').selectedId,
        isNull,
      );
      expect(_recipientOption('朋友'), findsOneWidget);
      expect(_recipientOption('同事'), findsOneWidget);
      expect(_recipientOption('Simon'), findsNothing);
      expect(_recipientOption('共同钱包'), findsOneWidget);

      // A full settlement has no amount field, keypad, or amount before a pick.
      expect(find.byKey(const ValueKey('settlement-amount')), findsNothing);
      expect(
        find.byKey(const ValueKey('bookkeeping-amount-input')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('bookkeeping-keypad-toggle')),
        findsNothing,
      );
      expect(find.text('确认结清'), findsOneWidget);
      expect(_confirmButton(tester).onPressed, isNull);

      await tester.tap(find.text('确认结清'));
      await tester.pumpAndSettle();
      expect(
        _settlementRecords(
          await database.getTransactionsForLedger(ledger.uuid),
        ),
        isEmpty,
      );

      // The shared wallet owns the final row and never clips its label.
      final wallet = _recipientOption('共同钱包');
      final grid = find.byKey(const ValueKey('settlement-recipient-grid'));
      final tile = find
          .ancestor(of: wallet, matching: find.byType(SizedBox))
          .first;
      expect(tester.getSize(tile).width, tester.getSize(grid).width);
      expect(
        tester.renderObject<RenderParagraph>(wallet).didExceedMaxLines,
        isFalse,
      );
      for (final name in ['朋友', '同事']) {
        expect(
          tester.getTopLeft(wallet).dy,
          greaterThan(tester.getTopLeft(_recipientOption(name)).dy),
        );
      }

      // Picking a recipient reveals the read-only full amount.
      await tester.tap(_recipientOption('朋友'));
      await tester.pumpAndSettle();
      expect(_settlementAmountText(tester), 'CNY 50.00');
      expect(
        find.byKey(const ValueKey('bookkeeping-amount-input')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('bookkeeping-keypad-toggle')),
        findsNothing,
      );
      expect(_confirmButton(tester).onPressed, isNotNull);

      // A synced expense invalidates the old quote, even by one cent.
      await database.saveTransaction(
        _settlementTransaction(
          uuid: 'synced-advance',
          ledgerUuid: ledger.uuid,
          amount: 0.01,
          payerPersonUuid: 'person-2',
          personUuids: const ['person-1'],
        ),
      );
      ProviderScope.containerOf(
        tester.element(find.byType(BookkeepingTab)),
        listen: false,
      ).invalidate(transactionProvider(ledger.uuid));
      await tester.pumpAndSettle();
      expect(_settlementAmountText(tester), isNull);
      expect(_confirmButton(tester).onPressed, isNull);
      await tester.tap(_recipientOption('朋友'));
      await tester.pumpAndSettle();
      expect(_settlementAmountText(tester), 'CNY 50.01');
    },
  );

  testWidgets('settlement saves the full amount and drops each settled debt', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final database = DatabaseService();
    final ledger = await _saveSettlementLedgerFixture(database);
    await _seedPairwiseSettlementDebts(database, ledger);
    await _pumpBookkeepingTab(tester, database, ledger);

    await tester.tap(find.text('结清'));
    await tester.pumpAndSettle();

    await tester.tap(_recipientOption('朋友'));
    await tester.pumpAndSettle();
    expect(_settlementAmountText(tester), 'CNY 50.00');
    await _confirmSettlement(tester);

    final afterFriend = _settlementRecords(
      await database.getTransactionsForLedger(ledger.uuid),
    );
    expect(afterFriend, hasLength(1));
    expect(afterFriend.single.amount, 50.00);
    expect(afterFriend.single.currencyCode, 'CNY');
    expect(afterFriend.single.category, '结清');
    expect(afterFriend.single.payerPersonUuid, 'person-1');
    expect(afterFriend.single.personUuids, ['person-2']);

    // No keyboard comes back and the settled pair leaves the grid.
    expect(tester.testTextInput.isVisible, isFalse);
    expect(
      find.byKey(const ValueKey('bookkeeping-amount-input')),
      findsNothing,
    );
    expect(_recipientOption('朋友'), findsNothing);
    expect(_recipientOption('同事'), findsOneWidget);
    expect(_settlementAmountText(tester), isNull);
    expect(_confirmButton(tester).onPressed, isNull);

    await tester.tap(_recipientOption('同事'));
    await tester.pumpAndSettle();
    expect(_settlementAmountText(tester), 'CNY 30.00');
    await _confirmSettlement(tester);

    await tester.tap(_recipientOption('共同钱包'));
    await tester.pumpAndSettle();
    expect(_settlementAmountText(tester), 'CNY 4.00');
    await _confirmSettlement(tester);

    final all = _settlementRecords(
      await database.getTransactionsForLedger(ledger.uuid),
    );
    expect(all, hasLength(3));
    final walletRecord = all
        .where((record) => record.category == '归还共同钱包')
        .toList();
    expect(walletRecord, hasLength(1));
    expect(walletRecord.single.amount, 4.00);
    expect(walletRecord.single.payerPersonUuid, 'person-1');
    expect(walletRecord.single.personUuids, isEmpty);

    // With nothing left to repay, the grid is replaced by 已结清.
    expect(find.textContaining('已结清'), findsOneWidget);
    _expectNoRecipientOptions(tester);
    expect(_settlementAmountText(tester), isNull);
    expect(_confirmButton(tester).onPressed, isNull);

    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
  });

  testWidgets('a ledger without debts shows 已结清 and cannot be saved', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final database = DatabaseService();
    final ledger = await _saveSettlementLedgerFixture(database);
    await _pumpBookkeepingTab(tester, database, ledger);

    await tester.tap(find.text('结清'));
    await tester.pumpAndSettle();

    expect(find.textContaining('已结清'), findsOneWidget);
    _expectNoRecipientOptions(tester);
    expect(_settlementAmountText(tester), isNull);
    expect(_confirmButton(tester).onPressed, isNull);

    await tester.tap(find.text('确认结清'));
    await tester.pumpAndSettle();
    expect(
      _settlementRecords(await database.getTransactionsForLedger(ledger.uuid)),
      isEmpty,
    );
  });

  testWidgets('settlement never claims 已结清 while transactions still load', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final database = DatabaseService();
    final ledger = await _saveSettlementLedgerFixture(database);
    final transactions = Completer<List<TransactionRecord>>();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
          transactionProvider(ledger.uuid).overrideWith(
            () => _PendingTransactionsNotifier(transactions.future),
          ),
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

    await tester.tap(find.text('结清'));
    await tester.pumpAndSettle();

    // Pending debts are not the same as no debts.
    expect(find.textContaining('已结清'), findsNothing);
    _expectNoRecipientOptions(tester);
    expect(_confirmButton(tester).onPressed, isNull);

    transactions.complete([
      _settlementTransaction(
        uuid: 'tx-pairwise',
        ledgerUuid: ledger.uuid,
        amount: 100,
        payerPersonUuid: 'person-2',
        personUuids: const ['person-1', 'person-2'],
      ),
    ]);
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.textContaining('已结清'), findsNothing);
    expect(
      find.byKey(const ValueKey('settlement-recipient-grid')),
      findsOneWidget,
    );
    expect(_recipientOption('朋友'), findsOneWidget);

    await tester.tap(_recipientOption('朋友'));
    await tester.pumpAndSettle();
    expect(_settlementAmountText(tester), 'CNY 50.00');
  });

  testWidgets('a single-member ledger settles the shared wallet in full', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final database = DatabaseService();
    final ledger = await _saveCnyLedgerFixture(
      database,
      personUuids: const ['person-1'],
      people: [
        Person()
          ..uuid = 'person-1'
          ..name = 'Simon'
          ..avatar = '😎'
          ..linkedUserUuid = 'user-1',
      ],
    );
    await database.saveTransaction(
      _settlementTransaction(
        uuid: 'tx-wallet',
        ledgerUuid: ledger.uuid,
        amount: 20,
        personUuids: const ['person-1'],
      ),
    );
    await _pumpBookkeepingTab(tester, database, ledger);

    await tester.tap(find.text('结清'));
    await tester.pumpAndSettle();

    expect(_personGrid(tester, 'settlement-payer-grid').selectedId, 'person-1');
    expect(_personGrid(tester, 'settlement-recipient-grid').selectedId, isNull);
    final wallet = _recipientOption('共同钱包');
    expect(wallet, findsOneWidget);
    expect(_recipientOption('Simon'), findsNothing);

    // The wallet tile still fills its own row without clipping.
    final grid = find.byKey(const ValueKey('settlement-recipient-grid'));
    final tile = find
        .ancestor(of: wallet, matching: find.byType(SizedBox))
        .first;
    expect(tester.getSize(tile).width, tester.getSize(grid).width);
    expect(
      tester.renderObject<RenderParagraph>(wallet).didExceedMaxLines,
      isFalse,
    );

    await tester.tap(wallet);
    await tester.pumpAndSettle();
    expect(_settlementAmountText(tester), 'CNY 20.00');
    expect(
      find.byKey(const ValueKey('bookkeeping-amount-input')),
      findsNothing,
    );

    await _confirmSettlement(tester);
    final saved = _settlementRecords(
      await database.getTransactionsForLedger(ledger.uuid),
    );
    expect(saved, hasLength(1));
    expect(saved.single.category, '归还共同钱包');
    expect(saved.single.amount, 20.00);
    expect(saved.single.payerPersonUuid, 'person-1');
    expect(saved.single.personUuids, isEmpty);

    expect(find.textContaining('已结清'), findsOneWidget);
    _expectNoRecipientOptions(tester);
    expect(tester.testTextInput.isVisible, isFalse);

    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
  });

  testWidgets('switching the payer only offers people they really owe', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final database = DatabaseService();
    final ledger = await _saveSettlementLedgerFixture(database);
    await _seedPairwiseSettlementDebts(database, ledger);
    await _pumpBookkeepingTab(tester, database, ledger);

    await tester.tap(find.text('结清'));
    await tester.pumpAndSettle();

    expect(_recipientOption('朋友'), findsOneWidget);
    expect(_recipientOption('同事'), findsOneWidget);
    expect(_recipientOption('共同钱包'), findsOneWidget);

    await tester.tap(_payerOption('朋友'));
    await tester.pumpAndSettle();

    expect(_personGrid(tester, 'settlement-payer-grid').selectedId, 'person-2');
    expect(_recipientOption('同事'), findsOneWidget);
    // The wallet only appears for a payer who really owes the wallet.
    expect(_recipientOption('共同钱包'), findsNothing);
    expect(_recipientOption('朋友'), findsNothing);
    expect(_recipientOption('Simon'), findsNothing);
    expect(_settlementAmountText(tester), isNull);
    expect(_confirmButton(tester).onPressed, isNull);

    await tester.tap(_recipientOption('同事'));
    await tester.pumpAndSettle();
    expect(_settlementAmountText(tester), 'CNY 10.00');

    // A payer who owes nothing gets no recipient grid and a disabled action.
    await tester.tap(_payerOption('同事'));
    await tester.pumpAndSettle();

    expect(_personGrid(tester, 'settlement-payer-grid').selectedId, 'person-3');
    expect(find.textContaining('已结清'), findsOneWidget);
    _expectNoRecipientOptions(tester);
    expect(_settlementAmountText(tester), isNull);
    expect(_confirmButton(tester).onPressed, isNull);

    // Switching back rebuilds the list from the new payer's debts.
    await tester.tap(_payerOption('朋友'));
    await tester.pumpAndSettle();
    expect(find.textContaining('已结清'), findsNothing);
    expect(_recipientOption('同事'), findsOneWidget);
    expect(_recipientOption('共同钱包'), findsNothing);
  });

  testWidgets('settlement ignores a second confirm tap while saving', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final database = DatabaseService();
    final ledger = await _saveCnyLedgerFixture(database);
    await database.saveTransaction(
      _settlementTransaction(
        uuid: 'tx-pairwise',
        ledgerUuid: ledger.uuid,
        amount: 100,
        payerPersonUuid: 'person-2',
        personUuids: const ['person-1', 'person-2'],
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          transactionRepositoryProvider.overrideWithValue(
            _SlowSaveTransactionRepository(
              LocalTransactionRepository(database),
            ),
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

    await tester.tap(find.text('结清'));
    await tester.pumpAndSettle();
    await tester.tap(_recipientOption('朋友'));
    await tester.pumpAndSettle();
    expect(_settlementAmountText(tester), 'CNY 50.00');

    final confirm = find.text('确认结清');
    await tester.tap(confirm);
    await tester.tap(confirm);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    final saved = _settlementRecords(
      await database.getTransactionsForLedger(ledger.uuid),
    );
    expect(saved, hasLength(1));
    expect(saved.single.amount, 50.00);

    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
  });

  testWidgets('category manager changes persist before the sheet is closed', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 900));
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
          home: Scaffold(body: BookkeepingTab(ledgers: [ledger])),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('category-manage')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('category-manager-add')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('category-manager-name-input')),
      '咖啡',
    );
    await tester.tap(
      find.byKey(const ValueKey('category-manager-name-confirm')),
    );
    await tester.pumpAndSettle();

    final stored = (await database.getAllLedgers()).firstWhere(
      (item) => item.uuid == ledger.uuid,
    );
    expect(stored.customCategoriesFor(0), contains('咖啡'));

    // Dismissing without "完成" must not roll the write back.
    await tester.tapAt(const Offset(195, 60));
    await tester.pumpAndSettle();
    expect(find.text('支出自定义分类'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('category-manage')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('category-manager-item-咖啡')),
      findsOneWidget,
    );

    await tester.tapAt(const Offset(195, 60));
    await tester.pumpAndSettle();
    expect(find.text('支出自定义分类'), findsNothing);
  });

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

Future<Ledger> _saveCnyLedgerFixture(
  DatabaseService database, {
  List<String> personUuids = const ['person-1', 'person-2'],
  List<Person>? people,
}) async {
  final ledger = Ledger()
    ..uuid = 'ledger-cny'
    ..name = '结算账本'
    ..baseCurrencyCode = 'CNY'
    ..personUuids = personUuids;
  await database.saveLedger(ledger);
  for (final person
      in people ??
          [
            Person()
              ..uuid = 'person-1'
              ..name = 'Simon'
              ..avatar = '😎'
              ..linkedUserUuid = 'user-1',
            Person()
              ..uuid = 'person-2'
              ..name = '朋友'
              ..avatar = '🙂',
          ]) {
    await database.savePerson(person);
  }
  return ledger;
}

TransactionRecord _settlementTransaction({
  required String uuid,
  required String ledgerUuid,
  required double amount,
  required List<String> personUuids,
  String? payerPersonUuid,
}) {
  return TransactionRecord()
    ..uuid = uuid
    ..ledgerUuid = ledgerUuid
    ..type = 0
    ..payerPersonUuid = payerPersonUuid
    ..amount = amount
    ..currencyCode = 'CNY'
    ..category = '餐饮'
    ..personUuids = personUuids
    ..note = ''
    ..createdAt = DateTime(2026, 12, 1);
}

Future<Ledger> _saveSettlementLedgerFixture(DatabaseService database) {
  return _saveCnyLedgerFixture(
    database,
    personUuids: const ['person-1', 'person-2', 'person-3'],
    people: [
      Person()
        ..uuid = 'person-1'
        ..name = 'Simon'
        ..avatar = '😎'
        ..linkedUserUuid = 'user-1',
      Person()
        ..uuid = 'person-2'
        ..name = '朋友'
        ..avatar = '🙂',
      Person()
        ..uuid = 'person-3'
        ..name = '同事'
        ..avatar = '🙂',
    ],
  );
}

/// person-1 owes 朋友 50, 同事 30, and the wallet 4. person-2 owes 同事 10,
/// while person-3 owes nobody.
Future<void> _seedPairwiseSettlementDebts(
  DatabaseService database,
  Ledger ledger,
) async {
  await database.saveTransaction(
    _settlementTransaction(
      uuid: 'tx-p1-p2',
      ledgerUuid: ledger.uuid,
      amount: 100,
      payerPersonUuid: 'person-2',
      personUuids: const ['person-1', 'person-2'],
    ),
  );
  await database.saveTransaction(
    _settlementTransaction(
      uuid: 'tx-p1-p3',
      ledgerUuid: ledger.uuid,
      amount: 60,
      payerPersonUuid: 'person-3',
      personUuids: const ['person-1', 'person-3'],
    ),
  );
  await database.saveTransaction(
    _settlementTransaction(
      uuid: 'tx-p2-p3',
      ledgerUuid: ledger.uuid,
      amount: 20,
      payerPersonUuid: 'person-3',
      personUuids: const ['person-2', 'person-3'],
    ),
  );
  await database.saveTransaction(
    _settlementTransaction(
      uuid: 'tx-wallet',
      ledgerUuid: ledger.uuid,
      amount: 4,
      personUuids: const ['person-1'],
    ),
  );
}

ColorScheme _saveButtonScheme(WidgetTester tester) {
  // The label changes with the transaction type, so anchor on the stable key.
  final saveButtonContext = tester.element(
    find.byKey(const ValueKey('save-enabled')),
  );
  return Theme.of(saveButtonContext).colorScheme;
}

AppPersonChoiceGrid _personGrid(WidgetTester tester, String key) =>
    tester.widget<AppPersonChoiceGrid>(find.byKey(ValueKey(key)));

Finder _payerOption(String name) => find.descendant(
  of: find.byKey(const ValueKey('settlement-payer-grid')),
  matching: find.text(name),
);

Finder _recipientOption(String name) => find.descendant(
  of: find.byKey(const ValueKey('settlement-recipient-grid')),
  matching: find.text(name),
);

String? _settlementAmountText(WidgetTester tester) {
  final amount = find.byKey(const ValueKey('settlement-amount'));
  if (amount.evaluate().isEmpty) return null;
  final widget = tester.widget(amount);
  return widget is Text ? widget.data : null;
}

List<AppPersonChoiceItem>? _maybeRecipientItems(WidgetTester tester) {
  final grid = find.byKey(const ValueKey('settlement-recipient-grid'));
  if (grid.evaluate().isEmpty) return null;
  return tester.widget<AppPersonChoiceGrid>(grid).items;
}

/// Accepts both "grid not built" and "grid built without any option".
void _expectNoRecipientOptions(WidgetTester tester) {
  expect(
    _maybeRecipientItems(tester) ?? const <AppPersonChoiceItem>[],
    isEmpty,
  );
}

TransactionSaveButton _confirmButton(WidgetTester tester) => tester
    .widget<TransactionSaveButton>(find.byKey(const ValueKey('save-enabled')));

Future<void> _confirmSettlement(WidgetTester tester) async {
  await tester.tap(find.text('确认结清'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 700));
}

List<TransactionRecord> _settlementRecords(List<TransactionRecord> records) =>
    records.where((record) => record.type == 2).toList();

Future<void> _pumpBookkeepingTab(
  WidgetTester tester,
  DatabaseService database,
  Ledger ledger,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(database),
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
}

class _PendingPeopleNotifier extends PersonNotifier {
  _PendingPeopleNotifier(this._people);

  final Future<List<Person>> _people;

  @override
  Future<List<Person>> build({
    bool includeDeleted = false,
    String? ledgerUuid,
  }) {
    return _people;
  }
}

class _PendingTransactionsNotifier extends TransactionNotifier {
  _PendingTransactionsNotifier(this._transactions);

  final Future<List<TransactionRecord>> _transactions;

  @override
  Future<List<TransactionRecord>> build(String ledgerUuid) {
    return _transactions;
  }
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

/// Keeps a save in flight long enough to prove the confirm action cannot be
/// triggered twice.
class _SlowSaveTransactionRepository implements TransactionRepository {
  _SlowSaveTransactionRepository(this._inner);

  final TransactionRepository _inner;

  @override
  Future<void> saveTransaction(TransactionRecord transaction) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    await _inner.saveTransaction(transaction);
  }

  @override
  Future<List<TransactionRecord>> getCachedTransactionsForLedger(
    String ledgerUuid, {
    bool includeDeleted = false,
  }) {
    return _inner.getCachedTransactionsForLedger(
      ledgerUuid,
      includeDeleted: includeDeleted,
    );
  }

  @override
  Future<List<TransactionRecord>> getTransactionsForLedger(
    String ledgerUuid, {
    bool includeDeleted = false,
  }) {
    return _inner.getTransactionsForLedger(
      ledgerUuid,
      includeDeleted: includeDeleted,
    );
  }

  @override
  Future<List<TransactionRecord>> getTransactionsForLedgers(
    List<String> ledgerUuids, {
    bool includeDeleted = false,
  }) {
    return _inner.getTransactionsForLedgers(
      ledgerUuids,
      includeDeleted: includeDeleted,
    );
  }

  @override
  Future<void> deleteTransaction(String ledgerUuid, String uuid) {
    return _inner.deleteTransaction(ledgerUuid, uuid);
  }

  @override
  Future<TransactionSyncResult> syncPendingTransactions(String ledgerUuid) {
    return _inner.syncPendingTransactions(ledgerUuid);
  }
}
