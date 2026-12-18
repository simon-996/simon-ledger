import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/theme/app_fonts.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';

void main() {
  group('AppSpace', () {
    test('spacing scale stays on the documented rhythm', () {
      expect(AppSpace.hairline, 1);
      expect(AppSpace.xxs, 2);
      expect(AppSpace.xs, 4);
      expect(AppSpace.xsPlus, 6);
      expect(AppSpace.sm, 8);
      expect(AppSpace.compactInset, 10);
      expect(AppSpace.md, 12);
      expect(AppSpace.controlInset, 14);
      expect(AppSpace.lg, 16);
      expect(AppSpace.page, 18);
      expect(AppSpace.lgPlus, 20);
      expect(AppSpace.modal, 20);
      expect(AppSpace.xl, 24);
      expect(AppSpace.xxl, 32);
    });

    test('edge inset presets match the scale', () {
      expect(
        AppSpace.pageHorizontal,
        const EdgeInsets.symmetric(horizontal: 18),
      );
      expect(AppSpace.pageAll, const EdgeInsets.all(18));
      expect(AppSpace.card, const EdgeInsets.all(16));
      expect(AppSpace.sheet, const EdgeInsets.fromLTRB(20, 12, 20, 18));
      expect(
        AppSpace.listItem,
        const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      );
    });
  });

  group('shape and size tokens', () {
    test('radii', () {
      expect(AppRadius.hairline, 2);
      expect(AppRadius.xs, 4);
      expect(AppRadius.sm, 12);
      expect(AppRadius.control, AppRadius.sm);
      expect(AppRadius.md, 20);
      expect(AppRadius.card, 28);
      expect(AppRadius.dialog, AppRadius.card);
      expect(AppRadius.sheet, AppRadius.card);
      expect(AppRadius.pill, 999);
    });

    test('border radius presets', () {
      expect(AppBorderRadius.hairline, BorderRadius.circular(2));
      expect(AppBorderRadius.xs, BorderRadius.circular(4));
      expect(AppBorderRadius.sm, BorderRadius.circular(12));
      expect(AppBorderRadius.control, BorderRadius.circular(12));
      expect(AppBorderRadius.md, BorderRadius.circular(20));
      expect(AppBorderRadius.card, BorderRadius.circular(28));
      expect(AppBorderRadius.dialog, BorderRadius.circular(28));
      expect(AppBorderRadius.sheet, BorderRadius.circular(28));
      expect(AppBorderRadius.pill, BorderRadius.circular(999));
      expect(
        AppBorderRadius.sheetTop,
        const BorderRadius.vertical(top: Radius.circular(28)),
      );
    });

    test('icon and avatar sizes', () {
      expect(AppIconSize.xs, 16);
      expect(AppIconSize.sm, 18);
      expect(AppIconSize.md, 20);
      expect(AppIconSize.lg, 24);
      expect(AppIconSize.xl, 40);
      expect(AppAvatarSize.sm, 20);
      expect(AppAvatarSize.md, 24);
      expect(AppAvatarSize.lg, 36);
      expect(AppAvatarSize.hero, 40);
    });

    test('layout widths', () {
      expect(AppLayout.narrowWidth, 520);
      expect(AppLayout.compactWidth, 680);
      expect(AppLayout.wideWidth, 840);
      expect(AppLayout.minTapTarget, 48);
      expect(AppLayout.navigationBreakpoint, 760);
    });
  });

  group('AppTextStyles', () {
    test('sixteen semantic roles stay on the documented scale', () {
      const expected = <(double, FontWeight, double)>[
        (24, FontWeight.w600, 1.25),
        (20, FontWeight.w600, 1.25),
        (17, FontWeight.w600, 1.20),
        (16, FontWeight.w600, 1.30),
        (15, FontWeight.w500, 1.35),
        (15, FontWeight.w400, 1.45),
        (16, FontWeight.w400, 1.35),
        (13, FontWeight.w400, 1.40),
        (12, FontWeight.w400, 1.30),
        (14, FontWeight.w600, 1.30),
        (14, FontWeight.w500, 1.30),
        (16, FontWeight.w600, 1.25),
        (30, FontWeight.w700, 1.15),
        (48, FontWeight.w700, 1.02),
        (34, FontWeight.w700, 1.10),
        (26, FontWeight.w700, 1.10),
      ];
      final actual = <TextStyle>[
        AppTextStyles.onboardingTitleBase,
        AppTextStyles.pageTitleBase,
        AppTextStyles.appBarTitleBase,
        AppTextStyles.cardTitleBase,
        AppTextStyles.listTitleBase,
        AppTextStyles.bodyBase,
        AppTextStyles.inputBase,
        AppTextStyles.captionBase,
        AppTextStyles.microBase,
        AppTextStyles.actionPrimaryBase,
        AppTextStyles.actionSecondaryBase,
        AppTextStyles.amountInlineBase,
        AppTextStyles.amountSummaryBase,
        AppTextStyles.amountHeroBase,
        AppTextStyles.amountInputLargeBase,
        AppTextStyles.amountInputCompactBase,
      ];
      for (var index = 0; index < actual.length; index++) {
        final style = actual[index];
        final role = expected[index];
        expect(style.fontSize, role.$1, reason: 'role #$index size');
        expect(style.fontWeight, role.$2, reason: 'role #$index weight');
        expect(style.height, role.$3, reason: 'role #$index height');
        expect(style.fontFamily, AppFonts.family);
        expect(style.fontFamilyFallback, AppFonts.fallback);
      }
      for (var index = 0; index < actual.length; index++) {
        if (index == 9 || index == 10) {
          expect(
            actual[index].fontFeatures,
            isNot(contains(const FontFeature.tabularFigures())),
            reason: 'action roles must not force tabular figures',
          );
        } else {
          expect(
            actual[index].fontFeatures,
            contains(const FontFeature.tabularFigures()),
            reason: 'role #$index must align numerals',
          );
        }
      }
    });

    testWidgets('context.text follows the active brightness', (tester) async {
      Future<AppTextStyles> capture(ThemeMode mode) async {
        late AppTextStyles styles;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: mode,
            home: Builder(
              builder: (context) {
                styles = context.text;
                return const SizedBox.shrink();
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        return styles;
      }

      final light = await capture(ThemeMode.light);
      final dark = await capture(ThemeMode.dark);
      expect(light.cardTitle.color, AppTheme.lightTheme.colorScheme.onSurface);
      expect(dark.cardTitle.color, AppTheme.darkTheme.colorScheme.onSurface);
      expect(
        light.micro.color,
        AppTheme.lightTheme.colorScheme.onSurfaceVariant,
      );
      expect(dark.micro.color, AppTheme.darkTheme.colorScheme.onSurfaceVariant);
      expect(light.amountHero.fontSize, 48);
      expect(dark.amountHero.fontSize, 48);
      expect(light.amountHero.color, AppTheme.lightTheme.colorScheme.onSurface);
    });

    testWidgets('theme text roles merge the token scale', (tester) async {
      final theme = AppTheme.lightTheme;
      expect(theme.textTheme.titleLarge?.fontSize, 20);
      expect(theme.textTheme.titleLarge?.fontWeight, FontWeight.w600);
      expect(theme.textTheme.titleLarge?.height, 1.25);
      expect(theme.textTheme.bodyMedium?.fontSize, 15);
      expect(theme.textTheme.bodyMedium?.height, 1.45);
      expect(theme.textTheme.labelLarge?.fontSize, 14);
      expect(theme.textTheme.headlineMedium?.fontSize, 30);
      expect(theme.textTheme.displayMedium?.fontSize, 48);
      expect(theme.textTheme.titleLarge?.color, isNotNull);
    });

    test('legacy theme constants forward to tokens', () {
      expect(AppTheme.radiusSmall, AppRadius.control);
      expect(AppTheme.radiusMedium, AppRadius.md);
      expect(AppTheme.radiusLarge, AppRadius.card);
      expect(AppTheme.radiusXLarge, AppRadius.sheet);
      expect(AppTheme.pagePadding, AppSpace.page);
      expect(AppTheme.cardPadding, AppSpace.lg);
      expect(AppTheme.spacingSmall, AppSpace.sm);
      expect(AppTheme.spacingMedium, AppSpace.lg);
      expect(AppTheme.spacingLarge, AppSpace.xl);
      expect(AppTheme.minTapTarget, AppLayout.minTapTarget);
      expect(AppTheme.contentWidthNarrow, AppLayout.narrowWidth);
      expect(AppTheme.contentWidthCompact, AppLayout.compactWidth);
      expect(AppTheme.contentWidthWide, AppLayout.wideWidth);
      expect(AppTheme.onboardingTitleStyle, AppTextStyles.onboardingTitleBase);
      expect(AppTheme.pageTitleStyle, AppTextStyles.pageTitleBase);
      expect(AppTheme.transactionAmountStyle, AppTextStyles.amountInlineBase);
    });
  });
}
