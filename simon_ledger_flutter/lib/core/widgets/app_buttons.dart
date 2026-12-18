import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'app_components.dart';

enum AppButtonVariant {
  primary,
  secondary,
  destructive,
  subtleDestructive,
  text,
}

/// Semantic button with a fixed height contract so business pages never need
/// to restyle [FilledButton], [OutlinedButton] or [TextButton] locally.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.icon,
    this.leading,
    this.loading = false,
    this.loadingLabel,
    this.expand = false,
    this.alignment,
    this.semanticLabel,
    this.buttonKey,
  });

  const AppButton.primary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.leading,
    this.loading = false,
    this.loadingLabel,
    this.expand = false,
    this.semanticLabel,
    this.buttonKey,
  }) : variant = AppButtonVariant.primary,
       alignment = null;

  const AppButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.leading,
    this.loading = false,
    this.loadingLabel,
    this.expand = false,
    this.semanticLabel,
    this.buttonKey,
  }) : variant = AppButtonVariant.secondary,
       alignment = null;

  const AppButton.destructive({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.leading,
    this.loading = false,
    this.loadingLabel,
    this.expand = false,
    this.semanticLabel,
    this.buttonKey,
  }) : variant = AppButtonVariant.destructive,
       alignment = null;

  const AppButton.subtleDestructive({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.leading,
    this.loading = false,
    this.loadingLabel,
    this.expand = false,
    this.semanticLabel,
    this.buttonKey,
  }) : variant = AppButtonVariant.subtleDestructive,
       alignment = null;

  const AppButton.text({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.leading,
    this.loading = false,
    this.loadingLabel,
    this.expand = false,
    this.alignment,
    this.semanticLabel,
    this.buttonKey,
  }) : variant = AppButtonVariant.text;

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final IconData? icon;
  final Widget? leading;
  final bool loading;

  /// Text shown while [loading] is true. Falls back to [label] when omitted.
  final String? loadingLabel;
  final bool expand;
  final Alignment? alignment;
  final String? semanticLabel;

  /// Key forwarded to the underlying Material button for widget-level tests/targets.
  final Key? buttonKey;

  bool get _enabled => onPressed != null && !loading;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final effectiveOnPressed = _enabled ? onPressed : null;
    final content = _ButtonContent(
      label: label,
      loadingLabel: loadingLabel,
      icon: icon,
      leading: leading,
      loading: loading,
      fallbackSpinnerColor: _spinnerColor(colorScheme),
    );
    final button = switch (variant) {
      AppButtonVariant.primary => FilledButton(
        key: buttonKey,
        onPressed: effectiveOnPressed,
        child: content,
      ),
      AppButtonVariant.destructive => FilledButton(
        key: buttonKey,
        onPressed: effectiveOnPressed,
        style: AppTheme.destructiveFilledButtonStyle(colorScheme),
        child: content,
      ),
      AppButtonVariant.secondary => OutlinedButton(
        key: buttonKey,
        onPressed: effectiveOnPressed,
        style: AppTheme.secondaryButtonStyle(context),
        child: content,
      ),
      AppButtonVariant.subtleDestructive => OutlinedButton(
        key: buttonKey,
        onPressed: effectiveOnPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: colorScheme.error,
          backgroundColor: colorScheme.errorContainer.withValues(alpha: 0.10),
          disabledForegroundColor: colorScheme.error.withValues(alpha: 0.55),
          side: BorderSide.none,
          minimumSize: const Size(0, AppTheme.secondaryActionHeight),
          tapTargetSize: MaterialTapTargetSize.padded,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.page,
            vertical: AppSpace.compactInset,
          ),
          shape: const RoundedRectangleBorder(
            borderRadius: AppBorderRadius.pill,
          ),
        ),
        child: content,
      ),
      AppButtonVariant.text => TextButton(
        key: buttonKey,
        onPressed: effectiveOnPressed,
        style: alignment == null
            ? null
            : TextButton.styleFrom(alignment: alignment),
        child: content,
      ),
    };

    final labelled = Semantics(
      button: true,
      enabled: _enabled,
      label: semanticLabel ?? label,
      child: AppPressable(enabled: _enabled, child: button),
    );
    if (!expand) return labelled;
    return SizedBox(width: double.infinity, child: labelled);
  }

  Color _spinnerColor(ColorScheme colorScheme) {
    return switch (variant) {
      AppButtonVariant.primary => colorScheme.onPrimary,
      AppButtonVariant.destructive => colorScheme.onError,
      AppButtonVariant.secondary ||
      AppButtonVariant.text => colorScheme.primary,
      AppButtonVariant.subtleDestructive => colorScheme.error,
    };
  }
}

class _ButtonContent extends StatelessWidget {
  const _ButtonContent({
    required this.label,
    required this.loadingLabel,
    required this.icon,
    required this.leading,
    required this.loading,
    required this.fallbackSpinnerColor,
  });

  final String label;
  final String? loadingLabel;
  final IconData? icon;
  final Widget? leading;
  final bool loading;

  /// Used when the surrounding button does not inject a resolved icon color.
  final Color fallbackSpinnerColor;

  @override
  Widget build(BuildContext context) {
    final visibleLabel = loading ? (loadingLabel ?? label) : label;
    // [ButtonStyleButton] injects an [IconTheme] whose color resolves from the
    // button foreground color, including the disabled foreground. Reusing it
    // keeps the loading spinner as legible as the label instead of painting
    // the enabled accent on a disabled background.
    final spinnerColor = IconTheme.of(context).color ?? fallbackSpinnerColor;
    final children = <Widget>[
      if (loading)
        SizedBox.square(
          dimension: AppIconSize.xs,
          child: CircularProgressIndicator(strokeWidth: 2, color: spinnerColor),
        )
      else if (leading != null)
        leading!
      else if (icon != null)
        Icon(icon, size: AppIconSize.sm),
      if (loading || leading != null || icon != null)
        const SizedBox(width: AppSpace.sm),
      Flexible(
        child: Text(
          visibleLabel,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
        ),
      ),
    ];
    return Row(mainAxisSize: MainAxisSize.min, children: children);
  }
}

/// Square icon action with a mandatory tooltip and optional selected state.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.selected = false,
    this.semanticLabel,
  }) : assert(tooltip.length > 0);

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool selected;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        selected: selected,
        label: semanticLabel ?? tooltip,
        child: AppPressable(
          enabled: onPressed != null,
          child: IconButton(
            onPressed: onPressed,
            icon: Icon(icon, size: AppIconSize.md),
            style: IconButton.styleFrom(
              foregroundColor: selected
                  ? colorScheme.primary
                  : colorScheme.onSurfaceVariant,
              backgroundColor: selected
                  ? colorScheme.primaryContainer.withValues(alpha: 0.55)
                  : Colors.transparent,
              disabledForegroundColor: colorScheme.onSurfaceVariant.withValues(
                alpha: 0.45,
              ),
              minimumSize: const Size.square(AppLayout.minTapTarget),
              visualDensity: VisualDensity.standard,
              shape: const RoundedRectangleBorder(
                borderRadius: AppBorderRadius.sm,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
