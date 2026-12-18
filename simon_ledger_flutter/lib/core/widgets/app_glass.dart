import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// A quiet, Apple-like ambient backdrop. It gives the translucent surfaces
/// something to blur without turning the product into a gradient poster.
class AppBackdrop extends StatelessWidget {
  const AppBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ColoredBox(
      color: dark ? AppPalette.darkBackdrop : AppPalette.backdrop,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: IgnorePointer(
              child: CustomPaint(painter: _AmbientBackdropPainter(dark: dark)),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _AmbientBackdropPainter extends CustomPainter {
  const _AmbientBackdropPainter({required this.dark});

  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()..color = dark ? AppPalette.darkBackdrop : AppPalette.backdrop,
    );

    void blob(Offset center, double radius, Color color) {
      final paint = Paint()
        ..shader = ui.Gradient.radial(
          center,
          radius,
          [color, color.withValues(alpha: 0)],
          [0, 1],
        );
      canvas.drawCircle(center, radius, paint);
    }

    final primary = dark ? AppPalette.darkPrimary : AppPalette.primary;
    blob(
      Offset(size.width * 0.08, -size.height * 0.02),
      math.max(size.width, size.height) * 0.62,
      primary.withValues(alpha: dark ? 0.16 : 0.20),
    );
    blob(
      Offset(size.width * 1.02, size.height * 0.08),
      math.max(size.width, size.height) * 0.5,
      const Color(0xFF38BDF8).withValues(alpha: dark ? 0.10 : 0.16),
    );
    blob(
      Offset(size.width * -0.02, size.height * 0.88),
      math.max(size.width, size.height) * 0.56,
      const Color(0xFF0E8A6D).withValues(alpha: dark ? 0.08 : 0.12),
    );
    blob(
      Offset(size.width * 0.72, size.height * 0.56),
      math.max(size.width, size.height) * 0.58,
      const Color(0xFF818CF8).withValues(alpha: dark ? 0.12 : 0.16),
    );
    blob(
      Offset(size.width * 0.62, size.height * 0.38),
      math.max(size.width, size.height) * 0.56,
      (dark ? AppPalette.darkSurface : Colors.white).withValues(
        alpha: dark ? 0.30 : 0.34,
      ),
    );
  }

  @override
  bool shouldRepaint(covariant _AmbientBackdropPainter oldDelegate) =>
      oldDelegate.dark != dark;
}

/// Glass intensity tier. [clear] is the iOS 26-style lighter capsule used by
/// floating navigation; [regular] is the default for transient overlays.
enum AppGlassVariant { regular, clear }

/// Host-supplied accessibility override for Reduce Transparency.
///
/// Flutter exposes high contrast directly through `MediaQuery` but not the
/// iOS "Reduce Transparency" switch. Native shells can wrap the app with this
/// scope and forward `UIAccessibility.isReduceTransparencyEnabled`; tests can
/// inject it to verify the opaque fallback.
class AppGlassAccessibility extends InheritedWidget {
  const AppGlassAccessibility({
    super.key,
    required this.reduceTransparency,
    required super.child,
  });

  final bool reduceTransparency;

  static bool reduceTransparencyOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<AppGlassAccessibility>()
          ?.reduceTransparency ??
      false;

