import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';
import 'package:simon_ledger_flutter/core/widgets/app_ai_processing_overlay.dart';
import 'package:simon_ledger_flutter/core/widgets/app_glass.dart';

void main() {
  group('semantic surface tiers', () {
    test('light and dark schemes map tiers to opaque M3 roles', () {
      for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
        final scheme = theme.colorScheme;
        expect(scheme.surfaceCard, scheme.surface);
        expect(scheme.surfaceSubtle, scheme.surfaceContainerLow);
        expect(scheme.surfaceMuted, scheme.surfaceContainerHigh);
        expect(scheme.surfaceStrong, scheme.surfaceContainerHighest);
        expect(scheme.borderSubtle, scheme.outlineVariant);
        expect(scheme.accentSoft, scheme.primaryContainer);
        expect(scheme.warningSoft, scheme.tertiaryContainer);
        expect(scheme.dangerSoft, scheme.errorContainer);
        expect(theme.cardTheme.color?.a, 1.0);
        expect(theme.cardTheme.color, scheme.surface);
      }
    });

    test('color scheme roles use the muted surface tokens', () {
      expect(
        AppTheme.lightTheme.colorScheme.secondaryContainer,
        AppPalette.surfaceMuted,
      );
      expect(
        AppTheme.darkTheme.colorScheme.secondaryContainer,
        AppPalette.darkSurfaceMuted,
      );
    });
  });

  group('glass tiers and accessibility', () {
    Widget host({
      bool reduceTransparency = false,
      bool highContrast = false,
      AppGlassVariant variant = AppGlassVariant.regular,
    }) {
      return MaterialApp(
        theme: AppTheme.lightTheme,
        home: MediaQuery(
          data: MediaQueryData(highContrast: highContrast),
          child: AppGlassAccessibility(
            reduceTransparency: reduceTransparency,
            child: Scaffold(
              body: AppGlassSurface(
                enableBlur: true,
                variant: variant,
                blurSigma: 30,
                child: const Text('玻璃'),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('blur sigma is capped at ten for clear and regular tiers', (
      tester,
    ) async {
      for (final variant in AppGlassVariant.values) {
        await tester.pumpWidget(host(variant: variant));
        await tester.pumpAndSettle();
        final filter = tester.widget<BackdropFilter>(
          find.byType(BackdropFilter),
        );
        expect(filter.filter, ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10));
      }
    });

    testWidgets('Reduce Transparency renders a solid surface without blur', (
      tester,
    ) async {
      await tester.pumpWidget(host(reduceTransparency: true));
      await tester.pumpAndSettle();
      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.text('玻璃'), findsOneWidget);
      expect(AppGlassSurface.maxBlurSigma, 10);
    });

    testWidgets('high contrast fallback also removes blur', (tester) async {
      await tester.pumpWidget(host(highContrast: true));
      await tester.pumpAndSettle();
      expect(find.byType(BackdropFilter), findsNothing);
    });

    testWidgets('AI overlay respects Reduce Transparency', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: AppGlassAccessibility(
            reduceTransparency: true,
            child: const Scaffold(
              body: AppAiProcessingOverlay(visible: true, title: '正在识别小票'),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.text('正在识别小票'), findsOneWidget);
    });
  });
}
