part of 'bookkeeping_tab.dart';

class _SettlementPeopleSection extends StatelessWidget {
  const _SettlementPeopleSection({
    required this.choices,
    required this.payerUuid,
    required this.selected,
    required this.options,
    required this.onPayerChanged,
    required this.onRecipientChanged,
  });

  final List<AppPersonChoiceItem> choices;
  final String? payerUuid;
  final _Repayment? selected;
  final _Debts options;
  final ValueChanged<String> onPayerChanged;
  final ValueChanged<_Repayment> onRecipientChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final recipients = [
      for (final item in choices)
        if (options.rows.containsKey(item.id)) item,
      if (options.rows.containsKey(_sharedWalletRecipientId))
        const AppPersonChoiceItem(
          id: _sharedWalletRecipientId,
          name: '共同钱包',
          avatar: '👛',
          fullWidth: true,
        ),
    ];
    final payment = selected;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              Icons.handshake_outlined,
              size: 18,
              color: AppColors.of(context).transaction(2),
            ),
            const SizedBox(width: 8),
            Text('谁还钱', style: theme.textTheme.titleSmall),
          ],
        ),
        const SizedBox(height: 8),
        AppPersonChoiceGrid(
          key: const ValueKey('settlement-payer-grid'),
          items: choices,
          selectedId: payerUuid,
          onSelect: onPayerChanged,
        ),
        const SizedBox(height: 14),
        Text('还给谁', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        if (options.message != null)
          Text(options.message!)
        else if (recipients.isEmpty)
          const Text('已结清', key: ValueKey('settlement-cleared'))
        else
          AppPersonChoiceGrid(
            key: const ValueKey('settlement-recipient-grid'),
            items: recipients,
            selectedId: payment?.recipient,
            onSelect: (id) => onRecipientChanged(options.rows[id]!),
          ),
        if (payment != null) ...[
          const SizedBox(height: 16),
          Text('本次结清金额', style: theme.textTheme.labelLarge),
          Text(
            '${payment.currency} ${(payment.cents / 100).toStringAsFixed(2)}',
            key: const ValueKey('settlement-amount'),
            style: theme.textTheme.headlineSmall?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
        const SizedBox(height: 8),
        Text('结清只冲抵欠款，不计入收入和支出。', style: theme.textTheme.bodySmall),
      ],
    );
  }
}

class _BookkeepingAmountPanel extends StatefulWidget {
  const _BookkeepingAmountPanel({
    super.key,
    this.errorText,
    required this.enabled,
    required this.selectedType,
    required this.onTypeChanged,
    required this.amountController,
    required this.amountFocusNode,
    required this.selectedCurrency,
    required this.currencies,
    required this.onCurrencyChanged,
    required this.onAmountChanged,
    required this.tapRegionGroup,
  });

  final String? errorText;
  final bool enabled;
  final int selectedType;
  final ValueChanged<int> onTypeChanged;
  final TextEditingController amountController;
  final FocusNode amountFocusNode;
  final String selectedCurrency;
  final List<String> currencies;
  final ValueChanged<String> onCurrencyChanged;
  final ValueChanged<String> onAmountChanged;
  final Object tapRegionGroup;

  @override
  State<_BookkeepingAmountPanel> createState() =>
      _BookkeepingAmountPanelState();
}

