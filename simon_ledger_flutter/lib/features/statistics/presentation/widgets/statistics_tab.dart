import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/models/ledger.dart';
import '../../../../core/models/money.dart';
import '../../../../core/models/person_lookup.dart';
import '../../../../core/models/person_transaction_stats.dart';
import '../../../../core/models/transaction_record.dart';
import '../../../../core/network/friendly_error.dart';
import '../../../../core/preferences/statistics_preference.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/transaction_date.dart';
import '../../../ledgers/presentation/providers/ledger_provider.dart';
import '../../../ledgers/presentation/providers/ledger_stats_provider.dart';
import '../../../ledgers/presentation/screens/ledger_dashboard_page.dart';
import '../../../ledgers/presentation/widgets/create_ledger_sheet.dart';
import 'transaction_date_controls.dart';
import 'statistics_date_preference.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_components.dart';
import '../../../../core/widgets/app_floating_tab_bar.dart';
import '../../../../core/widgets/app_inputs.dart';
import '../../../../core/widgets/currency_widgets.dart';
import '../../../people_pool/presentation/providers/person_provider.dart';
import '../../../transactions/presentation/providers/transaction_provider.dart';
import '../../../transactions/presentation/widgets/transaction_detail_sheet.dart';
import '../../../transactions/presentation/widgets/transaction_form_components.dart';

enum TimeFilter { week, month, year, all, custom }

class StatisticsTab extends ConsumerStatefulWidget {
  const StatisticsTab({super.key, required this.ledgers});

  final List<Ledger> ledgers;

  @override
  ConsumerState<StatisticsTab> createState() => _StatisticsTabState();
}

class _StatisticsTabState extends ConsumerState<StatisticsTab> {
  String? _selectedLedgerUuid;
  TimeFilter _timeFilter = TimeFilter.month;
  int _transactionType = 0;
  String _displayCurrency = 'CNY';
  DateTime _calendarMonth = DateTime.now();
  TransactionDateRange? _customRange;
  bool _minimumSettlements = true;

  @override
  void initState() {
    super.initState();
    _initDefaults();
  }

  @override
  void didUpdateWidget(covariant StatisticsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.ledgers == oldWidget.ledgers) return;

    if (_selectedLedgerUuid != null) {
      final exists = widget.ledgers.any((l) => l.uuid == _selectedLedgerUuid);
      if (!exists) {
        setState(() {
          _selectedLedgerUuid = widget.ledgers.isNotEmpty
              ? widget.ledgers.first.uuid
              : null;
          _calendarMonth = DateTime.now();
          _customRange = null;
          _timeFilter = TimeFilter.month;
        });
        unawaited(_restoreDatePreference());
      }
      return;
    }

