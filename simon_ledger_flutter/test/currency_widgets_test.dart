import 'package:country_flags/country_flags.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';
import 'package:simon_ledger_flutter/core/widgets/app_glass.dart';
import 'package:simon_ledger_flutter/core/widgets/currency_widgets.dart';

Widget _switcherHost({
  required List<String> currencies,
  required String selected,
  required ValueChanged<String> onChanged,
  double width = 600,
  double textScale = 1,
}) {
  return MaterialApp(
    theme: AppTheme.lightTheme,
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
      child: Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            child: AppCurrencySwitcher(
              currencies: currencies,
              selected: selected,
              onChanged: onChanged,
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('badge modes keep the flag and expose the right label', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              AppCurrencyBadge(code: 'CNY', mode: AppCurrencyBadgeMode.compact),
              AppCurrencyBadge(code: 'USD'),
              AppCurrencyBadge(
                code: 'EUR',
                mode: AppCurrencyBadgeMode.detailed,
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('CNY'), findsOneWidget);
    expect(find.text('US\$ USD'), findsOneWidget);
    expect(find.text('€ EUR · 欧元'), findsOneWidget);
    expect(find.byType(CountryFlag), findsNWidgets(3));
  });

  testWidgets('single currency renders no switcher', (tester) async {
    await tester.pumpWidget(
      _switcherHost(
        currencies: const ['CNY'],
        selected: 'CNY',
        onChanged: (_) {},
      ),
    );
    expect(find.byType(AppCurrencySwitcher), findsOneWidget);
    expect(find.byType(AppLiquidLens), findsNothing);
    expect(find.byKey(const ValueKey('currency-picker')), findsNothing);
  });

  testWidgets('two and three currencies stay inline with selectable lenses', (
    tester,
  ) async {
    var selected = 'CNY';
    await tester.pumpWidget(
      _switcherHost(
        currencies: const ['CNY', 'USD', 'EUR'],
        selected: selected,
        onChanged: (value) => selected = value,
      ),
    );
    expect(find.byType(AppLiquidLens), findsNWidgets(3));
    expect(find.byType(CountryFlag), findsNWidgets(3));
    expect(find.text('¥ CNY'), findsOneWidget);
    expect(find.text('US\$ USD'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('currency-option-EUR')));
    expect(selected, 'EUR');
    expect(find.byKey(const ValueKey('currency-picker')), findsNothing);
  });

  testWidgets('narrow text-scaled row degrades to flag plus code only', (
    tester,
  ) async {
    await tester.pumpWidget(
      _switcherHost(
        currencies: const ['CNY', 'USD', 'EUR'],
        selected: 'CNY',
        onChanged: (_) {},
        width: 276,
        textScale: 1.5,
      ),
    );
    expect(find.byType(CountryFlag), findsNWidgets(3));
    expect(find.text('CNY'), findsOneWidget);
    expect(find.text('USD'), findsOneWidget);
    expect(find.text('EUR'), findsOneWidget);
    expect(find.text('¥ CNY'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('large text keeps inline and collapsed switchers unclipped', (
    tester,
  ) async {
    for (final currencies in const [
      ['CNY', 'USD'],
      ['CNY', 'USD', 'EUR'],
      ['CNY', 'USD', 'EUR', 'JPY'],
    ]) {
      await tester.pumpWidget(
        _switcherHost(
          currencies: currencies,
          selected: 'CNY',
          onChanged: (_) {},
          width: currencies.length > 3 ? 320 : 360,
          textScale: 1.8,
        ),
      );
      await tester.pumpAndSettle();

      final switcherSize = tester.getSize(find.byType(AppCurrencySwitcher));
      expect(switcherSize.height, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
      if (currencies.length > 3) {
        expect(find.byKey(const ValueKey('currency-picker')), findsOneWidget);
      } else {
        expect(find.byType(CountryFlag), findsNWidgets(currencies.length));
      }
    }
  });

  testWidgets('more than three currencies collapse into a search trigger', (
    tester,
  ) async {
    var selected = 'CNY';
    await tester.pumpWidget(
      _switcherHost(
        currencies: const ['CNY', 'USD', 'EUR', 'JPY'],
        selected: selected,
        onChanged: (value) => selected = value,
        width: 320,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AppLiquidLens), findsNothing);
    expect(find.byKey(const ValueKey('currency-picker')), findsOneWidget);
    expect(find.text('¥ CNY'), findsOneWidget);
    expect(find.byType(CountryFlag), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('currency-picker')));
    await tester.pumpAndSettle();
    expect(find.text('选择币种'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'EUR');
    await tester.pumpAndSettle();
    expect(find.textContaining('欧元'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(CountryFlag),
      ),
      findsOneWidget,
    );
    await tester.tap(find.textContaining('欧元'));
    await tester.pumpAndSettle();
    expect(selected, 'EUR');
    expect(find.byType(BottomSheet), findsNothing);
  });
}
