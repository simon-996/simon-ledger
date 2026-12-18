import 'dart:math' as math;

import 'package:flutter/material.dart';

export 'app_surfaces.dart';

/// Raw color values live here; widgets consume ColorScheme or AppColors.
///
/// Palette A · Alpine Indigo. Interaction color is deliberately separated
/// from the dark charcoal expense amount so buttons never masquerade as money.
abstract final class AppPalette {
  static const primary = Color(0xFF2F54EB);
  static const onPrimary = Color(0xFFFFFFFF);
  static const primaryContainer = Color(0xFFEEF2FF);
  static const onPrimaryContainer = Color(0xFF1D39A8);
  static const secondary = Color(0xFF5C6475);
  static const warning = Color(0xFFB45309);
  static const warningContainer = Color(0xFFFEF3C7);
  static const onWarningContainer = Color(0xFF78350F);
  static const error = Color(0xFFDC2626);
  static const errorContainer = Color(0xFFFEE2E2);
  static const onErrorContainer = Color(0xFF7F1D1D);

  /// 收入绿：白底 5.3:1、surfaceLow 5.11:1，16px 金额文本满足 AA。
  static const income = Color(0xFF0B7A5F);
  static const incomeContainer = Color(0xFFECFDF5);
  static const expense = Color(0xFF181B24);
  static const settlement = Color(0xFF5B4BE0);
  static const onSettlement = Color(0xFFFFFFFF);
  static const settlementContainer = Color(0xFFF3F1FF);
  static const transparent = Color(0x00000000);
  static const success = Color(0xFF15803D);
  static const successContainer = Color(0xFFECFDF3);
  static const background = Color(0xFFF4F5F8);
  static const backdrop = Color(0xFFF3F5FA);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceLow = Color(0xFFFAFBFC);
  static const surfaceMuted = Color(0xFFF1F3F8);
  static const surfaceStrong = Color(0xFFE7EBF3);
  static const content = Color(0xFF181B24);
  static const disabledContent = Color(0xFF8C95A6);
  static const outline = Color(0xFFD5DBE8);
  static const cardBorder = Color(0xFFE5E8F0);
  static const divider = Color(0xFFE5E8F0);
  static const inversePrimary = Color(0xFF82A0FF);

  // Dark palette keeps the same hierarchy while avoiding pure-black/white
  // blocks: deep navy surfaces, cool text and a brighter interaction indigo.
  static const darkPrimary = Color(0xFF6C8CFF);
  static const darkOnPrimary = Color(0xFF0E1117);
  static const darkPrimaryContainer = Color(0xFF1D2A55);
  static const darkOnPrimaryContainer = Color(0xFFDCE3FF);
  static const darkSecondary = Color(0xFFA7B0C0);
  static const darkBackground = Color(0xFF0E1117);
  static const darkBackdrop = Color(0xFF0A0F17);
  static const darkSurface = Color(0xFF161B24);
  static const darkSurfaceLow = Color(0xFF111720);
  static const darkSurfaceMuted = Color(0xFF1E2532);
  static const darkSurfaceStrong = Color(0xFF232C3B);
  static const darkContent = Color(0xFFF3F5F9);
  static const darkOutline = Color(0xFF3A465B);
  static const darkCardBorder = Color(0xFF262F40);
  static const darkDivider = Color(0xFF262F40);
  static const darkError = Color(0xFFF87171);
  static const darkErrorContainer = Color(0xFF3A161A);
  static const darkOnErrorContainer = Color(0xFFFECACA);
  static const darkWarning = Color(0xFFFBBF24);
  static const darkWarningContainer = Color(0xFF3A2A10);
  static const darkOnWarningContainer = Color(0xFFFDE68A);

  static const chartColors = [
    Color(0xFF2F54EB),
    Color(0xFF0B7A5F),
    Color(0xFFD97706),
    Color(0xFF7C3AED),
    Color(0xFFDB2777),
    Color(0xFF0891B2),
    Color(0xFF64748B),
    Color(0xFF9A6B46),
  ];
}

