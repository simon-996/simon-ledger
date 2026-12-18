import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import 'app_components.dart';
import 'app_glass.dart';

@immutable
class AppTabDestination {
  const AppTabDestination({
    required this.icon,
    required this.label,
    this.badgeCount = 0,
  });

  final IconData icon;
  final String label;
  final int badgeCount;
}

/// The iOS 26-style floating tab bar. Four equal-width cells keep their
/// geometry stable; a separate tinted glass capsule slides behind the active
/// one and follows the pager during a drag. The rest of the bar stays quiet.
/// It slides away on scroll down and comes back on scroll up.
class AppFloatingTabBar extends StatelessWidget {
  const AppFloatingTabBar({
    super.key,
    required this.selectedIndex,
    required this.destinations,
    required this.onSelected,
    this.visible = true,
    this.selectionProgress,
  });

  final int selectedIndex;
  final List<AppTabDestination> destinations;
  final ValueChanged<int> onSelected;
  final bool visible;

  /// Fractional pager position (0.0–3.0 on phones). When provided, the glass
  /// capsule follows the finger during a page drag instead of waiting for the
  /// page to cross its halfway point and then animating on its own.
  final ValueListenable<double>? selectionProgress;

  /// Height occupied by the bar, used by pages that need to lift a bottom
  /// action above it when the keyboard opens.
  static double occupiedHeight(BuildContext context) {
    return MediaQuery.paddingOf(context).bottom +
        AppTheme.floatingNavigationHeight;
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final duration = reduced ? Duration.zero : AppMotion.normal;

    return RepaintBoundary(
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedSlide(
          offset: visible ? Offset.zero : const Offset(0, 1.35),
          duration: duration,
          curve: AppMotion.emphasized,
          child: SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(6, 6, 6, 8),
            child: Align(
              alignment: Alignment.bottomCenter,
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    // Keep every destination in an equal-width cell and slide a
                    // separate glass capsule behind it. Animating item widths
                    // made the row briefly wider than its viewport and shifted
                    // the icon/text centers during every tab change.
                    final barWidth = math.min(
                      312.0,
                      math.max(0.0, constraints.maxWidth - 24),
                    );
                    final contentWidth = barWidth - 10;
                    final itemWidth = contentWidth / destinations.length;
                    final capsuleWidth = itemWidth + 8;
                    final progress = selectedIndex
                        .toDouble()
                        .clamp(0.0, destinations.length - 1)
                        .toDouble();
                    final capsule = IgnorePointer(
                      child: AppLiquidLens(
                        key: const ValueKey('floating-tab-selection'),
                        borderRadius: AppRadius.card,
                        child: const SizedBox.expand(),
                      ),
                    );
                    final items = Row(
                      children: [
                        for (var i = 0; i < destinations.length; i++)
                          Expanded(
                            child: _FloatingTabItem(
                              key: ValueKey(
                                'floating-tab-${destinations[i].label}',
                              ),
                              destination: destinations[i],
                              selected: i == selectedIndex,
                              onTap: () {
                                if (i == selectedIndex) return;
                                HapticFeedback.selectionClick();
                                onSelected(i);
                              },
                            ),
                          ),
                      ],
                    );

                    Widget tabStack(
                      double rawProgress,
                      Widget items, {
                      required bool animate,
                    }) {
                      final value = rawProgress
                          .clamp(0.0, destinations.length - 1)
                          .toDouble();
                      final left = value * itemWidth - 4;
                      return Stack(
                        clipBehavior: Clip.none,
                        children: [
                          if (animate)
                            AnimatedPositioned(
                              duration: duration,
                              curve: AppMotion.emphasized,
                              left: left,
                              top: 0,
                              width: capsuleWidth,
                              height: 56,
                              child: capsule,
                            )
                          else
                            Positioned(
                              left: left,
                              top: 0,
                              width: capsuleWidth,
                              height: 56,
                              child: capsule,
                            ),
                          items,
                        ],
                      );
                    }

                    return SizedBox(
                      width: barWidth,
                      child: AppGlassSurface(
                        borderRadius: AppRadius.pill,
                        padding: const EdgeInsets.all(5),
                        blurSigma: 10,
                        variant: AppGlassVariant.clear,
                        enableBlur: visible,
                        child: SizedBox(
                          height: 56,
                          child: selectionProgress == null
                              ? tabStack(progress, items, animate: true)
                              : ValueListenableBuilder<double>(
                                  valueListenable: selectionProgress!,
                                  child: items,
                                  builder: (context, value, child) =>
                                      tabStack(value, child!, animate: false),
                                ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FloatingTabItem extends StatelessWidget {
  const _FloatingTabItem({
    super.key,
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final AppTabDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final duration = reduced ? Duration.zero : AppMotion.slow;

    return Semantics(
      button: true,
      selected: selected,
      label: destination.label,
      excludeSemantics: true,
      child: AppPressable(
        pressedScale: 0.96,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            height: 56,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: 26,
                  height: 22,
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: [
                      Icon(
                        destination.icon,
                        size: 20,
                        color: selected
                            ? colorScheme.primary
                            : colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.88,
                              ),
                      ),
                      if (destination.badgeCount > 0)
                        Positioned(
                          top: 0,
                          right: 0,
                          child: Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: colorScheme.error,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                AnimatedDefaultTextStyle(
                  duration: duration,
                  curve: AppMotion.emphasized,
                  style: TextStyle(
                    color: selected
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant,
                    fontSize: 11.5,
                    height: 1,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    letterSpacing: -0.1,
                  ),
                  child: Text(
                    destination.label,
                    maxLines: 1,
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Wide layouts get a vertical glass dock instead of stretching the phone
/// tab bar across the desktop.
class AppGlassSidebar extends StatelessWidget {
  const AppGlassSidebar({
    super.key,
    required this.selectedIndex,
    required this.destinations,
    required this.onSelected,
  });

  final int selectedIndex;
  final List<AppTabDestination> destinations;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return RepaintBoundary(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 12, 4, 12),
        child: AppGlassSurface(
          borderRadius: AppRadius.card,
          padding: const EdgeInsets.fromLTRB(7, 14, 7, 14),
          blurSigma: 10,
          variant: AppGlassVariant.clear,
          enableBlur: true,
          child: SizedBox(
            width: 54,
            child: Column(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        colorScheme.primary,
                        colorScheme.primary.withValues(alpha: 0.72),
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: colorScheme.primary.withValues(alpha: 0.28),
                        blurRadius: 18,
                        spreadRadius: -6,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: const Icon(
                    CupertinoIcons.book,
                    size: 19,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 22),
                for (var i = 0; i < destinations.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: _SidebarTabItem(
                      destination: destinations[i],
                      selected: i == selectedIndex,
                      onTap: () {
                        if (i == selectedIndex) return;
                        HapticFeedback.selectionClick();
                        onSelected(i);
                      },
                    ),
                  ),
                const Spacer(),
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colorScheme.primary.withValues(alpha: 0.45),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SidebarTabItem extends StatelessWidget {
  const _SidebarTabItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final AppTabDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Semantics(
      button: true,
      selected: selected,
      label: destination.label,
      excludeSemantics: true,
      child: AppPressable(
        pressedScale: 0.96,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AppLiquidLens(
            selected: selected,
            borderRadius: AppRadius.md,
            child: SizedBox(
              width: 54,
              height: 52,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    destination.icon,
                    size: 21,
                    color: selected
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    destination.label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected
                          ? colorScheme.primary
                          : colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