  @override
  bool updateShouldNotify(AppGlassAccessibility oldWidget) =>
      oldWidget.reduceTransparency != reduceTransparency;
}

/// Frosted glass surface with a hairline specular edge. Use it sparingly:
/// navigation, transient overlays and AI masking. Normal content cards stay
/// opaque. When Reduce Transparency / high contrast is active it degrades to
/// a solid surface without mounting a [BackdropFilter].
class AppGlassSurface extends StatelessWidget {
  const AppGlassSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin = EdgeInsets.zero,
    this.borderRadius = 28,
    this.blurSigma = AppGlassSurface.maxBlurSigma,
    this.enableBlur = false,
    this.variant = AppGlassVariant.regular,
    this.tint,
    this.borderColor,
    this.showHighlight = true,
    this.shadow = true,
  });

  /// Performance red line: effective blur sigma never exceeds 10.
  static const double maxBlurSigma = 10;

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final double borderRadius;
  final double blurSigma;
  final bool enableBlur;
  final AppGlassVariant variant;
  final Color? tint;
  final Color? borderColor;
  final bool showHighlight;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final baseTint = tint ?? (dark ? AppPalette.darkSurface : Colors.white);
    final highContrast = MediaQuery.highContrastOf(context);
    final reduceTransparency =
        highContrast || AppGlassAccessibility.reduceTransparencyOf(context);
    final isRouteCurrent = ModalRoute.isCurrentOf(context) ?? true;
    final shouldBlur =
        enableBlur && isRouteCurrent && !reduceTransparency && blurSigma > 0;
    final clear = variant == AppGlassVariant.clear;
    final boxShadow = shadow
        ? [
            BoxShadow(
              color: (dark ? Colors.black : AppPalette.content).withValues(
                alpha: dark ? 0.24 : 0.08,
              ),
              blurRadius: 16,
              spreadRadius: -6,
              offset: const Offset(0, 8),
            ),
          ]
        : null;
    final resolvedBorderColor =
        borderColor ??
        (dark
            ? AppPalette.darkCardBorder.withValues(alpha: 0.9)
            : Colors.white.withValues(alpha: 0.92));

    if (!shouldBlur) {
      final solid = AppGlassAccessibility.reduceTransparencyOf(context);
      return Container(
        margin: margin,
        padding: padding,
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              baseTint.withValues(
                alpha: solid
                    ? 1.0
                    : (highContrast ? 0.96 : (dark ? 0.90 : 0.92)),
              ),
              baseTint.withValues(
                alpha: solid
                    ? 1.0
                    : (highContrast ? 0.96 : (dark ? 0.82 : 0.84)),
              ),
            ],
          ),
          border: showHighlight || borderColor != null
              ? Border.all(color: resolvedBorderColor, width: 1.0)
              : null,
          boxShadow: boxShadow,
        ),
        child: child,
      );
    }

    final effectiveSigma = math.min(blurSigma, AppGlassSurface.maxBlurSigma);
    return Container(
      margin: margin,
      decoration: BoxDecoration(borderRadius: radius, boxShadow: boxShadow),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(
            sigmaX: effectiveSigma,
            sigmaY: effectiveSigma,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: clear
                    ? [
                        baseTint.withValues(alpha: dark ? 0.44 : 0.50),
                        baseTint.withValues(alpha: dark ? 0.26 : 0.30),
                      ]
                    : [
                        baseTint.withValues(alpha: dark ? 0.62 : 0.68),
                        baseTint.withValues(alpha: dark ? 0.42 : 0.48),
                      ],
              ),
              borderRadius: radius,
              border: showHighlight || borderColor != null
                  ? Border.all(color: resolvedBorderColor, width: 1.0)
                  : null,
            ),
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

/// iOS 26-style transparent crystal lens used for every selection state.
///
/// It deliberately does not paint a solid tint: the parent glass, page and
/// ambient lights remain visible through the lens. Only the child icon and
/// label switch to the interaction primary color.
class AppLiquidLens extends StatelessWidget {
  const AppLiquidLens({
    super.key,
    required this.child,
    this.selected = true,
    this.borderRadius = 999,
    this.padding = EdgeInsets.zero,
    this.margin = EdgeInsets.zero,
  });

