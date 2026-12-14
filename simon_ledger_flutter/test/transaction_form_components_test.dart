import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:country_flags/country_flags.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';
import 'package:simon_ledger_flutter/core/widgets/currency_widgets.dart';
import 'package:simon_ledger_flutter/features/transactions/presentation/widgets/transaction_form_components.dart';

void main() {
  testWidgets('currency search remains scrollable with a landscape keyboard', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(600, 360);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetViewInsets);
    String? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CurrencySelector(
            currencies: const ['CNY', 'USD', 'EUR', 'JPY', 'GBP'],
            selectedCurrency: 'CNY',
            onChanged: (value) => selected = value,
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('currency-picker')));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 220);
    await tester.enterText(find.byType(TextField), 'EUR');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.textContaining('欧元'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('欧元'));
    await tester.pumpAndSettle();
    expect(selected, 'EUR');
  });
  testWidgets('currency labels include symbol, ISO code and name', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              CurrencyLabel(code: 'CNY'),
              CurrencyLabel(code: 'USD'),
              CurrencyLabel(code: 'THB'),
            ],
          ),
        ),
      ),
    );
    expect(find.text('¥ CNY · 人民币'), findsOneWidget);
    expect(find.text('US\$ USD · 美元'), findsOneWidget);
    expect(find.text('฿ THB · 泰铢'), findsOneWidget);
  });

  testWidgets(
    'two currencies remain directly selectable in narrow amount row',
    (tester) async {
      var selected = 'CNY';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 160,
              child: CurrencySelector(
                currencies: const ['CNY', 'USD'],
                selectedCurrency: selected,
                onChanged: (value) => selected = value,
              ),
            ),
          ),
        ),
      );
      expect(find.byKey(const ValueKey('currency-option-USD')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('currency-option-USD')));
      expect(selected, 'USD');
      expect(find.byType(BottomSheet), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('currency search accepts symbols and closes on selection', (
    tester,
  ) async {
    String? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CurrencySelector(
            currencies: const ['CNY', 'USD', 'EUR', 'JPY', 'THB'],
            selectedCurrency: 'CNY',
            onChanged: (value) => selected = value,
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('currency-picker')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '฿');
    await tester.pumpAndSettle();
    expect(find.textContaining('泰铢'), findsOneWidget);
    await tester.tap(find.textContaining('泰铢'));
    await tester.pumpAndSettle();
    expect(selected, 'THB');
    expect(find.byType(BottomSheet), findsNothing);
  });
  for (final width in [320.0, 900.0]) {
    for (final currencies in const [
      ['CNY'],
      ['CNY', 'USD'],
      ['CNY', 'USD', 'EUR', 'GBP'],
      ['CNY', 'USD', 'EUR', 'GBP', 'JPY'],
    ]) {
      testWidgets(
        'amount and currency controls align at width $width with ${currencies.length} currencies',
        (tester) async {
          await tester.binding.setSurfaceSize(Size(width, 650));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final amountKey = GlobalKey();
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: Scaffold(
                body: TransactionResponsivePair(
                  breakpoint: 0,
                  first: SizedBox(
                    key: amountKey,
                    height: 58,
                    child: const TextField(
                      decoration: InputDecoration(labelText: '金额'),
                    ),
                  ),
                  second: CurrencySelector(
                    currencies: currencies,
                    selectedCurrency: 'CNY',
                    onChanged: (_) {},
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final amount = tester.getRect(find.byKey(amountKey));
          final selector = tester.getRect(find.byType(CurrencySelector));
          expect(selector.top, closeTo(amount.top, 0.01));
          expect(selector.bottom, closeTo(amount.bottom, 0.01));
          final visual = currencies.length == 1
              ? find.byType(AppCurrencyBadge)
              : find
                    .byKey(const ValueKey('currency-picker'))
                    .evaluate()
                    .isNotEmpty
              ? find.byKey(const ValueKey('currency-picker'))
              : find.byKey(const ValueKey('currency-option-CNY'));
          expect(tester.getCenter(visual).dy, closeTo(amount.center.dy, 0.01));
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('compact four currency selector preserves readable options', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(280, 650));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var selected = 'CNY';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CurrencySelector(
            currencies: const ['CNY', 'USD', 'EUR', 'GBP'],
            selectedCurrency: selected,
            onChanged: (value) => selected = value,
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('currency-picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('欧元'));
    await tester.pumpAndSettle();
    expect(selected, 'EUR');
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'currency flags use union and regional flags with unknown fallback',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                CurrencyLabel(code: 'EUR'),
                CurrencyLabel(code: 'HKD'),
                CurrencyLabel(code: 'MOP'),
                CurrencyLabel(code: 'TWD'),
                CurrencyLabel(code: 'ZZZ'),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widgetList<CountryFlag>(find.byType(CountryFlag))
            .map((flag) => flag.flagCode),
        ['eu', 'hk', 'mo', 'tw'],
      );
      expect(find.textContaining('ZZZ'), findsOneWidget);
      expect(find.byIcon(Icons.currency_exchange_rounded), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('one currency is an informative static label', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CurrencySelector(
            currencies: const ['CNY'],
            selectedCurrency: 'CNY',
            onChanged: (_) {},
          ),
        ),
      ),
    );
    expect(find.textContaining('人民币'), findsOneWidget);
    expect(tester.widget<CountryFlag>(find.byType(CountryFlag)).flagCode, 'cn');
    expect(find.byType(InkWell), findsNothing);
  });

  testWidgets('many currencies can be searched without horizontal scrolling', (
    tester,
  ) async {
    String selected = 'CNY';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CurrencySelector(
            currencies: const ['CNY', 'USD', 'EUR', 'JPY', 'GBP'],
            selectedCurrency: selected,
            onChanged: (value) => selected = value,
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('currency-picker')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'GBP');
    await tester.pumpAndSettle();
    final flag = find.byType(CountryFlag);
    expect(tester.widget<CountryFlag>(flag.last).flagCode, 'gb');
    expect(
      tester.getCenter(flag.last).dx,
      lessThan(tester.getCenter(find.textContaining('英镑')).dx),
    );
    await tester.tap(find.textContaining('英镑'));
    await tester.pumpAndSettle();
    expect(selected, 'GBP');
  });

  testWidgets('choice selectors share a solid selected contract', (
    tester,
  ) async {
    for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
      var paymentTaps = 0;
      var currencyTaps = 0;
      var categoryTaps = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  PaymentModePanel(
                    mode: TransactionPaymentMode.shared,
                    description: '共同承担',
                    onChanged: (_) => paymentTaps++,
                  ),
                  CurrencySelector(
                    currencies: const ['CNY', 'USD'],
                    selectedCurrency: 'CNY',
                    onChanged: (_) => currencyTaps++,
                  ),
                  CategorySelector(
                    categories: const ['餐饮', '交通'],
                    selectedCategory: '餐饮',
                    isIncome: false,
                    onChanged: (_) => categoryTaps++,
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      final scheme = theme.colorScheme;
      final accent = scheme.primary;
      final cases = <(ValueKey<String>, bool, Color)>[
        (const ValueKey('payment-mode-option-共同支出'), true, accent),
        (const ValueKey('payment-mode-option-个人垫付'), false, accent),
        (const ValueKey('currency-option-CNY'), true, accent),
        (const ValueKey('currency-option-USD'), false, accent),
        (
          const ValueKey('category-option-餐饮'),
          true,
          AppColors.of(tester.element(find.byType(CategorySelector))).expense,
        ),
        (
          const ValueKey('category-option-交通'),
          false,
          AppColors.of(tester.element(find.byType(CategorySelector))).expense,
        ),
      ];
      for (final (key, selected, caseAccent) in cases) {
        final option = tester.widget<AnimatedContainer>(find.byKey(key));
        final decoration = option.decoration! as BoxDecoration;
        final side = decoration.border! as Border;
        final expectedBackground = selected
            ? Color.alphaBlend(
                caseAccent.withValues(alpha: 0.10),
                scheme.surfaceContainerLowest,
              )
            : scheme.surfaceContainerLow;
        expect(
          decoration.color,
          expectedBackground,
          reason: '$key ${theme.brightness} background',
        );
        expect(
          decoration.color!.a,
          1,
          reason: '$key ${theme.brightness} must stay opaque',
        );
        expect(
          side.top.color,
          selected
              ? caseAccent.withValues(alpha: 0.55)
              : scheme.outlineVariant.withValues(alpha: 0.72),
          reason: '$key ${theme.brightness} border',
        );
        expect(
          side.top.width,
          selected ? 1.2 : 1,
          reason: '$key ${theme.brightness} border width',
        );
        final semantics = tester.getSemantics(find.byKey(key));
        expect(
          semantics.flagsCollection.isSelected,
          selected ? Tristate.isTrue : Tristate.isFalse,
          reason: '$key ${theme.brightness} semantics',
        );
      }

      await tester.tap(find.byKey(const ValueKey('payment-mode-option-个人垫付')));
      await tester.tap(find.byKey(const ValueKey('currency-option-USD')));
      await tester.tap(find.byKey(const ValueKey('category-option-交通')));
      await tester.pumpAndSettle();
      expect(paymentTaps, 1);
      expect(currencyTaps, 1);
      expect(categoryTaps, 1);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('transaction type options use solid selected surfaces', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: TransactionTypeSelector(selectedType: 0, onChanged: (_) {}),
        ),
      ),
    );

    final scheme = AppTheme.lightTheme.colorScheme;
    final cases = <(ValueKey<String>, bool, Color)>[
      (
        const ValueKey('transaction-type-option-0'),
        true,
        AppColors.light.expense,
      ),
      (
        const ValueKey('transaction-type-option-1'),
        false,
        AppColors.light.income,
      ),
      (
        const ValueKey('transaction-type-option-2'),
        false,
        AppColors.light.settlement,
      ),
    ];
    for (final (key, selected, accent) in cases) {
      final option = tester.widget<AnimatedContainer>(find.byKey(key));
      final decoration = option.decoration! as BoxDecoration;
      final side = decoration.border! as Border;
      expect(
        decoration.color,
        selected
            ? Color.alphaBlend(
                accent.withValues(alpha: 0.10),
                scheme.surfaceContainerLowest,
              )
            : scheme.surfaceContainerLow,
        reason: '$key background',
      );
      expect(
        side.top.color,
        selected
            ? accent.withValues(alpha: 0.55)
            : scheme.outlineVariant.withValues(alpha: 0.72),
        reason: '$key border',
      );
      final semantics = tester.getSemantics(find.byKey(key));
      expect(
        semantics.flagsCollection.isSelected,
        selected ? Tristate.isTrue : Tristate.isFalse,
        reason: '$key semantics',
      );
    }
  });

  testWidgets('save button fills loose switcher constraints in every state', (
    tester,
  ) async {
    Widget host({required bool loading}) => MaterialApp(
      theme: AppTheme.lightTheme,
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: SizedBox(
            width: 354,
            child: Stack(
              alignment: Alignment.center,
              children: [
                TransactionSaveButton(
                  key: const ValueKey('save-button'),
                  onPressed: loading ? null : () {},
                  loading: loading,
                  readyLabel: '保存记账',
                  loadingLabel: '准备中',
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.pumpWidget(host(loading: true));
    final loadingWidth = tester
        .getSize(find.byKey(const ValueKey('save-button')))
        .width;
    expect(loadingWidth, 354);

    await tester.pumpWidget(host(loading: false));
    await tester.pump();
    expect(
      tester.getSize(find.byKey(const ValueKey('save-button'))).width,
      loadingWidth,
    );
  });

  testWidgets('save spinner follows accent-theme disabled colors', (
    tester,
  ) async {
    final base = AppTheme.lightTheme;
    final scheme = base.colorScheme;
    final accentTheme = base.copyWith(
      filledButtonTheme: FilledButtonThemeData(
        style: base.filledButtonTheme.style!.copyWith(
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled)
                ? scheme.surfaceContainerHighest
                : AppColors.light.expense,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled)
                ? scheme.onSurfaceVariant
                : Colors.white,
          ),
        ),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: accentTheme,
        home: Scaffold(
          body: Center(
            child: TransactionSaveButton(
              onPressed: null,
              loading: true,
              readyLabel: '保存记账',
              loadingLabel: '准备中',
            ),
          ),
        ),
      ),
    );

    final spinner = tester.widget<CircularProgressIndicator>(
      find.byType(CircularProgressIndicator),
    );
    expect(spinner.color, scheme.onSurfaceVariant);
  });

  testWidgets('category chips pack four per row and centre the last row', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const longName = '这是一个非常非常长的自定义分类名称';
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(AppSpace.page),
            child: CategorySelector(
              categories: const ['交通', '餐饮', '购物', '娱乐', '居住', longName],
              selectedCategory: '交通',
              isIncome: false,
              onChanged: (_) {},
              onAddCategory: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final wrap = tester.getRect(
      find.descendant(
        of: find.byType(CategorySelector),
        matching: find.byType(Wrap),
      ),
    );
    final cells = [
      for (final key in [
        'category-option-交通',
        'category-option-餐饮',
        'category-option-购物',
        'category-option-娱乐',
        'category-option-居住',
        'category-option-$longName',
        'category-option-add',
      ])
        tester.getRect(find.byKey(ValueKey(key))),
    ];

    final firstRow = cells.sublist(0, 4);
    for (final rect in cells) {
      expect(rect.width, closeTo(firstRow.first.width, 0.01));
    }
    for (final rect in firstRow) {
      expect(rect.top, firstRow.first.top);
    }
    expect(firstRow.first.left, closeTo(wrap.left, 0.5));
    expect(firstRow.last.right, closeTo(wrap.right, 0.5));

    final lastRow = cells.sublist(4);
    expect(lastRow.first.top, greaterThan(firstRow.first.bottom));
    expect(
      (lastRow.first.left + lastRow.last.right) / 2,
      closeTo(wrap.center.dx, 0.5),
    );

    // A long label is clipped inside its own cell instead of widening the row.
    final longLabel = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const ValueKey('category-option-$longName')),
        matching: find.text(longName),
      ),
    );
    expect(longLabel.maxLines, 1);
    expect(longLabel.overflow, TextOverflow.ellipsis);
    expect(tester.takeException(), isNull);
  });

  testWidgets('category selector exposes a custom category action', (
    tester,
  ) async {
    var tapped = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: CategorySelector(
            categories: const ['餐饮', '交通'],
            selectedCategory: '餐饮',
            isIncome: false,
            onChanged: (_) {},
            onAddCategory: () => tapped = true,
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('category-option-add')));

    expect(tapped, isTrue);
  });

  testWidgets('custom category action stays reachable with many categories', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: CategorySelector(
            categories: const ['交通', '餐饮', '默认', '购物', '娱乐', '居住'],
            selectedCategory: '交通',
            isIncome: false,
            onChanged: (_) {},
            onAddCategory: () {},
          ),
        ),
      ),
    );

    expect(
      find.byKey(const ValueKey('category-option-add')).hitTestable(),
      findsOneWidget,
    );
  });

  testWidgets('choice controls keep a 48dp minimum tap target', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                PaymentModePanel(
                  mode: TransactionPaymentMode.shared,
                  description: '共同承担',
                  onChanged: (_) {},
                ),
                CategorySelector(
                  categories: const ['餐饮'],
                  selectedCategory: '餐饮',
                  isIncome: false,
                  onChanged: (_) {},
                  onAddCategory: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final key in [
      const ValueKey('payment-mode-option-共同支出'),
      const ValueKey('payment-mode-option-个人垫付'),
      const ValueKey('category-option-餐饮'),
      const ValueKey('category-option-add'),
    ]) {
      expect(
        tester.getSize(find.byKey(key)).height,
        greaterThanOrEqualTo(AppLayout.minTapTarget),
        reason: '$key',
      );
    }

    final addOption = tester.widget<AnimatedContainer>(
      find.byKey(const ValueKey('category-option-add')),
    );
    final addDecoration = addOption.decoration! as BoxDecoration;
    expect(addDecoration.color!.a, 1, reason: 'custom category stays opaque');
  });

  testWidgets('selectors stay usable at 280dp and 1.8x text', (tester) async {
    await tester.binding.setSurfaceSize(const Size(280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    var paymentTaps = 0;
    var currencyTaps = 0;
    var categoryTaps = 0;
    var typeTaps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.8)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpace.md),
            child: Column(
              children: [
                TransactionTypeSelector(
                  selectedType: 0,
                  onChanged: (_) => typeTaps++,
                ),
                PaymentModePanel(
                  mode: TransactionPaymentMode.shared,
                  description: '共同承担',
                  onChanged: (_) => paymentTaps++,
                ),
                CurrencySelector(
                  currencies: const ['CNY', 'USD'],
                  selectedCurrency: 'CNY',
                  onChanged: (_) => currencyTaps++,
                ),
                CategorySelector(
                  categories: const ['餐饮', '交通'],
                  selectedCategory: '餐饮',
                  isIncome: false,
                  onChanged: (_) => categoryTaps++,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    for (final key in [
      const ValueKey('transaction-type-option-1'),
      const ValueKey('payment-mode-option-个人垫付'),
      const ValueKey('currency-option-USD'),
      const ValueKey('category-option-交通'),
    ]) {
      final rect = tester.getRect(find.byKey(key));
      expect(rect.right, lessThanOrEqualTo(280), reason: '$key');
      expect(
        rect.height,
        greaterThanOrEqualTo(AppLayout.minTapTarget),
        reason: '$key',
      );
    }

    await tester.tap(find.byKey(const ValueKey('transaction-type-option-1')));
    await tester.tap(find.byKey(const ValueKey('payment-mode-option-个人垫付')));
    await tester.tap(find.byKey(const ValueKey('currency-option-USD')));
    await tester.tap(find.byKey(const ValueKey('category-option-交通')));
    await tester.pumpAndSettle();
    expect(typeTaps, 1);
    expect(paymentTaps, 1);
    expect(currencyTaps, 1);
    expect(categoryTaps, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('expense offers three modes and income only two', (tester) async {
    var mode = TransactionPaymentMode.shared;
    var income = false;
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return PaymentModePanel(
                mode: mode,
                isIncome: income,
                description: income ? '计入总收入与分类统计' : '计入总支出与分类统计',
                onChanged: (next) => setState(() => mode = next),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('共同支出'), findsOneWidget);
    expect(find.text('个人垫付'), findsOneWidget);
    expect(find.text('纯记账'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('payment-mode-option-纯记账')));
    await tester.pumpAndSettle();
    expect(mode, TransactionPaymentMode.recordOnly);

    await tester.tap(find.byKey(const ValueKey('payment-mode-option-个人垫付')));
    await tester.pumpAndSettle();
    expect(mode, TransactionPaymentMode.advance);

    update(() => income = true);
    await tester.pumpAndSettle();
    expect(find.text('共同收入'), findsOneWidget);
    expect(find.text('共同支出'), findsNothing);
    expect(find.text('个人垫付'), findsNothing);
    expect(find.text('纯记账'), findsOneWidget);
    expect(find.text('计入总收入与分类统计'), findsOneWidget);
  });
}
