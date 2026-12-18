import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'app_components.dart';

/// One option for [AppSegmentedControl].
class AppSelectionOption<T> {
  const AppSelectionOption({
    required this.value,
    required this.label,
    this.icon,
    this.key,
  });

  final T value;
  final String label;
  final IconData? icon;
  final Key? key;
}

/// Unified solid choice pill used by every single-select surface.
///
/// Visual treatment lives in [AppSelectionStyles]: selected pills composite
/// the accent at 10% over the opaque lowest surface with a 0.55 accent border;
/// unselected pills sit on the low surface with a quiet hairline outline.
/// Business pages must use this component (or [AppSegmentedControl]) instead
/// of `ChoiceChip`, `FilterChip`, `SegmentedButton` or raw selection styling.
class AppSelectionChip extends StatelessWidget {
  const AppSelectionChip({
    super.key,
    this.optionKey,
    this.tapKey,
    this.label,
    this.child,
    required this.selected,
    this.onTap,
    this.icon,
    this.leading,
    this.accent,
    this.enabled = true,
    this.expand = false,
    this.axis = Axis.horizontal,
    this.compact = false,
    this.minHeight = AppLayout.minTapTarget,
    this.borderRadius = AppBorderRadius.pill,
    this.semanticLabel,
    this.textStyle,
    this.labelWrap = false,
  }) : assert(label != null || child != null);

  /// Key placed on the animated surface so layout and decoration probes can
  /// target the same widget the legacy selection controls exposed.
  final Key? optionKey;

  /// Optional key placed on the [InkWell] tap surface.
  final Key? tapKey;
  final String? label;
  final Widget? child;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;
  final Widget? leading;
  final Color? accent;
  final bool enabled;
  final bool expand;
  final Axis axis;
  final bool compact;
  final double minHeight;
  final BorderRadius borderRadius;
  final String? semanticLabel;
  final TextStyle? textStyle;

  /// Allows long labels (for example currency-rate direction pairs) to wrap
  /// instead of truncating; the pill still keeps the standard 48dp height.
  final bool labelWrap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final effectiveAccent = accent ?? colorScheme.primary;
    final background = AppSelectionStyles.background(
      context,
      selected: selected,
      accent: effectiveAccent,
    );
    final borderColor = AppSelectionStyles.border(
      context,
      selected: selected,
      accent: effectiveAccent,
    );
    final foreground = enabled
        ? AppSelectionStyles.foreground(
            context,
            selected: selected,
            accent: effectiveAccent,
          )
        : AppColors.of(context).disabledContent;
    final resolvedTextStyle =
        (textStyle ??
                (axis == Axis.vertical
                    ? theme.textTheme.labelMedium
                    : theme.textTheme.labelLarge))
            ?.copyWith(
              color: foreground,
              fontWeight: selected
                  ? AppTheme.emphasisWeight
                  : FontWeight.w500,
            );

    Widget content;
    if (child != null) {
      content = child!;
    } else if (axis == Axis.vertical) {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null)
            Icon(icon, size: 18, color: foreground)
          // ignore: use_null_aware_elements, build_runner's analyzer cannot parse ?element yet.
          else if (leading != null)
            leading!,
          // ignore: use_null_aware_elements, build_runner's analyzer cannot parse ?element yet.
          if (icon != null || leading != null)
            const SizedBox(height: AppSpace.xs),
          Flexible(
            child: Text(
              label!,
              maxLines: 1,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: resolvedTextStyle,
            ),
          ),
        ],
      );
    } else {
      content = Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: AppSpace.xsPlus),
          ],
          if (icon != null) ...[
            Icon(icon, size: 18, color: foreground),
            // ignore: use_null_aware_elements, build_runner's analyzer cannot parse ?element yet.
            if (leading != null || label != null)
              const SizedBox(width: AppSpace.xsPlus),
          ],
          Flexible(
            child: Text(
              label ?? '',
              maxLines: labelWrap ? null : 1,
              softWrap: labelWrap,
              textAlign: labelWrap ? TextAlign.center : null,
              overflow: labelWrap ? TextOverflow.visible : TextOverflow.ellipsis,
              style: resolvedTextStyle,
            ),
          ),
        ],
      );
    }

    if (semanticLabel != null) {
      content = ExcludeSemantics(child: content);
    }

    final horizontalPadding = axis == Axis.vertical
        ? AppSpace.xs
        : compact
        ? AppSpace.xsPlus
        : leading == null && icon == null && child == null
        ? AppSpace.md
        : AppSpace.sm;
    final verticalPadding = axis == Axis.vertical
        ? AppSpace.xsPlus
        : AppSpace.xs;
    final borderWidth = AppSelectionStyles.borderWidth(selected: selected);
    // Decoration borders add their width as layout padding around the child;
    // subtract it from the inner minimum so the outer tap target stays exactly
    // [minHeight] unless a wrapping label legitimately needs more room.
    final innerMinHeight = tapKey != null
        ? minHeight
        : (minHeight - borderWidth * 2).clamp(0.0, minHeight);

    final surface = AnimatedContainer(
      key: optionKey,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : AppMotion.fast,
      curve: AppMotion.standard,
      constraints: BoxConstraints(minWidth: minHeight, minHeight: minHeight),
      decoration: BoxDecoration(
        color: background,
        borderRadius: borderRadius,
        border: Border.all(color: borderColor, width: borderWidth),
      ),
      child: Material(
        color: AppPalette.transparent,
        borderRadius: borderRadius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: tapKey,
          borderRadius: borderRadius,
          onTap: enabled ? onTap : null,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: innerMinHeight,
              minHeight: innerMinHeight,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: verticalPadding,
              ),
              child: Center(
                widthFactor: axis == Axis.horizontal && !expand ? 1 : null,
                heightFactor: 1,
                child: content,
              ),
            ),
          ),
        ),
      ),
    );

    final sized = expand
        ? SizedBox(width: double.infinity, child: surface)
        : surface;

    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      label: semanticLabel,
      child: sized,
    );
  }
}

/// Capsule segmented single-select control built on [AppSelectionChip].
class AppSegmentedControl<T> extends StatelessWidget {
  const AppSegmentedControl({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.accent,
    this.compact = true,
  });

  final List<AppSelectionOption<T>> options;

  /// Current selection; `null` renders every option as unselected (used by
  /// filters that can carry a custom range outside the preset options).
  final T? value;

  /// `null` disables interaction while an async action is in flight.
  final ValueChanged<T>? onChanged;
  final Color? accent;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var index = 0; index < options.length; index++) ...[
          if (index > 0) const SizedBox(width: AppSpace.xsPlus),
          Expanded(
            child: AppSelectionChip(
              optionKey: options[index].key,
              label: options[index].label,
              icon: options[index].icon,
              selected: options[index].value == value,
              accent: accent,
              compact: compact,
              expand: true,
              enabled: onChanged != null,
              onTap: onChanged == null
                  ? null
                  : () => onChanged!(options[index].value),
            ),
          ),
        ],
      ],
    );
  }
}