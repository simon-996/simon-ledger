import 'package:flutter/material.dart';

import 'app_fonts.dart';
export 'app_surfaces.dart';

/// Spacing scale. Business pages must compose layout from these values instead
/// of writing raw numeric padding or gaps.
abstract final class AppSpace {
  static const double hairline = 1;
  static const double xxs = 2;
  static const double xs = 4;

  /// 4 与 8 之间的半步，用于微距与紧凑控件内距。
  static const double xsPlus = 6;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double page = 18;

  /// 16 与 24 之间的半步，同时是弹层/弹窗左右统一基线。
  static const double lgPlus = 20;
  static const double modal = lgPlus;
  static const double xl = 24;
  static const double xxl = 32;

  static const EdgeInsets pageHorizontal = EdgeInsets.symmetric(
    horizontal: page,
  );
  static const EdgeInsets pageAll = EdgeInsets.all(page);
  static const EdgeInsets card = EdgeInsets.all(lg);
  static const EdgeInsets sheet = EdgeInsets.fromLTRB(modal, md, modal, page);
  static const EdgeInsets listItem = EdgeInsets.symmetric(
    horizontal: controlInset,
    vertical: compactInset,
  );

  /// Secondary compact inset used by list rows and dense chips.
  static const double controlInset = 14;
  static const double compactInset = 10;
}

abstract final class AppRadius {
  static const double hairline = 2;
  static const double xs = 4;
  static const double sm = 12;
  static const double control = sm;
  static const double md = 20;
  static const double card = 28;
  static const double dialog = card;
  static const double sheet = card;
  static const double pill = 999;
}

abstract final class AppBorderRadius {
  static const BorderRadius hairline = BorderRadius.all(
    Radius.circular(AppRadius.hairline),
  );
  static const BorderRadius xs = BorderRadius.all(
    Radius.circular(AppRadius.xs),
  );
  static const BorderRadius sm = BorderRadius.all(
    Radius.circular(AppRadius.sm),
  );
  static const BorderRadius control = BorderRadius.all(
    Radius.circular(AppRadius.control),
  );
  static const BorderRadius md = BorderRadius.all(
    Radius.circular(AppRadius.md),
  );
  static const BorderRadius card = BorderRadius.all(
    Radius.circular(AppRadius.card),
  );
  static const BorderRadius dialog = BorderRadius.all(
    Radius.circular(AppRadius.dialog),
  );
  static const BorderRadius sheet = BorderRadius.all(
    Radius.circular(AppRadius.sheet),
  );
  static const BorderRadius sheetTop = BorderRadius.vertical(
    top: Radius.circular(AppRadius.sheet),
  );
  static const BorderRadius pill = BorderRadius.all(
    Radius.circular(AppRadius.pill),
  );
}

abstract final class AppIconSize {
  static const double xs = 16;
  static const double sm = 18;
  static const double md = 20;
  static const double lg = 24;
  static const double xl = 40;
  static const double statusDot = 8;
  static const double statusIcon = 12;
}

abstract final class AppAvatarSize {
  static const double sm = 20;
  static const double md = 24;
  static const double lg = 36;
  static const double hero = 40;
  static const double xl = 56;
}

abstract final class AppLayout {
  static const double narrowWidth = 520;
  static const double compactWidth = 680;
  static const double compactBreakpoint = 380;
  static const double headerRowBreakpoint = 640;
  static const double wideWidth = 840;
  static const double minTapTarget = 48;
  static const double fieldBadge = 32;
  static const double navigationBreakpoint = 760;
}

/// Semantic text roles. Uncolored base styles live here; [AppTextStyles.of]
/// resolves them against the active theme so pages never redefine typography.
class AppTextStyles {
  const AppTextStyles({
    required this.onboardingTitle,
    required this.pageTitle,
    required this.appBarTitle,
    required this.cardTitle,
    required this.listTitle,
    required this.body,
    required this.input,
    required this.caption,
    required this.micro,
    required this.actionPrimary,
    required this.actionSecondary,
    required this.amountInline,
    required this.amountSummary,
    required this.amountHero,
    required this.amountInputLarge,
    required this.amountInputCompact,
  });

  factory AppTextStyles.of(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final primary = colorScheme.onSurface;
    final secondary = colorScheme.onSurfaceVariant;
    return AppTextStyles(
      onboardingTitle: onboardingTitleBase.copyWith(color: primary),
      pageTitle: pageTitleBase.copyWith(color: primary),
      appBarTitle: appBarTitleBase.copyWith(color: primary),
      cardTitle: cardTitleBase.copyWith(color: primary),
      listTitle: listTitleBase.copyWith(color: primary),
      body: bodyBase.copyWith(color: primary),
      input: inputBase.copyWith(color: primary),
      caption: captionBase.copyWith(color: secondary),
      micro: microBase.copyWith(color: secondary),
      actionPrimary: actionPrimaryBase.copyWith(color: primary),
      actionSecondary: actionSecondaryBase.copyWith(color: primary),
      amountInline: amountInlineBase.copyWith(color: primary),
      amountSummary: amountSummaryBase.copyWith(color: primary),
      amountHero: amountHeroBase.copyWith(color: primary),
      amountInputLarge: amountInputLargeBase.copyWith(color: primary),
      amountInputCompact: amountInputCompactBase.copyWith(color: primary),
    );
  }