    if (widget.ledgers.isNotEmpty) {
      setState(() {
        _selectedLedgerUuid = widget.ledgers.first.uuid;
      });
      unawaited(_restoreDatePreference());
    }
  }

  Future<void> _initDefaults() async {
    final preference = await StatisticsPreference.read();
    if (!mounted) return;
    setState(() {
      _timeFilter = TimeFilter.values.firstWhere(
        (filter) => filter.name == preference?.timeFilter,
        orElse: () => TimeFilter.month,
      );
      _transactionType = preference?.transactionType == 1 ? 1 : 0;
      _displayCurrency = preference?.displayCurrency ?? 'CNY';
      final preferredLedgerUuid = preference?.ledgerUuid;
      if (widget.ledgers.any((ledger) => ledger.uuid == preferredLedgerUuid)) {
        _selectedLedgerUuid = preferredLedgerUuid;
      } else if (widget.ledgers.isNotEmpty) {
        _selectedLedgerUuid = widget.ledgers.first.uuid;
      }
    });
    await _restoreDatePreference();
  }

  Future<void> _restoreDatePreference() async {
    final uuid = _effectiveLedger()?.uuid;
    if (uuid == null) return;
    final date = await StatisticsDatePreference.read(uuid);
    if (!mounted || _effectiveLedger()?.uuid != uuid) return;
    setState(() {
      _calendarMonth = date?.month ?? DateTime.now();
      _customRange = date?.custom;
      if (date != null) {
        _timeFilter = TimeFilter.values.firstWhere(
          (f) => f.name == date.mode,
          orElse: () => TimeFilter.month,
        );
      }
      if (_timeFilter == TimeFilter.custom && _customRange == null) {
        _timeFilter = TimeFilter.month;
      }
    });
  }

  Future<void> _showLedgerPicker() async {
    final currentLedger = _effectiveLedger();
    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: ListView.separated(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(
              AppSpace.lg,
              0,
              AppSpace.lg,
              AppSpace.lg,
            ),
            itemCount: widget.ledgers.length,
            separatorBuilder: (context, index) => const SizedBox(height: AppSpace.sm),
            itemBuilder: (context, index) {
              final ledger = widget.ledgers[index];
              final selected = ledger.uuid == currentLedger?.uuid;
              return _LedgerPickerTile(
                ledger: ledger,
                selected: selected,
                onTap: () => Navigator.of(context).pop(ledger.uuid),
              );
            },
          ),
        );
      },
    );
    if (selected == null || selected == _selectedLedgerUuid || !mounted) {
      return;
    }
    setState(() {
      _selectedLedgerUuid = selected;
      _calendarMonth = DateTime.now();
      _customRange = null;
      _timeFilter = TimeFilter.month;
    });
    await _restoreDatePreference();
    _persistPreference();
  }

  void _persistPreference() {
    final uuid = _effectiveLedger()?.uuid;
    if (uuid != null) {
      unawaited(
        StatisticsDatePreference(
          month: _calendarMonth,
          mode: _timeFilter.name,
          custom: _customRange,
        ).write(uuid),
      );
    }
    unawaited(
      StatisticsPreference.write(
        StatisticsPreference(
          ledgerUuid: _effectiveLedger()?.uuid ?? _selectedLedgerUuid,
          timeFilter: _timeFilter.name,
          transactionType: _transactionType,
          displayCurrency: _displayCurrency,
        ),
      ),
    );
  }

  Ledger? _effectiveLedger() {
    if (widget.ledgers.isEmpty) return null;
    return widget.ledgers.firstWhere(
      (ledger) => ledger.uuid == _selectedLedgerUuid,
      orElse: () => widget.ledgers.first,
    );
  }

  List<TransactionRecord> _filterTransactions(
    List<TransactionRecord> transactions,
  ) {
    final range = _selectedRange;
    return transactions
        .where(
          (t) =>
              t.type == _transactionType &&
              (range == null || range.contains(t.createdAt)),
        )
        .toList();
  }

  TransactionDateRange? get _selectedRange => switch (_timeFilter) {
    TimeFilter.week => TransactionDateRange.week(DateTime.now()),
    TimeFilter.month => TransactionDateRange.month(_calendarMonth),
    TimeFilter.year => TransactionDateRange.year(_calendarMonth),
    TimeFilter.custom => _customRange,
    TimeFilter.all => null,
  };

  String get _rangeLabel => switch (_timeFilter) {
    TimeFilter.custom => _customRange?.label ?? '自定义时间',
    TimeFilter.all => '全部时间',
    TimeFilter.week => '近 7 天',
    TimeFilter.year => '${_calendarMonth.year}年',
    TimeFilter.month => '${_calendarMonth.year}年${_calendarMonth.month}月',
  };

  Future<void> _updateRates(Ledger ledger) async {
    final result = await showModalBottomSheet<CreateLedgerResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => CreateLedgerSheet(existingLedger: ledger),
    );
    if (result == null || !mounted) return;
    final oldRates = Map<String, double>.from(ledger.currencyRatesToCny);
    final oldRate = ledger.exchangeRateToCNY;
    ledger
      ..baseCurrencyCode = result.baseCurrencyCode
      ..exchangeRateToCNY = result.exchangeRateToCNY
      ..currencyRatesToCny = Map.of(result.currencyRatesToCny);
    try {
      await ref.read(ledgerProvider.notifier).updateLedger(ledger);
      ref.invalidate(transactionProvider(ledger.uuid));
      ref.invalidate(ledgerStatsProvider);
      if (!mounted) return;
      AppNotice.success(context, '汇率已更新，统计已重算');
    } catch (error) {
      ledger
        ..currencyRatesToCny = oldRates
        ..exchangeRateToCNY = oldRate;
      if (!mounted) return;
      AppNotice.error(
        context,
        FriendlyError.message(error, fallback: '保存汇率失败，请稍后重试。'),
      );
    }
  }

  void _resetFilters() {
    setState(() {
      _timeFilter = TimeFilter.month;
      _calendarMonth = DateTime.now();
      _customRange = null;
      _transactionType = 0;
      _displayCurrency = 'CNY';
    });
    _persistPreference();
  }

  void _openCategory(Ledger ledger, String category) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LedgerDashboardPage(
          ledger: ledger,
          initialCategory: category,
          initialTransactionType: _transactionType,
          initialDateRange: _selectedRange,
          initialDisplayCurrency: _displayCurrency,
        ),
      ),
    );
  }

  Map<String, double> _aggregateByCategory(
    List<TransactionRecord> transactions,
    Ledger ledger,
    String displayCurrency,
  ) {
    final map = <String, double>{};
    for (final t in transactions) {
      map[t.category] =
          (map[t.category] ?? 0.0) +
          transactionAmountForDisplay(t, ledger, displayCurrency);
    }
    return map;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.ledgers.isEmpty) {
      return const SizedBox.expand(
        child: AppEmptyState(
          icon: Icons.bar_chart_rounded,
          title: '还没有数据',
          message: '先记几笔，再来看统计。',
        ),
      );
    }

    final currentLedger = _effectiveLedger()!;

    final transactionsAsyncValue = ref.watch(
      transactionProvider(currentLedger.uuid),
    );
    final peopleAsyncValue = ref.watch(
      personProvider(includeDeleted: true, ledgerUuid: currentLedger.uuid),
    );

    return AppContentFrame(
      maxWidth: AppTheme.contentWidthWide,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              MediaQuery.sizeOf(context).width < AppLayout.compactBreakpoint
                  ? AppSpace.sm
                  : AppTheme.pagePadding,
              AppSpace.page,
              MediaQuery.sizeOf(context).width < AppLayout.compactBreakpoint
                  ? AppSpace.sm
                  : AppTheme.pagePadding,
              AppSpace.md,
            ),
            child: _StatsFilterPanel(
              ledger: currentLedger,
              transactionType: _transactionType,
              timeFilter: _timeFilter,
              rangeLabel: _rangeLabel,
              calendarMonth: _calendarMonth,
              customRange: _customRange,
              onCustomChanged: (range) {
                setState(() {
                  _customRange = range;
                  _timeFilter = TimeFilter.custom;
                });
                _persistPreference();
              },
              onReset: _resetFilters,
              onLedgerTap: _showLedgerPicker,
              onTypeChanged: (type) {
                setState(() => _transactionType = type);
                _persistPreference();
              },
              onTimeChanged: (filter) {
                setState(() {
                  _timeFilter = filter;
                  if (filter == TimeFilter.month || filter == TimeFilter.year) {
                    _calendarMonth = DateTime.now();
                  }
                });
                _persistPreference();
              },
            ),
          ),
          Expanded(
            child: transactionsAsyncValue.when(
              loading: () => const AppLoadingState(
                title: '统计',
                icon: Icons.pie_chart_outline_rounded,
              ),
              error: (err, stack) => AppEmptyState(
                icon: Icons.error_outline_rounded,
                title: '加载统计失败',
                message: FriendlyError.message(
                  err,
                  fallback: '暂时无法加载统计，请稍后重试。',
                ),
              ),
              data: (allTransactions) {
                final filtered = _filterTransactions(allTransactions);
                final range = _selectedRange;
                final previous = range?.previous;
                final comparisonTransactions = previous == null
                    ? <TransactionRecord>[]
                    : allTransactions
                          .where(
                            (t) =>
                                t.type == _transactionType &&
                                previous.contains(t.createdAt),
                          )
                          .toList();
                final rateScope = <TransactionRecord>[
                  ...filtered,
                  ...comparisonTransactions,
                ];
                final missingRates = missingCurrencyRates(
                  rateScope,
                  currentLedger,
                );
                if (missingRates.isNotEmpty) {
                  return AppEmptyState(
                    icon: Icons.currency_exchange_rounded,
                    title: '需要补充汇率',
                    message: '在账本设置里补充 ${missingRates.join('、')} 汇率。',
                    action: AppButton.primary(
                      key: const ValueKey('statistics-update-rates'),
                      label: '更新汇率',
                      icon: Icons.currency_exchange_rounded,
                      onPressed: () => _updateRates(currentLedger),
                    ),
                  );
                }
                try {
                  for (final transaction in rateScope) {
                    transactionAmountForDisplay(
                      transaction,
                      currentLedger,
                      _displayCurrency,
                    );
                  }
                } on FormatException catch (error) {
                  return AppEmptyState(
                    icon: Icons.info_outline,
                    title: '金额暂无法统计',
                    message: error.message,
                  );
                }
                final displayCurrencies = supportedCurrenciesForLedger(
                  currentLedger,
                );
                if (!displayCurrencies.contains(_displayCurrency)) {
                  _displayCurrency = 'CNY';
                }
                final categoryMap = _aggregateByCategory(
                  filtered,
                  currentLedger,
                  _displayCurrency,
                );
                final sortedCategories = categoryMap.entries.toList()
                  ..sort((a, b) => b.value.compareTo(a.value));
                final totalAmount = sortedCategories.fold<double>(
                  0,
                  (sum, item) => sum + item.value,
                );
                final sortedTransactions = List<TransactionRecord>.from(
                  filtered,
                )..sort((a, b) => b.createdAt.compareTo(a.createdAt));
                final averageAmount = sortedTransactions.isEmpty
                    ? 0.0
                    : totalAmount / sortedTransactions.length;
                final previousAmount = comparisonTransactions.fold<double>(
                  0,
                  (sum, t) =>
                      sum +
                      transactionAmountForDisplay(
                        t,
                        currentLedger,
                        _displayCurrency,
                      ),
                );
                final comparison = PeriodComparison(
                  current: totalAmount,
                  previous: previousAmount,
                  previousCount: comparisonTransactions.length,
                );
                final scope = _displayCurrency;
                final dailyGroups = groupTransactionsByDay(
                  sortedTransactions,
                  amountOf: (t) => transactionAmountForDisplay(
                    t,
                    currentLedger,
                    _displayCurrency,
                  ),
                );

                final PersonTransactionStats personStats;
                try {
                  personStats = calculatePersonTransactionStats(
                    sortedTransactions,
                    canonicalPersonUuidOf: (uuid) => canonicalPersonUuidFor(
                      peopleAsyncValue.value
                          ?.where((person) => person.uuid == uuid)
                          .firstOrNull,
                      uuid,
                    ),
                    amountOf: (transaction) => transactionAmountForDisplay(
                      transaction,
                      currentLedger,
                      _displayCurrency,
                    ),
                  );
                } on FormatException catch (error) {
                  return AppEmptyState(
                    icon: Icons.info_outline,
                    title: '金额暂无法统计',
                    message: error.message,
                  );
                }
                final personBalances = personStats.personBalances;

                return CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppTheme.pagePadding,
                          0,
                          AppTheme.pagePadding,
                          AppSpace.controlInset,
                        ),
                        child: _SummaryChartCard(
                          title: switch (_transactionType) {
                            0 => '总支出',
                            1 => '总收入',
                            _ => '总结清',
                          },
                          rangeLabel: _rangeLabel,
                          scope: scope,
                          comparison: previous == null
                              ? '全部时间不做上期比较'
                              : comparison.label(_displayCurrency),
                          previousScope: null,
                          trend: dailyGroups.length > 1
                              ? _DailyTrend(
                                  groups: dailyGroups,
                                  range: range,
                                  transactionType: _transactionType,
                                  currency: _displayCurrency,
                                )
                              : null,
                          amount: formatMoney(_displayCurrency, totalAmount),
                          transactionCount: sortedTransactions.length,
                          averageAmount: formatMoney(
                            _displayCurrency,
                            averageAmount,
                          ),
                          isExpense: _transactionType == 0,
                          categories: sortedCategories,
                          totalAmount: totalAmount,
                          displayCurrencies: displayCurrencies,
                          selectedCurrency: _displayCurrency,
                          onCurrencyChanged: (currency) {
                            setState(() => _displayCurrency = currency);
                            _persistPreference();
                          },
                        ),
                      ),
                    ),
                    if (filtered.isEmpty)
                      SliverToBoxAdapter(
                        child: AppEmptyState(
                          icon: Icons.pie_chart_outline_rounded,
                          title: '这个时间段没有记录',
                          message: '换个时间范围试试。',
                          action: AppButton.text(
                            label: '重置',
                            onPressed: _resetFilters,
                          ),
                        ),
                      ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppTheme.pagePadding,
                          0,
                          AppTheme.pagePadding,
                          AppSpace.sm,
                        ),
                        child: AppSectionHeader(
                          title: '分类占比',
                          trailing: Text(
                            '${sortedCategories.length} 类',
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                                ),
                          ),
                        ),
                      ),
                    ),
                    SliverList.builder(
                      itemCount: sortedCategories.length,
                      itemBuilder: (context, index) {
                        final entry = sortedCategories[index];
                        final percentage = totalAmount == 0
                            ? 0.0
                            : entry.value / totalAmount * 100;
                        return _CategoryBreakdownTile(
                          key: ValueKey('statistics-category-${entry.key}'),
                          onTap: () => _openCategory(currentLedger, entry.key),
                          color: AppColors.of(context).chartColorFor(entry.key),
                          category: entry.key,
                          amount: formatMoney(_displayCurrency, entry.value),
                          percentage: '${percentage.toStringAsFixed(1)}%',
                          progress: percentage / 100,
                        );
                      },
                    ),
                    peopleAsyncValue.when(
                      loading: () => const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: AppTheme.pagePadding,
                          ),
                          child: AppInlineLoadingCard(message: '人员结余'),
                        ),
                      ),
                      error: (e, st) => SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppTheme.pagePadding,
                          ),
                          child: AppSectionCard(
                            child: Text(
                              FriendlyError.message(
                                e,
                                fallback: '人员结余加载失败，请稍后重试。',
                              ),
                            ),
                          ),
                        ),
                      ),
                      data: (peoplePool) {
                        final personMap = peopleByUuid(peoplePool);
                        final peopleInLedger = personBalances.keys.map((pid) {
                          return personOrFallback(personMap, pid);
                        }).toList();

                        if (peopleInLedger.isEmpty) {
                          return const SliverToBoxAdapter(
                            child: SizedBox.shrink(),
                          );
                        }

                        return SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  AppTheme.pagePadding,
                                  AppSpace.page,
                                  AppTheme.pagePadding,
                                  AppSpace.sm,
                                ),
                                child: Text(
                                  _transactionType == 0 ? '人员分摊' : '人员收入',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                              ),
                              SizedBox(
                                height: 112,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppSpace.lg,
                                  ),
                                  itemCount: peopleInLedger.length,
                                  separatorBuilder: (context, index) =>
                                      const SizedBox(width: AppSpace.compactInset),
                                  itemBuilder: (context, index) {
                                    final p = peopleInLedger[index];
                                    final pBalance = personBalanceAmount(
                                      personBalances,
                                      p,
                                    );
                                    return AppPersonBalanceCard(
                                      avatar: p.avatar,
                                      name: p.name,
                                      balance: formatMoney(
                                        _displayCurrency,
                                        pBalance,
                                        signed: true,
                                      ),
                                      isPositive: pBalance >= 0,
                                    );
                                  },
                                ),
                              ),
                              if ((_minimumSettlements
                                      ? personStats.minimumSettlements
                                      : personStats.settlements)
                                  .isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    AppSpace.lg,
                                    AppSpace.md,
                                    AppSpace.lg,
                                    0,
                                  ),
                                  child: AppSectionCard(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Text(
                                          '代付结算',
                                          style: Theme.of(
                                            context,
                                          ).textTheme.titleMedium,
                                        ),
                                        const SizedBox(height: AppSpace.sm),
                                        SegmentedButton<bool>(
                                          key: const ValueKey(
                                            'statistics-settlement-mode',
                                          ),
                                          showSelectedIcon: false,
                                          segments: const [
                                            ButtonSegment(
                                              value: true,
                                              label: Text('最少转账'),
                                            ),
                                            ButtonSegment(
                                              value: false,
                                              label: Text('按代付明细'),
                                            ),
                                          ],
                                          selected: {_minimumSettlements},
                                          onSelectionChanged: (selection) =>
                                              setState(
                                                () => _minimumSettlements =
                                                    selection.first,
                                              ),
                                        ),
                                        const SizedBox(height: AppSpace.compactInset),
                                        ...(_minimumSettlements
                                                ? personStats.minimumSettlements
                                                : personStats.settlements)
                                            .map((settlement) {
                                              final from = personOrFallback(
                                                personMap,
                                                settlement.fromPersonUuid,
                                              );
                                              final to = personOrFallback(
                                                personMap,
                                                settlement.toPersonUuid,
                                              );
                                              return Padding(
                                                padding: const EdgeInsets.only(
                                                  bottom: AppSpace.sm,
                                                ),
                                                child: AppSettlementTile(
                                                  fromAvatar: from.avatar,
                                                  fromName: from.name,
                                                  toAvatar: to.avatar,
                                                  toName: to.name,
                                                  amount: formatMoney(
                                                    _displayCurrency,
                                                    settlement.amount,
                                                  ),
                                                ),
                                              );
                                            }),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppTheme.pagePadding,
                          AppSpace.xl,
                          AppTheme.pagePadding,
                          AppSpace.sm,
                        ),
                        child: AppSectionHeader(
                          title: '明细记录',
                          trailing: Text(
                            '${sortedTransactions.length} 条',
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                                ),
                          ),
                        ),
                      ),
                    ),
                    peopleAsyncValue.when(
                      loading: () =>
                          const SliverToBoxAdapter(child: SizedBox.shrink()),
                      error: (e, st) =>
                          const SliverToBoxAdapter(child: SizedBox.shrink()),
                      data: (peoplePool) {
                        final personMap = peopleByUuid(peoplePool);
                        final now = DateTime.now();
                        return SliverList.builder(
                          itemCount: sortedTransactions.length,
                          itemBuilder: (context, index) {
                            final t = sortedTransactions[index];
                            final dateStr = transactionRowDate(
                              t.createdAt,
                              now,
                              datePrecision: t.datePrecision,
                            );
                            final peopleStr = avatarsForPeople(
                              personMap,
                              t.personUuids,
                            );

                            return AppTransactionTile(
                              category: t.category,
                              date: dateStr,
                              people: peopleStr,
                              note: t.note,
                              createdByText: t.createdByNickname,
                              createdByAvatar: t.createdByAvatar,
                              amount: formatTransactionPrimaryAmount(t),
                              convertedAmount: formatTransactionConvertedAmount(
                                t,
                                currentLedger,
                              ),
                              isExpense: t.type == 0,
                              transactionType: t.type,
                              tag: t.isRecordOnly ? '纯记账' : null,
                              syncStatus: _syncStatusFor(t),
                              syncError: t.syncError,
                              compactSyncStatus: true,
                              onTap: () async {
                                final deleted =
                                    await showModalBottomSheet<bool>(
                                      context: context,
                                      isScrollControlled: true,
                                      backgroundColor: AppPalette.transparent,
                                      builder: (context) =>
                                          TransactionDetailSheet(
                                            transaction: t,
                                            peoplePool: peoplePool,
                                            ledger: currentLedger,
                                          ),
                                    );
                                if (deleted == true && context.mounted) {
                                  AppNotice.success(context, '明细已删除');
                                }
                              },
                            );
                          },
                        );
                      },
                    ),
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height:
                            MediaQuery.sizeOf(context).width >=
                                AppTheme.navigationBreakpoint
                            ? 24
                            : AppFloatingTabBar.occupiedHeight(context) + 16,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  TransactionSyncStatus? _syncStatusFor(TransactionRecord transaction) {
    if (!transaction.pendingSync) {
      return null;
    }
    final error = transaction.syncError;
    if (error != null && error.isNotEmpty) {
      return TransactionSyncStatus.failed;
    }
    return TransactionSyncStatus.pending;
  }
}

