import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:simon_ledger_flutter/core/widgets/app_buttons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import '../../../../core/common/gallery_launcher.dart';
import '../../../../core/common/image_saver.dart';
import '../../../../core/di/providers.dart';
import '../../../../core/models/ledger.dart';
import '../../../../core/models/money.dart';
import '../../../../core/models/person.dart';
import '../../../../core/models/person_lookup.dart';
import '../../../../core/models/person_transaction_stats.dart';
import '../../../../core/models/transaction_record.dart';
import '../../../../core/models/transaction_date_precision.dart';
import '../../../../core/network/friendly_error.dart';
import '../../../../core/services/ledger_csv_export.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/transaction_date.dart';
import '../../../statistics/presentation/widgets/transaction_date_controls.dart';
import '../../../../core/widgets/app_components.dart';
import '../../../../core/widgets/app_glass.dart';
import '../../../../core/widgets/currency_widgets.dart';
import '../../../transactions/presentation/widgets/transaction_detail_sheet.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../transactions/presentation/providers/transaction_provider.dart';
import '../../../people_pool/presentation/providers/person_provider.dart';
import '../providers/ledger_provider.dart';
import '../providers/ledger_stats_provider.dart';
import '../widgets/ledger_invite_widgets.dart';
import 'ledger_members_page.dart';
import '../widgets/long_image_capture.dart';
import '../widgets/share_ledger_image_widget.dart';

enum _DetailTransactionTypeFilter { all, expense, income }

enum _LedgerMenuAction { invite, members, image, csv }

enum _LedgerImageAction { share, save }

enum _DetailTimeFilter { all, week, month, year, custom }

enum _DetailSyncFilter { all, pending, failed }

class LedgerDashboardPage extends ConsumerStatefulWidget {
  const LedgerDashboardPage({
    super.key,
    required this.ledger,
    this.onRecord,
    this.initialCategory,
    this.initialTransactionType,
    this.initialDateRange,
    this.initialDisplayCurrency,
  });

  final Ledger ledger;
  final VoidCallback? onRecord;
  final String? initialCategory;
  final int? initialTransactionType;
  final TransactionDateRange? initialDateRange;
  final String? initialDisplayCurrency;

  @override
  ConsumerState<LedgerDashboardPage> createState() =>
      _LedgerDashboardPageState();
}

class _LedgerDashboardPageState extends ConsumerState<LedgerDashboardPage> {
  final Set<String> _selectedFilterPersonUuids = {};
  final TextEditingController _searchController = TextEditingController();
  _DetailTransactionTypeFilter _typeFilter = _DetailTransactionTypeFilter.all;
  _DetailTimeFilter _timeFilter = _DetailTimeFilter.all;
  _DetailSyncFilter _syncFilter = _DetailSyncFilter.all;
  String? _categoryFilter;
  bool _isGeneratingImage = false;
  String _displayCurrency = 'CNY';
  TransactionDateRange? _dateRange;
  bool _minimumSettlements = true;
  int _personFilterVersion = 0;

  List<TransactionRecord>? _cachedTransactions;
  int _cachedTransactionsLength = -1;
  List<Person>? _cachedPeople;
  int _cachedPeopleLength = -1;
  Ledger? _cachedLedger;
  String _cachedBaseCurrency = '';
  double _cachedRateToCny = double.nan;
  int _cachedCurrencyRatesLength = -1;
  String _cachedDisplayCurrency = '';
  String _cachedSearchText = '';
  int _cachedPersonFilterVersion = -1;
  _DetailTransactionTypeFilter? _cachedTypeFilter;
  _DetailTimeFilter? _cachedTimeFilter;
  TransactionDateRange? _cachedDateRange;
  String? _cachedCategoryFilter;
  _DetailSyncFilter? _cachedSyncFilter;
  int _cachedDayKey = -1;
  _DashboardComputedData? _cachedDashboardData;

  Ledger get _currentLedger {
    final ledgers = ref.read(ledgerProvider).value;
    if (ledgers != null) {
      for (final ledger in ledgers) {
        if (ledger.uuid == widget.ledger.uuid) return ledger;
      }
    }
    return widget.ledger;
  }

  @override
  void initState() {
    super.initState();
    _categoryFilter = widget.initialCategory;
    _typeFilter = switch (widget.initialTransactionType) {
      0 => _DetailTransactionTypeFilter.expense,
      1 => _DetailTransactionTypeFilter.income,
      _ => _DetailTransactionTypeFilter.all,
    };
    _dateRange = widget.initialDateRange;
    if (_dateRange != null) _timeFilter = _DetailTimeFilter.custom;
    _displayCurrency = widget.initialDisplayCurrency ?? 'CNY';
    WidgetsBinding.instance.addPostFrameCallback((_) => _silentSyncPending());
  }

