import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/database/database_service.dart';
import 'package:simon_ledger_flutter/core/di/providers.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';
import 'package:simon_ledger_flutter/core/models/person.dart';
import 'package:simon_ledger_flutter/core/models/transaction_record.dart';
import 'package:simon_ledger_flutter/core/network/token_store.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';
import 'package:simon_ledger_flutter/core/widgets/app_inputs.dart';
import 'package:simon_ledger_flutter/features/ledgers/presentation/widgets/ledger_list_tab.dart';
import 'package:simon_ledger_flutter/features/statistics/presentation/widgets/statistics_tab.dart';
import 'package:simon_ledger_flutter/features/transactions/presentation/widgets/bookkeeping_tab.dart';
import 'package:simon_ledger_flutter/features/transactions/presentation/widgets/transaction_form_components.dart';

void main() {
  testWidgets('top selects and search fields share one pill shell', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = 'top-controls-ledger'
      ..name = '北海道秋日旅行'
      ..baseCurrencyCode = 'CNY'
      ..personUuids = ['simon'];
    await database.saveLedger(ledger);
    await database.savePerson(
      Person()
        ..uuid = 'simon'
        ..name = 'Simon'
        ..avatar = 'S',
    );

    Widget host(Widget child) => ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(database),
        authTokenProvider.overrideWith((ref) async => null),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(body: child),
      ),
    );

    // Bookkeeping top ledger selector.
    await tester.pumpWidget(host(BookkeepingTab(ledgers: [ledger])));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final bookkeepingSelect = find.byType(AppSelectField);
    expect(bookkeepingSelect, findsOneWidget);
    _expectSharedShell(tester, bookkeepingSelect);
    expect(
      find.descendant(
        of: bookkeepingSelect,
        matching: find.byIcon(Icons.menu_book_outlined),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: bookkeepingSelect,
        matching: find.byIcon(Icons.expand_more_rounded),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: bookkeepingSelect, matching: find.text('北海道秋日旅行')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: bookkeepingSelect,
        matching: find.textContaining('CNY'),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: bookkeepingSelect,
        matching: find.textContaining('本机账本'),
      ),
      findsNothing,
    );
    final bookkeepingIcon = tester.widget<Icon>(
      find.descendant(
        of: bookkeepingSelect,
        matching: find.byIcon(Icons.menu_book_outlined),
      ),
    );
    expect(
      bookkeepingIcon.color,
      Theme.of(tester.element(bookkeepingSelect)).colorScheme.onSurfaceVariant,
    );

    // Ledger list top search field.
    await tester.pumpWidget(
      host(
        LedgerListTab(
          ledgers: [ledger],
          ledgerStats: const {},
          autoSyncEnabled: false,
          onTap: (_) {},
          onEdit: (_) {},
          onShare: (_) async {},
          onDelete: (_) async {},
          onCreate: () {},
          onSync: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final ledgerSearch = find.byKey(const ValueKey('ledger-search-surface'));
    expect(ledgerSearch, findsOneWidget);
    _expectSharedShell(tester, ledgerSearch);
    expect(find.byIcon(Icons.search_rounded), findsOneWidget);

    // Statistics top ledger selector, transaction type selector and time pills.
    await tester.pumpWidget(host(StatisticsTab(ledgers: [ledger])));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final statsSelect = find.byKey(
      const ValueKey('statistics-ledger-selector'),
    );
    expect(statsSelect, findsOneWidget);
    _expectSharedShell(tester, statsSelect);
    final statsCard = tester.widget<DecoratedBox>(
      find.byKey(const ValueKey('statistics-filter-card')),
    );
    final statsCardDecoration = statsCard.decoration as BoxDecoration;
    expect(
      statsCardDecoration.color,
      Theme.of(tester.element(statsSelect)).colorScheme.surfaceContainerLowest,
    );
    expect(statsCardDecoration.borderRadius, AppBorderRadius.card);
    final statsCardRect = tester.getRect(
      find.byKey(const ValueKey('statistics-filter-card')),
    );
    final rangeLabelRect = tester.getRect(
      find.byKey(const ValueKey('statistics-range-label')),
    );
    final customDateRect = tester.getRect(
      find.byKey(const ValueKey('statistics-custom-date')),
    );
    expect(
      statsCardRect.bottom - rangeLabelRect.bottom,
      greaterThanOrEqualTo(AppSpace.lg - 0.5),
    );
    expect(
      rangeLabelRect.top - customDateRect.bottom,
      greaterThanOrEqualTo(AppSpace.md - 0.5),
    );
    expect(
      rangeLabelRect.left - statsCardRect.left,
      greaterThanOrEqualTo(AppSpace.sm - 0.5),
    );

    final typeSelector = find.byType(TransactionTypeSelector);
    expect(typeSelector, findsOneWidget);
    for (final value in [0, 1, 2]) {
      final option = find.byKey(ValueKey('transaction-type-option-$value'));
      expect(option, findsOneWidget);
      expect(tester.getSize(option).height, AppLayout.minTapTarget);
      final decoration =
          tester.widget<AnimatedContainer>(option).decoration! as BoxDecoration;
      expect(decoration.borderRadius, AppBorderRadius.pill);
    }

    for (final filter in ['week', 'month', 'year', 'all']) {
      final option = find.byKey(ValueKey('statistics-time-filter-$filter'));
      expect(option, findsOneWidget);
      expect(tester.getSize(option).height, AppLayout.minTapTarget);
      final decoration =
          tester
                  .widget<AnimatedContainer>(
                    find.descendant(
                      of: option,
                      matching: find.byType(AnimatedContainer),
                    ),
                  )
                  .decoration!
              as BoxDecoration;
      expect(decoration.borderRadius, AppBorderRadius.pill);
    }
  });

  testWidgets('bookkeeping ledger icon follows sync status colors', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final database = DatabaseService();
    final person = Person()
      ..uuid = 'simon'
      ..name = 'Simon'
      ..avatar = 'S';
    await database.savePerson(person);

    final localLedger = Ledger()
      ..uuid = 'local-ledger'
      ..name = '本机账本'
      ..baseCurrencyCode = 'CNY'
      ..personUuids = ['simon'];
    final syncedLedger = Ledger()
      ..uuid = '11111111111111111111111111111111'
      ..name = '同步账本'
      ..baseCurrencyCode = 'CNY'
      ..cloudPolicy = LedgerCloudPolicy.cloudManaged
      ..role = 'owner'
      ..personUuids = ['simon'];
    final pendingLedger = Ledger()
      ..uuid = '22222222222222222222222222222222'
      ..name = '待同步账本'
      ..baseCurrencyCode = 'CNY'
      ..cloudPolicy = LedgerCloudPolicy.cloudManaged
      ..role = 'owner'
      ..personUuids = ['simon'];
    await database.saveLedger(localLedger);
    await database.saveLedger(syncedLedger);
    await database.saveLedger(pendingLedger);
    await database.saveTransaction(
      TransactionRecord()
        ..uuid = 'pending-tx'
        ..ledgerUuid = pendingLedger.uuid
        ..type = 0
        ..amount = 12
        ..currencyCode = 'CNY'
        ..category = '餐饮'
        ..note = ''
        ..personUuids = const []
        ..createdAt = DateTime(2026, 12, 17)
        ..pendingSync = true,
    );

    Future<void> pumpLedger(Ledger ledger) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(database),
            authTokenProvider.overrideWith(
              (ref) async => const AuthToken(name: 'satoken', value: 'token'),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: BookkeepingTab(
                key: ValueKey(ledger.uuid),
                ledgers: [ledger],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    Color? iconColor() => tester
        .widget<Icon>(
          find.descendant(
            of: find.byType(AppSelectField),
            matching: find.byIcon(Icons.menu_book_outlined),
          ),
        )
        .color;

    await pumpLedger(localLedger);
    expect(
      iconColor(),
      Theme.of(
        tester.element(find.byType(BookkeepingTab)),
      ).colorScheme.onSurfaceVariant,
    );

    await pumpLedger(syncedLedger);
    final syncedContext = tester.element(find.byType(BookkeepingTab));
    expect(iconColor(), AppColors.of(syncedContext).success);

    await pumpLedger(pendingLedger);
    expect(
      iconColor(),
      Theme.of(
        tester.element(find.byType(BookkeepingTab)),
      ).colorScheme.tertiary,
    );
  });
}

void _expectSharedShell(WidgetTester tester, Finder field) {
  final colorScheme = Theme.of(tester.element(field)).colorScheme;
  expect(tester.getSize(field).height, AppLayout.minTapTarget);
  final shell = tester.widget<AnimatedContainer>(
    find.descendant(of: field, matching: find.byType(AnimatedContainer)).first,
  );
  final fill = shell.decoration! as BoxDecoration;
  final border = shell.foregroundDecoration! as BoxDecoration;
  expect(fill.color, colorScheme.surfaceContainerLowest);
  expect(fill.borderRadius, AppBorderRadius.pill);
  expect(border.borderRadius, AppBorderRadius.pill);
  final side = (border.border! as Border).top;
  expect(side.width, 1);
  expect(side.color, colorScheme.outlineVariant.withValues(alpha: 0.72));
  final badge = find.descendant(
    of: field,
    matching: find.byKey(const ValueKey('app-field-leading-badge')),
  );
  expect(badge, findsOneWidget);
  expect(
    tester.getSize(badge),
    const Size(AppLayout.fieldBadge, AppLayout.fieldBadge),
  );
  final badgeDecoration =
      tester.widget<Container>(badge).decoration! as BoxDecoration;
  expect(badgeDecoration.color, colorScheme.primaryContainer);
  expect(badgeDecoration.borderRadius, AppBorderRadius.sm);
}
