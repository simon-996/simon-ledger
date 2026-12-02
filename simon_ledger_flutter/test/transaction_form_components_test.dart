import 'package:flutter/material.dart';
import 'package:country_flags/country_flags.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';
import 'package:simon_ledger_flutter/core/widgets/app_glass.dart';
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

  testWidgets('transaction form options use crystal lenses', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                TransactionTypeSelector(selectedType: 0, onChanged: (_) {}),
                PaymentModePanel(
                  paidByPerson: false,
                  description: '共同承担',
                  onChanged: (_) {},
                ),
                CurrencySelector(
                  currencies: const ['CNY', 'USD'],
                  selectedCurrency: 'CNY',
                  onChanged: (_) {},
                ),
                CategorySelector(
                  categories: const ['餐饮', '交通'],
                  selectedCategory: '餐饮',
                  isIncome: false,
                  onChanged: (_) {},
                ),
              ],
            ),
          ),
        ),
      ),
    );

    for (final (key, selected) in [
      (ValueKey('transaction-type-option-0'), true),
      (ValueKey('transaction-type-option-1'), false),
      (ValueKey('payment-mode-option-共同支出'), true),
      (ValueKey('payment-mode-option-个人垫付'), false),
      (ValueKey('currency-option-CNY'), true),
      (ValueKey('currency-option-USD'), false),
      (ValueKey('category-option-餐饮'), true),
      (ValueKey('category-option-交通'), false),
    ]) {
      final option = tester.widget<AppLiquidLens>(find.byKey(key));
      expect(option.selected, selected, reason: '$key');
    }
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
}
