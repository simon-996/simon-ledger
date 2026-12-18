import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';
import 'package:simon_ledger_flutter/core/theme/app_fonts.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';
import 'package:simon_ledger_flutter/core/widgets/app_components.dart';
import 'package:simon_ledger_flutter/features/ledgers/presentation/widgets/share_ledger_image_widget.dart';
import 'package:simon_ledger_flutter/features/transactions/presentation/widgets/transaction_form_components.dart';

void main() {
  test('AppTheme uses the Alpine Indigo semantic baseline', () {
    final theme = AppTheme.lightTheme;
    final scheme = theme.colorScheme;
    final colors = theme.extension<AppColors>()!;

    expect(AppPalette.primary, const Color(0xFF2F54EB));
    expect(AppColors.light.income, const Color(0xFF0B7A5F));
    expect(AppColors.light.expense, const Color(0xFF181B24));
    expect(AppColors.light.settlement, const Color(0xFF5B4BE0));
    expect(colors.success, const Color(0xFF15803D));
    expect(colors.info, scheme.primary);
    expect(scheme.tertiary, const Color(0xFFB45309));
    expect(scheme.error, const Color(0xFFDC2626));
    expect(AppPalette.background, const Color(0xFFF4F5F8));
    expect(AppTheme.radiusLarge, 28);
    expect(theme.scaffoldBackgroundColor, AppPalette.backdrop);
    expect(theme.appBarTheme.systemOverlayStyle, SystemUiOverlayStyle.dark);
    expect(scheme.surfaceContainerLowest, Colors.white);
    expect(scheme.surfaceContainerLow, const Color(0xFFFAFBFC));
    expect(scheme.outlineVariant, const Color(0xFFE5E8F0));
    expect(theme.cardTheme.elevation, 0);
    expect(theme.navigationBarTheme.height, 68);
    expect(
      theme.navigationBarTheme.backgroundColor,
      Colors.white.withValues(alpha: 0.84),
    );
  });

  test('AppTheme exposes the unified type, spacing and button specs', () {
    final theme = AppTheme.lightTheme;
    final textTheme = theme.textTheme;

    expect(AppTheme.contentWidthNarrow, 520);
    expect(AppTheme.contentWidthCompact, 680);
    expect(AppTheme.contentWidthWide, 840);
    expect(AppTheme.pagePadding, 18);
    expect(AppTheme.cardPadding, 16);
    expect(AppTheme.spacingSmall, 8);
    expect(AppTheme.spacingMedium, 16);
    expect(AppTheme.spacingLarge, 24);

    expect(textTheme.headlineSmall?.fontSize, 24);
    expect(textTheme.headlineSmall?.fontWeight, FontWeight.w600);
    expect(textTheme.headlineSmall?.height, 1.25);
    expect(textTheme.titleLarge?.fontSize, 20);
    expect(textTheme.titleLarge?.fontWeight, FontWeight.w600);
    expect(textTheme.titleMedium?.fontSize, 16);
    expect(textTheme.titleMedium?.fontWeight, FontWeight.w600);
    expect(textTheme.titleSmall?.fontSize, 15);
    expect(textTheme.titleSmall?.fontWeight, FontWeight.w500);
    expect(textTheme.titleSmall?.height, 1.35);
    expect(textTheme.bodyMedium?.fontSize, 15);
    expect(textTheme.bodyMedium?.fontWeight, FontWeight.w400);
    expect(textTheme.bodyMedium?.height, 1.45);
    expect(textTheme.bodySmall?.fontSize, 13);
    expect(textTheme.bodySmall?.fontWeight, FontWeight.w400);
    expect(AppTheme.transactionAmountStyle.fontSize, 16);
    expect(AppTheme.transactionAmountStyle.fontWeight, FontWeight.w600);

    final filled = theme.filledButtonTheme.style!;
    expect(filled.minimumSize!.resolve(<WidgetState>{}), const Size(0, 48));
    expect(
      (filled.shape!.resolve(<WidgetState>{})! as RoundedRectangleBorder)
          .borderRadius,
      BorderRadius.circular(999),
    );
    final outlined = theme.outlinedButtonTheme.style!;
    expect(outlined.minimumSize!.resolve(<WidgetState>{}), const Size(0, 44));
    expect(outlined.textStyle!.resolve(<WidgetState>{})!.fontSize, 14);
    final textButton = theme.textButtonTheme.style!;
    expect(
      textButton.minimumSize!.resolve(<WidgetState>{}),
      const Size(48, 48),
    );
    final iconButton = theme.iconButtonTheme.style!;
    expect(iconButton.iconSize!.resolve(<WidgetState>{}), 20);
    expect(
      iconButton.minimumSize!.resolve(<WidgetState>{}),
      const Size(48, 48),
    );

    final destructive = AppTheme.destructiveFilledButtonStyle(
      theme.colorScheme,
    );
    expect(
      destructive.backgroundColor!.resolve(<WidgetState>{}),
      theme.colorScheme.error,
    );
    expect(
      destructive.minimumSize!.resolve(<WidgetState>{}),
      const Size(0, 48),
    );
  });

  test('AppTheme keeps light and dark shapes and states aligned', () {
    for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
      final method = '${theme.brightness}';
      final filled = theme.filledButtonTheme.style!;
      final outlined = theme.outlinedButtonTheme.style!;

      expect(
        (filled.shape!.resolve(<WidgetState>{})! as RoundedRectangleBorder)
            .borderRadius,
        BorderRadius.circular(AppRadius.pill),
        reason: '$method primary shape',
      );
      expect(
        (outlined.shape!.resolve(<WidgetState>{})! as RoundedRectangleBorder)
            .borderRadius,
        BorderRadius.circular(AppRadius.pill),
        reason: '$method secondary shape',
      );
      expect(
        filled.minimumSize!.resolve(<WidgetState>{}),
        const Size(0, AppTheme.primaryActionHeight),
        reason: '$method primary height',
      );
      expect(
        outlined.minimumSize!.resolve(<WidgetState>{}),
        const Size(0, AppTheme.secondaryActionHeight),
        reason: '$method secondary height',
      );
      expect(filled.tapTargetSize, MaterialTapTargetSize.padded);
      expect(outlined.tapTargetSize, MaterialTapTargetSize.padded);

      expect(
        filled.backgroundColor!.resolve(<WidgetState>{WidgetState.disabled}),
        theme.brightness == Brightness.light
            ? AppPalette.divider
            : AppPalette.darkDivider,
        reason: '$method disabled fill',
      );
      expect(
        filled.foregroundColor!.resolve(<WidgetState>{WidgetState.disabled}),
        theme.brightness == Brightness.light
            ? AppPalette.disabledContent
            : AppPalette.darkSecondary,
        reason: '$method disabled label',
      );

      expect(
        outlined.overlayColor!.resolve(<WidgetState>{WidgetState.pressed}),
        theme.colorScheme.primary.withValues(alpha: 0.14),
        reason: '$method secondary pressed',
      );
      expect(
        outlined.overlayColor!.resolve(<WidgetState>{WidgetState.focused}),
        theme.colorScheme.primary.withValues(alpha: 0.08),
        reason: '$method secondary focused',
      );
      expect(
        outlined.overlayColor!.resolve(<WidgetState>{WidgetState.disabled}),
        isNull,
        reason: '$method secondary disabled',
      );
      expect(
        outlined.side!.resolve(<WidgetState>{WidgetState.disabled}),
        BorderSide(color: theme.extension<AppColors>()!.cardBorder),
        reason: '$method secondary disabled border',
      );
      expect(
        outlined.backgroundColor!.resolve(<WidgetState>{WidgetState.disabled}),
        theme.colorScheme.surface.withValues(alpha: 0.52),
        reason: '$method secondary disabled fill',
      );

      final inputTheme = theme.inputDecorationTheme;
      for (final border in [
        inputTheme.border,
        inputTheme.enabledBorder,
        inputTheme.focusedBorder,
        inputTheme.errorBorder,
        inputTheme.focusedErrorBorder,
      ]) {
        expect(
          (border! as OutlineInputBorder).borderRadius,
          AppBorderRadius.md,
          reason: '$method input border radius',
        );
      }

      final cardShape = theme.cardTheme.shape! as RoundedRectangleBorder;
      expect(
        (cardShape.borderRadius as BorderRadius).topLeft.x,
        AppRadius.card,
        reason: '$method card radius',
      );
      final dialogShape = theme.dialogTheme.shape! as RoundedRectangleBorder;
      expect(
        (dialogShape.borderRadius as BorderRadius).topLeft.x,
        AppRadius.dialog,
        reason: '$method dialog radius',
      );
      final sheetShape =
          theme.bottomSheetTheme.shape! as RoundedRectangleBorder;
      expect(
        (sheetShape.borderRadius as BorderRadius).topLeft.x,
        AppRadius.sheet,
        reason: '$method sheet radius',
      );
    }
  });

  test('AppTheme resolves display fonts in every interactive text slot', () {
    for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
      final segmentStyle = theme.segmentedButtonTheme.style!;
      for (final states in [
        <WidgetState>{},
        {WidgetState.selected},
        {WidgetState.disabled},
      ]) {
        final textStyle = segmentStyle.textStyle!.resolve(states)!;
        expect(textStyle.fontFamily, AppFonts.family, reason: '$states');
        expect(textStyle.fontFamilyFallback, AppFonts.fallback);
      }
      final textButtonStyle = theme.textButtonTheme.style!;
      final textButtonFont = textButtonStyle.textStyle!.resolve({})!;
      expect(textButtonFont.fontFamily, AppFonts.family);
      expect(textButtonFont.fontFamilyFallback, AppFonts.fallback);

      expect(theme.chipTheme.labelStyle!.fontFamily, AppFonts.family);
      expect(theme.chipTheme.labelStyle!.fontFamilyFallback, AppFonts.fallback);
      expect(theme.chipTheme.secondaryLabelStyle!.fontFamily, AppFonts.family);
      expect(
        theme.chipTheme.secondaryLabelStyle!.fontFamilyFallback,
        AppFonts.fallback,
      );
    }
  });

  test('AppTheme uses crystal options with hairline borders', () {
    final theme = AppTheme.lightTheme;
    final chipTheme = theme.chipTheme;
    final segmentStyle = theme.segmentedButtonTheme.style!;
    final outlinedStyle = theme.outlinedButtonTheme.style!;

    expect(chipTheme.side?.color, AppPalette.cardBorder.withValues(alpha: 0.8));
    expect(
      chipTheme.backgroundColor,
      AppPalette.surface.withValues(alpha: 0.58),
    );
    expect(chipTheme.selectedColor, AppPalette.surface.withValues(alpha: 0.9));
    expect(segmentStyle.side!.resolve(<WidgetState>{}), BorderSide.none);
    expect(
      segmentStyle.backgroundColor!.resolve(<WidgetState>{}),
      AppPalette.surface.withValues(alpha: 0.34),
    );
    expect(
      segmentStyle.backgroundColor!.resolve(<WidgetState>{
        WidgetState.selected,
      }),
      AppPalette.surface.withValues(alpha: 0.88),
    );
    expect(
      outlinedStyle.side!.resolve(<WidgetState>{}),
      BorderSide(color: AppPalette.cardBorder),
    );
    expect(
      outlinedStyle.backgroundColor!.resolve(<WidgetState>{}),
      AppPalette.surface.withValues(alpha: 0.52),
    );
  });

  test('AppTheme gives standard buttons visible pressed state layers', () {
    final theme = AppTheme.lightTheme;
    const pressed = <WidgetState>{WidgetState.pressed};

    expect(
      theme.filledButtonTheme.style!.overlayColor!.resolve(pressed),
      Colors.white.withValues(alpha: 0.16),
    );
    expect(
      theme.outlinedButtonTheme.style!.overlayColor!.resolve(pressed),
      AppPalette.primary.withValues(alpha: 0.14),
    );
    expect(
      theme.textButtonTheme.style!.overlayColor!.resolve(pressed),
      AppPalette.primary.withValues(alpha: 0.14),
    );
    expect(
      theme.iconButtonTheme.style!.overlayColor!.resolve(pressed),
      AppPalette.primary.withValues(alpha: 0.14),
    );
  });

  test('AppTheme uses calm floating surfaces for modals', () {
    final theme = AppTheme.lightTheme;
    final scheme = theme.colorScheme;

    expect(theme.bottomSheetTheme.backgroundColor, AppPalette.surface);
    expect(theme.bottomSheetTheme.modalBackgroundColor, AppPalette.surface);
    expect(
      theme.bottomSheetTheme.dragHandleColor,
      scheme.outlineVariant.withValues(alpha: 0.58),
    );
    final bottomSheetShape =
        theme.bottomSheetTheme.shape! as RoundedRectangleBorder;
    final bottomSheetRadius = bottomSheetShape.borderRadius as BorderRadius;
    expect(bottomSheetRadius.topLeft.x, 28);
    expect(bottomSheetRadius.topRight.x, 28);

    expect(theme.dialogTheme.backgroundColor, AppPalette.surface);
    final dialogShape = theme.dialogTheme.shape! as RoundedRectangleBorder;
    final dialogRadius = dialogShape.borderRadius as BorderRadius;
    expect(dialogRadius.topLeft.x, 28);
    expect(dialogRadius.bottomRight.x, 28);
  });

  testWidgets('one theme override reaches forms, balances, and share images', (
    tester,
  ) async {
    final colors = AppColors.light.copyWith(
      income: const Color(0xFF305045),
      expense: const Color(0xFF804F50),
    );
    final base = AppTheme.lightTheme;
    final scheme = base.colorScheme.copyWith(
      onSurfaceVariant: const Color(0xFF5B6570),
    );
    final ledger = Ledger()
      ..uuid = 'palette-preview'
      ..name = '颜色预览'
      ..baseCurrencyCode = 'CNY';
    await tester.pumpWidget(
      MaterialApp(
        theme: base.copyWith(colorScheme: scheme, extensions: [colors]),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                TransactionTypeSelector(selectedType: 1, onChanged: (_) {}),
                const AppPersonBalanceCard(
                  avatar: '?',
                  name: '林',
                  balance: '42.00',
                  isPositive: true,
                ),
                const AppPersonBalanceCard(
                  avatar: '?',
                  name: '陈',
                  balance: '-18.00',
                  isPositive: false,
                ),
                ShareLedgerImageWidget(
                  ledger: ledger,
                  transactions: const [],
                  peoplePool: const [],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Color? textColor(String text) =>
        tester.widget<Text>(find.text(text)).style?.color;
    expect(textColor('收入'), colors.income);
    expect(textColor('42.00'), colors.income);
    expect(textColor('-18.00'), colors.expense);
    expect(textColor('总收入 · CNY'), colors.income);
    expect(textColor('总支出 · CNY'), colors.expense);
    expect(textColor('结余 (CNY)'), scheme.onSurfaceVariant);
  });

  testWidgets('notices follow overridden semantic colors', (tester) async {
    final colors = AppColors.light.copyWith(
      success: const Color(0xFF305045),
      info: const Color(0xFF395A73),
    );
    late BuildContext noticeContext;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme.copyWith(extensions: [colors]),
        home: Builder(
          builder: (context) {
            noticeContext = context;
            return const Scaffold();
          },
        ),
      ),
    );
    for (final notice in [
      (AppNoticeType.success, Icons.check_rounded, colors.success),
      (AppNoticeType.info, Icons.info_outline_rounded, colors.info),
      (
        AppNoticeType.error,
        Icons.error_outline_rounded,
        AppTheme.lightTheme.colorScheme.error,
      ),
    ]) {
      AppNotice.show(noticeContext, '提示', type: notice.$1);
      await tester.pumpAndSettle();
      expect(tester.widget<Icon>(find.byIcon(notice.$2)).color, notice.$3);
      AppNotice.dismiss();
      await tester.pump();
    }
  });

  test('category colors remain stable across ranking and custom palettes', () {
    final colors = AppColors.light;
    final categories = ['默认', '交通', '购物', '餐饮', '杂费', '娱乐', '居住'];
    final before = {
      for (final category in categories)
        category: colors.chartColorFor(category),
    };
    final after = {
      for (final category in categories.reversed)
        category: colors.chartColorFor(category),
    };
    expect(after, before);
    expect(before.values.toSet(), hasLength(categories.length));
    expect(colors.chartColorFor('自定义分类'), colors.chartColorFor(' 自定义分类 '));
    final custom = colors.copyWith(chartColors: [colors.income]);
    expect(custom.chartColorFor('餐饮'), colors.income);
    expect(custom.chartColorFor('自定义分类'), colors.income);
  });

  test('semantic colors and chart labels have readable contrast', () {
    final scheme = AppTheme.lightTheme.colorScheme;
    final colors = AppColors.light;
    double contrast(Color a, Color b) {
      final first = a.computeLuminance();
      final second = b.computeLuminance();
      return first > second
          ? (first + 0.05) / (second + 0.05)
          : (second + 0.05) / (first + 0.05);
    }

    expect(
      contrast(scheme.primary, scheme.onPrimary),
      greaterThanOrEqualTo(3.0),
      reason: 'iOS system blue is a brand accent, used for bold controls',
    );

    expect(
      contrast(colors.expense, colors.onExpense),
      greaterThanOrEqualTo(3.0),
      reason: 'expense uses charcoal for strong amounts',
    );

    for (final pair in [
      (scheme.tertiary, scheme.onTertiary),
      (scheme.error, scheme.onError),
      (scheme.surfaceContainerLowest, scheme.onSurfaceVariant),
    ]) {
      expect(
        contrast(pair.$1, pair.$2),
        greaterThanOrEqualTo(4.5),
        reason: '${pair.$1} on ${pair.$2}',
      );
    }
    for (final background in [colors.onIncome, scheme.surfaceContainerLow]) {
      expect(
        contrast(colors.income, background),
        greaterThanOrEqualTo(4.5),
        reason: 'income text on $background',
      );
    }

    for (final color in colors.chartColors) {
      expect(
        contrast(color, AppColors.foregroundFor(color, scheme)),
        greaterThanOrEqualTo(4.0),
        reason: 'chart label on $color',
      );
    }
  });
}