  final TextStyle onboardingTitle;
  final TextStyle pageTitle;
  final TextStyle appBarTitle;
  final TextStyle cardTitle;
  final TextStyle listTitle;
  final TextStyle body;
  final TextStyle input;
  final TextStyle caption;
  final TextStyle micro;
  final TextStyle actionPrimary;
  final TextStyle actionSecondary;
  final TextStyle amountInline;
  final TextStyle amountSummary;
  final TextStyle amountHero;
  final TextStyle amountInputLarge;
  final TextStyle amountInputCompact;

  static const TextStyle onboardingTitleBase = TextStyle(
    fontFamily: AppFonts.family,
    fontFamilyFallback: AppFonts.fallback,
    fontSize: 24,
    fontWeight: FontWeight.w600,
    height: 1.25,
    letterSpacing: -0.2,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const TextStyle pageTitleBase = TextStyle(
    fontFamily: AppFonts.family,
    fontFamilyFallback: AppFonts.fallback,
    fontSize: 20,
    fontWeight: FontWeight.w600,
    height: 1.25,
    letterSpacing: -0.2,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const TextStyle appBarTitleBase = TextStyle(
    fontFamily: AppFonts.family,
    fontFamilyFallback: AppFonts.fallback,
    fontSize: 17,
    fontWeight: FontWeight.w600,
    height: 1.2,
    letterSpacing: -0.2,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const TextStyle cardTitleBase = TextStyle(
    fontFamily: AppFonts.family,
    fontFamilyFallback: AppFonts.fallback,
    fontSize: 16,
    fontWeight: FontWeight.w600,
    height: 1.3,
    letterSpacing: -0.1,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const TextStyle listTitleBase = TextStyle(
    fontFamily: AppFonts.family,
    fontFamilyFallback: AppFonts.fallback,
    fontSize: 15,
    fontWeight: FontWeight.w500,
    height: 1.35,
    letterSpacing: 0,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const TextStyle bodyBase = TextStyle(
    fontFamily: AppFonts.family,
    fontFamilyFallback: AppFonts.fallback,
    fontSize: 15,
    fontWeight: FontWeight.w400,
    height: 1.45,
    letterSpacing: 0,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const TextStyle inputBase = TextStyle(
    fontFamily: AppFonts.family,
    fontFamilyFallback: AppFonts.fallback,
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 1.35,
    letterSpacing: -0.1,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const TextStyle captionBase = TextStyle(
    fontFamily: AppFonts.family,
    fontFamilyFallback: AppFonts.fallback,
    fontSize: 13,
    fontWeight: FontWeight.w400,
    height: 1.4,
    letterSpacing: 0,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const TextStyle microBase = TextStyle(
    fontFamily: AppFonts.family,
    fontFamilyFallback: AppFonts.fallback,
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.3,
    letterSpacing: 0,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const TextStyle actionPrimaryBase = TextStyle(
    fontFamily: AppFonts.family,
    fontFamilyFallback: AppFonts.fallback,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.3,
    letterSpacing: 0,
  );

  static const TextStyle actionSecondaryBase = TextStyle(
    fontFamily: AppFonts.family,
    fontFamilyFallback: AppFonts.fallback,
    fontSize: 14,
    fontWeight: FontWeight.w500,
    height: 1.3,
    letterSpacing: 0,
  );

  static const TextStyle amountInlineBase = TextStyle(
    fontFamily: AppFonts.family,
    fontFamilyFallback: AppFonts.fallback,
    fontSize: 16,
    fontWeight: FontWeight.w600,
    height: 1.25,
    letterSpacing: 0,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const TextStyle amountSummaryBase = TextStyle(
    fontFamily: AppFonts.family,
    fontFamilyFallback: AppFonts.fallback,
    fontSize: 30,
    fontWeight: FontWeight.w700,
    height: 1.15,
    letterSpacing: -0.5,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const TextStyle amountHeroBase = TextStyle(
    fontFamily: AppFonts.family,
    fontFamilyFallback: AppFonts.fallback,
    fontSize: 48,
    fontWeight: FontWeight.w700,
    height: 1.02,
    letterSpacing: -0.8,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const TextStyle amountInputLargeBase = TextStyle(
    fontFamily: AppFonts.family,
    fontFamilyFallback: AppFonts.fallback,
    fontSize: 34,
    fontWeight: FontWeight.w700,
    height: 1.1,
    letterSpacing: -0.6,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const TextStyle amountInputCompactBase = TextStyle(
    fontFamily: AppFonts.family,
    fontFamilyFallback: AppFonts.fallback,
    fontSize: 26,
    fontWeight: FontWeight.w700,
    height: 1.1,
    letterSpacing: -0.4,
    fontFeatures: [FontFeature.tabularFigures()],
  );
}

extension AppTypographyContext on BuildContext {
  AppTextStyles get text => AppTextStyles.of(this);
}
