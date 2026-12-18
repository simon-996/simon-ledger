part of 'ledger_dashboard_page.dart';

class _TransactionDayHeader extends StatelessWidget {
  const _TransactionDayHeader({
    required this.label,
    required this.expense,
    required this.income,
  });
  final String label;
  final String expense;
  final String income;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpace.lg,
      AppSpace.controlInset,
      AppSpace.lg,
      AppSpace.xsPlus,
    ),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 12,
      runSpacing: 4,
      children: [
        Text(label, style: Theme.of(context).textTheme.titleSmall),
        Text(
          '支出 $expense · 收入 $income',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    ),
  );
}

class _TransactionFilterToolbar extends StatelessWidget {
  const _TransactionFilterToolbar({
    required this.searchController,
    required this.activeCount,
    required this.onSearchChanged,
    required this.onFilterTap,
    required this.onClear,
  });

  final TextEditingController searchController;
  final int activeCount;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onFilterTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.lg,
        0,
        AppSpace.lg,
        AppSpace.md,
      ),
      child: Row(
        children: [
          Expanded(
            child: AppSearchField(
              controller: searchController,
              hint: '搜索分类、备注或添加人',
              onChanged: onSearchChanged,
            ),
          ),
          const SizedBox(width: AppSpace.sm),
          Stack(
            clipBehavior: Clip.none,
            children: [
              AppIconButton(
                icon: Icons.tune_rounded,
                tooltip: '筛选流水',
                selected: activeCount > 0,
                onPressed: onFilterTap,
              ),
              if (activeCount > 0)
                Positioned(
                  right: -2,
                  top: -2,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 18),
                    height: 18,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.xs,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.primary,
                      borderRadius: AppBorderRadius.pill,
                      border: Border.all(
                        color: colorScheme.surface,
                        width: 1.5,
                      ),
                    ),
                    child: Text(
                      activeCount.toString(),
                      textAlign: TextAlign.center,
                      style: context.text.micro.copyWith(
                        color: colorScheme.onPrimary,
                        fontWeight: AppTheme.emphasisWeight,
                        height: 1,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (onClear != null) ...[
            const SizedBox(width: AppSpace.xs),
            AppIconButton(
              tooltip: '清除筛选',
              icon: Icons.filter_alt_off_rounded,
              onPressed: onClear,
            ),
          ],
        ],
      ),
    );
  }
}

class _TransactionFilterSelection {
  const _TransactionFilterSelection({
    required this.typeFilter,
    required this.timeFilter,
    this.dateRange,
    required this.categoryFilter,
    required this.syncFilter,
  });

  final _DetailTransactionTypeFilter typeFilter;
  final _DetailTimeFilter timeFilter;
  final TransactionDateRange? dateRange;
  final String? categoryFilter;
  final _DetailSyncFilter syncFilter;
}

class _TransactionFilterSheet extends StatefulWidget {
  const _TransactionFilterSheet({
    required this.typeFilter,
    required this.timeFilter,
    this.dateRange,
    required this.categoryFilter,
    required this.syncFilter,
    required this.categories,
  });

  final _DetailTransactionTypeFilter typeFilter;
  final _DetailTimeFilter timeFilter;
  final TransactionDateRange? dateRange;
  final String? categoryFilter;
  final _DetailSyncFilter syncFilter;
  final List<String> categories;

  @override
  State<_TransactionFilterSheet> createState() =>
      _TransactionFilterSheetState();
}

class _TransactionFilterSheetState extends State<_TransactionFilterSheet> {
  late _DetailTransactionTypeFilter _typeFilter;
  late _DetailTimeFilter _timeFilter;
  TransactionDateRange? _dateRange;
  late String? _categoryFilter;
  late _DetailSyncFilter _syncFilter;

