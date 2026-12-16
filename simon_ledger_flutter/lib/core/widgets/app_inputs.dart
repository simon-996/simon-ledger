import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import 'app_buttons.dart';
import 'app_components.dart';

/// Theme-bound text field: optional leading icon, inline validation and a
/// password reveal action that keeps the 48px tap target.
class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    this.controller,
    this.label,
    this.hint,
    this.prefixIcon,
    this.prefixIconColor,
    this.errorText,
    this.helperText,
    this.maxLength,
    this.maxLengthEnforcement,
    this.obscureText = false,
    this.showPasswordToggle = false,
    this.passwordToggleKey,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.keyboardType,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
    this.focusNode,
    this.autofocus = false,
    this.enabled = true,
    this.maxLines = 1,
    this.minLines,
    this.textCapitalization = TextCapitalization.none,
  });

  final TextEditingController? controller;
  final String? label;
  final String? hint;
  final IconData? prefixIcon;
  final Color? prefixIconColor;
  final String? errorText;
  final String? helperText;
  final int? maxLength;
  final MaxLengthEnforcement? maxLengthEnforcement;
  final bool obscureText;
  final bool showPasswordToggle;
  final Key? passwordToggleKey;
  final bool autocorrect;
  final bool enableSuggestions;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final bool autofocus;
  final bool enabled;
  final int? maxLines;
  final int? minLines;
  final TextCapitalization textCapitalization;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  late bool _obscured = widget.obscureText;

  @override
  void didUpdateWidget(covariant AppTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.obscureText) _obscured = false;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final showToggle = widget.showPasswordToggle && widget.obscureText;
    return TextField(
      controller: widget.controller,
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      enabled: widget.enabled,
      obscureText: showToggle ? _obscured : widget.obscureText,
      autocorrect: widget.autocorrect,
      enableSuggestions: widget.enableSuggestions,
      maxLength: widget.maxLength,
      maxLengthEnforcement: widget.maxLengthEnforcement,
      keyboardType: widget.keyboardType,
      textInputAction: widget.textInputAction,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      maxLines: widget.obscureText ? 1 : widget.maxLines,
      minLines: widget.minLines,
      textCapitalization: widget.textCapitalization,
      style: context.text.input,
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.hint,
        errorText: widget.errorText,
        helperText: widget.helperText,
        prefixIcon: widget.prefixIcon == null
            ? null
            : Icon(
                widget.prefixIcon,
                size: AppIconSize.md,
                color: widget.prefixIconColor,
              ),
        suffixIcon: showToggle
            ? AppIconButton(
                key: widget.passwordToggleKey,
                icon: _obscured
                    ? Icons.visibility_off_rounded
                    : Icons.visibility_rounded,
                tooltip: _obscured ? '显示密码' : '隐藏密码',
                onPressed: widget.enabled
                    ? () => setState(() => _obscured = !_obscured)
                    : null,
              )
            : null,
        suffixIconColor: colorScheme.onSurfaceVariant,
      ),
    );
  }
}

/// Shared pill shell used by the top search and select controls so both
/// families keep the same height, radius, surface and hairline border.
class _AppFieldShell extends StatelessWidget {
  const _AppFieldShell({
    required this.child,
    this.focused = false,
    this.highlighted = false,
  });

  final Widget child;
  final bool focused;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final emphasized = focused || highlighted;
    final borderColor = highlighted
        ? colorScheme.error.withValues(alpha: 0.72)
        : focused
        ? colorScheme.primary.withValues(alpha: 0.55)
        : colorScheme.outlineVariant.withValues(alpha: 0.72);
    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : AppMotion.fast,
      curve: AppMotion.standard,
      height: AppLayout.minTapTarget,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        borderRadius: AppBorderRadius.pill,
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: AppBorderRadius.pill,
        border: Border.all(
          color: borderColor,
          width: AppSelectionStyles.borderWidth(selected: emphasized),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: AppBorderRadius.pill,
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}

/// Soft lavender tile carrying the field's line icon, matching the account
/// card language without changing the page backdrop.
class _AppFieldBadge extends StatelessWidget {
  const _AppFieldBadge({
    required this.icon,
    this.danger = false,
    this.iconColor,
  });

  final IconData icon;
  final bool danger;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('app-field-leading-badge'),
      width: AppLayout.fieldBadge,
      height: AppLayout.fieldBadge,
      decoration: BoxDecoration(
        color: danger
            ? colorScheme.errorContainer.withValues(alpha: 0.72)
            : colorScheme.primaryContainer,
        borderRadius: AppBorderRadius.sm,
      ),
      alignment: Alignment.center,
      child: Icon(
        icon,
        size: AppIconSize.sm,
        color: danger ? colorScheme.error : (iconColor ?? colorScheme.primary),
      ),
    );
  }
}

/// Solid pill select field that opens a picker. Mirrors [AppSearchField] so
/// top-of-page ledger selectors and search fields read as one control family.
class AppSelectField extends StatelessWidget {
  const AppSelectField({
    super.key,
    required this.label,
    this.meta,
    this.leadingIcon,
    this.leadingIconColor,
    this.highlighted = false,
    this.mutedLabel = false,
    this.semanticLabel,
    required this.onTap,
  });

  final String label;
  final String? meta;
  final IconData? leadingIcon;
  final Color? leadingIconColor;
  final bool highlighted;
  final bool mutedLabel;
  final String? semanticLabel;
  final VoidCallback? onTap;

