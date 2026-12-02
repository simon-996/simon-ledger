import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';
import 'package:simon_ledger_flutter/core/widgets/app_buttons.dart';
import 'package:simon_ledger_flutter/core/widgets/app_inputs.dart';

Widget _host(Widget child, {bool disableAnimations = false}) {
  return MaterialApp(
    theme: AppTheme.lightTheme,
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: Scaffold(body: Center(child: child)),
    ),
  );
}

void main() {
  group('AppButton', () {
    testWidgets('primary uses the 48px pill contract', (tester) async {
      await tester.pumpWidget(
        _host(
          AppButton.primary(
            label: '保存',
            icon: Icons.check_rounded,
            onPressed: () {},
          ),
        ),
      );
      final size = tester.getSize(find.byType(FilledButton));
      expect(size.height, 48);
      expect(find.text('保存'), findsOneWidget);
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      final shape = tester
          .widget<FilledButton>(find.byType(FilledButton))
          .style
          ?.shape
          ?.resolve({});
      expect(shape, isNull); // theme supplies the pill shape
    });

    testWidgets('secondary keeps 44px visuals with a 48px tap target', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(AppButton.secondary(label: '再记一笔', onPressed: () {})),
      );
      final button = tester.widget<OutlinedButton>(find.byType(OutlinedButton));
      expect(button.style?.minimumSize?.resolve({}), const Size(0, 44));
      expect(button.style?.tapTargetSize, MaterialTapTargetSize.padded);
      expect(tester.getSize(find.byType(OutlinedButton)).height, 48);
      expect(find.byType(OutlinedButton), findsOneWidget);
    });

    testWidgets('destructive uses the error fill', (tester) async {
      await tester.pumpWidget(
        _host(AppButton.destructive(label: '删除', onPressed: () {})),
      );
      final style = tester
          .widget<FilledButton>(find.byType(FilledButton))
          .style!
          .backgroundColor!
          .resolve({WidgetState.pressed});
      expect(style, AppTheme.lightTheme.colorScheme.error);
    });

    testWidgets('subtle destructive avoids a red border and fills tap target', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(AppButton.subtleDestructive(label: '退出登录', onPressed: () {})),
      );
      final button = tester.widget<OutlinedButton>(find.byType(OutlinedButton));
      final side = button.style!.side?.resolve({});
      expect(side, BorderSide.none);
      final background = button.style!.backgroundColor!.resolve({});
      expect(background?.a, closeTo(0.10, 0.001));
      expect(button.style?.minimumSize?.resolve({}), const Size(0, 44));
      expect(button.style?.tapTargetSize, MaterialTapTargetSize.padded);
      expect(tester.getSize(find.byType(OutlinedButton)).height, 48);
    });

    testWidgets('compact secondary rows avoid overflow at 360px and 1.8x', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.8)),
            child: Scaffold(
              body: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: AppButton.secondary(
                        label: '保存再记一笔',
                        onPressed: () {},
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: AppButton.subtleDestructive(
                        label: '取消',
                        onPressed: () {},
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byType(OutlinedButton).first).height,
        greaterThanOrEqualTo(48),
      );
    });

    testWidgets('loading disables taps and keeps the label width', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          AppButton.primary(
            label: '保存账本',
            loading: true,
            onPressed: () => taps++,
          ),
        ),
      );
      final disabledButton = tester.widget<FilledButton>(
        find.byType(FilledButton),
      );
      expect(disabledButton.onPressed, isNull);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('保存账本'), findsOneWidget);
      await tester.tap(find.byType(AppButton), warnIfMissed: false);
      expect(taps, 0);
    });

    testWidgets('expand fills the available width', (tester) async {
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 320,
            child: AppButton.primary(
              label: '继续',
              expand: true,
              onPressed: () {},
            ),
          ),
        ),
      );
      expect(tester.getSize(find.byType(FilledButton)).width, 320);
    });

    testWidgets('icon button always exposes a tooltip and selected state', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          AppIconButton(
            icon: Icons.tune_rounded,
            tooltip: '筛选',
            selected: true,
            onPressed: () {},
          ),
        ),
      );
      expect(find.byTooltip('筛选'), findsOneWidget);
      expect(tester.getSize(find.byType(IconButton)), const Size(48, 48));
      final semantics = tester.getSemantics(find.bySemanticsLabel('筛选'));
      expect(semantics.flagsCollection.isSelected, Tristate.isTrue);
    });
  });

  group('AppTextField', () {
    testWidgets('shows an inline error and optional prefix icon', (
      tester,
    ) async {
      final controller = TextEditingController(text: '12');
      await tester.pumpWidget(
        _host(
          AppTextField(
            controller: controller,
            label: '金额',
            prefixIcon: Icons.payments_outlined,
            errorText: '请输入有效金额',
          ),
        ),
      );
      expect(find.text('请输入有效金额'), findsOneWidget);
      expect(find.byIcon(Icons.payments_outlined), findsOneWidget);
    });

    testWidgets('password toggle switches obscure state', (tester) async {
      final controller = TextEditingController(text: 'secret');
      await tester.pumpWidget(
        _host(
          AppTextField(
            controller: controller,
            obscureText: true,
            showPasswordToggle: true,
          ),
        ),
      );
      expect(find.byTooltip('显示密码'), findsOneWidget);
      await tester.tap(find.byTooltip('显示密码'));
      await tester.pump();
      expect(find.byTooltip('隐藏密码'), findsOneWidget);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.obscureText, isFalse);
    });
  });

  group('AppSearchField', () {
    testWidgets('clear action only appears for non-empty text', (tester) async {
      final controller = TextEditingController();
      await tester.pumpWidget(
        _host(AppSearchField(controller: controller, hint: '搜索账本')),
      );
      expect(find.byTooltip('清除搜索'), findsNothing);
      await tester.enterText(find.byType(TextField), '旅行');
      await tester.pump();
      expect(find.byTooltip('清除搜索'), findsOneWidget);
      await tester.tap(find.byTooltip('清除搜索'));
      await tester.pump();
      expect(controller.text, isEmpty);
      expect(find.byTooltip('清除搜索'), findsNothing);
    });

    testWidgets('renders as a filled pill with a search icon', (tester) async {
      final controller = TextEditingController();
      await tester.pumpWidget(_host(AppSearchField(controller: controller)));
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.decoration?.filled, isTrue);
      expect(field.decoration?.border, isA<OutlineInputBorder>());
      expect(find.byIcon(Icons.search_rounded), findsOneWidget);
    });
  });
}
