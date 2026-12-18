import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_components.dart';
import '../../../../core/widgets/app_sheets.dart';
import '../../../../core/widgets/app_inputs.dart';
import '../../../../core/widgets/app_selection.dart';
import '../../../../core/widgets/currency_widgets.dart';

export 'transaction_split_summary.dart';
export 'transaction_date_control.dart';

const transactionAmountControlHeight = 58.0;

Color transactionAccentColor(BuildContext context, int transactionType) {
  return AppColors.of(context).transaction(transactionType);
}

Color transactionOnAccentColor(BuildContext context, int transactionType) {
  return AppColors.of(context).onTransaction(transactionType);
}

/// Applies the active transaction type's semantic accent to primary controls
/// and filled actions so quick entry and edit share one selection language.
ThemeData transactionAccentTheme(BuildContext context, int transactionType) {
  final baseTheme = Theme.of(context);
  final baseScheme = baseTheme.colorScheme;
  final isDark = baseTheme.brightness == Brightness.dark;
  final accent = isDark && transactionType == 0
      ? baseScheme.primary
      : transactionAccentColor(context, transactionType);
  final onAccent = isDark && transactionType == 0
      ? baseScheme.onPrimary
      : transactionOnAccentColor(context, transactionType);
  final colorScheme = baseScheme.copyWith(
    primary: accent,
    onPrimary: onAccent,
    primaryContainer: baseScheme.softStrong(accent),
    onPrimaryContainer: accent,
  );
  final disabledBackground = baseScheme.surfaceContainerHighest;
  final disabledForeground = baseScheme.onSurfaceVariant;
  final filledButtonStyle =
      baseTheme.filledButtonTheme.style ?? const ButtonStyle();
  final textButtonStyle =
      baseTheme.textButtonTheme.style ?? const ButtonStyle();
  final outlinedButtonStyle =
      baseTheme.outlinedButtonTheme.style ?? const ButtonStyle();

  return baseTheme.copyWith(
    colorScheme: colorScheme,
    filledButtonTheme: FilledButtonThemeData(
      style: filledButtonStyle.copyWith(
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return disabledBackground;
          }
          return accent;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return disabledForeground;
          }
          return onAccent;
        }),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: textButtonStyle.copyWith(
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return disabledForeground;
          }
          return accent;
        }),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: outlinedButtonStyle.copyWith(
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return baseScheme.onSurfaceVariant;
          }
          return accent;
        }),
      ),
    ),
  );
}

class TransactionTypeSelector extends StatelessWidget {
  const TransactionTypeSelector({
    super.key,
    required this.selectedType,
    required this.onChanged,
    this.borderRadius = AppBorderRadius.pill,
    this.usePrimaryAccent = false,
  });