  @override
  void initState() {
    super.initState();
    _typeFilter = widget.typeFilter;
    _timeFilter = widget.timeFilter;
    _dateRange = widget.dateRange;
    _categoryFilter = widget.categoryFilter;
    _syncFilter = widget.syncFilter;
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.modal,
            0,
            AppSpace.modal,
            AppSpace.modal,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '筛选流水',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: AppTheme.emphasisWeight,
                ),
              ),
              const SizedBox(height: AppSpace.controlInset),
              _FilterGroup(
                title: '收支类型',
                child: SegmentedButton<_DetailTransactionTypeFilter>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: _DetailTransactionTypeFilter.all,
                      label: Text('全部'),
                    ),
                    ButtonSegment(
                      value: _DetailTransactionTypeFilter.expense,
                      label: Text('支出'),
                    ),
                    ButtonSegment(
                      value: _DetailTransactionTypeFilter.income,
                      label: Text('收入'),
                    ),
                  ],
                  selected: {_typeFilter},
                  onSelectionChanged: (values) {
                    setState(() => _typeFilter = values.single);
                  },
                ),
              ),
              const SizedBox(height: AppSpace.controlInset),
              _FilterGroup(
                title: '时间范围',
                child: SegmentedButton<_DetailTimeFilter>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: _DetailTimeFilter.all,
                      label: Text('全部'),
                    ),
                    ButtonSegment(
                      value: _DetailTimeFilter.week,
                      label: Text('7 天'),
                    ),
                    ButtonSegment(
                      value: _DetailTimeFilter.month,
                      label: Text('本月'),
                    ),
                    ButtonSegment(
                      value: _DetailTimeFilter.year,
                      label: Text('本年'),
                    ),
                  ],
                  emptySelectionAllowed: true,
                  selected:
                      _timeFilter == _DetailTimeFilter.custom ||
                          (_timeFilter == _DetailTimeFilter.month &&
                              _dateRange != null &&
                              (_dateRange!.start.year != DateTime.now().year ||
                                  _dateRange!.start.month !=
                                      DateTime.now().month))
                      ? <_DetailTimeFilter>{}
                      : {_timeFilter},
                  onSelectionChanged: (values) {
                    if (values.isEmpty) return;
                    setState(() {
                      _timeFilter = values.single;
                      _dateRange = null;
                    });
                  },
                ),
              ),
              TransactionDateControls(
                month: _dateRange?.start ?? DateTime.now(),
                yearMode: _timeFilter == _DetailTimeFilter.year,
                customRange: _timeFilter == _DetailTimeFilter.custom
                    ? _dateRange
                    : null,
                showPeriodNavigation:
                    _timeFilter == _DetailTimeFilter.month ||
                    _timeFilter == _DetailTimeFilter.year ||
                    _timeFilter == _DetailTimeFilter.custom,
                onMonthChanged: (month) => setState(() {
                  if (_timeFilter == _DetailTimeFilter.year) {
                    _dateRange = TransactionDateRange.year(month);
                  } else {
                    _timeFilter = _DetailTimeFilter.month;
                    _dateRange = TransactionDateRange.month(month);
                  }
                }),
                onCustomChanged: (range) => setState(() {
                  _timeFilter = _DetailTimeFilter.custom;
                  _dateRange = range;
                }),
              ),
              const SizedBox(height: AppSpace.controlInset),
              _FilterGroup(
                title: '同步状态',
                child: SegmentedButton<_DetailSyncFilter>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: _DetailSyncFilter.all,
                      label: Text('全部'),
                    ),
                    ButtonSegment(
                      value: _DetailSyncFilter.pending,
                      label: Text('待同步'),
                    ),
                    ButtonSegment(
                      value: _DetailSyncFilter.failed,
                      label: Text('失败'),
                    ),
                  ],
                  selected: {_syncFilter},
                  onSelectionChanged: (values) {
                    setState(() => _syncFilter = values.single);
                  },
                ),
              ),
              if (widget.categories.isNotEmpty) ...[
                const SizedBox(height: AppSpace.controlInset),
                _FilterGroup(
                  title: '分类',
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilterChip(
                        label: const Text('全部'),
                        selected: _categoryFilter == null,
                        onSelected: (_) =>
                            setState(() => _categoryFilter = null),
                      ),
                      for (final category in widget.categories)
                        FilterChip(
                          label: Text(category),
                          selected: _categoryFilter == category,
                          onSelected: (_) {
                            setState(() => _categoryFilter = category);
                          },
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpace.lgPlus),
              Row(
                children: [
                  Expanded(
                    child: AppButton.secondary(
                      label: '重置',
                      expand: true,
                      onPressed: _reset,
                    ),
                  ),
                  const SizedBox(width: AppSpace.compactInset),
                  Expanded(
                    flex: 2,
                    child: AppButton.primary(
                      label: '应用筛选',
                      icon: Icons.check_rounded,
                      expand: true,
                      onPressed: _apply,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _reset() {
    setState(() {
      _typeFilter = _DetailTransactionTypeFilter.all;
      _timeFilter = _DetailTimeFilter.all;
      _dateRange = null;
      _categoryFilter = null;
      _syncFilter = _DetailSyncFilter.all;
    });
  }

  void _apply() {
    Navigator.of(context).pop(
      _TransactionFilterSelection(
        typeFilter: _typeFilter,
        timeFilter: _timeFilter,
        dateRange: _dateRange,
        categoryFilter: _categoryFilter,
        syncFilter: _syncFilter,
      ),
    );
  }
}

class _FilterGroup extends StatelessWidget {
  const _FilterGroup({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: AppTheme.headingWeight),
        ),
        const SizedBox(height: AppSpace.sm),
        child,
      ],
    );
  }
}

class _ShareOptionTile extends StatelessWidget {
  const _ShareOptionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Material(
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
      borderRadius: AppBorderRadius.control,
      child: InkWell(
        borderRadius: AppBorderRadius.control,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.controlInset),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  borderRadius: AppBorderRadius.control,
                ),
                child: Icon(icon, color: colorScheme.onPrimaryContainer),
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: AppTheme.headingWeight,
                      ),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.sm),
              Icon(
                Icons.chevron_right_rounded,
                color: colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
