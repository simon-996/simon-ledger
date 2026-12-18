import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Opens a bottom sheet with the app's shared modal defaults:
/// full-height scroll control, safe area, drag handle and keyboard-aware
/// layout through [AppSheetScaffold]. Business pages call [showAppSheet]
/// instead of wiring `showModalBottomSheet` options individually.
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
  bool useSafeArea = true,
  bool showDragHandle = true,
  bool isDismissible = true,
  bool enableDrag = true,
  bool transparent = false,
  Color? backgroundColor,
  BoxConstraints? constraints,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useSafeArea: useSafeArea,
    showDragHandle: showDragHandle,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    backgroundColor: transparent ? AppPalette.transparent : backgroundColor,
    constraints: constraints,
    builder: builder,
  );
}

/// Shared bottom-sheet content shell: safe area, keyboard avoidance, the
/// unified 20dp horizontal inset ([AppSpace.sheet]) and optional title block.
class AppSheetScaffold extends StatelessWidget {
  const AppSheetScaffold({
    super.key,
    required this.child,
    this.title,
    this.subtitle,
    this.trailing,
    this.padding = AppSpace.sheet,
    this.applyBottomInset = true,
    this.maxHeightFactor,
  });

  final Widget child;
  final String? title;
  final String? subtitle;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;
  final bool applyBottomInset;
  final double? maxHeightFactor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    var content = child;
    if (title != null || subtitle != null) {
      final body = child;
      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (title != null)
                      Text(title!, style: theme.textTheme.titleLarge),
                    if (subtitle != null) ...[
                      if (title != null) const SizedBox(height: AppSpace.xsPlus),
                      Text(
                        subtitle!,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: AppSpace.sm),
                trailing!,
              ],
            ],
          ),
          const SizedBox(height: AppSpace.md),
          body,
        ],
      );
    }
    if (maxHeightFactor != null) {
      content = ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * maxHeightFactor!,
        ),
        child: content,
      );
    }
    Widget body = SafeArea(
      top: false,
      child: Padding(padding: padding, child: content),
    );
    if (applyBottomInset) {
      body = Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: body,
      );
    }
    return body;
  }
}