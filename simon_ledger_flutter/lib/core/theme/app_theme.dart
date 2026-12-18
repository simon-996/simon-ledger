import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

export 'app_surfaces.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';
import 'app_fonts.dart';
import 'app_tokens.dart';

export 'app_colors.dart';
export 'app_tokens.dart';

class AppTheme {
  static const double navigationBreakpoint = AppLayout.navigationBreakpoint;
  static const double contentMaxWidth = 1240;
  static const FontWeight headingWeight = FontWeight.w600;
  static const FontWeight emphasisWeight = FontWeight.w600;

  // Backward-compatible aliases while business pages migrate to tokens.
  static const double radiusSmall = AppRadius.control;
  static const double radiusMedium = AppRadius.md;
  static const double radiusLarge = AppRadius.card;
  static const double radiusXLarge = AppRadius.sheet;
  static const double pagePadding = AppSpace.page;
  static const double modalBarrierOpacity = 0.28;

  /// Centered content widths. Narrow: onboarding and sign-in entry screens.
  static const double contentWidthNarrow = AppLayout.narrowWidth;

  /// Compact: bookkeeping and the account tab.
  static const double contentWidthCompact = AppLayout.compactWidth;

  /// Wide: ledger lists, statistics and ledger detail.
  static const double contentWidthWide = AppLayout.wideWidth;

  /// Card inner padding and the shared vertical rhythm.
  static const double cardPadding = AppSpace.lg;
  static const double spacingSmall = AppSpace.sm;
  static const double spacingMedium = AppSpace.lg;
  static const double spacingLarge = AppSpace.xl;

  /// Minimum touch target for every interactive control.
  static const double minTapTarget = AppLayout.minTapTarget;

  /// Shared action heights: primary fills 48dp, secondary keeps a 44dp visual
  /// while padded tap targets still guarantee 48dp.
  static const double primaryActionHeight = AppLayout.minTapTarget;
  static const double secondaryActionHeight = 44;

  /// Shared text styles that pages should reference instead of redefining.
  static const TextStyle onboardingTitleStyle =
      AppTextStyles.onboardingTitleBase;
  static const TextStyle pageTitleStyle = AppTextStyles.pageTitleBase;
  static const TextStyle transactionAmountStyle =
      AppTextStyles.amountInlineBase;

  static const EdgeInsets pageInsets = AppSpace.pageHorizontal;

  /// Height of the floating tab bar, excluding the device bottom safe area.
  static const double floatingNavigationHeight = 80;