  final Widget child;
  final bool selected;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final highContrast = MediaQuery.highContrastOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(borderRadius);
    final selectedHighlight = dark
        ? AppPalette.darkSurfaceStrong
        : Colors.white;

    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 260),
      curve: const Cubic(0.22, 1, 0.36, 1),
      margin: margin,
      padding: padding,
      foregroundDecoration: selected
          ? BoxDecoration(
              borderRadius: radius,
              gradient: RadialGradient(
                center: const Alignment(0.82, 0.9),
                radius: 0.85,
                colors: [
                  colorScheme.primary.withValues(alpha: dark ? 0.20 : 0.12),
                  colorScheme.primary.withValues(alpha: 0),
                ],
              ),
            )
          : null,
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: selected
            ? RadialGradient(
                center: const Alignment(-0.4, -0.7),
                radius: 0.95,
                colors: highContrast
                    ? [
                        selectedHighlight.withValues(alpha: 0.96),
                        selectedHighlight.withValues(alpha: 0.88),
                      ]
                    : [
                        selectedHighlight.withValues(alpha: dark ? 0.92 : 0.80),
                        selectedHighlight.withValues(alpha: dark ? 0.30 : 0.20),
                        selectedHighlight.withValues(alpha: dark ? 0.56 : 0.44),
                      ],
                stops: highContrast ? null : const [0, 0.55, 1],
              )
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  (dark ? AppPalette.darkSurface : AppPalette.surface)
                      .withValues(alpha: 0.36),
                  (dark ? AppPalette.darkSurface : AppPalette.surface)
                      .withValues(alpha: 0.22),
                ],
              ),
        border: Border.all(
          color: selected
              ? (dark
                    ? colorScheme.primary.withValues(alpha: 0.62)
                    : Colors.white.withValues(alpha: 0.96))
              : (dark ? AppPalette.darkCardBorder : AppPalette.cardBorder)
                    .withValues(alpha: 0.72),
          width: selected ? 1.2 : 0.8,
        ),
        boxShadow: selected
            ? [
                BoxShadow(
                  color: colorScheme.primary.withValues(alpha: 0.13),
                  blurRadius: 18,
                  spreadRadius: -5,
                  offset: const Offset(0, 6),
                ),
                BoxShadow(
                  color: (dark ? Colors.black : AppPalette.content).withValues(
                    alpha: dark ? 0.18 : 0.06,
                  ),
                  blurRadius: 10,
                  spreadRadius: -4,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: child,
    );
  }
}

/// A 360° diagonal specular rim: bright top-left, dim middle, soft bottom-right
/// reflection and a hairline dark inner edge for crystal thickness.
class AppSpecularRimPainter extends CustomPainter {
  const AppSpecularRimPainter({
    required this.borderRadius,
    this.borderColor,
    this.dark = false,
  });

  final double borderRadius;
  final Color? borderColor;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final outer = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(borderRadius),
    );
    final inner = RRect.fromRectAndRadius(
      Rect.fromLTWH(1.4, 1.4, size.width - 2.8, size.height - 2.8),
      Radius.circular(math.max(0, borderRadius - 1.4)),
    );

    final shader = ui.Gradient.sweep(
      size.center(Offset.zero) - Offset(0, size.height * 0.18),
      [
        Colors.white.withValues(alpha: dark ? 0.30 : 0.96),
        Colors.white.withValues(alpha: dark ? 0.06 : 0.18),
        Colors.white.withValues(alpha: dark ? 0.16 : 0.62),
        Colors.white.withValues(alpha: dark ? 0.30 : 0.96),
      ],
      const [0, 0.36, 0.72, 1],
      TileMode.clamp,
      math.pi * 0.75,
      math.pi * 2.0,
    );

    canvas.drawRRect(
      outer,
      Paint()
        ..shader = shader
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    canvas.drawRRect(
      inner,
      Paint()
        ..color = borderColor ?? Colors.black.withValues(alpha: 0.06)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8,
    );
  }

  @override
  bool shouldRepaint(covariant AppSpecularRimPainter oldDelegate) {
    return oldDelegate.borderRadius != borderRadius ||
        oldDelegate.borderColor != borderColor ||
        oldDelegate.dark != dark;
  }
}

/// A compact circular glass action, for things like close, search and share.
class AppGlassIconButton extends StatelessWidget {
  const AppGlassIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.size = 42,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return AppGlassSurface(
      borderRadius: AppRadius.pill,
      padding: EdgeInsets.zero,
      blurSigma: 18,
      shadow: false,
      child: SizedBox(
        width: size,
        height: size,
        child: IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          icon: Icon(
            icon,
            size: 20,
            color: colorScheme.onSurface.withValues(alpha: 0.86),
          ),
        ),
      ),
    );
  }
}