  Future<void> _silentSyncPending() async {
    try {
      final changed = await ref.read(syncCoordinatorProvider).syncAllPending();
      if (!changed || !mounted) return;
      ref.invalidate(transactionProvider(_currentLedger.uuid));
      ref.invalidate(
        personProvider(includeDeleted: true, ledgerUuid: _currentLedger.uuid),
      );
      ref.invalidate(ledgerStatsProvider);
      ref.invalidate(syncOverviewProvider);
    } catch (_) {
      // Silent retry: local content stays available while offline.
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _toggleFilterSelection(
    String uuid,
    List<TransactionRecord> transactions,
  ) {
    final adding = !_selectedFilterPersonUuids.contains(uuid);
    if (adding) {
      final hasRecords = transactions.any(
        (transaction) =>
            !transaction.isDeleted &&
            (transaction.personUuids.contains(uuid) ||
                transaction.payerPersonUuid == uuid),
      );
      if (!hasRecords) {
        AppNotice.info(context, '该成员在账本暂无记录');
      }
    }
    setState(() {
      if (adding) {
        _selectedFilterPersonUuids.add(uuid);
      } else {
        _selectedFilterPersonUuids.remove(uuid);
      }
      _personFilterVersion++;
    });
  }

  Future<void> _shareLedgerInvite() async {
    try {
      final invite = await ref
          .read(inviteRepositoryProvider)
          .getCurrentInvite(_currentLedger.remoteSyncUuid);
      if (!mounted) return;
      await showLedgerInviteShareSheet(
        context: context,
        ledgerUuid: _currentLedger.remoteSyncUuid,
        initialInvite: invite,
      );
    } catch (error) {
      if (!mounted) return;
      AppNotice.error(
        context,
        FriendlyError.message(error, fallback: '暂时无法生成邀请，请稍后重试。'),
      );
    }
  }

  List<PersonSettlement> _settlementRows(PersonTransactionStats stats) =>
      _minimumSettlements ? stats.minimumSettlements : stats.settlements;

  Future<void> _confirmSettlement(
    PersonSettlement settlement,
    List<Person> people,
  ) async {
    final ledger = _currentLedger;
    if (!ledger.canRecordTransactions) return;
    final amountController = TextEditingController(
      text: settlement.amount.toStringAsFixed(2),
    );
    final formKey = GlobalKey<FormState>();
    final amount = await showDialog<double>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('确认已结清'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '记录一笔还款，只冲抵欠款，不计入旅行支出。',
                style: Theme.of(dialogContext).textTheme.bodySmall,
              ),
              const SizedBox(height: 14),
              TextFormField(
                key: const ValueKey('settlement-amount-input'),
                controller: amountController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: '还款金额',
                  prefixText: '$_displayCurrency ',
                ),
                validator: (value) {
                  final parsed = double.tryParse(value?.trim() ?? '');
                  if (parsed == null || parsed <= 0) {
                    return '请输入大于 0 的金额';
                  }
                  if (parsed - settlement.amount > 0.0001) {
                    return '不能超过待结清金额';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('取消'),
          ),
          FilledButton(
            key: const ValueKey('settlement-confirm'),
            onPressed: () {
              if (formKey.currentState?.validate() != true) return;
              Navigator.pop(
                dialogContext,
                double.parse(amountController.text.trim()),
              );
            },
            child: const Text('确认已结清'),
          ),
        ],
      ),
    );
    unawaited(
      Future<void>.delayed(
        const Duration(milliseconds: 300),
        amountController.dispose,
      ),
    );
    if (amount == null || !mounted) return;
    final currentUser = ref.read(currentUserProvider).value;
    final payerPersonUuid = localPersonUuidForCanonical(
      people,
      settlement.fromPersonUuid,
    );
    final recipientPersonUuid = localPersonUuidForCanonical(
      people,
      settlement.toPersonUuid,
    );
    final record = TransactionRecord()
      ..uuid = DateTime.now().microsecondsSinceEpoch.toString()
      ..ledgerUuid = ledger.uuid
      ..type = 2
      ..payerPersonUuid = payerPersonUuid
      ..amount = amount
      ..currencyCode = _displayCurrency
      ..category = '结清'
      ..personUuids = [recipientPersonUuid]
      ..note = '已结清'
      ..datePrecision = TransactionDatePrecision.time
      ..createdAt = DateTime.now()
      ..createdByUserUuid = currentUser?.uuid
      ..createdByNickname = currentUser?.nickname;
    try {
      await ref
          .read(transactionProvider(ledger.uuid).notifier)
          .addTransaction(record);
      ref.invalidate(transactionProvider(ledger.uuid));
      ref.invalidate(ledgerStatsProvider);
      if (!mounted) return;
      AppNotice.success(context, '已记录结清，待结算金额已更新');
    } catch (error) {
      if (!mounted) return;
      AppNotice.error(
        context,
        FriendlyError.message(error, fallback: '记录结清失败，请稍后重试。'),
      );
    }
  }