class _BookkeepingAmountPanelState extends State<_BookkeepingAmountPanel> {
  bool _keypadVisible = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return DecoratedBox(
      key: const ValueKey('bookkeeping-amount-panel'),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        borderRadius: AppBorderRadius.card,
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.controlInset,
          AppSpace.controlInset,
          AppSpace.controlInset,
          AppSpace.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TransactionTypeSelector(
              selectedType: widget.selectedType,
              onChanged: widget.onTypeChanged,
            ),
            if (widget.selectedType == 2) ...[
              if (widget.currencies.length > 1) ...[
                const SizedBox(height: 12),
                CurrencySelector(
                  currencies: widget.currencies,
                  selectedCurrency: widget.selectedCurrency,
                  onChanged: widget.onCurrencyChanged,
                ),
              ],
            ] else ...[
              const SizedBox(height: 16),
              Builder(
                builder: (context) {
                  final amountField = TapRegion(
                    groupId: widget.tapRegionGroup,
                    onTapOutside: (_) => FocusScope.of(context).unfocus(),
                    child: SizedBox(
                      height: widget.errorText == null
                          ? transactionAmountControlHeight
                          : 118,
                      child: TextField(
                        key: const ValueKey('bookkeeping-amount-input'),
                        enabled: widget.enabled,
                        controller: widget.amountController,
                        focusNode: widget.amountFocusNode,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        style:
                            (widget.currencies.length <= 1
                                    ? context.text.amountInputLarge
                                    : context.text.amountInputCompact)
                                .copyWith(height: 1.05),
                        decoration: InputDecoration(
                          labelText: '金额',
                          errorText: widget.errorText,
                          errorMaxLines: 3,
                          hintText: '0.00',
                          hintStyle: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                color: colorScheme.onSurfaceVariant.withValues(
                                  alpha: 0.58,
                                ),
                                fontWeight: FontWeight.w700,
                              ),
                          prefixText: widget.currencies.length <= 1
                              ? null
                              : '${widget.selectedCurrency} ',
                          prefixStyle: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                fontWeight: AppTheme.emphasisWeight,
                              ),
                          suffixIcon: IconButton(
                            key: const ValueKey('bookkeeping-keypad-toggle'),
                            tooltip: _keypadVisible ? '收起计算器' : '打开计算器',
                            icon: Icon(
                              _keypadVisible
                                  ? Icons.keyboard_hide_outlined
                                  : Icons.calculate_outlined,
                            ),
                            onPressed: widget.enabled
                                ? () => setState(
                                    () => _keypadVisible = !_keypadVisible,
                                  )
                                : null,
                          ),
                        ),
                        onChanged: widget.onAmountChanged,
                      ),
                    ),
                  );
                  if (widget.currencies.length <= 1) return amountField;
                  return TransactionResponsivePair(
                    first: amountField,
                    second: CurrencySelector(
                      currencies: widget.currencies,
                      selectedCurrency: widget.selectedCurrency,
                      onChanged: widget.onCurrencyChanged,
                    ),
                  );
                },
              ),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: widget.amountController,
                builder: (context, value, _) {
                  final preview = bookkeepingExpressionPreview(value.text);
                  if (preview == null) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: AppSpace.sm),
                    child: Text(
                      preview,
                      key: const ValueKey('bookkeeping-expression-preview'),
                      textAlign: TextAlign.right,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  );
                },
              ),
              if (_keypadVisible) ...[
                const SizedBox(height: 12),
                TapRegion(
                  groupId: widget.tapRegionGroup,
                  child: BookkeepingAmountKeypad(
                    controller: widget.amountController,
                    focusNode: widget.amountFocusNode,
                    enabled: widget.enabled,
                    showPreview: false,
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _BookkeepingSyncBanner extends StatelessWidget {
  const _BookkeepingSyncBanner({required this.status});

  final LedgerSyncStatus status;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final failed = status.hasFailed;
    final color = failed ? colorScheme.error : colorScheme.tertiary;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.md,
        vertical: AppSpace.sm + AppSpace.hairline,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: AppBorderRadius.sm,
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          Icon(
            failed ? Icons.error_outline_rounded : Icons.cloud_sync_outlined,
            size: 17,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              failed
                  ? '部分数据同步失败，已保存在本机'
                  : '待同步 ${status.pendingCount} 项，联网后自动上传',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickEntryHeader extends StatelessWidget {
  const _QuickEntryHeader({
    super.key,
    required this.ledgers,
    required this.ledger,
    required this.peopleById,
    required this.currencyCode,
    required this.highlight,
    required this.onLedgerChanged,
  });

  final List<Ledger> ledgers;
  final Ledger? ledger;
  final Map<String, Person> peopleById;
  final String? currencyCode;
  final bool highlight;
  final ValueChanged<String> onLedgerChanged;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final mutedColor = colorScheme.onSurfaceVariant;

    return AppSectionCard(
      padding: EdgeInsets.zero,
      color: colorScheme.surface,
      borderColor: highlight
          ? colorScheme.error.withValues(alpha: 0.72)
          : AppColors.of(context).cardBorder,
      child: Material(
        color: AppPalette.transparent,
        borderRadius: AppBorderRadius.card,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: AppBorderRadius.card,
          onTap: () => _showLedgerPicker(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.controlInset,
              vertical: AppSpace.md,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ledger?.name ?? '点击选择一个账本',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              color: ledger == null
                                  ? colorScheme.onSurfaceVariant
                                  : colorScheme.onSurface,
                              fontWeight: ledger == null
                                  ? FontWeight.w600
                                  : AppTheme.emphasisWeight,
                            ),
                      ),
                      if (ledger != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          '${currencyCode ?? 'CNY'} · ${ledger!.isLocalOnly ? '本机账本' : '多端同步'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: mutedColor,
                                fontWeight: FontWeight.w500,
                              ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.expand_more_rounded,
                  size: 20,
                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.72),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showLedgerPicker(BuildContext context) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => _LedgerPickerSheet(
        ledgers: ledgers,
        selectedLedgerUuid: ledger?.uuid,
        peopleById: peopleById,
      ),
    );

    if (picked != null) {
      onLedgerChanged(picked);
    }
  }
}

/// Reserves room for the floating tab bar under the save tray, then follows
/// the bar as it slides away and settles just above the system bottom inset.
/// The keyboard always wins so the tray stays reachable while typing.
///
/// Only the bar's collapse delta is animated: the system inset applies on the
/// frame the keyboard closes, so the tray never dips into the gesture area
/// while it catches up.
class _BookkeepingSaveTray extends StatelessWidget {
  const _BookkeepingSaveTray({
    required this.navigationReserve,
    required this.bottomSafeInset,
    required this.navigationVisible,
    required this.surfaceColor,
    required this.child,
  });

  /// The fixed [TransactionSaveButton] height. The scroll view reserves this
  /// plus the tray's own padding so the last fields can always scroll clear.
  static const double contentHeight = AppTheme.primaryActionHeight;

  /// Stable bottom padding for the scroll view. It never depends on whether
  /// the tab bar is currently visible, so collapsing the bar cannot change the
  /// scroll metrics in the middle of a drag or a fling.
  static double scrollBottomInset({
    required double navigationReserve,
    required double bottomSafeInset,
    required double keyboardBottom,
  }) {
    final barReserve = math.max(navigationReserve, bottomSafeInset);
    return contentHeight +
        AppSpace.page +
        AppSpace.md +
        math.max(barReserve, keyboardBottom);
  }

  final double navigationReserve;
  final double bottomSafeInset;
  final ValueListenable<bool>? navigationVisible;
  final Color surfaceColor;
  final Widget child;

  static final ValueNotifier<bool> _alwaysVisible = ValueNotifier<bool>(true);

  @override
  Widget build(BuildContext context) {
    final collapsedReserve = math.min(bottomSafeInset, navigationReserve);
    final expandedReserve = math.max(0.0, navigationReserve - collapsedReserve);
    return ValueListenableBuilder<bool>(
      valueListenable: navigationVisible ?? _alwaysVisible,
      builder: (context, visible, _) {
        final reduceMotion = MediaQuery.disableAnimationsOf(context);
        final targetExpandedReserve = visible ? expandedReserve : 0.0;
        return TweenAnimationBuilder<double>(
          tween: Tween<double>(
            begin: targetExpandedReserve,
            end: targetExpandedReserve,
          ),
          duration: reduceMotion ? Duration.zero : AppMotion.normal,
          curve: AppMotion.emphasized,
          builder: (context, animatedExpandedReserve, _) {
            final reserve = collapsedReserve + animatedExpandedReserve;
            final keyboardBottom = MediaQuery.viewInsetsOf(context).bottom;
            final bottomReserve = math.max(reserve, keyboardBottom);
            final keyboardLift = bottomReserve - reserve;
            return Padding(
              padding: EdgeInsets.only(bottom: keyboardLift),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      surfaceColor.withValues(alpha: 0),
                      surfaceColor.withValues(alpha: 0.72),
                      surfaceColor.withValues(alpha: 0.96),
                    ],
                    stops: const [0, 0.32, 0.62],
                  ),
                ),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    AppSpace.page,
                    AppSpace.page,
                    AppSpace.page,
                    AppSpace.md + reserve,
                  ),
                  child: child,
                ),
              ),
            );
          },
        );
      },
    );
  }
}
