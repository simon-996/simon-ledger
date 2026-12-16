import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/database/database_service.dart';
import 'package:simon_ledger_flutter/core/di/providers.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';
import 'package:simon_ledger_flutter/core/models/person.dart';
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
    expect(find.text('CNY · 本机账本'), findsOneWidget);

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
