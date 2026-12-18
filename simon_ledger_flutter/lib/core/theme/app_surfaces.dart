import 'package:flutter/material.dart';

/// Semantic surface tiers for light and dark themes.
///
/// Business pages consume these opaque roles instead of hand-tuning alpha
/// values on `surfaceContainer*`, `outlineVariant` or accent colors. Alpha
/// blending for soft fills/borders is centralized here so one tier definition
/// drives every page. Content surfaces remain solid (M3); glass belongs only
/// to the floating navigation/AI overlay components.
extension AppSurfaceTokens on ColorScheme {
  /// Standard opaque card / sheet surface.
  Color get surfaceCard => surface;

  /// Quiet inset surface (list sub-blocks, grouped rows).
  Color get surfaceSubtle => surfaceContainerLow;

  /// Muted control / chip / secondary block surface.
  Color get surfaceMuted => surfaceContainerHigh;

  /// Strongest neutral tier (empty-state tiles, pressed neutral fills).
  Color get surfaceStrong => surfaceContainerHighest;

  /// Hairline neutral border for cards, lists and dividers.
  Color get borderSubtle => outlineVariant;

  /// Registered M3 container roles used as opaque soft backgrounds.
  Color get accentSoft => primaryContainer;
  Color get warningSoft => tertiaryContainer;
  Color get dangerSoft => errorContainer;

  /// Soft 10% accent wash composited over the card surface.
  Color soft(Color accent) =>
      Color.alphaBlend(accent.withValues(alpha: 0.10), surface);

  /// Quiet 16% accent wash for emphasized status tiles.
  Color softStrong(Color accent) =>
      Color.alphaBlend(accent.withValues(alpha: 0.16), surface);

  /// 24% accent hairline composited over the card surface.
  Color borderTint(Color accent) =>
      Color.alphaBlend(accent.withValues(alpha: 0.24), surface);

  /// Stronger accent border for focused/selected content.
  Color borderStrong(Color accent) =>
      Color.alphaBlend(accent.withValues(alpha: 0.50), surface);

  /// Subtle elevation shadow tint (kept translucent for BoxShadow).
  Color get shadowSoft => shadow.withValues(alpha: 0.08);

  /// Subtle barrier/scrim tint for transient overlays.
  Color get scrimSubtle => scrim.withValues(alpha: 0.12);

  /// Dim overlay behind busy loading indicators.
  Color get surfaceOverlay => surface.withValues(alpha: 0.50);

  /// Floating tray fade gradient tiers.
  Color get surfaceFadeStart => surface.withValues(alpha: 0);
  Color get surfaceFadeMid => surface.withValues(alpha: 0.72);
  Color get surfaceFadeEnd => surface;
}

/// Fixed fade tiers for custom surface colors passed into shared chrome.
extension AppSurfaceFade on Color {
  Color get fadeStart => withValues(alpha: 0);
  Color get fadeMid => withValues(alpha: 0.72);
  Color get fadeEnd => withValues(alpha: 1);
}
