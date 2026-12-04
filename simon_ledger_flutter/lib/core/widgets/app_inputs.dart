import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_tokens.dart';
import 'app_buttons.dart';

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

/// Pill search field with a clear action that only appears for non-empty text.
class AppSearchField extends StatefulWidget {
  const AppSearchField({
    super.key,
    required this.controller,
    this.hint = '搜索',
    this.suffixText,
    this.onChanged,
    this.onSubmitted,
    this.focusNode,
    this.autofocus = false,
    this.enabled = true,
  });

  final TextEditingController controller;
  final String hint;
  final String? suffixText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final bool autofocus;
  final bool enabled;

  @override
  State<AppSearchField> createState() => _AppSearchFieldState();
}

class _AppSearchFieldState extends State<AppSearchField> {
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: widget.controller,
      builder: (context, value, _) {
        return TextField(
          controller: widget.controller,
          focusNode: widget.focusNode,
          autofocus: widget.autofocus,
          enabled: widget.enabled,
          onChanged: widget.onChanged,
          onSubmitted: widget.onSubmitted,
          textInputAction: TextInputAction.search,
          style: context.text.body,
          decoration: InputDecoration(
            hintText: widget.hint,
            hintStyle: context.text.caption,
            filled: true,
            fillColor: colorScheme.surfaceContainerLow,
            prefixIcon: Icon(
              Icons.search_rounded,
              size: AppIconSize.md,
              color: colorScheme.onSurfaceVariant,
            ),
            prefixIconConstraints: const BoxConstraints(
              minWidth: AppLayout.minTapTarget,
              minHeight: AppLayout.minTapTarget,
            ),
            suffixIcon: widget.suffixText == null && value.text.isEmpty
                ? null
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.suffixText != null)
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
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      if (value.text.isNotEmpty)
                        IconButton(
                          tooltip: '清除搜索',
                          onPressed: () {
                            widget.controller.clear();
                            widget.onChanged?.call('');
                          },
                          icon: Icon(
                            Icons.close_rounded,
                            size: AppIconSize.sm,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppSpace.lg,
              vertical: AppSpace.md,
            ),
            isDense: true,
            border: const OutlineInputBorder(
              borderRadius: AppBorderRadius.pill,
              borderSide: BorderSide.none,
            ),
            enabledBorder: const OutlineInputBorder(
              borderRadius: AppBorderRadius.pill,
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: AppBorderRadius.pill,
              borderSide: BorderSide(
                color: colorScheme.primary.withValues(alpha: 0.45),
              ),
            ),
          ),
        );
      },
    );
  }
}