  Future<void> _showShareOptions(
    List<TransactionRecord> allTransactions,
    List<Person> peoplePool,
  ) async {
    final transactions = _visibleTransactions(
      allTransactions,
      people: peoplePool,
    );
    try {
      for (final transaction in transactions) {
        transactionAmountInCny(transaction, _currentLedger);
      }
    } on FormatException catch (error) {
      AppNotice.info(context, error.message);
      return;
    }
    final currencyOptions = supportedCurrenciesForLedger(_currentLedger);
    var shareCurrency = currencyOptions.contains(_displayCurrency)
        ? _displayCurrency
        : 'CNY';
    final dateFiltered = _hasActiveFilters;
    final includeTransactions = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.xl - AppSpace.xs,
              AppSpace.sm,
              AppSpace.xl - AppSpace.xs,
              AppSpace.xl - AppSpace.xs,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('分享账本', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 6),
                Text(
                  dateFiltered ? '将按当前搜索和筛选结果导出' : '选择导出的图片内容',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                if (currencyOptions.length > 1) ...[
                  const SizedBox(height: 12),
                  Text(
                    '汇总币种',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: currencyOptions
                        .map(
                          (currency) => ChoiceChip(
                            key: ValueKey('share-currency-$currency'),
                            label: Text(currency),
                            selected: shareCurrency == currency,
                            onSelected: (_) =>
                                setSheetState(() => shareCurrency = currency),
                          ),
                        )
                        .toList(),
                  ),
                ],
                const SizedBox(height: 16),
                _ShareOptionTile(
                  icon: Icons.account_balance_wallet_outlined,
                  title: '只分享账本概览',
                  subtitle: '包含结余、收入支出和人员结算',
                  onTap: () => Navigator.of(context).pop(false),
                ),
                const SizedBox(height: 10),
                _ShareOptionTile(
                  icon: Icons.receipt_long_outlined,
                  title: '分享概览和流水',
                  subtitle: transactions.isEmpty
                      ? '当前没有流水，会导出空明细状态'
                      : '包含当前 ${transactions.length} 条流水明细',
                  onTap: () => Navigator.of(context).pop(true),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (includeTransactions == null || !mounted) {
      return;
    }

    await _exportLedgerImage(
      transactions: transactions,
      peoplePool: peoplePool,
      includeTransactions: includeTransactions,
      displayCurrency: shareCurrency,
    );
  }

  Future<void> _exportCsv(
    List<TransactionRecord> transactions,
    List<Person> peoplePool,
  ) async {
    final box = context.findRenderObject();
    final origin = box is RenderBox
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    try {
      await LedgerCsvExporter.share(
        ledger: _currentLedger,
        transactions: transactions,
        people: peoplePool,
        subject: _hasActiveFilters
            ? 'Simon Ledger · ${_currentLedger.name} 流水（筛选）'
            : null,
        sharePositionOrigin: origin,
      );
      if (mounted) AppNotice.success(context, 'CSV 已导出，可用 Excel/Numbers 打开');
    } catch (error) {
      if (mounted) {
        AppNotice.error(
          context,
          FriendlyError.message(error, fallback: '导出 CSV 失败，请稍后重试。'),
        );
      }
    }
  }

  Future<void> _exportLedgerImage({
    required List<TransactionRecord> transactions,
    required List<Person> peoplePool,
    required bool includeTransactions,
    required String displayCurrency,
  }) async {
    setState(() {
      _isGeneratingImage = true;
    });

    try {
      final devicePixelRatio = MediaQuery.of(context).devicePixelRatio;
      final pixelRatio = devicePixelRatio.clamp(1.0, 2.0).toDouble();

      const exportImageWidth = 400.0;
      const maxTransactionsPerImage = 18;
      final pageCount = includeTransactions
          ? (transactions.length / maxTransactionsPerImage).ceil().clamp(
              1,
              9999,
            )
          : 1;
      final total = transactions.length;
      final base = total ~/ pageCount;
      final remainder = total % pageCount;

      final pages = <List<TransactionRecord>>[];
      if (includeTransactions) {
        var start = 0;
        for (var i = 0; i < pageCount; i++) {
          final size = base + (i < remainder ? 1 : 0);
          pages.add(
            size <= 0 ? const [] : transactions.sublist(start, start + size),
          );
          start += size;
        }
      } else {
        pages.add(const []);
      }

      if (!mounted) return;

      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final imageNames = <String>[];
      final imageBytesList = <Uint8List>[];
      for (var i = 0; i < pages.length; i++) {
        if (!mounted) return;
        final imageBytes = await LongImageCapture.capture(
          context,
          ShareLedgerImageWidget(
            ledger: _currentLedger,
            transactions: pages[i],
            summaryTransactions: transactions,
            peoplePool: peoplePool,
            includeTransactions: includeTransactions,
            displayCurrency: displayCurrency,
            filterSummary: _hasActiveFilters ? '筛选：$_filterDescription' : null,
            rateSummary: _shareRateSummary(displayCurrency),
            pageIndex: includeTransactions ? i + 1 : null,
            totalPages: includeTransactions ? pages.length : null,
            minimumSettlements: _minimumSettlements,
          ),
          width: exportImageWidth,
          pixelRatio: pixelRatio,
        );

        imageNames.add('SimonLedger_${nowMs}_p${i + 1}of${pages.length}');
        imageBytesList.add(imageBytes);
      }

      if (!mounted) return;
      final shareOrigin = context.findRenderObject() is RenderBox
          ? (context.findRenderObject() as RenderBox).localToGlobal(
                  Offset.zero,
                ) &
                (context.findRenderObject() as RenderBox).size
          : null;
      final action = await showModalBottomSheet<_LedgerImageAction>(
        context: context,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.xl - AppSpace.xs,
              AppSpace.sm,
              AppSpace.xl - AppSpace.xs,
              AppSpace.xl - AppSpace.xs,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('对账长图已生成', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 6),
                Text(
                  pages.length > 1
                      ? '共 ${pages.length} 张，可直接分享或保存'
                      : '可直接分享或保存到相册',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                if (imageBytesList.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: AppBorderRadius.sm,
                    child: Image.memory(
                      imageBytesList.first,
                      height: 160,
                      fit: BoxFit.contain,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                ListTile(
                  key: const ValueKey('ledger-image-share'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.share_outlined),
                  title: const Text('发给好友（系统分享）'),
                  onTap: () =>
                      Navigator.of(context).pop(_LedgerImageAction.share),
                ),
                ListTile(
                  key: const ValueKey('ledger-image-save'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.download_outlined),
                  title: const Text('保存到相册'),
                  onTap: () =>
                      Navigator.of(context).pop(_LedgerImageAction.save),
                ),
              ],
            ),
          ),
        ),
      );
      if (action == null || !mounted) return;

      if (action == _LedgerImageAction.share) {
        await SharePlus.instance.share(
          ShareParams(
            files: [
              for (var i = 0; i < imageBytesList.length; i++)
                XFile.fromData(
                  imageBytesList[i],
                  mimeType: 'image/png',
                  name: '${imageNames[i]}.png',
                ),
            ],
            fileNameOverrides: [for (final name in imageNames) '$name.png'],
            subject: 'Simon Ledger · ${_currentLedger.name} 对账长图',
            sharePositionOrigin: shareOrigin,
          ),
        );
        if (mounted) AppNotice.success(context, '已打开系统分享');
        return;
      }

      final hasAccess = await ImageSaver.ensureAccess();
      if (!hasAccess) {
        if (mounted) AppNotice.error(context, '需要相册权限才能保存图片');
        return;
      }
      for (var i = 0; i < imageBytesList.length; i++) {
        await ImageSaver.saveImageBytes(imageBytesList[i], name: imageNames[i]);
      }

      if (mounted) {
        AppNotice.success(
          context,
          ImageSaver.canOpenSavedImage
              ? (pages.length > 1 ? '已保存 ${pages.length} 张到相册' : '长图已保存到相册')
              : (pages.length > 1 ? '已下载 ${pages.length} 张分享图片' : '分享图片已下载'),
          actionLabel: ImageSaver.canOpenSavedImage ? '打开相册' : null,
          onAction: ImageSaver.canOpenSavedImage
              ? () async {
                  try {
                    if (imageNames.isNotEmpty) {
                      await GalleryLauncher.openImageByName(imageNames.first);
                    } else {
                      await GalleryLauncher.openGalleryApp();
                    }
                  } catch (e) {
                    if (!mounted) return;
                    AppNotice.error(
                      context,
                      FriendlyError.message(e, fallback: '无法打开相册，请手动查看。'),
                    );
                  }
                }
              : null,
        );
      }
    } catch (e, stackTrace) {
      debugPrint('share image capture failed: $e\n$stackTrace');
      if (mounted) {
        AppNotice.error(
          context,
          FriendlyError.message(e, fallback: '生成长图失败，请稍后重试。'),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isGeneratingImage = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(ledgerProvider);
    final transactionsAsyncValue = ref.watch(
      transactionProvider(_currentLedger.uuid),
    );
    final peopleAsyncValue = ref.watch(
      personProvider(includeDeleted: true, ledgerUuid: _currentLedger.uuid),
    );

    return AppBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          centerTitle: true,
          leadingWidth: 64,
          leading: Navigator.of(context).canPop()
              ? const Align(
                  alignment: Alignment.centerLeft,
                  child: BackButton(),
                )
              : const SizedBox.shrink(),
          title: _LedgerAppBarTitle(ledger: _currentLedger),
          actions: [
            IconButton(
              key: const ValueKey('ledger-record-button'),
              tooltip: '记一笔',
              icon: const Icon(Icons.add_rounded),
              onPressed: widget.onRecord,
            ),
            peopleAsyncValue.when(
              data: (peoplePool) => transactionsAsyncValue.when(
                data: (transactions) => _isGeneratingImage
                    ? const Padding(
                        padding: EdgeInsets.all(AppSpace.md),
                        child: Center(
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      )
                    : PopupMenuButton<_LedgerMenuAction>(
                        key: const ValueKey('ledger-share-menu'),
                        tooltip: '分享',
                        icon: const Icon(Icons.share_outlined),
                        onSelected: (action) {
                          if (action == _LedgerMenuAction.invite) {
                            _shareLedgerInvite();
                          } else if (action == _LedgerMenuAction.members) {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (context) =>
                                    LedgerMembersPage(ledger: _currentLedger),
                              ),
                            );
                          } else if (action == _LedgerMenuAction.csv) {
                            _exportCsv(transactions, peoplePool);
                          } else {
                            _showShareOptions(transactions, peoplePool);
                          }
                        },
                        itemBuilder: (context) => [
                          if (_currentLedger.canInviteMembers)
                            const PopupMenuItem(
                              value: _LedgerMenuAction.invite,
                              child: ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(Icons.group_add_outlined),
                                title: Text('邀请同行伙伴'),
                                subtitle: Text('仅多端账本可用'),
                              ),
                            ),
                          if (_currentLedger.isCloudManaged)
                            const PopupMenuItem(
                              value: _LedgerMenuAction.members,
                              child: ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(Icons.group_outlined),
                                title: Text('成员管理'),
                                subtitle: Text('改角色、移除或转让群主'),
                              ),
                            ),
                          const PopupMenuItem(
                            value: _LedgerMenuAction.image,
                            child: ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.image_outlined),
                              title: Text('生成对账长图'),
                            ),
                          ),
                          const PopupMenuItem(
                            value: _LedgerMenuAction.csv,
                            child: ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.table_chart_outlined),
                              title: Text('导出 CSV 表格'),
                              subtitle: Text('UTF-8 带 BOM，Excel 直接打开'),
                            ),
                          ),
                        ],
                      ),
                loading: () => const SizedBox(),
                error: (err, st) => const SizedBox(),
              ),
              loading: () => const SizedBox(),
              error: (err, st) => const SizedBox(),
            ),
            IconButton(
              tooltip: '刷新',
              icon: const Icon(Icons.refresh),
              onPressed: () {
                ref.invalidate(transactionProvider(_currentLedger.uuid));
              },
            ),
          ],
        ),
        body: AppContentFrame(
          child: transactionsAsyncValue.when(
            loading: () => const AppLoadingState(
              title: '流水',
              icon: Icons.receipt_long_outlined,
            ),
            error: (err, stack) => AppEmptyState(
              icon: Icons.error_outline_rounded,
              title: '加载流水失败',
              message: FriendlyError.message(
                err,
                fallback: '暂时无法加载流水，请检查网络后重试。',
              ),
            ),
            data: (transactions) {
              final displayCurrencies = supportedCurrenciesForLedger(
                _currentLedger,
              );
              if (!displayCurrencies.contains(_displayCurrency)) {
                _displayCurrency = 'CNY';
              }
              final computed = _getDashboardData(
                transactions: transactions,
                people: peopleAsyncValue.value ?? const [],
                ledger: _currentLedger,
              );
              final filteredTransactions = computed.filteredTransactions;
              final calculationError = computed.calculationError;
              final totalExpense = computed.totalExpense;
              final totalIncome = computed.totalIncome;
              final balance = computed.balance;
              final (summaryLabel, summaryAmount) = switch (_typeFilter) {
                _DetailTransactionTypeFilter.all => ('结余', balance),
                _DetailTransactionTypeFilter.expense => ('支出', totalExpense),
                _DetailTransactionTypeFilter.income => ('收入', totalIncome),
              };
              final groupsByDate = computed.groupsByDate;
              final personStats = computed.personStats;
              final personBalances = personStats.personBalances;

              final colorScheme = Theme.of(context).colorScheme;

              return peopleAsyncValue.when(
                loading: () => const AppLoadingState(
                  title: '人员',
                  icon: Icons.group_outlined,
                ),
                error: (e, st) => AppEmptyState(
                  icon: Icons.error_outline_rounded,
                  title: '加载人员失败',
                  message: FriendlyError.message(
                    e,
                    fallback: '暂时无法加载账本人员，请稍后重试。',
                  ),
                ),
                data: (peoplePool) {
                  final personMap = peopleByUuid(peoplePool);
                  final peopleInLedger = _dashboardPersonIds(
                    transactions,
                    personMap,
                  ).map((pid) => personOrFallback(personMap, pid)).toList();

                  final summaryOverview = Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppTheme.pagePadding,
                      AppSpace.sm,
                      AppTheme.pagePadding,
                      AppSpace.md,
                    ),
                    child: AppSectionCard(
                      padding: const EdgeInsets.all(AppSpace.xl - AppSpace.xs),
                      color: colorScheme.primaryContainer.withValues(
                        alpha: 0.42,
                      ),
                      borderColor: colorScheme.primary.withValues(alpha: 0.12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (calculationError != null) ...[
                            Text(
                              calculationError,
                              key: const ValueKey('ledger-conversion-warning'),
                              style: TextStyle(color: colorScheme.tertiary),
                            ),
                            const SizedBox(height: 12),
                          ],
                          Row(
                            key: const ValueKey('dashboard-summary-heading'),
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                summaryLabel,
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                              ),
                              const SizedBox(width: AppSpace.sm),
                              AppCurrencyBadge(
                                code: _displayCurrency,
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ],
                          ),
                          if (displayCurrencies.length > 1) ...[
                            const SizedBox(height: AppSpace.sm),
                            Center(
                              child: AppCurrencySwitcher(
                                currencies: displayCurrencies,
                                selected: _displayCurrency,
                                onChanged: (currency) {
                                  setState(() => _displayCurrency = currency);
                                },
                              ),
                            ),
                          ],
                          const SizedBox(height: 8),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              formatMoney(_displayCurrency, summaryAmount),
                              style: Theme.of(context).textTheme.displayMedium
                                  ?.copyWith(
                                    fontWeight: AppTheme.emphasisWeight,
                                  ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          Row(
                            children: [
                              Expanded(
                                child: AppMetricTile(
                                  icon: Icons.arrow_downward_rounded,
                                  label: '总收入',
                                  value: formatMoney(
                                    _displayCurrency,
                                    totalIncome,
                                  ),
                                  color: AppColors.of(context).income,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: AppMetricTile(
                                  icon: Icons.arrow_upward_rounded,
                                  label: '总支出',
                                  value: formatMoney(
                                    _displayCurrency,
                                    totalExpense,
                                  ),
                                  color: AppColors.of(context).expense,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                  final peopleOverview = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpace.lg,
                          AppSpace.xxs,
                          AppSpace.lg,
                          AppSpace.compactInset,
                        ),
                        child: AppSectionHeader(
                          title: '人员结余',
                          trailing: SizedBox(
                            height: 32,
                            child: AnimatedSwitcher(
                              duration: AppMotion.fast,
                              child: _selectedFilterPersonUuids.isEmpty
                                  ? const SizedBox(
                                      key: ValueKey('empty-filter-action'),
                                      width: 1,
                                    )
                                  : AppButton.text(
                                      key: const ValueKey(
                                        'clear-filter-action',
                                      ),
                                      label: '清除筛选',
                                      onPressed: () {
                                        setState(() {
                                          _selectedFilterPersonUuids.clear();
                                          _personFilterVersion++;
                                        });
                                      },
                                    ),
                            ),
                          ),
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
                              const SizedBox(width: 10),
                          itemBuilder: (context, index) {
                            final p = peopleInLedger[index];
                            final pBalance = calculationError == null
                                ? personBalanceAmount(personBalances, p)
                                : double.nan;
                            return AppPersonBalanceCard(
                              avatar: p.avatar,
                              name: p.isDeleted ? '${p.name}（已删除）' : p.name,
                              balance: formatMoney(
                                _displayCurrency,
                                pBalance,
                                signed: true,
                              ),
                              isPositive: pBalance >= 0,
                              isSelected: _selectedFilterPersonUuids.contains(
                                p.uuid,
                              ),
                              onTap: () =>
                                  _toggleFilterSelection(p.uuid, transactions),
                            );
                          },
                        ),
                      ),
                      if (_settlementRows(personStats).isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpace.lg,
                          ),
                          child: AppSectionCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '代付结算',
                                        style: Theme.of(
                                          context,
                                        ).textTheme.titleMedium,
                                      ),
                                    ),
                                    SegmentedButton<bool>(
                                      key: const ValueKey(
                                        'settlement-mode-toggle',
                                      ),
                                      showSelectedIcon: false,
                                      style: SegmentedButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                      ),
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
                                  ],
                                ),
                                const SizedBox(height: AppSpace.sm),
                                AppCurrencyBadge(
                                  code: _displayCurrency,
                                  mode: AppCurrencyBadgeMode.detailed,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                ),
                                if (_currentLedger.baseCurrencyCode
                                        .trim()
                                        .toUpperCase() !=
                                    _displayCurrency) ...[
                                  const SizedBox(height: AppSpace.xs),
                                  Text(
                                    '代付结算已按 $_displayCurrency 折算',
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                  ),
                                ],
                                const SizedBox(height: 10),
                                ..._settlementRows(personStats).map((
                                  settlement,
                                ) {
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
                                      fromName: from.isDeleted
                                          ? '${from.name}（已删除）'
                                          : from.name,
                                      toAvatar: to.avatar,
                                      toName: to.isDeleted
                                          ? '${to.name}（已删除）'
                                          : to.name,
                                      amount: formatMoney(
                                        _displayCurrency,
                                        settlement.amount,
                                      ),
                                      action:
                                          _currentLedger.canRecordTransactions
                                          ? AppButton.text(
                                              key: ValueKey(
                                                'settlement-paid-${settlement.fromPersonUuid}-${settlement.toPersonUuid}',
                                              ),
                                              label: '已结清',
                                              onPressed: () =>
                                                  _confirmSettlement(
                                                    settlement,
                                                    peoplePool,
                                                  ),
                                            )
                                          : null,
                                    ),
                                  );
                                }),
                              ],
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                    ],
                  );

                  return CustomScrollView(
                    slivers: [
                      SliverPersistentHeader(
                        pinned: true,
                        delegate: _LedgerFilterHeader(
                          height: _hasActiveFilters ? 96 : 64,
                          child: ColoredBox(
                            color: colorScheme.surface,
                            child: Column(
                              children: [
                                _TransactionFilterToolbar(
                                  searchController: _searchController,
                                  activeCount: _activeFilterCount,
                                  onSearchChanged: (_) => setState(() {}),
                                  onClear: _hasActiveFilters
                                      ? _clearTransactionFilters
                                      : null,
                                  onFilterTap: () =>
                                      _showTransactionFilterSheet(transactions),
                                ),
                                if (_hasActiveFilters)
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      AppSpace.lg,
                                      0,
                                      AppSpace.lg,
                                      AppSpace.sm,
                                    ),
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        _filterDescription,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(
                                          context,
                                        ).textTheme.bodySmall,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            if (peopleInLedger.isEmpty) return summaryOverview;
                            if (constraints.maxWidth >= 840) {
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: summaryOverview),
                                  Expanded(child: peopleOverview),
                                ],
                              );
                            }
                            return Column(
                              children: [summaryOverview, peopleOverview],
                            );
                          },
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpace.lg,
                            AppSpace.xs,
                            AppSpace.lg,
                            AppSpace.sm,
                          ),
                          child: AppSectionHeader(
                            title: '流水明细',
                            trailing: Text(
                              '${filteredTransactions.length} 条',
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                            ),
                          ),
                        ),
                      ),
                      if (filteredTransactions.isEmpty)
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: AppEmptyState(
                            icon: Icons.receipt_long_outlined,
                            title: _hasActiveFilters ? '无匹配流水' : '暂无记账流水',
                            message: _hasActiveFilters
                                ? '调整搜索或筛选条件后再查看。'
                                : '保存一条记账后，这里会显示明细。',
                            action: _hasActiveFilters
                                ? TextButton(
                                    onPressed: _clearTransactionFilters,
                                    child: const Text('清除筛选'),
                                  )
                                : null,
                          ),
                        )
                      else
                        Builder(
                          builder: (context) {
                            final now = DateTime.now();
                            return SliverList.builder(
                              itemCount: filteredTransactions.length,
                              itemBuilder: (context, index) {
                                final t = filteredTransactions[index];
                                final dateStr = transactionRowDate(
                                  t.createdAt,
                                  now,
                                  datePrecision: t.datePrecision,
                                );
                                final peopleStr = avatarsForPeople(
                                  personMap,
                                  t.personUuids,
                                );

                                final day = transactionDay(t.createdAt);
                                final startsDay =
                                    index == 0 ||
                                    transactionDay(
                                          filteredTransactions[index - 1]
                                              .createdAt,
                                        ) !=
                                        day;
                                final group = groupsByDate[day]!;
                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (startsDay)
                                      _TransactionDayHeader(
                                        label: transactionDayLabel(day, now),
                                        expense: formatMoney(
                                          _displayCurrency,
                                          group.expense,
                                        ),
                                        income: formatMoney(
                                          _displayCurrency,
                                          group.income,
                                        ),
                                      ),
                                    AppTransactionTile(
                                      selected: false,
                                      category: t.category,
                                      date: dateStr,
                                      people: peopleStr,
                                      note: t.note,
                                      createdByText: t.createdByNickname,
                                      createdByAvatar: t.createdByAvatar,
                                      amount: formatTransactionPrimaryAmount(t),
                                      convertedAmount:
                                          formatTransactionConvertedAmount(
                                            t,
                                            _currentLedger,
                                          ),
                                      isExpense: t.type == 0,
                                      transactionType: t.type,
                                      syncStatus: _syncStatusFor(t),
                                      syncError: t.syncError,
                                      onLongPress: null,
                                      onTap: () async {
                                        final deleted =
                                            await showModalBottomSheet<bool>(
                                              context: context,
                                              isScrollControlled: true,
                                              backgroundColor:
                                                  Colors.transparent,
                                              builder: (context) =>
                                                  TransactionDetailSheet(
                                                    transaction: t,
                                                    peoplePool: peoplePool,
                                                    ledger: _currentLedger,
                                                  ),
                                            );
                                        if (deleted == true &&
                                            context.mounted) {
                                          AppNotice.success(context, '明细已删除');
                                        }
                                      },
                                    ),
                                  ],
                                );
                              },
                            );
                          },
                        ),
                      const SliverToBoxAdapter(child: SizedBox(height: 24)),
                    ],
                  );
                },
              );
            },
          ),
        ),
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

  List<TransactionRecord> _visibleTransactions(
    List<TransactionRecord> transactions, {
    List<Person> people = const [],
  }) {
    final keyword = _searchController.text.trim().toLowerCase();
    final now = DateTime.now();
    final personMap = peopleByUuid(people);
    return List<TransactionRecord>.from(
      transactions.where((transaction) {
        if (!_matchesPersonFilter(transaction)) return false;
        if (!_matchesTypeFilter(transaction)) return false;
        if (!_matchesTimeFilter(transaction, now)) return false;
        if (!_matchesCategoryFilter(transaction)) return false;
        if (!_matchesSyncFilter(transaction)) return false;
        if (!_matchesKeyword(transaction, keyword, personMap)) return false;
        return true;
      }),
    )..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  bool _matchesPersonFilter(TransactionRecord transaction) {
    if (_selectedFilterPersonUuids.isEmpty) return true;
    return transaction.personUuids.any(_selectedFilterPersonUuids.contains) ||
        (transaction.payerPersonUuid != null &&
            _selectedFilterPersonUuids.contains(transaction.payerPersonUuid));
  }

  bool _matchesTypeFilter(TransactionRecord transaction) {
    return switch (_typeFilter) {
      _DetailTransactionTypeFilter.all => true,
      _DetailTransactionTypeFilter.expense => transaction.type == 0,
      _DetailTransactionTypeFilter.income => transaction.type == 1,
    };
  }

  bool _matchesTimeFilter(TransactionRecord transaction, DateTime now) {
    final range =
        _dateRange ??
        switch (_timeFilter) {
          _DetailTimeFilter.all => null,
          _DetailTimeFilter.week => TransactionDateRange.week(now),
          _DetailTimeFilter.month => TransactionDateRange.month(now),
          _DetailTimeFilter.year => TransactionDateRange.year(now),
          _DetailTimeFilter.custom => null,
        };
    return range == null || range.contains(transaction.createdAt);
  }

  String get _filterDescription => [
    ?_categoryFilter,
    if (_typeFilter != _DetailTransactionTypeFilter.all)
      _typeFilter == _DetailTransactionTypeFilter.expense ? '支出' : '收入',
    if (_dateRange != null)
      _dateRange!.label
    else if (_timeFilter != _DetailTimeFilter.all)
      switch (_timeFilter) {
        _DetailTimeFilter.week => '近7天',
        _DetailTimeFilter.month => '本月',
        _DetailTimeFilter.year => '本年',
        _ => '',
      },
    if (_selectedFilterPersonUuids.isNotEmpty)
      '${_selectedFilterPersonUuids.length}位人员',
    if (_searchController.text.trim().isNotEmpty)
      '搜索：${_searchController.text.trim()}',
    if (_syncFilter != _DetailSyncFilter.all)
      _syncFilter == _DetailSyncFilter.failed ? '同步失败' : '待同步',
    _displayCurrency,
  ].join(' · ');

  bool _matchesCategoryFilter(TransactionRecord transaction) {
    final category = _categoryFilter;
    if (category == null || category.isEmpty) return true;
    return transaction.category == category;
  }

  bool _matchesSyncFilter(TransactionRecord transaction) {
    return switch (_syncFilter) {
      _DetailSyncFilter.all => true,
      _DetailSyncFilter.pending => transaction.pendingSync,
      _DetailSyncFilter.failed =>
        transaction.pendingSync &&
            transaction.syncError != null &&
            transaction.syncError!.isNotEmpty,
    };
  }

  bool _matchesKeyword(
    TransactionRecord transaction,
    String keyword,
    Map<String, Person> personMap,
  ) {
    if (keyword.isEmpty) return true;
    final peopleText = [
      ...transaction.personUuids.map(
        (uuid) => personOrFallback(personMap, uuid).name,
      ),
      if (transaction.payerPersonUuid != null)
        personOrFallback(personMap, transaction.payerPersonUuid!).name,
    ].join(' ').toLowerCase();
    return transaction.category.toLowerCase().contains(keyword) ||
        transaction.note.toLowerCase().contains(keyword) ||
        (transaction.createdByNickname ?? '').toLowerCase().contains(keyword) ||
        peopleText.contains(keyword) ||
        transaction.amount.toString().contains(keyword) ||
        transaction.amount.toStringAsFixed(2).contains(keyword);
  }

  int get _activeFilterCount {
    var count = 0;
    if (_selectedFilterPersonUuids.isNotEmpty) count += 1;
    if (_searchController.text.trim().isNotEmpty) count += 1;
    if (_typeFilter != _DetailTransactionTypeFilter.all) count += 1;
    if (_timeFilter != _DetailTimeFilter.all) count += 1;
    if (_categoryFilter != null) count += 1;
    if (_syncFilter != _DetailSyncFilter.all) count += 1;
    return count;
  }

  bool get _hasActiveFilters => _activeFilterCount > 0;

  String? _shareRateSummary(String displayCurrency) {
    final base = _currentLedger.baseCurrencyCode.trim().toUpperCase();
    if ((base.isEmpty || base == 'CNY') && displayCurrency == 'CNY') {
      return null;
    }
    final rate = _currentLedger.exchangeRateToCNY;
    if (!rate.isFinite || rate <= 0) return null;
    return '账本参考汇率：1 ${base.isEmpty ? 'CNY' : base} = ${rate.toStringAsFixed(4)} CNY'
        ' · 汇总币种 $displayCurrency';
  }

  void _clearTransactionFilters() {
    setState(() {
      _selectedFilterPersonUuids.clear();
      _personFilterVersion++;
      _searchController.clear();
      _typeFilter = _DetailTransactionTypeFilter.all;
      _timeFilter = _DetailTimeFilter.all;
      _dateRange = null;
      _categoryFilter = null;
      _syncFilter = _DetailSyncFilter.all;
    });
  }

  _DashboardComputedData _getDashboardData({
    required List<TransactionRecord> transactions,
    required List<Person> people,
    required Ledger ledger,
  }) {
    final now = DateTime.now();
    final dayKey = now.year * 10000 + now.month * 100 + now.day;
    final searchText = _searchController.text;
    final cached = _cachedDashboardData;
    if (cached != null &&
        identical(_cachedTransactions, transactions) &&
        _cachedTransactionsLength == transactions.length &&
        identical(_cachedPeople, people) &&
        _cachedPeopleLength == people.length &&
        identical(_cachedLedger, ledger) &&
        _cachedBaseCurrency == ledger.baseCurrencyCode &&
        _cachedRateToCny == ledger.exchangeRateToCNY &&
        _cachedCurrencyRatesLength == ledger.currencyRatesToCny.length &&
        _cachedDisplayCurrency == _displayCurrency &&
        _cachedSearchText == searchText &&
        _cachedPersonFilterVersion == _personFilterVersion &&
        _cachedTypeFilter == _typeFilter &&
        _cachedTimeFilter == _timeFilter &&
        _cachedDateRange == _dateRange &&
        _cachedCategoryFilter == _categoryFilter &&
        _cachedSyncFilter == _syncFilter &&
        _cachedDayKey == dayKey) {
      return cached;
    }

    final filteredTransactions = _visibleTransactions(
      transactions,
      people: people,
    );
    String? calculationError;
    final amounts = <String, double>{};
    for (final transaction in filteredTransactions) {
      try {
        amounts[transaction.uuid] = transactionAmountForDisplay(
          transaction,
          ledger,
          _displayCurrency,
        );
      } on FormatException catch (error) {
        calculationError ??= error.message;
        amounts[transaction.uuid] = double.nan;
      }
    }
    double amountOf(TransactionRecord transaction) =>
        amounts[transaction.uuid]!;
    final totalExpense = filteredTransactions
        .where((t) => t.type == 0)
        .fold(0.0, (sum, t) => sum + amountOf(t));
    final totalIncome = filteredTransactions
        .where((t) => t.type == 1)
        .fold(0.0, (sum, t) => sum + amountOf(t));
    final balance = totalIncome - totalExpense;
    final dayGroups = groupTransactionsByDay(
      filteredTransactions,
      amountOf: amountOf,
    );
    final groupsByDate = {for (final group in dayGroups) group.date: group};
    final canonicalPeople = peopleByUuid(people);
    final personStats = calculationError == null
        ? calculatePersonTransactionStats(
            filteredTransactions,
            amountOf: amountOf,
            canonicalPersonUuidOf: (uuid) =>
                canonicalPersonUuidFor(canonicalPeople[uuid], uuid),
          )
        : PersonTransactionStats(
            personBalances: {},
            settlements: [],
            minimumSettlements: [],
          );

    final next = _DashboardComputedData(
      filteredTransactions: filteredTransactions,
      calculationError: calculationError,
      totalExpense: totalExpense,
      totalIncome: totalIncome,
      balance: balance,
      groupsByDate: groupsByDate,
      personStats: personStats,
    );
    _cachedTransactions = transactions;
    _cachedTransactionsLength = transactions.length;
    _cachedPeople = people;
    _cachedPeopleLength = people.length;
    _cachedLedger = ledger;
    _cachedBaseCurrency = ledger.baseCurrencyCode;
    _cachedRateToCny = ledger.exchangeRateToCNY;
    _cachedCurrencyRatesLength = ledger.currencyRatesToCny.length;
    _cachedDisplayCurrency = _displayCurrency;
    _cachedSearchText = searchText;
    _cachedPersonFilterVersion = _personFilterVersion;
    _cachedTypeFilter = _typeFilter;
    _cachedTimeFilter = _timeFilter;
    _cachedDateRange = _dateRange;
    _cachedCategoryFilter = _categoryFilter;
    _cachedSyncFilter = _syncFilter;
    _cachedDayKey = dayKey;
    _cachedDashboardData = next;
    return next;
  }

  Future<void> _showTransactionFilterSheet(
    List<TransactionRecord> transactions,
  ) async {
    final selection = await showModalBottomSheet<_TransactionFilterSelection>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => _TransactionFilterSheet(
        typeFilter: _typeFilter,
        timeFilter: _timeFilter,
        dateRange: _dateRange,
        categoryFilter: _categoryFilter,
        syncFilter: _syncFilter,
        categories: _availableCategories(transactions),
      ),
    );
    if (selection == null || !mounted) return;
    setState(() {
      _typeFilter = selection.typeFilter;
      _timeFilter = selection.timeFilter;
      _dateRange = selection.dateRange;
      _categoryFilter = selection.categoryFilter;
      _syncFilter = selection.syncFilter;
    });
  }

  List<String> _availableCategories(List<TransactionRecord> transactions) {
    return transactions
        .map((transaction) => transaction.category.trim())
        .where((category) => category.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
  }

  List<String> _dashboardPersonIds(
    List<TransactionRecord> transactions,
    Map<String, Person> personMap,
  ) {
    final ids = <String>{};
    void add(String uuid) {
      ids.add(canonicalPersonUuidFor(personMap[uuid], uuid));
    }

    for (final uuid in _currentLedger.personUuids) {
      add(uuid);
    }
    for (final transaction in transactions) {
      for (final uuid in transaction.personUuids) {
        add(uuid);
      }
      final payer = transaction.payerPersonUuid;
      if (payer != null && payer.isNotEmpty) add(payer);
    }
    return ids.toList();
  }
}