  static const double _metaMinContentWidth = 220;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final mutedColor = colorScheme.onSurfaceVariant;
    final iconColor = highlighted ? colorScheme.error : mutedColor;
    final startInset = leadingIcon == null ? AppSpace.lg : AppSpace.sm;
    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: semanticLabel != null,
      child: _AppFieldShell(
        highlighted: highlighted,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.only(left: startInset, right: AppSpace.lg),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final showMeta =
                    meta != null &&
                    constraints.maxWidth >= _metaMinContentWidth;
                return Row(
                  children: [
                    if (leadingIcon != null) ...[
                      _AppFieldBadge(
                        icon: leadingIcon!,
                        danger: highlighted,
                        iconColor: leadingIconColor,
                      ),
                      const SizedBox(width: AppSpace.md),
                    ],
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.listTitle.copyWith(
                          color: mutedLabel
                              ? mutedColor
                              : colorScheme.onSurface,
                          fontWeight: AppTheme.emphasisWeight,
                        ),
                      ),
                    ),
                    if (showMeta) ...[
                      const SizedBox(width: AppSpace.sm),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: constraints.maxWidth * 0.42,
                        ),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerHigh.withValues(
                              alpha: 0.64,
                            ),
                            borderRadius: AppBorderRadius.pill,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpace.sm,
                              vertical: AppSpace.xs,
                            ),
                            child: Text(
                              meta!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.micro.copyWith(
                                color: mutedColor,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(width: AppSpace.sm),
                    Icon(
                      Icons.expand_more_rounded,
                      size: AppIconSize.md,
                      color: iconColor,
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Pill search field with a clear action that only appears for non-empty text.
class AppSearchField extends StatefulWidget {
  const AppSearchField({
    super.key,
    required this.controller,
    this.hint = '搜索',
    this.leadingIcon = Icons.search_rounded,
    this.suffixText,
    this.trailing,
    this.showClear = true,
    this.textCapitalization = TextCapitalization.none,
    this.keyboardType,
    this.onChanged,
    this.onSubmitted,
    this.focusNode,
    this.autofocus = false,
    this.enabled = true,
  });

  final TextEditingController controller;
  final String hint;
  final IconData leadingIcon;
  final String? suffixText;
  final Widget? trailing;
  final bool showClear;
  final TextCapitalization textCapitalization;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final bool autofocus;
  final bool enabled;

  @override
  State<AppSearchField> createState() => _AppSearchFieldState();
}

class _AppSearchFieldState extends State<AppSearchField> {
  FocusNode? _internalFocusNode;
  bool _focused = false;

  FocusNode get _focusNode =>
      widget.focusNode ?? (_internalFocusNode ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocusChange);
    _focused = _focusNode.hasFocus;
  }

  @override
  void didUpdateWidget(covariant AppSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _internalFocusNode)?.removeListener(
        _handleFocusChange,
      );
      _focusNode.addListener(_handleFocusChange);
      _focused = _focusNode.hasFocus;
    }
  }

  @override
  void dispose() {
    (widget.focusNode ?? _internalFocusNode)?.removeListener(
      _handleFocusChange,
    );
    _internalFocusNode?.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    final focused = _focusNode.hasFocus;
    if (_focused == focused) return;
    setState(() => _focused = focused);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final mutedColor = colorScheme.onSurfaceVariant;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: widget.controller,
      builder: (context, value, _) {
        final clearVisible = widget.showClear && value.text.isNotEmpty;
        final hasSuffix = widget.suffixText != null;
        return _AppFieldShell(
          focused: _focused,
          child: Row(
            children: [
              const SizedBox(width: AppSpace.sm),
              _AppFieldBadge(icon: widget.leadingIcon),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: TextField(
                  controller: widget.controller,
                  focusNode: _focusNode,
                  autofocus: widget.autofocus,
                  enabled: widget.enabled,
                  onChanged: widget.onChanged,
                  onSubmitted: widget.onSubmitted,
                  textInputAction: TextInputAction.search,
                  textCapitalization: widget.textCapitalization,
                  keyboardType: widget.keyboardType,
                  maxLines: 1,
                  textAlignVertical: TextAlignVertical.center,
                  style: context.text.body,
                  cursorColor: colorScheme.primary,
                  decoration: InputDecoration(
                    hintText: widget.hint,
                    hintStyle: context.text.caption,
                    filled: false,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    errorBorder: InputBorder.none,
                    focusedErrorBorder: InputBorder.none,
                  ),
                ),
              ),
              if (hasSuffix)
                Padding(
                  padding: const EdgeInsets.only(
                    left: AppSpace.sm,
                    right: AppSpace.xxs,
                  ),
                  child: Text(
                    widget.suffixText!,
                    maxLines: 1,
                    style: context.text.micro.copyWith(
                      fontWeight: FontWeight.w500,
                      color: mutedColor,
                    ),
                  ),
                ),
              if (clearVisible)
                IconButton(
                  tooltip: '清除搜索',
                  onPressed: widget.enabled
                      ? () {
                          widget.controller.clear();
                          widget.onChanged?.call('');
                        }
                      : null,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: AppLayout.minTapTarget,
                    minHeight: AppLayout.minTapTarget,
                  ),
                  icon: Icon(
                    Icons.close_rounded,
                    size: AppIconSize.sm,
                    color: mutedColor,
                  ),
                ),
              if (widget.trailing != null) ...[
                Container(
                  width: AppSpace.hairline,
                  height: AppSpace.xl,
                  color: colorScheme.outlineVariant.withValues(alpha: 0.72),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: AppSpace.xxs),
                  child: widget.trailing!,
                ),
              ] else if (!clearVisible && !hasSuffix)
                const SizedBox(width: AppSpace.lg),
            ],
          ),
        );
      },
    );
  }
}