class _SummaryChartCard extends StatelessWidget {
  const _SummaryChartCard({
    required this.title,
    required this.rangeLabel,
    required this.amount,
    required this.transactionCount,
    required this.averageAmount,
    required this.isExpense,
    required this.categories,
    required this.totalAmount,
    required this.displayCurrencies,
    required this.selectedCurrency,
    required this.onCurrencyChanged,
    required this.scope,
    required this.comparison,
    required this.trend,
    this.previousScope,
  });

  final String title;
  final String rangeLabel;
  final String amount;
  final int transactionCount;
  final String averageAmount;
  final bool isExpense;
  final List<MapEntry<String, double>> categories;
  final double totalAmount;
  final List<String> displayCurrencies;
  final String selectedCurrency;
  final ValueChanged<String> onCurrencyChanged;
  final String scope;
  final String comparison;
  final String? previousScope;
  final Widget? trend;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final accent = transactionAccentColor(context, isExpense ? 0 : 1);
    final colors = AppColors.of(context);
    final hasPie = categories.length > 1 && totalAmount > 0;

    return AppSectionCard(
      key: const ValueKey('statistics-summary-card'),
      padding: const EdgeInsets.fromLTRB(
        AppSpace.page,
        AppSpace.page,
        AppSpace.page,
        AppSpace.modal,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: AppTheme.emphasisWeight,
                      ),
                    ),
                    const SizedBox(height: AppSpace.xsPlus),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        amount,
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(
                              fontWeight: AppTheme.emphasisWeight,
                              color: accent,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.md),
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.1),
                  borderRadius: AppBorderRadius.control,
                ),
                child: Icon(
                  isExpense
                      ? Icons.trending_down_rounded
                      : Icons.trending_up_rounded,
                  color: accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.compactInset),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpace.xs,
            runSpacing: AppSpace.xs,
            children: [
              Text(
                '$rangeLabel · 统计币种',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              AppCurrencyBadge(
                code: scope,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.xsPlus),
          Text(comparison, style: Theme.of(context).textTheme.labelLarge),
          if (previousScope != null)
            Text(
              previousScope!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          const SizedBox(height: AppSpace.controlInset),
          Row(
            children: [
              Expanded(
                child: _SummaryMetric(
                  label: '记录',
                  value: '$transactionCount 条',
                  color: accent,
                ),
              ),
              const SizedBox(width: AppSpace.compactInset),
              Expanded(
                child: _SummaryMetric(
                  label: '平均',
                  value: averageAmount,
                  color: colorScheme.onSurface,
                ),
              ),
            ],
          ),
          if (displayCurrencies.length > 1) ...[
            const SizedBox(height: AppSpace.md),
            AppCurrencySwitcher(
              currencies: displayCurrencies,
              selected: selectedCurrency,
              onChanged: onCurrencyChanged,
            ),
          ],
          if (transactionCount > 0 && !hasPie && trend == null) ...[
            const SizedBox(height: AppSpace.controlInset),
            Text(
              '再记一天，就能看到每日趋势。',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (hasPie || trend != null) ...[
            const SizedBox(height: AppSpace.lgPlus),
            LayoutBuilder(
              builder: (context, constraints) {
                final pie = SizedBox(
                  height: 210,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      PieChart(
                        PieChartData(
                          sectionsSpace: 3,
                          centerSpaceRadius: 52,
                          sections: List.generate(categories.length, (index) {
                            final entry = categories[index];
                            final color = colors.chartColorFor(entry.key);
                            final percentage = entry.value / totalAmount * 100;
                            return PieChartSectionData(
                              color: color,
                              value: entry.value,
                              title: percentage >= 6
                                  ? '${percentage.toStringAsFixed(0)}%'
                                  : '',
                              radius: 58,
                              titleStyle: context.text.micro.copyWith(
                                fontWeight: AppTheme.headingWeight,
                                color: AppColors.foregroundFor(
                                  color,
                                  colorScheme,
                                ),
                              ),
                            );
                          }),
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isExpense
                                ? Icons.trending_down_rounded
                                : Icons.trending_up_rounded,
                            color: accent,
                            size: 22,
                          ),
                          const SizedBox(height: AppSpace.xs),
                          Text(
                            '分类',
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                  fontWeight: AppTheme.headingWeight,
                                ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
                if (constraints.maxWidth >= 680 && hasPie && trend != null) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: pie),
                      const SizedBox(width: AppSpace.xl),
                      Expanded(child: trend!),
                    ],
                  );
                }
                return Column(
                  children: [
                    if (hasPie) pie,
                    if (trend != null) ...[
                      if (hasPie) const SizedBox(height: AppSpace.md),
                      trend!,
                    ],
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _DailyTrend extends StatelessWidget {
  const _DailyTrend({
    required this.groups,
    required this.range,
    required this.transactionType,
    required this.currency,
  });
  final List<TransactionDayGroup> groups;
  final TransactionDateRange? range;
  final int transactionType;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final accent = transactionAccentColor(context, transactionType);
    final colorScheme = Theme.of(context).colorScheme;
    final today = transactionDay(DateTime.now());
    final rangeEnd = range?.end ?? (groups.isEmpty ? today : groups.first.date);
    final end = rangeEnd.isAfter(today) ? today : rangeEnd;
    final originalStart =
        range?.start ?? (groups.isEmpty ? today : groups.last.date);
    if (originalStart.isAfter(end)) {
      return Text(
        '所选日期尚未开始，暂无每日趋势',
        style: Theme.of(context).textTheme.bodySmall,
      );
    }
    final limit = DateTime(end.year, end.month, end.day - 365);
    final start = originalStart.isBefore(limit) ? limit : originalStart;
    final dates = <DateTime>[];
    for (
      var date = start;
      !date.isAfter(end);
      date = DateTime(date.year, date.month, date.day + 1)
    ) {
      dates.add(date);
    }
    final amounts = {
      for (final group in groups)
        group.date: transactionType == 0
            ? group.expense
            : transactionType == 1
            ? group.income
            : group.settlement,
    };
    final values = [for (final date in dates) amounts[date] ?? 0.0];
    final monthTotals = <DateTime, double>{};
    for (var i = 0; i < dates.length; i++) {
      final month = DateTime(dates[i].year, dates[i].month);
      monthTotals[month] = (monthTotals[month] ?? 0) + values[i];
    }
    final months = monthTotals.keys.toList()..sort((a, b) => a.compareTo(b));
    final monthValues = [for (final month in months) monthTotals[month]!];
    final maxMonth = monthValues.fold<double>(0, (max, value) {
      return value > max ? value : max;
    });
    final axisMax = maxMonth <= 0 ? 1.0 : maxMonth * 1.15;
    final axisInterval = axisMax / 4;
    String axisLabel(double value) {
      if (value >= 10000) return '${(value / 10000).toStringAsFixed(1)}万';
      if (value >= 1000) return '${(value / 1000).toStringAsFixed(1)}k';
      return value.toStringAsFixed(0);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '月度${switch (transactionType) {
            0 => '支出',
            1 => '收入',
            _ => '结清',
          }}趋势 · $currency',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Text(
          '按月份聚合 · 截至 ${end.year}/${end.month}/${end.day}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (groups.any((group) => group.date.isAfter(today)))
          Text(
            '未来日期记录计入上方合计，未计入趋势',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        if (originalStart.isBefore(limit))
          Text('显示所选范围的最近366天', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: AppSpace.md),
        Semantics(
          label: '月度金额按月份从早到晚排列，Y 轴显示金额刻度',
          child: SizedBox(
            height: 170,
            child: BarChart(
              BarChartData(
                minY: 0,
                maxY: axisMax,
                alignment: BarChartAlignment.spaceAround,
                borderData: FlBorderData(show: false),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: axisInterval,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                    strokeWidth: 1,
                  ),
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 44,
                      interval: axisInterval,
                      getTitlesWidget: (value, meta) => Text(
                        axisLabel(value),
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 26,
                      interval: (months.length / 4)
                          .ceil()
                          .clamp(1, 24)
                          .toDouble(),
                      getTitlesWidget: (value, meta) {
                        final index = value.toInt();
                        if (index < 0 || index >= months.length) {
                          return const SizedBox.shrink();
                        }
                        final month = months[index];
                        return Padding(
                          padding: const EdgeInsets.only(
                            top: AppSpace.xsPlus,
                          ),
                          child: Text(
                            '${month.month}月',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipItem: (group, groupIndex, rod, rodIndex) {
                      final month = months[group.x];
                      return BarTooltipItem(
                        '${month.year}/${month.month}\n${formatMoney(currency, rod.toY)}',
                        context.text.micro.copyWith(
                          color: colorScheme.onSurface,
                        ),
                      );
                    },
                    getTooltipColor: (_) => colorScheme.surfaceContainerHigh,
                  ),
                ),
                barGroups: [
                  for (var i = 0; i < monthValues.length; i++)
                    BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: monthValues[i],
                          color: accent,
                          width: 14,
                          borderRadius: AppBorderRadius.xs,
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.md,
        vertical: AppSpace.compactInset,
      ),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow.withValues(alpha: 0.72),
        borderRadius: AppBorderRadius.control,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: AppTheme.headingWeight,
            ),
          ),
          const SizedBox(height: AppSpace.xs),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: color,
                fontWeight: AppTheme.emphasisWeight,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryBreakdownTile extends StatelessWidget {
  const _CategoryBreakdownTile({
    super.key,
    required this.onTap,
    required this.color,
    required this.category,
    required this.amount,
    required this.percentage,
    required this.progress,
  });

  final Color color;
  final String category;
  final String amount;
  final String percentage;
  final double progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.lg,
        vertical: AppSpace.xs,
      ),
      child: Material(
        color: colorScheme.surfaceContainerLowest,
        borderRadius: AppBorderRadius.sm,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppBorderRadius.sm,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.controlInset,
              vertical: AppSpace.md,
            ),
            child: Row(
              children: [
                Container(
                  width: 12,
                  height: 36,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: AppBorderRadius.pill,
                  ),
                ),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        category,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: AppSpace.xs),
                      Text(
                        percentage,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: AppSpace.sm),
                      ClipRRect(
                        borderRadius: AppBorderRadius.pill,
                        child: LinearProgressIndicator(
                          minHeight: 6,
                          value: progress.clamp(0, 1),
                          color: color,
                          backgroundColor: color.withValues(alpha: 0.12),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.md),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 150),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      amount,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: AppTheme.headingWeight,
                      ),
                    ),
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
      ),
    );
  }
}

class _StatsFilterPanel extends StatelessWidget {
  const _StatsFilterPanel({
    required this.ledger,
    required this.transactionType,
    required this.timeFilter,
    required this.rangeLabel,
    required this.onLedgerTap,
    required this.onTypeChanged,
    required this.onTimeChanged,
    required this.calendarMonth,
    required this.customRange,
    required this.onCustomChanged,
    required this.onReset,
  });

  final Ledger ledger;
  final int transactionType;
  final TimeFilter timeFilter;
  final String rangeLabel;
  final VoidCallback onLedgerTap;
  final ValueChanged<int> onTypeChanged;
  final ValueChanged<TimeFilter> onTimeChanged;
  final DateTime calendarMonth;
  final TransactionDateRange? customRange;
  final ValueChanged<TransactionDateRange> onCustomChanged;
  final VoidCallback onReset;

  static const double _typeSelectorRowWidth = 264;

  Future<void> _pickCustomRange(BuildContext context) async {
    final range = await showTransactionDateRangePicker(
      context,
      month: calendarMonth,
      initialRange: customRange,
    );
    if (range != null) {
      onCustomChanged(range);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final monthIsCurrent =
        calendarMonth.year == DateTime.now().year &&
        calendarMonth.month == DateTime.now().month;
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.2;

    final ledgerPicker = AppSelectField(
      key: const ValueKey('statistics-ledger-selector'),
      label: ledger.name,
      leadingIcon: Icons.menu_book_outlined,
      semanticLabel: '切换账本，${ledger.name}',
      onTap: onLedgerTap,
    );
    final typeSelector = TransactionTypeSelector(
      selectedType: transactionType,
      onChanged: onTypeChanged,
      borderRadius: AppBorderRadius.pill,
      usePrimaryAccent: true,
    );
    final resetButton = AppIconButton(
      key: const ValueKey('statistics-reset-filter'),
      tooltip: '重置筛选 · $rangeLabel',
      icon: Icons.restart_alt_rounded,
      onPressed: onReset,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final stackHeader =
            constraints.maxWidth < AppLayout.headerRowBreakpoint || largeText;
        final cardInset =
            MediaQuery.sizeOf(context).width < AppLayout.compactBreakpoint
            ? AppSpace.sm
            : AppSpace.md;
        return DecoratedBox(
          key: const ValueKey('statistics-filter-card'),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerLowest,
            borderRadius: AppBorderRadius.card,
            border: Border.all(
              color: colorScheme.outlineVariant.withValues(alpha: 0.55),
            ),
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              cardInset,
              cardInset,
              cardInset,
              AppSpace.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (stackHeader)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(child: ledgerPicker),
                          const SizedBox(width: AppSpace.sm),
                          resetButton,
                        ],
                      ),
                      const SizedBox(height: AppSpace.sm),
                      typeSelector,
                    ],
                  )
                else
                  Row(
                    children: [
                      Expanded(child: ledgerPicker),
                      const SizedBox(width: AppSpace.sm),
                      SizedBox(
                        width: _typeSelectorRowWidth,
                        child: typeSelector,
                      ),
                      const SizedBox(width: AppSpace.sm),
                      resetButton,
                    ],
                  ),
                const SizedBox(height: AppSpace.sm),
                Wrap(
                  spacing: AppSpace.sm,
                  runSpacing: AppSpace.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final (filter, label) in const [
                      (TimeFilter.week, '近7天'),
                      (TimeFilter.month, '本月'),
                      (TimeFilter.year, '本年'),
                      (TimeFilter.all, '全部'),
                    ])
                      _StatsTimeFilterOption(
                        key: ValueKey('statistics-time-filter-${filter.name}'),
                        label: label,
                        selected:
                            timeFilter == filter &&
                            (filter != TimeFilter.month || monthIsCurrent),
                        onTap: () => onTimeChanged(filter),
                      ),
                    AppIconButton(
                      key: const ValueKey('statistics-custom-date'),
                      icon: Icons.calendar_month_outlined,
                      tooltip: '自定义时间',
                      selected: timeFilter == TimeFilter.custom,
                      onPressed: () => _pickCustomRange(context),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.md),
                Text(
                  rangeLabel,
                  key: const ValueKey('statistics-range-label'),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _StatsTimeFilterOption extends StatelessWidget {
  const _StatsTimeFilterOption({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final background = AppSelectionStyles.background(
      context,
      selected: selected,
      accent: accent,
    );
    final borderColor = AppSelectionStyles.border(
      context,
      selected: selected,
      accent: accent,
    );
    final foreground = AppSelectionStyles.foreground(
      context,
      selected: selected,
      accent: accent,
    );
    return Semantics(
      button: true,
      selected: selected,
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : AppMotion.fast,
        curve: AppMotion.standard,
        height: AppLayout.minTapTarget,
        decoration: BoxDecoration(
          color: background,
          borderRadius: AppBorderRadius.pill,
          border: Border.all(
            color: borderColor,
            width: AppSelectionStyles.borderWidth(selected: selected),
          ),
        ),
        child: Material(
          color: AppPalette.transparent,
          borderRadius: AppBorderRadius.pill,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: selected ? null : onTap,
            child: Align(
              widthFactor: 1,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: foreground,
                    fontWeight: selected
                        ? AppTheme.emphasisWeight
                        : FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LedgerPickerTile extends StatelessWidget {
  const _LedgerPickerTile({
    required this.ledger,
    required this.selected,
    required this.onTap,
  });

  final Ledger ledger;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Material(
      color: selected
          ? colorScheme.primaryContainer.withValues(alpha: 0.62)
          : colorScheme.surfaceContainerLow,
      borderRadius: AppBorderRadius.control,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppBorderRadius.control,
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.menu_book_outlined,
                color: selected ? colorScheme.primary : colorScheme.onSurface,
              ),
              const SizedBox(width: AppSpace.compactInset),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ledger.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: AppTheme.emphasisWeight,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
