import 'package:country_flags/country_flags.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';
import 'package:simon_ledger_flutter/core/widgets/currency_widgets.dart';

Widget _switcherHost({
  required List<String> currencies,
  required String selected,
  required ValueChanged<String> onChanged,
  double width = 600,
  double textScale = 1,
  ThemeData? theme,
}) {
  return MaterialApp(
    theme: theme ?? AppTheme.lightTheme,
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
    expect(find.byKey(const ValueKey('currency-picker')), findsNothing);
  });

  testWidgets('two and three currencies stay inline with solid options', (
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
    expect(find.byType(CountryFlag), findsNWidgets(3));
    expect(find.text('¥ CNY'), findsOneWidget);
    expect(find.text('US\$ USD'), findsOneWidget);
    for (final code in const ['CNY', 'USD', 'EUR']) {
      expect(find.byKey(ValueKey('currency-option-$code')), findsOneWidget);
    }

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
    expect(find.byKey(const ValueKey('currency-option-CNY')), findsNothing);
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

  testWidgets('currency options and picker current item stay solid', (
    tester,
  ) async {
    for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
      await tester.pumpWidget(
        _switcherHost(
          currencies: const ['CNY', 'USD'],
          selected: 'CNY',
          onChanged: (_) {},
          theme: theme,
        ),
      );
      await tester.pumpAndSettle();
      final scheme = theme.colorScheme;
      for (final (code, selected) in [('CNY', true), ('USD', false)]) {
        final option = tester.widget<AnimatedContainer>(
          find.byKey(ValueKey('currency-option-$code')),
        );
        final decoration = option.decoration! as BoxDecoration;
        final border = decoration.border! as Border;
        final expectedBackground = selected
            ? Color.alphaBlend(
                scheme.primary.withValues(alpha: 0.10),
                scheme.surfaceContainerLowest,
              )
            : scheme.surfaceContainerLow;
        expect(
          decoration.color,
          expectedBackground,
          reason: '$code ${theme.brightness}',
        );
        expect(decoration.color!.a, 1, reason: '$code must stay opaque');
        expect(
          border.top.color,
          selected
              ? scheme.primary.withValues(alpha: 0.55)
              : scheme.outlineVariant.withValues(alpha: 0.72),
          reason: '$code ${theme.brightness} border',
        );
      }

      await tester.pumpWidget(
        _switcherHost(
          currencies: const ['CNY', 'USD', 'EUR', 'JPY'],
          selected: 'CNY',
          onChanged: (_) {},
          width: 320,
          theme: theme,
        ),
      );
      await tester.pumpAndSettle();
      final trigger = tester.widget<AnimatedContainer>(
        find
            .ancestor(
              of: find.byKey(const ValueKey('currency-picker')),
              matching: find.byType(AnimatedContainer),
            )
            .first,
      );
      final triggerDecoration = trigger.decoration! as BoxDecoration;
      expect(triggerDecoration.color!.a, 1);
      expect(
        (triggerDecoration.border! as Border).top.color,
        scheme.primary.withValues(alpha: 0.55),
      );

      await tester.tap(find.byKey(const ValueKey('currency-picker')));
      await tester.pumpAndSettle();
      final current = tester.widget<AnimatedContainer>(
        find.byKey(const ValueKey('currency-result-CNY')),
      );
      final currentDecoration = current.decoration! as BoxDecoration;
      expect(currentDecoration.color!.a, 1);
      expect(
        currentDecoration.color,
        Color.alphaBlend(
          scheme.primary.withValues(alpha: 0.10),
          scheme.surfaceContainerLowest,
        ),
      );
      expect(
        (currentDecoration.border! as Border).top.color,
        scheme.primary.withValues(alpha: 0.55),
      );
      final other = tester.widget<AnimatedContainer>(
        find.byKey(const ValueKey('currency-result-USD')),
      );
      expect(
        (other.decoration! as BoxDecoration).color,
        scheme.surfaceContainerLow,
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('currency-result-USD')));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('duplicate and unknown currency codes normalize', (tester) async {
    var selected = 'ZZZ';
    await tester.pumpWidget(
      _switcherHost(
        currencies: const ['cny', 'CNY', 'usd', 'USD'],
        selected: selected,
        onChanged: (value) => selected = value,
        width: 400,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('currency-option-CNY')), findsOneWidget);
    expect(find.byKey(const ValueKey('currency-option-USD')), findsOneWidget);
    expect(find.byType(CountryFlag), findsNWidgets(2));
    expect(find.byKey(const ValueKey('currency-picker')), findsNothing);

    await tester.pumpWidget(
      _switcherHost(
        currencies: const ['CNY', 'USD', 'EUR', 'JPY', 'usd'],
        selected: selected,
        onChanged: (_) {},
        width: 400,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('currency-picker')), findsOneWidget);
  });

  testWidgets('currency trigger stays usable at 280dp and 1.8x text', (
    tester,
  ) async {
    var selected = 'CNY';
    await tester.pumpWidget(
      _switcherHost(
        currencies: const ['CNY', 'USD', 'EUR', 'JPY'],
        selected: selected,
        onChanged: (value) => selected = value,
        width: 280,
        textScale: 1.8,
      ),
    );
    await tester.pumpAndSettle();
    final trigger = find.byKey(const ValueKey('currency-picker'));
    expect(trigger, findsOneWidget);
    expect(tester.getSize(trigger).height, greaterThanOrEqualTo(48));
    expect(tester.getSize(trigger).width, lessThanOrEqualTo(280));
    expect(tester.takeException(), isNull);

    await tester.tap(trigger);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('currency-result-EUR')));
    await tester.pumpAndSettle();
    expect(selected, 'EUR');
  });
}