  final int selectedType;
  final ValueChanged<int> onChanged;
  final BorderRadius borderRadius;
  final bool usePrimaryAccent;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    const options = <(int, String, IconData)>[
      (0, '支出', Icons.remove_rounded),
      (1, '收入', Icons.add_rounded),
      (2, '结清', Icons.handshake_outlined),
    ];
    return Row(
      children: [
        for (var index = 0; index < options.length; index++) ...[
          if (index > 0) const SizedBox(width: AppSpace.xsPlus),
          Expanded(
            child: Builder(
              builder: (context) {
                final (value, label, icon) = options[index];
                final selected = selectedType == value;
                return AppSelectionChip(
                  optionKey: ValueKey('transaction-type-option-$value'),
                  label: label,
                  icon: icon,
                  selected: selected,
                  accent: usePrimaryAccent
                      ? primary
                      : transactionAccentColor(context, value),
                  borderRadius: borderRadius,
                  compact: true,
                  expand: true,
                  onTap: selected ? null : () => onChanged(value),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

/// How the bookkeeping form treats a row: spending from the shared pool, paid
/// by one member, or kept in the ledger totals without touching settlement.
enum TransactionPaymentMode { shared, advance, recordOnly }

class PaymentModePanel extends StatelessWidget {
  const PaymentModePanel({
    super.key,
    required this.mode,
    this.isIncome = false,
    required this.description,
    required this.onChanged,
  });

  final TransactionPaymentMode mode;
  final bool isIncome;
  final String description;
  final ValueChanged<TransactionPaymentMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final options = <(TransactionPaymentMode, String, IconData)>[
      (
        TransactionPaymentMode.shared,
        isIncome ? '共同收入' : '共同支出',
        Icons.account_balance_wallet_outlined,
      ),
      if (!isIncome)
        (TransactionPaymentMode.advance, '个人垫付', Icons.person_outline_rounded),
      (TransactionPaymentMode.recordOnly, '纯记账', Icons.receipt_long_outlined),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (var index = 0; index < options.length; index++) ...[
              if (index > 0) const SizedBox(width: AppSpace.xsPlus),
              Expanded(
                child: Builder(
                  builder: (context) {
                    final (value, label, icon) = options[index];
                    final selected = mode == value;
                    final dense = !isIncome;
                    return AppSelectionChip(
                      optionKey: ValueKey('payment-mode-option-$label'),
                      label: label,
                      icon: icon,
                      selected: selected,
                      compact: dense,
                      borderRadius: AppBorderRadius.md,
                      expand: true,
                      textStyle: dense
                          ? Theme.of(context).textTheme.labelMedium
                          : Theme.of(context).textTheme.labelLarge,
                      onTap: selected ? null : () => onChanged(value),
                    );
                  },
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: AppSpace.compactInset),
        AnimatedSwitcher(
          duration: AppMotion.fast,
          child: Text(
            description,
            key: ValueKey(description),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class TransactionAnimatedVisibility extends StatelessWidget {
  const TransactionAnimatedVisibility({
    super.key,
    required this.visible,
    required this.visibleKey,
    required this.hiddenKey,
    required this.child,
  });

  final bool visible;
  final Object visibleKey;
  final Object hiddenKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: AppMotion.normal,
      curve: AppMotion.emphasized,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: AppMotion.fast,
        switchInCurve: AppMotion.emphasized,
        switchOutCurve: AppMotion.standard,
        transitionBuilder: transactionTopFadeSlideTransition,
        child: visible
            ? KeyedSubtree(key: ValueKey(visibleKey), child: child)
            : SizedBox.shrink(key: ValueKey(hiddenKey)),
      ),
    );
  }
}

class CurrencySelector extends StatelessWidget {
  const CurrencySelector({
    super.key,
    required this.currencies,
    required this.selectedCurrency,
    required this.onChanged,
  });

  final List<String> currencies;
  final String selectedCurrency;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final options = [for (final code in currencies) code.trim().toUpperCase()];
    if (options.length == 1) {
      return ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: transactionAmountControlHeight,
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          heightFactor: 1,
          child: AppCurrencyBadge(
            code: options.first,
            mode: AppCurrencyBadgeMode.detailed,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      );
    }
    return SizedBox(
      height: transactionAmountControlHeight,
      child: Align(
        alignment: Alignment.centerLeft,
        child: AppCurrencySwitcher(
          currencies: options,
          selected: selectedCurrency,
          onChanged: onChanged,
        ),
      ),
    );
  }
}

class CategorySelector extends StatelessWidget {
  const CategorySelector({
    super.key,
    required this.categories,
    required this.selectedCategory,
    required this.isIncome,
    required this.onChanged,
    this.onAddCategory,
  });

  final List<String> categories;
  final String selectedCategory;
  final bool isIncome;
  final ValueChanged<String> onChanged;
  final VoidCallback? onAddCategory;

  /// Chips pack four to a row at equal width so long custom lists stay compact
  /// instead of pushing the rest of the form down.
  static const int columns = 4;
  static const double _spacing = 8;

  @override
  Widget build(BuildContext context) {
    final showAddAction = onAddCategory != null;
    final items = <Widget>[
      for (final category in categories)
        _CategoryQuickItem(
          category: category,
          icon: _iconFor(category),
          selected: category == selectedCategory,
          isIncome: isIncome,
          onTap: () {
            if (category != selectedCategory) {
              onChanged(category);
            }
          },
        ),
      if (showAddAction)
        _AddCategoryQuickItem(isIncome: isIncome, onTap: onAddCategory!),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width - AppTheme.pagePadding * 2;
        final cellWidth = available <= 0
            ? 0.0
            : ((available - _spacing * (columns - 1)) / columns)
                  .floorToDouble();
        return Wrap(
          alignment: WrapAlignment.center,
          spacing: _spacing,
          runSpacing: _spacing,
          children: [
            for (final item in items) SizedBox(width: cellWidth, child: item),
          ],
        );
      },
    );
  }

  IconData _iconFor(String category) {
    return switch (category) {
      '交通' => Icons.directions_bus_filled_outlined,
      '购物' => Icons.shopping_bag_outlined,
      '餐饮' => Icons.restaurant_outlined,
      '杂费' => Icons.widgets_outlined,
      '娱乐' => Icons.sports_esports_outlined,
      '居住' => Icons.home_outlined,
      '工资' => Icons.badge_outlined,
      '兼职' => Icons.work_outline_rounded,
      '理财' => Icons.account_balance_outlined,
      '红包' => Icons.card_giftcard_rounded,
      '其他' => Icons.more_horiz_rounded,
      _ => Icons.category_outlined,
    };
  }
}

Future<String?> showTransactionCategoryCreateSheet({
  required BuildContext context,
  required List<String> categories,
  required bool isIncome,
}) {
  return showAppSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (context) =>
        _CategoryCreateSheet(categories: categories, isIncome: isIncome),
  );
}

class _AddCategoryQuickItem extends StatelessWidget {
  const _AddCategoryQuickItem({required this.isIncome, required this.onTap});

  final bool isIncome;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = transactionAccentColor(context, isIncome ? 1 : 0);
    final colorScheme = Theme.of(context).colorScheme;

    return Tooltip(
      message: '添加自定义分类',
      child: AnimatedContainer(
        key: const ValueKey('category-option-add'),
        duration: AppMotion.fast,
        curve: AppMotion.standard,
        constraints: const BoxConstraints(minHeight: AppLayout.minTapTarget),
        decoration: BoxDecoration(
          color: colorScheme.soft(accent),
          borderRadius: AppBorderRadius.sm,
        ),
        child: Material(
          color: AppPalette.transparent,
          child: InkWell(
            borderRadius: AppBorderRadius.sm,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.xs,
                vertical: AppSpace.xsPlus,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_rounded, size: 18, color: accent),
                  const SizedBox(height: AppSpace.xs),
                  Text(
                    '自定义',
                    maxLines: 1,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(
                      context,
                    ).textTheme.labelMedium?.copyWith(color: accent),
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

class _CategoryCreateSheet extends StatefulWidget {
  const _CategoryCreateSheet({
    required this.categories,
    required this.isIncome,
  });

  final List<String> categories;
  final bool isIncome;

  @override
  State<_CategoryCreateSheet> createState() => _CategoryCreateSheetState();
}

class _CategoryCreateSheetState extends State<_CategoryCreateSheet> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  String _value = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = transactionAccentColor(context, widget.isIncome ? 1 : 0);
    final normalized = _value.trim();
    final duplicated = widget.categories.contains(normalized);
    final canSubmit = normalized.isNotEmpty && !duplicated;

    return AppSheetScaffold(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '添加${widget.isIncome ? '收入' : '支出'}分类',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              AppIconButton(
                tooltip: '关闭',
                icon: Icons.close_rounded,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          AppTextField(
            key: const ValueKey('category-create-input'),
            controller: _controller,
            focusNode: _focusNode,
            label: '分类名称',
            hint: widget.isIncome ? '例如 奖金' : '例如 咖啡',
            prefixIcon: Icons.category_outlined,
            prefixIconColor: accent,
            errorText: duplicated ? '这个分类已经存在' : null,
            autofocus: true,
            maxLength: 8,
            textInputAction: TextInputAction.done,
            onChanged: (value) => setState(() => _value = value),
            onSubmitted: (_) => _submit(canSubmit, normalized),
          ),
          const SizedBox(height: AppSpace.md),
          AppButton.primary(
            key: const ValueKey('category-create-submit'),
            onPressed: canSubmit ? () => _submit(true, normalized) : null,
            icon: Icons.add_rounded,
            label: '添加分类',
            expand: true,
          ),
        ],
      ),
    );
  }

  void _submit(bool canSubmit, String normalized) {
    if (!canSubmit) return;
    Navigator.of(context).pop(normalized);
  }
}

class _CategoryQuickItem extends StatelessWidget {
  const _CategoryQuickItem({
    required this.category,
    required this.icon,
    required this.selected,
    required this.isIncome,
    required this.onTap,
  });

  final String category;
  final IconData icon;
  final bool selected;
  final bool isIncome;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = transactionAccentColor(context, isIncome ? 1 : 0);
    return AppSelectionChip(
      optionKey: ValueKey('category-option-$category'),
      label: category,
      icon: icon,
      axis: Axis.vertical,
      selected: selected,
      accent: accent,
      borderRadius: AppBorderRadius.md,
      onTap: onTap,
    );
  }
}

class TransactionSaveButton extends StatelessWidget {
  const TransactionSaveButton({
    super.key,
    required this.onPressed,
    required this.loading,
    required this.readyLabel,
    required this.loadingLabel,
  });

  final VoidCallback? onPressed;
  final bool loading;
  final String readyLabel;
  final String loadingLabel;

  @override
  Widget build(BuildContext context) {
    return AppButton.primary(
      onPressed: onPressed,
      label: readyLabel,
      loadingLabel: loadingLabel,
      loading: loading,
      icon: Icons.check_rounded,
      expand: true,
    );
  }
}

class TransactionResponsivePair extends StatelessWidget {
  const TransactionResponsivePair({
    super.key,
    required this.first,
    required this.second,
    this.breakpoint = 420,
  });

  final Widget first;
  final Widget second;
  final double breakpoint;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < breakpoint) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              first,
              const SizedBox(height: AppSpace.md),
              second,
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: first),
            const SizedBox(width: AppSpace.md),
            Expanded(child: second),
          ],
        );
      },
    );
  }
}

Widget transactionTopFadeSlideTransition(
  Widget child,
  Animation<double> animation,
) {
  final curved = CurvedAnimation(
    parent: animation,
    curve: AppMotion.emphasized,
  );
  final offset = Tween<Offset>(
    begin: const Offset(0, -0.035),
    end: Offset.zero,
  ).animate(curved);

  return FadeTransition(
    opacity: animation,
    child: SlideTransition(position: offset, child: child),
  );
}

class TransactionFieldError extends StatelessWidget {
  const TransactionFieldError({super.key, required this.message});
  final String? message;
  @override
  Widget build(BuildContext context) => message == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: AppSpace.sm),
          child: Semantics(
            liveRegion: true,
            child: Text(
              message!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        );
}

void revealTransactionField(GlobalKey key, {FocusNode? focus}) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final context = key.currentContext;
    if (context == null || !context.mounted) return;
    focus?.requestFocus();
    Scrollable.ensureVisible(
      context,
      duration: MediaQuery.maybeOf(context)?.disableAnimations == true
          ? Duration.zero
          : const Duration(milliseconds: 220),
      alignment: .15,
    );
  });
}
