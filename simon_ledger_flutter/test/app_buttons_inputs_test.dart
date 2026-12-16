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

ThemeData _accentTheme(ThemeData base, Color accent) {
  return base.copyWith(
    colorScheme: base.colorScheme.copyWith(
      primary: accent,
      onPrimary: Colors.white,
    ),
  );
}

Color _composite(Color foreground, Color background) {
  final alpha = foreground.a;
  return Color.from(
    alpha: 1,
    red: foreground.r * alpha + background.r * (1 - alpha),
    green: foreground.g * alpha + background.g * (1 - alpha),
    blue: foreground.b * alpha + background.b * (1 - alpha),
  );
}

double _contrastRatio(Color first, Color second) {
  final firstLuminance = first.computeLuminance();
  final secondLuminance = second.computeLuminance();
  final lighter = firstLuminance > secondLuminance
      ? firstLuminance
      : secondLuminance;
  final darker = firstLuminance > secondLuminance
      ? secondLuminance
      : firstLuminance;
  return (lighter + 0.05) / (darker + 0.05);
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
      final style = button.style!;
      expect(style.minimumSize!.resolve({}), const Size(0, 44));
      expect(style.tapTargetSize, MaterialTapTargetSize.padded);
      expect(
        style.side!.resolve({}),
        BorderSide(color: AppColors.light.cardBorder),
      );
      expect(
        style.backgroundColor!.resolve({}),
        AppPalette.surface.withValues(alpha: 0.52),
      );
      expect(tester.getSize(find.byType(OutlinedButton)).height, 48);
      expect(find.byType(OutlinedButton), findsOneWidget);
    });

    testWidgets(
      'secondary disabled semantics hold in light, dark and accent themes',
      (tester) async {
        final themeCases = <String, ThemeData>{
          'light': AppTheme.lightTheme,
          'dark': AppTheme.darkTheme,
          'income accent': _accentTheme(
            AppTheme.lightTheme,
            AppColors.light.income,
          ),
          'expense accent': _accentTheme(
            AppTheme.lightTheme,
            AppColors.light.expense,
          ),
        };
        for (final entry in themeCases.entries) {
          final theme = entry.value;
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: Scaffold(
                body: Center(
                  child: AppButton.secondary(label: '再记一笔', onPressed: () {}),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final style = tester
              .widget<OutlinedButton>(find.byType(OutlinedButton))
              .style!;
          final disabledForeground = style.foregroundColor!.resolve({
            WidgetState.disabled,
          })!;
          final background = style.backgroundColor!.resolve({
            WidgetState.disabled,
          })!;
          expect(
            disabledForeground,
            theme.colorScheme.onSurfaceVariant,
            reason: entry.key,
          );
          expect(background.a, closeTo(0.52, 0.001), reason: entry.key);
          expect(
            style.side!.resolve({WidgetState.disabled}),
            BorderSide(
              color: AppColors.of(
                tester.element(find.byType(OutlinedButton)),
              ).cardBorder,
            ),
            reason: entry.key,
          );
          final effectiveBackground = _composite(
            background,
            theme.scaffoldBackgroundColor,
          );
          expect(
            _contrastRatio(disabledForeground, effectiveBackground),
            greaterThanOrEqualTo(4.5),
            reason: '${entry.key} disabled secondary label contrast',
          );
          expect(
            tester.getSize(find.byType(OutlinedButton)).height,
            greaterThanOrEqualTo(48),
            reason: entry.key,
          );
        }
      },
    );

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

    testWidgets('loading spinner follows the disabled label color', (
      tester,
    ) async {
      for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
        final disabledForeground = theme
            .filledButtonTheme
            .style!
            .foregroundColor!
            .resolve({WidgetState.disabled});
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: Center(
                child: AppButton.primary(
                  label: '保存记账',
                  loadingLabel: '保存中',
                  loading: true,
                  onPressed: () {},
                ),
              ),
            ),
          ),
        );
        // Let the app theme and the button's own icon theme transition finish
        // before sampling the spinner color.
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        final spinner = tester.widget<CircularProgressIndicator>(
          find.byType(CircularProgressIndicator),
        );
        expect(
          spinner.color,
          disabledForeground,
          reason: '${theme.brightness} loading spinner should match the label',
        );
      }
    });

    testWidgets('destructive loading spinner stays legible when disabled', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Center(
              child: AppButton.destructive(
                label: '删除账本',
                loadingLabel: '删除中',
                loading: true,
                onPressed: () {},
              ),
            ),
          ),
        ),
      );
      final spinner = tester.widget<CircularProgressIndicator>(
        find.byType(CircularProgressIndicator),
      );
      final disabledForeground = AppTheme
          .lightTheme
          .filledButtonTheme
          .style!
          .foregroundColor!
          .resolve({WidgetState.disabled});
      expect(spinner.color, disabledForeground);
    });

    testWidgets('accent secondary spinner matches its disabled label', (
      tester,
    ) async {
      final theme = _accentTheme(AppTheme.lightTheme, AppColors.light.expense);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Center(
              child: AppButton.secondary(
                label: '保存记账',
                loadingLabel: '保存中',
                loading: true,
                onPressed: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      final spinner = tester.widget<CircularProgressIndicator>(
        find.byType(CircularProgressIndicator),
      );
      final disabledForeground = tester
          .widget<OutlinedButton>(find.byType(OutlinedButton))
          .style!
          .foregroundColor!
          .resolve({WidgetState.disabled});
      expect(spinner.color, disabledForeground);
    });

    testWidgets('loading label replaces the resting copy without resizing', (
      tester,
    ) async {
      Widget host({required bool loading}) => _host(
        SizedBox(
          width: 240,
          child: AppButton.primary(
            label: '保存记账',
            loadingLabel: '保存中',
            loading: loading,
            onPressed: () {},
          ),
        ),
      );
      await tester.pumpWidget(host(loading: true));
      expect(find.text('保存中'), findsOneWidget);
      expect(find.text('保存记账'), findsNothing);
      final loadingSize = tester.getSize(find.byType(FilledButton));

      await tester.pumpWidget(host(loading: false));
      expect(find.text('保存记账'), findsOneWidget);
      expect(tester.getSize(find.byType(FilledButton)), loadingSize);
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

    testWidgets('icon button keeps its own 48px shape without AppTheme', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(useMaterial3: true),
          home: Scaffold(
            body: Center(
              child: AppIconButton(
                icon: Icons.tune_rounded,
                tooltip: '筛选',
                onPressed: () {},
              ),
            ),
          ),
        ),
      );
      expect(tester.getSize(find.byType(IconButton)), const Size(48, 48));
      final style = tester.widget<IconButton>(find.byType(IconButton)).style!;
      expect(style.minimumSize!.resolve({}), const Size(48, 48));
      final shape = style.shape!.resolve({})! as RoundedRectangleBorder;
      expect(shape.borderRadius, AppBorderRadius.sm);
    });

    testWidgets('selected icon button uses a composed theme fill', (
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
      final style = tester.widget<IconButton>(find.byType(IconButton)).style!;
      final background = style.backgroundColor!.resolve({})!;
      final expected = AppTheme.lightTheme.colorScheme.primaryContainer
          .withValues(alpha: 0.55);
      expect(background, expected);
      expect(tester.getSize(find.byType(IconButton)), const Size(48, 48));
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

    testWidgets('forwards controller focus keyboard length and callbacks', (
      tester,
    ) async {
      final controller = TextEditingController();
      final focusNode = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focusNode.dispose);
      String? changed;
      String? submitted;
      await tester.pumpWidget(
        _host(
          AppTextField(
            controller: controller,
            focusNode: focusNode,
            label: '邮箱',
            helperText: '用于登录',
            maxLength: 8,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.search,
            onChanged: (value) => changed = value,
            onSubmitted: (value) => submitted = value,
          ),
        ),
      );
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller, same(controller));
      expect(field.focusNode, same(focusNode));
      expect(field.maxLength, 8);
      expect(field.keyboardType, TextInputType.emailAddress);
      expect(field.textInputAction, TextInputAction.search);
      expect(field.autocorrect, isTrue);
      expect(field.enableSuggestions, isTrue);
      expect(field.decoration?.helperText, '用于登录');
      await tester.enterText(find.byType(TextField), 'a@b.c');
      expect(changed, 'a@b.c');
      field.onSubmitted?.call('a@b.c');
      expect(submitted, 'a@b.c');
    });

    testWidgets('password toggle exposes its key and follows disabled', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          AppTextField(
            obscureText: true,
            showPasswordToggle: true,
            passwordToggleKey: const ValueKey('pw-toggle'),
            enabled: false,
          ),
        ),
      );
      expect(find.byKey(const ValueKey('pw-toggle')), findsOneWidget);
      expect(
        tester
            .widget<AppIconButton>(find.byKey(const ValueKey('pw-toggle')))
            .onPressed,
        isNull,
      );
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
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
      final scheme = Theme.of(
        tester.element(find.byType(AppSearchField)),
      ).colorScheme;
      final shell = tester.widget<AnimatedContainer>(
        find.descendant(
          of: find.byType(AppSearchField),
          matching: find.byType(AnimatedContainer),
        ),
      );
      final decoration = shell.decoration! as BoxDecoration;
      final foreground = shell.foregroundDecoration! as BoxDecoration;
      expect(
        tester.getSize(find.byType(AppSearchField)).height,
        AppLayout.minTapTarget,
      );
      expect(decoration.color, scheme.surfaceContainerLowest);
      expect(decoration.borderRadius, AppBorderRadius.pill);
      expect(foreground.borderRadius, AppBorderRadius.pill);
      expect(
        (foreground.border! as Border).top.color,
        scheme.outlineVariant.withValues(alpha: 0.72),
      );
      expect(find.byIcon(Icons.search_rounded), findsOneWidget);
      expect(
        find.byKey(const ValueKey('app-field-leading-badge')),
        findsOneWidget,
      );
    });
  });

  group('AppSelectField', () {
    testWidgets('shares the search pill shell and reports taps', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 320,
            child: AppSelectField(
              label: '旅行账本',
              meta: 'CNY · 本机账本',
              leadingIcon: Icons.menu_book_outlined,
              onTap: () => taps++,
            ),
          ),
        ),
      );
      final scheme = Theme.of(
        tester.element(find.byType(AppSelectField)),
      ).colorScheme;
      final shell = tester.widget<AnimatedContainer>(
        find.descendant(
          of: find.byType(AppSelectField),
          matching: find.byType(AnimatedContainer),
        ),
      );
      final decoration = shell.decoration! as BoxDecoration;
      final foreground = shell.foregroundDecoration! as BoxDecoration;
      expect(
        tester.getSize(find.byType(AppSelectField)).height,
        AppLayout.minTapTarget,
      );
      expect(decoration.color, scheme.surfaceContainerLowest);
      expect(decoration.borderRadius, AppBorderRadius.pill);
      expect(foreground.borderRadius, AppBorderRadius.pill);
      expect(
        (foreground.border! as Border).top.color,
        scheme.outlineVariant.withValues(alpha: 0.72),
      );
      expect(find.text('旅行账本'), findsOneWidget);
      expect(find.text('CNY · 本机账本'), findsOneWidget);
      expect(find.byIcon(Icons.menu_book_outlined), findsOneWidget);
      expect(find.byIcon(Icons.expand_more_rounded), findsOneWidget);
      await tester.tap(find.byType(AppSelectField));
      expect(taps, 1);
    });

    testWidgets('keeps 48dp and hides meta when narrow', (tester) async {
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 240,
            child: AppSelectField(
              label: '一个很长的旅行账本名称',
              meta: 'CNY · 本机账本',
              leadingIcon: Icons.menu_book_outlined,
              onTap: () {},
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byType(AppSelectField)).height,
        AppLayout.minTapTarget,
      );
      expect(find.text('CNY · 本机账本'), findsNothing);
      expect(find.text('一个很长的旅行账本名称'), findsOneWidget);
    });

    testWidgets('uses the error border when highlighted', (tester) async {
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 320,
            child: AppSelectField(
              label: '点击选择一个账本',
              mutedLabel: true,
              highlighted: true,
              onTap: () {},
            ),
          ),
        ),
      );
      final scheme = Theme.of(
        tester.element(find.byType(AppSelectField)),
      ).colorScheme;
      final shell = tester.widget<AnimatedContainer>(
        find.descendant(
          of: find.byType(AppSelectField),
          matching: find.byType(AnimatedContainer),
        ),
      );
      final foreground = shell.foregroundDecoration! as BoxDecoration;
      expect(
        (foreground.border! as Border).top.color,
        scheme.error.withValues(alpha: 0.72),
      );
      expect(
        tester.widget<Text>(find.text('点击选择一个账本')).style?.color,
        scheme.onSurfaceVariant,
      );
    });
  });
}