class _LedgerFilterHeader extends SliverPersistentHeaderDelegate {
  _LedgerFilterHeader({required this.height, required this.child});
  final double height;
  final Widget child;
  @override
  double get minExtent => height;
  @override
  double get maxExtent => height;
  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => child;
  @override
  bool shouldRebuild(covariant _LedgerFilterHeader oldDelegate) => true;
}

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
      AppSpace.sm - AppSpace.xxs,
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
            child: SizedBox(
              height: 46,
              child: TextField(
                controller: searchController,
                onChanged: onSearchChanged,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: '搜索分类、备注或添加人',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: searchController.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: '清除搜索',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () {
                            searchController.clear();
                            onSearchChanged('');
                          },
                        ),
                  filled: true,
                  fillColor: colorScheme.surfaceContainerLow,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.md,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: AppBorderRadius.control,
                    borderSide: BorderSide(color: colorScheme.outlineVariant),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: AppBorderRadius.control,
                    borderSide: BorderSide(color: colorScheme.outlineVariant),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Stack(
            clipBehavior: Clip.none,
            children: [
              IconButton.filledTonal(
                tooltip: '筛选流水',
                onPressed: onFilterTap,
                icon: const Icon(Icons.tune_rounded),
              ),
              if (activeCount > 0)
                Positioned(
                  right: -2,
                  top: -2,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 18),
                    height: 18,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.xs + AppSpace.hairline,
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
            const SizedBox(width: 4),
            IconButton(
              tooltip: '清除筛选',
              onPressed: onClear,
              icon: const Icon(Icons.filter_alt_off_rounded),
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
            AppSpace.xl - AppSpace.xs,
            0,
            AppSpace.xl - AppSpace.xs,
            AppSpace.xl - AppSpace.xs,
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
              const SizedBox(height: 14),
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
              const SizedBox(height: 14),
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
              const SizedBox(height: 14),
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
                const SizedBox(height: 14),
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
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _reset,
                      child: const Text('重置'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: _apply,
                      icon: const Icon(Icons.check_rounded),
                      label: const Text('应用筛选'),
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
        const SizedBox(height: 8),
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
              const SizedBox(width: 12),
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
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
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

class _LedgerAppBarTitle extends StatelessWidget {
  const _LedgerAppBarTitle({required this.ledger});
  final Ledger ledger;

  @override
  Widget build(BuildContext context) => Text(
    ledger.name,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: Theme.of(context).textTheme.titleLarge,
  );
}

class _DashboardComputedData {
  const _DashboardComputedData({
    required this.filteredTransactions,
    required this.calculationError,
    required this.totalExpense,
    required this.totalIncome,
    required this.balance,
    required this.groupsByDate,
    required this.personStats,
  });

  final List<TransactionRecord> filteredTransactions;
  final String? calculationError;
  final double totalExpense;
  final double totalIncome;
  final double balance;
  final Map<DateTime, TransactionDayGroup> groupsByDate;
  final PersonTransactionStats personStats;
}