/// Domain colors that have no standard Material ColorScheme role.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.income,
    required this.expense,
    required this.onIncome,
    required this.onExpense,
    required this.settlement,
    required this.onSettlement,
    required this.settlementContainer,
    required this.surfaceMuted,
    required this.cardBorder,
    required this.success,
    required this.successContainer,
    required this.onSuccessContainer,
    required this.info,
    required this.disabledContent,
    required List<Color> chartColors,
  }) : _chartColors = chartColors;

  static const light = AppColors(
    income: AppPalette.income,
    expense: AppPalette.expense,
    onIncome: AppPalette.onPrimary,
    onExpense: AppPalette.onPrimary,
    settlement: AppPalette.settlement,
    onSettlement: AppPalette.onSettlement,
    settlementContainer: AppPalette.settlementContainer,
    surfaceMuted: AppPalette.surfaceMuted,
    cardBorder: AppPalette.cardBorder,
    success: AppPalette.success,
    successContainer: AppPalette.successContainer,
    onSuccessContainer: Color(0xFF14532D),
    info: AppPalette.primary,
    disabledContent: AppPalette.disabledContent,
    chartColors: AppPalette.chartColors,
  );

  /// Dark-mode domain palette enabled by `AppTheme.darkTheme`.
  static const dark = AppColors(
    income: Color(0xFF34D399),
    expense: Color(0xFFF3F5F9),
    onIncome: Color(0xFF0E1117),
    onExpense: Color(0xFF0E1117),
    settlement: Color(0xFF9D92FF),
    onSettlement: Color(0xFF0E1117),
    settlementContainer: Color(0xFF241F45),
    surfaceMuted: Color(0xFF1E2532),
    cardBorder: Color(0xFF262F40),
    success: Color(0xFF4ADE80),
    successContainer: Color(0xFF12351F),
    onSuccessContainer: Color(0xFFBBF7D0),
    info: Color(0xFF6C8CFF),
    disabledContent: Color(0xFF647084),
    chartColors: [
      Color(0xFF6C8CFF),
      Color(0xFF34D399),
      Color(0xFFFBBF24),
      Color(0xFFA78BFA),
      Color(0xFFF472B6),
      Color(0xFF22D3EE),
      Color(0xFF94A3B8),
      Color(0xFFD6A97A),
    ],
  );

  static AppColors of(BuildContext context) =>
      Theme.of(context).extension<AppColors>() ?? light;

  final Color income;
  final Color expense;
  final Color onIncome;
  final Color onExpense;
  final Color settlement;
  final Color onSettlement;
  final Color settlementContainer;
  final Color surfaceMuted;
  final Color cardBorder;
  final Color success;
  final Color successContainer;
  final Color onSuccessContainer;
  final Color info;
  final Color disabledContent;
  final List<Color> _chartColors;
  List<Color> get chartColors =>
      _chartColors.isEmpty ? AppPalette.chartColors : _chartColors;

  Color amount(bool isPositive) => isPositive ? income : expense;

  Color transaction(int type) => switch (type) {
    1 => income,
    2 => settlement,
    _ => expense,
  };

  Color onTransaction(int type) => switch (type) {
    1 => onIncome,
    2 => onSettlement,
    _ => onExpense,
  };

  // Keep built-in categories distinct within each transaction type.
  static const _categorySlots = {
    '默认': 0,
    '交通': 1,
    '购物': 3,
    '餐饮': 7,
    '杂费': 6,
    '娱乐': 4,
    '居住': 5,
    '工资': 1,
    '兼职': 2,
    '理财': 2,
    '红包': 4,
    '其他': 6,
  };

  /// Category color is independent of amount, rank, and time filter.
  Color chartColorFor(String category) {
    final key = category.trim();
    var slot = _categorySlots[key];
    if (slot == null) {
      var hash = 0;
      for (final rune in key.runes) {
        hash = (hash * 31 + rune) & 0x7fffffff;
      }
      slot = hash;
    }
    return chartColors[slot % chartColors.length];
  }

  static Color foregroundFor(Color background, ColorScheme scheme) {
    final luminance = background.computeLuminance();
    double contrast(Color foreground) {
      final other = foreground.computeLuminance();
      return (math.max(luminance, other) + 0.05) /
          (math.min(luminance, other) + 0.05);
    }

    return contrast(scheme.onPrimary) >= contrast(scheme.onSurface)
        ? scheme.onPrimary
        : scheme.onSurface;
  }

  @override
  AppColors copyWith({
    Color? income,
    Color? expense,
    Color? onIncome,
    Color? onExpense,
    Color? settlement,
    Color? onSettlement,
    Color? settlementContainer,
    Color? surfaceMuted,
    Color? cardBorder,
    Color? success,
    Color? successContainer,
    Color? onSuccessContainer,
    Color? info,
    Color? disabledContent,
    List<Color>? chartColors,
  }) => AppColors(
    income: income ?? this.income,
    expense: expense ?? this.expense,
    onIncome: onIncome ?? this.onIncome,
    onExpense: onExpense ?? this.onExpense,
    settlement: settlement ?? this.settlement,
    onSettlement: onSettlement ?? this.onSettlement,
    settlementContainer: settlementContainer ?? this.settlementContainer,
    surfaceMuted: surfaceMuted ?? this.surfaceMuted,
    cardBorder: cardBorder ?? this.cardBorder,
    success: success ?? this.success,
    successContainer: successContainer ?? this.successContainer,
    onSuccessContainer: onSuccessContainer ?? this.onSuccessContainer,
    info: info ?? this.info,
    disabledContent: disabledContent ?? this.disabledContent,
    chartColors: List.unmodifiable(chartColors ?? this.chartColors),
  );

  @override
  AppColors lerp(covariant AppColors? other, double t) {
    if (other == null || t <= 0) return this;
    if (t >= 1) return other;
    return AppColors(
      income: Color.lerp(income, other.income, t)!,
      expense: Color.lerp(expense, other.expense, t)!,
      onIncome: Color.lerp(onIncome, other.onIncome, t)!,
      onExpense: Color.lerp(onExpense, other.onExpense, t)!,
      settlement: Color.lerp(settlement, other.settlement, t)!,
      onSettlement: Color.lerp(onSettlement, other.onSettlement, t)!,
      settlementContainer: Color.lerp(
        settlementContainer,
        other.settlementContainer,
        t,
      )!,
      surfaceMuted: Color.lerp(surfaceMuted, other.surfaceMuted, t)!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
      success: Color.lerp(success, other.success, t)!,
      successContainer: Color.lerp(
        successContainer,
        other.successContainer,
        t,
      )!,
      onSuccessContainer: Color.lerp(
        onSuccessContainer,
        other.onSuccessContainer,
        t,
      )!,
      info: Color.lerp(info, other.info, t)!,
      disabledContent: Color.lerp(disabledContent, other.disabledContent, t)!,
      chartColors: List.unmodifiable(
        List.generate(
          math.max(chartColors.length, other.chartColors.length),
          (index) => Color.lerp(
            chartColors[index % chartColors.length],
            other.chartColors[index % other.chartColors.length],
            t,
          )!,
        ),
      ),
    );
  }
}