  static ThemeData get lightTheme {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      fontFamily: AppFonts.family,
      fontFamilyFallback: AppFonts.fallback,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppPalette.primary,
        primary: AppPalette.primary,
        secondary: AppPalette.secondary,
        tertiary: AppPalette.warning,
        error: AppPalette.error,
        brightness: Brightness.light,
      ),
    );

    final colorScheme = base.colorScheme.copyWith(
      primary: AppPalette.primary,
      onPrimary: AppPalette.onPrimary,
      primaryContainer: AppPalette.primaryContainer,
      onPrimaryContainer: AppPalette.onPrimaryContainer,
      secondary: AppPalette.secondary,
      onSecondary: AppPalette.onPrimary,
      secondaryContainer: AppPalette.surfaceMuted,
      onSecondaryContainer: AppPalette.content,
      tertiary: AppPalette.warning,
      onTertiary: AppPalette.onPrimary,
      tertiaryContainer: AppPalette.warningContainer,
      onTertiaryContainer: AppPalette.onWarningContainer,
      error: AppPalette.error,
      onError: AppPalette.onPrimary,
      errorContainer: AppPalette.errorContainer,
      onErrorContainer: AppPalette.onErrorContainer,
      inverseSurface: AppPalette.content,
      onInverseSurface: AppPalette.surface,
      inversePrimary: AppPalette.inversePrimary,
      scrim: AppPalette.content,
      surface: AppPalette.surface,
      surfaceContainerLowest: AppPalette.surface,
      surfaceContainerLow: AppPalette.surfaceLow,
      surfaceContainer: AppPalette.surface,
      surfaceContainerHigh: AppPalette.surfaceMuted,
      surfaceContainerHighest: AppPalette.surfaceStrong,
      onSurface: AppPalette.content,
      onSurfaceVariant: AppPalette.secondary,
      outline: AppPalette.outline,
      outlineVariant: AppPalette.divider,
      surfaceTint: Colors.transparent,
      shadow: AppPalette.content,
    );

    final appliedTextTheme = base.textTheme.apply(
      fontFamily: AppFonts.family,
      fontFamilyFallback: AppFonts.fallback,
      bodyColor: AppPalette.content,
      displayColor: AppPalette.content,
    );
    final textTheme = appliedTextTheme.copyWith(
      displayLarge: appliedTextTheme.displayLarge?.copyWith(
        fontFeatures: const [FontFeature.tabularFigures()],
        fontSize: 58,
        fontWeight: FontWeight.w700,
        letterSpacing: -1.2,
        height: 1.0,
      ),
      displayMedium: appliedTextTheme.displayMedium?.merge(
        AppTextStyles.amountHeroBase,
      ),
      headlineMedium: appliedTextTheme.headlineMedium?.merge(
        AppTextStyles.amountSummaryBase,
      ),
      headlineSmall: appliedTextTheme.headlineSmall?.merge(
        AppTextStyles.onboardingTitleBase,
      ),
      titleLarge: appliedTextTheme.titleLarge?.merge(
        AppTextStyles.pageTitleBase,
      ),
      titleMedium: appliedTextTheme.titleMedium?.merge(
        AppTextStyles.cardTitleBase,
      ),
      titleSmall: appliedTextTheme.titleSmall?.merge(
        AppTextStyles.listTitleBase,
      ),
      bodyLarge: appliedTextTheme.bodyLarge?.merge(AppTextStyles.inputBase),
      bodyMedium: appliedTextTheme.bodyMedium?.merge(AppTextStyles.bodyBase),
      bodySmall: appliedTextTheme.bodySmall?.merge(AppTextStyles.captionBase),
      labelLarge: appliedTextTheme.labelLarge?.merge(
        AppTextStyles.actionPrimaryBase,
      ),
      labelMedium: appliedTextTheme.labelMedium?.merge(
        AppTextStyles.captionBase.copyWith(fontWeight: FontWeight.w500),
      ),
      labelSmall: appliedTextTheme.labelSmall?.merge(AppTextStyles.microBase),
    );

    return base.copyWith(
      colorScheme: colorScheme,
      extensions: const [AppColors.light],
      textTheme: textTheme,
      scaffoldBackgroundColor: AppPalette.backdrop,
      canvasColor: AppPalette.background,
      visualDensity: VisualDensity.standard,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      hoverColor: AppPalette.primary.withValues(alpha: 0.05),
      focusColor: AppPalette.primary.withValues(alpha: 0.08),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.linux: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: CupertinoPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: AppPalette.content,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: textTheme.titleMedium?.copyWith(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
        toolbarHeight: 56,
        iconTheme: const IconThemeData(color: AppPalette.content, size: 22),
        actionsIconTheme: const IconThemeData(
          color: AppPalette.content,
          size: 22,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppPalette.surface,
        surfaceTintColor: Colors.transparent,
        shadowColor: AppPalette.content,
        elevation: 0,
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        shape: RoundedRectangleBorder(
          borderRadius: AppBorderRadius.card,
          side: BorderSide(color: AppPalette.cardBorder.withValues(alpha: 0.9)),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: colorScheme.onSurfaceVariant,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        minVerticalPadding: 10,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusMedium),
        ),
        titleTextStyle: textTheme.titleMedium?.copyWith(fontSize: 16),
        subtitleTextStyle: textTheme.bodySmall?.copyWith(
          color: colorScheme.onSurfaceVariant,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: colorScheme.outlineVariant.withValues(alpha: 0.55),
        thickness: 1,
        space: 1,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        elevation: 0,
        backgroundColor: AppPalette.surface.withValues(alpha: 0.84),
        indicatorColor: AppPalette.primary.withValues(alpha: 0.12),
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            color: selected ? AppPalette.primary : AppPalette.secondary,
            fontWeight: selected ? emphasisWeight : FontWeight.w500,
            fontSize: 12,
            letterSpacing: 0,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? AppPalette.primary : AppPalette.secondary,
            size: selected ? 24 : 23,
          );
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppPalette.surface.withValues(alpha: 0.72),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        border: _inputBorder(AppPalette.cardBorder),
        enabledBorder: _inputBorder(AppPalette.cardBorder),
        focusedBorder: _inputBorder(AppPalette.primary.withValues(alpha: 0.55)),
        errorBorder: _inputBorder(AppPalette.error.withValues(alpha: 0.55)),
        focusedErrorBorder: _inputBorder(AppPalette.error),
        labelStyle: TextStyle(color: colorScheme.onSurfaceVariant),
        hintStyle: TextStyle(
          color: colorScheme.onSurfaceVariant,
          fontSize: 14.5,
        ),
        helperStyle: TextStyle(color: colorScheme.onSurfaceVariant),
        prefixIconColor: colorScheme.onSurfaceVariant,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          visualDensity: VisualDensity.standard,
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: AppSpace.sm),
          ),
          elevation: WidgetStateProperty.resolveWith((states) {
            return states.contains(WidgetState.selected) ? 3 : 0;
          }),
          shadowColor: WidgetStateProperty.all(
            AppPalette.content.withValues(alpha: 0.14),
          ),
          side: WidgetStateProperty.all(BorderSide.none),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return AppPalette.surface.withValues(alpha: 0.88);
            }
            return AppPalette.surface.withValues(alpha: 0.34);
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return AppPalette.primary;
            }
            return colorScheme.onSurfaceVariant;
          }),
          textStyle: WidgetStateProperty.all(
            const TextStyle(
              fontFamily: AppFonts.family,
              fontFamilyFallback: AppFonts.fallback,
              fontWeight: emphasisWeight,
              letterSpacing: 0,
              fontSize: 14,
            ),
          ),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: _filledButtonStyle(AppPalette.primary),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: _filledButtonStyle(AppPalette.primary),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: _secondaryButtonStyle(
          foreground: AppPalette.primary,
          background: AppPalette.surface.withValues(alpha: 0.52),
          border: AppPalette.cardBorder,
          disabledForeground: colorScheme.onSurfaceVariant,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppPalette.primary,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
          shape: const RoundedRectangleBorder(borderRadius: AppBorderRadius.sm),
          textStyle: const TextStyle(
            fontFamily: AppFonts.family,
            fontFamilyFallback: AppFonts.fallback,
            fontSize: 14,
            fontWeight: FontWeight.w500,
            letterSpacing: 0,
          ),
        ).copyWith(overlayColor: _tintedButtonOverlayColor(AppPalette.primary)),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(
            Size(minTapTarget, minTapTarget),
          ),
          iconSize: const WidgetStatePropertyAll(AppIconSize.md),
          padding: const WidgetStatePropertyAll(EdgeInsets.all(AppSpace.md)),
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: AppBorderRadius.sm),
          ),
          overlayColor: _tintedButtonOverlayColor(AppPalette.primary),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: AppPalette.primary,
        foregroundColor: AppPalette.onPrimary,
        elevation: 8,
        focusElevation: 8,
        hoverElevation: 8,
        highlightElevation: 10,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppPalette.surface.withValues(alpha: 0.58),
        disabledColor: colorScheme.surfaceContainerHigh,
        labelStyle: TextStyle(
          fontFamily: AppFonts.family,
          fontFamilyFallback: AppFonts.fallback,
          color: colorScheme.onSurface,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        secondaryLabelStyle: const TextStyle(
          fontFamily: AppFonts.family,
          fontFamilyFallback: AppFonts.fallback,
          color: AppPalette.primary,
          fontWeight: emphasisWeight,
        ),
        selectedColor: AppPalette.surface.withValues(alpha: 0.9),
        checkmarkColor: AppPalette.primary,
        shadowColor: AppPalette.primary.withValues(alpha: 0.18),
        elevation: 0,
        pressElevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        side: BorderSide(color: AppPalette.cardBorder.withValues(alpha: 0.8)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        modalBarrierColor: colorScheme.scrim.withValues(
          alpha: modalBarrierOpacity,
        ),
        backgroundColor: AppPalette.surface,
        modalBackgroundColor: AppPalette.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.sheet),
          ),
        ),
        dragHandleColor: colorScheme.outlineVariant.withValues(alpha: 0.58),
        showDragHandle: true,
      ),
      dialogTheme: DialogThemeData(
        barrierColor: colorScheme.scrim.withValues(alpha: modalBarrierOpacity),
        backgroundColor: AppPalette.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: AppBorderRadius.dialog,
        ),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: colorScheme.onSurfaceVariant,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppPalette.content.withValues(alpha: 0.92),
        contentTextStyle: const TextStyle(color: AppPalette.onPrimary),
        actionTextColor: AppPalette.inversePrimary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),
    );
  }

  static ThemeData get darkTheme {
    final light = lightTheme;
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: AppPalette.darkPrimary,
          brightness: Brightness.dark,
        ).copyWith(
          primary: AppPalette.darkPrimary,
          onPrimary: AppPalette.darkOnPrimary,
          primaryContainer: AppPalette.darkPrimaryContainer,
          onPrimaryContainer: AppPalette.darkOnPrimaryContainer,
          secondary: AppPalette.darkSecondary,
          onSecondary: AppPalette.darkOnPrimary,
          secondaryContainer: AppPalette.darkSurfaceMuted,
          onSecondaryContainer: AppPalette.darkContent,
          tertiary: AppPalette.darkWarning,
          onTertiary: AppPalette.darkOnPrimary,
          tertiaryContainer: AppPalette.darkWarningContainer,
          onTertiaryContainer: AppPalette.darkOnWarningContainer,
          error: AppPalette.darkError,
          onError: AppPalette.darkOnPrimary,
          errorContainer: AppPalette.darkErrorContainer,
          onErrorContainer: AppPalette.darkOnErrorContainer,
          inverseSurface: AppPalette.darkContent,
          onInverseSurface: AppPalette.darkSurface,
          inversePrimary: AppPalette.darkPrimary,
          scrim: Colors.black,
          surface: AppPalette.darkSurface,
          surfaceContainerLowest: AppPalette.darkBackground,
          surfaceContainerLow: AppPalette.darkSurfaceLow,
          surfaceContainer: AppPalette.darkSurface,
          surfaceContainerHigh: AppPalette.darkSurfaceMuted,
          surfaceContainerHighest: AppPalette.darkSurfaceStrong,
          onSurface: AppPalette.darkContent,
          onSurfaceVariant: AppPalette.darkSecondary,
          outline: AppPalette.darkOutline,
          outlineVariant: AppPalette.darkDivider,
          surfaceTint: Colors.transparent,
          shadow: Colors.black,
        );
    final textTheme = light.textTheme.apply(
      bodyColor: AppPalette.darkContent,
      displayColor: AppPalette.darkContent,
    );

    return light.copyWith(
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      iconTheme: IconThemeData(color: kDefaultIconLightColor),
      extensions: const [AppColors.dark],
      textTheme: textTheme,
      canvasColor: AppPalette.darkBackground,
      scaffoldBackgroundColor: AppPalette.darkBackdrop,
      hoverColor: AppPalette.darkPrimary.withValues(alpha: 0.08),
      focusColor: AppPalette.darkPrimary.withValues(alpha: 0.12),
      appBarTheme: light.appBarTheme.copyWith(
        backgroundColor: Colors.transparent,
        foregroundColor: AppPalette.darkContent,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        titleTextStyle: textTheme.titleMedium?.copyWith(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
        iconTheme: const IconThemeData(color: AppPalette.darkContent, size: 22),
        actionsIconTheme: const IconThemeData(
          color: AppPalette.darkContent,
          size: 22,
        ),
      ),
      cardTheme: light.cardTheme.copyWith(
        color: AppPalette.darkSurface,
        shadowColor: Colors.black,
        shape: RoundedRectangleBorder(
          borderRadius: AppBorderRadius.card,
          side: BorderSide(
            color: AppPalette.darkCardBorder.withValues(alpha: 0.9),
          ),
        ),
      ),
      listTileTheme: light.listTileTheme.copyWith(
        iconColor: colorScheme.onSurfaceVariant,
        titleTextStyle: textTheme.titleMedium?.copyWith(fontSize: 16),
        subtitleTextStyle: textTheme.bodySmall?.copyWith(
          color: colorScheme.onSurfaceVariant,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: colorScheme.outlineVariant.withValues(alpha: 0.68),
        thickness: 1,
        space: 1,
      ),
      navigationBarTheme: light.navigationBarTheme.copyWith(
        backgroundColor: AppPalette.darkSurface.withValues(alpha: 0.88),
        indicatorColor: AppPalette.darkPrimary.withValues(alpha: 0.18),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            color: selected ? AppPalette.darkPrimary : AppPalette.darkSecondary,
            fontWeight: selected ? emphasisWeight : FontWeight.w500,
            fontSize: 12,
            letterSpacing: 0,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? AppPalette.darkPrimary : AppPalette.darkSecondary,
            size: selected ? 24 : 23,
          );
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppPalette.darkSurface.withValues(alpha: 0.72),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        border: _inputBorder(AppPalette.darkCardBorder),
        enabledBorder: _inputBorder(AppPalette.darkCardBorder),
        focusedBorder: _inputBorder(
          AppPalette.darkPrimary.withValues(alpha: 0.62),
        ),
        errorBorder: _inputBorder(AppPalette.darkError.withValues(alpha: 0.62)),
        focusedErrorBorder: _inputBorder(AppPalette.darkError),
        labelStyle: TextStyle(color: colorScheme.onSurfaceVariant),
        hintStyle: TextStyle(
          color: colorScheme.onSurfaceVariant,
          fontSize: 14.5,
        ),
        helperStyle: TextStyle(color: colorScheme.onSurfaceVariant),
        prefixIconColor: colorScheme.onSurfaceVariant,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          visualDensity: VisualDensity.standard,
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: AppSpace.sm),
          ),
          elevation: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected) ? 2 : 0,
          ),
          shadowColor: WidgetStateProperty.all(
            Colors.black.withValues(alpha: 0.28),
          ),
          side: const WidgetStatePropertyAll(BorderSide.none),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return AppPalette.darkSurfaceStrong.withValues(alpha: 0.92);
            }
            return AppPalette.darkSurface.withValues(alpha: 0.38);
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return AppPalette.darkPrimary;
            }
            return colorScheme.onSurfaceVariant;
          }),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(
              fontFamily: AppFonts.family,
              fontFamilyFallback: AppFonts.fallback,
              fontWeight: emphasisWeight,
              letterSpacing: 0,
              fontSize: 14,
            ),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: _filledButtonStyle(
          AppPalette.darkPrimary,
          foreground: AppPalette.darkOnPrimary,
          disabledBackground: AppPalette.darkDivider,
          disabledForeground: AppPalette.darkSecondary,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: _filledButtonStyle(
          AppPalette.darkPrimary,
          foreground: AppPalette.darkOnPrimary,
          disabledBackground: AppPalette.darkDivider,
          disabledForeground: AppPalette.darkSecondary,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: _secondaryButtonStyle(
          foreground: AppPalette.darkPrimary,
          background: AppPalette.darkSurface.withValues(alpha: 0.52),
          border: AppPalette.darkCardBorder,
          disabledForeground: colorScheme.onSurfaceVariant,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style:
            TextButton.styleFrom(
              foregroundColor: AppPalette.darkPrimary,
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
              shape: const RoundedRectangleBorder(
                borderRadius: AppBorderRadius.sm,
              ),
              textStyle: const TextStyle(
                fontFamily: AppFonts.family,
                fontFamilyFallback: AppFonts.fallback,
                fontSize: 14,
                fontWeight: FontWeight.w500,
                letterSpacing: 0,
              ),
            ).copyWith(
              overlayColor: _tintedButtonOverlayColor(AppPalette.darkPrimary),
            ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(
            Size(minTapTarget, minTapTarget),
          ),
          iconSize: const WidgetStatePropertyAll(AppIconSize.md),
          padding: const WidgetStatePropertyAll(EdgeInsets.all(AppSpace.md)),
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: AppBorderRadius.sm),
          ),
          overlayColor: _tintedButtonOverlayColor(AppPalette.darkPrimary),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: AppPalette.darkPrimary,
        foregroundColor: AppPalette.darkOnPrimary,
        elevation: 8,
        focusElevation: 8,
        hoverElevation: 8,
        highlightElevation: 10,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppPalette.darkSurface.withValues(alpha: 0.58),
        disabledColor: colorScheme.surfaceContainerHigh,
        labelStyle: TextStyle(
          fontFamily: AppFonts.family,
          fontFamilyFallback: AppFonts.fallback,
          color: colorScheme.onSurface,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        secondaryLabelStyle: const TextStyle(
          fontFamily: AppFonts.family,
          fontFamilyFallback: AppFonts.fallback,
          color: AppPalette.darkPrimary,
          fontWeight: emphasisWeight,
        ),
        selectedColor: AppPalette.darkSurfaceStrong.withValues(alpha: 0.92),
        checkmarkColor: AppPalette.darkPrimary,
        shadowColor: AppPalette.darkPrimary.withValues(alpha: 0.16),
        elevation: 0,
        pressElevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        side: BorderSide(
          color: AppPalette.darkCardBorder.withValues(alpha: 0.8),
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
      ),
      bottomSheetTheme: light.bottomSheetTheme.copyWith(
        modalBarrierColor: Colors.black.withValues(alpha: 0.48),
        backgroundColor: AppPalette.darkSurface,
        modalBackgroundColor: AppPalette.darkSurface,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: colorScheme.outlineVariant.withValues(alpha: 0.72),
      ),
      dialogTheme: light.dialogTheme.copyWith(
        barrierColor: Colors.black.withValues(alpha: 0.58),
        backgroundColor: AppPalette.darkSurface,
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: colorScheme.onSurfaceVariant,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppPalette.darkContent.withValues(alpha: 0.94),
        contentTextStyle: const TextStyle(color: AppPalette.darkBackground),
        actionTextColor: AppPalette.darkPrimary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),
    );
  }

  static OutlineInputBorder _inputBorder(Color color, {double width = 1}) {
    return OutlineInputBorder(
      borderRadius: AppBorderRadius.md,
      borderSide: BorderSide(color: color, width: width),
    );
  }

  static WidgetStateProperty<Color?> _filledButtonOverlayColor() {
    return WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) return null;
      if (states.contains(WidgetState.pressed)) {
        return Colors.white.withValues(alpha: 0.16);
      }
      if (states.contains(WidgetState.hovered) ||
          states.contains(WidgetState.focused)) {
        return Colors.white.withValues(alpha: 0.1);
      }
      return null;
    });
  }

  static WidgetStateProperty<Color?> _tintedButtonOverlayColor(Color color) {
    return WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) return null;
      if (states.contains(WidgetState.pressed)) {
        return color.withValues(alpha: 0.14);
      }
      if (states.contains(WidgetState.hovered) ||
          states.contains(WidgetState.focused)) {
        return color.withValues(alpha: 0.08);
      }
      return null;
    });
  }

  /// Shared secondary action style: light surface, hairline border, pill shape.
  /// Native `OutlinedButton` and `AppButton.secondary` resolve to this exact
  /// spec so both entry points stay visually identical.
  static ButtonStyle secondaryButtonStyle(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = AppColors.of(context);
    return _secondaryButtonStyle(
      foreground: colorScheme.primary,
      background: colorScheme.surface.withValues(alpha: 0.52),
      border: colors.cardBorder,
      disabledForeground: colorScheme.onSurfaceVariant,
    );
  }

  static ButtonStyle _secondaryButtonStyle({
    required Color foreground,
    required Color background,
    required Color border,
    required Color disabledForeground,
  }) {
    return OutlinedButton.styleFrom(
      backgroundColor: background,
      foregroundColor: foreground,
      disabledForegroundColor: disabledForeground,
      side: BorderSide(color: border),
      minimumSize: const Size(0, secondaryActionHeight),
      tapTargetSize: MaterialTapTargetSize.padded,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.page + AppSpace.xs,
        vertical: AppSpace.md,
      ),
      shape: const RoundedRectangleBorder(borderRadius: AppBorderRadius.pill),
      textStyle: const TextStyle(
        fontFamily: AppFonts.family,
        fontFamilyFallback: AppFonts.fallback,
        fontSize: 14,
        fontWeight: FontWeight.w500,
        letterSpacing: 0,
      ),
    ).copyWith(overlayColor: _tintedButtonOverlayColor(foreground));
  }

  static ButtonStyle _filledButtonStyle(
    Color color, {
    Color foreground = AppPalette.onPrimary,
    Color disabledBackground = AppPalette.divider,
    Color disabledForeground = AppPalette.disabledContent,
  }) {
    return FilledButton.styleFrom(
      backgroundColor: color,
      foregroundColor: foreground,
      disabledBackgroundColor: disabledBackground,
      disabledForegroundColor: disabledForeground,
      elevation: 0,
      minimumSize: const Size(0, primaryActionHeight),
      tapTargetSize: MaterialTapTargetSize.padded,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.page + AppSpace.xs,
        vertical: AppSpace.md,
      ),
      shape: const RoundedRectangleBorder(borderRadius: AppBorderRadius.pill),
      textStyle: const TextStyle(
        fontFamily: AppFonts.family,
        fontFamilyFallback: AppFonts.fallback,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
      ),
    ).copyWith(overlayColor: _filledButtonOverlayColor());
  }

  /// Confirmation/destructive action that reuses the primary button footprint.
  static ButtonStyle destructiveFilledButtonStyle(ColorScheme colorScheme) {
    final isDark = colorScheme.brightness == Brightness.dark;
    return FilledButton.styleFrom(
      backgroundColor: colorScheme.error,
      foregroundColor: colorScheme.onError,
      disabledBackgroundColor: isDark
          ? AppPalette.darkDivider
          : AppPalette.divider,
      disabledForegroundColor: isDark
          ? AppPalette.darkSecondary
          : AppPalette.disabledContent,
      minimumSize: const Size(0, primaryActionHeight),
      tapTargetSize: MaterialTapTargetSize.padded,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.page + AppSpace.xs,
        vertical: AppSpace.md,
      ),
      shape: const RoundedRectangleBorder(borderRadius: AppBorderRadius.pill),
      textStyle: const TextStyle(
        fontFamily: AppFonts.family,
        fontFamilyFallback: AppFonts.fallback,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
      ),
    ).copyWith(overlayColor: _filledButtonOverlayColor());
  }
}

/// Shared solid selection treatment for choice tiles and currency options.
///
/// Selected backgrounds composite the accent over an opaque theme surface so
/// no backdrop layer can bleed through; unselected tiles stay on the ordinary
/// theme surface with a hairline outline.
abstract final class AppSelectionStyles {
  static Color background(
    BuildContext context, {
    required bool selected,
    required Color accent,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    if (!selected) return colorScheme.surfaceContainerLow;
    return Color.alphaBlend(
      accent.withValues(alpha: 0.10),
      colorScheme.surfaceContainerLowest,
    );
  }

  static Color border(
    BuildContext context, {
    required bool selected,
    required Color accent,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return selected
        ? accent.withValues(alpha: 0.55)
        : colorScheme.outlineVariant.withValues(alpha: 0.72);
  }

  static double borderWidth({required bool selected}) => selected ? 1.2 : 1;

  static Color foreground(
    BuildContext context, {
    required bool selected,
    required Color accent,
  }) {
    return selected ? accent : Theme.of(context).colorScheme.onSurfaceVariant;
  }
}
