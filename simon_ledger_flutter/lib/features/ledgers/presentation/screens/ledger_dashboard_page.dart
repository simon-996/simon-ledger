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
import '../../../../core/widgets/app_inputs.dart';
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

part 'ledger_dashboard_filter_sheet.dart';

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
  bool _settlementBusy = false;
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

  /// Recheck against the entire ledger. A filter can hide prior repayments.
  List<PersonSettlement> _calculateSettlementRows({
    required List<TransactionRecord> transactions,
    required List<Person> people,
    required Ledger ledger,
    required String displayCurrency,
    required bool useMinimumSettlements,
  }) {
    final personMap = peopleByUuid(people);
    final stats = calculatePersonTransactionStats(
      transactions.where((row) => !row.isDeleted),
      amountOf: (row) =>
          transactionAmountForDisplay(row, ledger, displayCurrency),
      canonicalPersonUuidOf: (uuid) =>
          canonicalPersonUuidFor(personMap[uuid], uuid),
    );
    return useMinimumSettlements ? stats.minimumSettlements : stats.settlements;
  }

  Future<void> _confirmSettlement(
    PersonSettlement settlement,
    List<Person> people,
  ) async {
    if (_settlementBusy || _hasActiveFilters) return;
    final scope = ref.read(activeLocalDataScopeProvider);
    final ledger = _currentLedger;
    if (!ledger.canRecordTransactions) return;
    final displayCurrency = _displayCurrency;
    final useMinimumSettlements = _minimumSettlements;
    final personMap = peopleByUuid(people);
    final fromPerson = personOrFallback(personMap, settlement.fromPersonUuid);
    final toPerson = personOrFallback(personMap, settlement.toPersonUuid);
    final fromName = fromPerson.isDeleted
        ? '${fromPerson.name}（已删除）'
        : fromPerson.name;
    final toName = toPerson.isDeleted ? '${toPerson.name}（已删除）' : toPerson.name;
    final amountText =
        '${displayCurrency.trim().toUpperCase()} '
        '${settlement.amount.toStringAsFixed(2)}';

    _settlementBusy = true;
    try {
      var popAccepted = false;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          final textTheme = Theme.of(dialogContext).textTheme;
          final colorScheme = Theme.of(dialogContext).colorScheme;
          return AppAlertDialog(
            scrollable: true,
            title: const Text('确认已结清'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('记录一笔还款，只冲抵欠款，不计入旅行支出。', style: textTheme.bodySmall),
                const SizedBox(height: AppSpace.controlInset),
                _SettlementDialogParty(
                  label: '还款人',
                  name: fromName,
                  nameKey: const ValueKey('settlement-dialog-from'),
                ),
                const SizedBox(height: AppSpace.xsPlus),
                _SettlementDialogParty(
                  label: '收款人',
                  name: toName,
                  nameKey: const ValueKey('settlement-dialog-to'),
                ),
                const SizedBox(height: AppSpace.controlInset),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.md,
                    vertical: AppSpace.sm,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.08),
                    borderRadius: AppBorderRadius.sm,
                  ),
                  child: Column(
                    children: [
                      Text(
                        '本次结清金额',
                        style: textTheme.labelMedium?.copyWith(
                          color: colorScheme.primary,
                          fontWeight: AppTheme.headingWeight,
                        ),
                      ),
                      const SizedBox(height: AppSpace.xs),
                      Text(
                        amountText,
                        key: const ValueKey('settlement-dialog-amount'),
                        textAlign: TextAlign.center,
                        style: textTheme.titleLarge?.copyWith(
                          color: colorScheme.primary,
                          fontWeight: AppTheme.emphasisWeight,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              AppButton.text(
                label: '取消',
                onPressed: () => Navigator.pop(dialogContext),
              ),
              AppButton.primary(
                buttonKey: const ValueKey('settlement-confirm'),
                label: '确认已结清',
                onPressed: () {
                  if (popAccepted) return;
                  popAccepted = true;
                  Navigator.pop(dialogContext, true);
                },
              ),
            ],
          );
        },
      );
      if (confirmed != true || !mounted) return;

      if (!_currentLedger.canRecordTransactions) {
        AppNotice.info(context, '当前账本不可记账，无法结清。');
        return;
      }
      final List<TransactionRecord> latestTransactions;
      final List<Person> latestPeople;
      try {
        latestTransactions = await ref.read(
          transactionProvider(ledger.uuid).future,
        );
        latestPeople = await ref.read(
          personProvider(includeDeleted: true, ledgerUuid: ledger.uuid).future,
        );
      } catch (_) {
        if (!mounted) return;
        AppNotice.error(context, '无法获取最新结算，请刷新后重试。');
        return;
      }
      if (!mounted) return;

      final latestLedger = _currentLedger;
      final latestMap = peopleByUuid(latestPeople);
      if (ref.read(activeLocalDataScopeProvider) != scope ||
          !latestLedger.canRecordTransactions ||
          personOrFallback(latestMap, settlement.fromPersonUuid).isDeleted ||
          personOrFallback(latestMap, settlement.toPersonUuid).isDeleted ||
          latestLedger.uuid != ledger.uuid ||
          _hasActiveFilters ||
          _displayCurrency != displayCurrency ||
          _minimumSettlements != useMinimumSettlements) {
        AppNotice.info(context, '账本状态已变化，请重新确认。');
        return;
      }
      final List<PersonSettlement> latestRows;
      try {
        latestRows = _calculateSettlementRows(
          transactions: latestTransactions,
          people: latestPeople,
          ledger: latestLedger,
          displayCurrency: displayCurrency,
          useMinimumSettlements: useMinimumSettlements,
        );
      } on FormatException catch (error) {
        if (!mounted) return;
        AppNotice.error(context, error.message);
        return;
      } catch (_) {
        if (!mounted) return;
        AppNotice.error(context, '无法获取最新结算，请刷新后重试。');
        return;
      }

      PersonSettlement? latestSettlement;
      for (final row in latestRows) {
        if (row.fromPersonUuid == settlement.fromPersonUuid &&
            row.toPersonUuid == settlement.toPersonUuid) {
          latestSettlement = row;
          break;
        }
      }
      if (latestSettlement == null ||
          moneyMinorUnits(latestSettlement.amount) !=
              moneyMinorUnits(settlement.amount)) {
        ref.invalidate(transactionProvider(ledger.uuid));
        ref.invalidate(ledgerStatsProvider);
        if (!mounted) return;
        AppNotice.info(context, '结算金额或对象已变化，请刷新后重新确认。');
        return;
      }

      final currentUser = ref.read(currentUserProvider).value;
      final record = TransactionRecord()
        ..uuid = DateTime.now().microsecondsSinceEpoch.toString()
        ..ledgerUuid = ledger.uuid
        ..type = 2
        ..payerPersonUuid = localPersonUuidForCanonical(
          latestPeople,
          latestSettlement.fromPersonUuid,
        )
        ..amount = latestSettlement.amount
        ..currencyCode = displayCurrency
        ..category = '结清'
        ..personUuids = [
          localPersonUuidForCanonical(
            latestPeople,
            latestSettlement.toPersonUuid,
          ),
        ]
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
    } finally {
      _settlementBusy = false;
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
              AppSpace.modal,
              AppSpace.sm,
              AppSpace.modal,
              AppSpace.modal,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('分享账本', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: AppSpace.xsPlus),
                Text(
                  dateFiltered ? '将按当前搜索和筛选结果导出' : '选择导出的图片内容',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                if (currencyOptions.length > 1) ...[
                  const SizedBox(height: AppSpace.md),
                  Text(
                    '汇总币种',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpace.xsPlus),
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
                const SizedBox(height: AppSpace.lg),
                _ShareOptionTile(
                  icon: Icons.account_balance_wallet_outlined,
                  title: '只分享账本概览',
                  subtitle: '包含结余、收入支出和人员结算',
                  onTap: () => Navigator.of(context).pop(false),
                ),
                const SizedBox(height: AppSpace.compactInset),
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
              AppSpace.modal,
              AppSpace.sm,
              AppSpace.modal,
              AppSpace.modal,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('对账长图已生成', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: AppSpace.xsPlus),
                Text(
                  pages.length > 1
                      ? '共 ${pages.length} 张，可直接分享或保存'
                      : '可直接分享或保存到相册',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                if (imageBytesList.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.md),
                  ClipRRect(
                    borderRadius: AppBorderRadius.sm,
                    child: Image.memory(
                      imageBytesList.first,
                      height: 160,
                      fit: BoxFit.contain,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpace.md),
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
        backgroundColor: AppPalette.transparent,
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
            AppIconButton(
              key: const ValueKey('ledger-record-button'),
              tooltip: '记一笔',
              icon: Icons.add_rounded,
              onPressed: widget.onRecord,
            ),
            peopleAsyncValue.when(
              data: (peoplePool) => transactionsAsyncValue.when(
                data: (transactions) => _isGeneratingImage
                    ? const Padding(
                        padding: EdgeInsets.all(AppSpace.md),
                        child: Center(
                          child: SizedBox(
                            width: AppSpace.lgPlus,
                            height: AppSpace.modal,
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
            AppIconButton(
              tooltip: '刷新',
              icon: Icons.refresh,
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
                      AppSpace.lg,
                      AppSpace.sm,
                      AppSpace.lg,
                      AppSpace.md,
                    ),
                    child: AppSectionCard(
                      padding: const EdgeInsets.all(AppSpace.modal),
                      color: colorScheme.primaryContainer,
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
                            const SizedBox(height: AppSpace.md),
                          ],
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              key: const ValueKey('dashboard-summary-heading'),
                              mainAxisSize: MainAxisSize.min,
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
                          const SizedBox(height: AppSpace.sm),
                          FittedBox(
                            key: const ValueKey('dashboard-summary-amount'),
                            fit: BoxFit.scaleDown,
                            child: Text(
                              formatMoney(_displayCurrency, summaryAmount),
                              style: Theme.of(context).textTheme.displayMedium
                                  ?.copyWith(
                                    fontWeight: AppTheme.emphasisWeight,
                                  ),
                            ),
                          ),
                          const SizedBox(height: AppSpace.lgPlus),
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
                              const SizedBox(width: AppSpace.compactInset),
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
                          AppTheme.pagePadding,
                          AppSpace.xxs,
                          AppTheme.pagePadding,
                          AppSpace.compactInset,
                        ),
                        child: AppSectionHeader(
                          title: '人员结余',
                          trailing: SizedBox(
                            height: AppSpace.xxl,
                            child: AnimatedSwitcher(
                              duration: AppMotion.fast,
                              child: _selectedFilterPersonUuids.isEmpty
                                  ? const SizedBox(
                                      key: ValueKey('empty-filter-action'),
                                      width: AppSpace.hairline,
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
                        height: 112 * MediaQuery.textScalerOf(context).scale(1),
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppTheme.pagePadding,
                          ),
                          itemCount: peopleInLedger.length,
                          separatorBuilder: (context, index) =>
                              const SizedBox(width: AppSpace.compactInset),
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
                        const SizedBox(height: AppSpace.md),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppTheme.pagePadding,
                          ),
                          child: AppSectionCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  '代付结算',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                                const SizedBox(height: AppSpace.sm),
                                SegmentedButton<bool>(
                                  key: const ValueKey('settlement-mode-toggle'),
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
                                  onSelectionChanged: (selection) => setState(
                                    () => _minimumSettlements = selection.first,
                                  ),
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
                                const SizedBox(height: AppSpace.compactInset),
                                if (_hasActiveFilters)
                                  const Text('筛选结果可能不含已还款流水，请清除筛选后结清。'),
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
                                          _currentLedger
                                                  .canRecordTransactions &&
                                              !_hasActiveFilters &&
                                              !from.isDeleted &&
                                              !to.isDeleted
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
                      const SizedBox(height: AppSpace.md),
                    ],
                  );

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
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
                            AppTheme.pagePadding,
                            0,
                            AppTheme.pagePadding,
                            AppSpace.sm,
                          ),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              _filterDescription,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ),
                      Expanded(
                        child: CustomScrollView(
                          slivers: [
                            SliverToBoxAdapter(
                              child: LayoutBuilder(
                                builder: (context, constraints) {
                                  if (peopleInLedger.isEmpty) {
                                    return summaryOverview;
                                  }
                                  if (constraints.maxWidth >= 840) {
                                    return Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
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
                                  AppTheme.pagePadding,
                                  AppSpace.xs,
                                  AppTheme.pagePadding,
                                  AppSpace.sm,
                                ),
                                child: AppSectionHeader(
                                  title: '流水明细',
                                  trailing: Text(
                                    '${filteredTransactions.length} 条',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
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
                                      ? AppButton.text(
                                          label: '清除筛选',
                                          onPressed: _clearTransactionFilters,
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
                                              label: transactionDayLabel(
                                                day,
                                                now,
                                              ),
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
                                            amount:
                                                formatTransactionPrimaryAmount(
                                                  t,
                                                ),
                                            convertedAmount:
                                                formatTransactionConvertedAmount(
                                                  t,
                                                  _currentLedger,
                                                ),
                                            isExpense: t.type == 0,
                                            transactionType: t.type,
                                            tag: t.isRecordOnly ? '纯记账' : null,
                                            syncStatus: _syncStatusFor(t),
                                            syncError: t.syncError,
                                            onLongPress: null,
                                            onTap: () async {
                                              final deleted =
                                                  await showModalBottomSheet<
                                                    bool
                                                  >(
                                                    context: context,
                                                    isScrollControlled: true,
                                                    backgroundColor:
                                                        AppPalette.transparent,
                                                    builder: (context) =>
                                                        TransactionDetailSheet(
                                                          transaction: t,
                                                          peoplePool:
                                                              peoplePool,
                                                          ledger:
                                                              _currentLedger,
                                                        ),
                                                  );
                                              if (deleted == true &&
                                                  context.mounted) {
                                                AppNotice.success(
                                                  context,
                                                  '明细已删除',
                                                );
                                              }
                                            },
                                          ),
                                        ],
                                      );
                                    },
                                  );
                                },
                              ),
                            const SliverToBoxAdapter(
                              child: SizedBox(height: AppSpace.xl),
                            ),
                          ],
                        ),
                      ),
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
    var personStats = PersonTransactionStats(
      personBalances: {},
      settlements: [],
      minimumSettlements: [],
    );
    if (calculationError == null) {
      try {
        personStats = calculatePersonTransactionStats(
          filteredTransactions,
          amountOf: amountOf,
          canonicalPersonUuidOf: (uuid) =>
              canonicalPersonUuidFor(canonicalPeople[uuid], uuid),
        );
      } on FormatException catch (error) {
        calculationError = error.message;
      }
    }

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

class _SettlementDialogParty extends StatelessWidget {
  const _SettlementDialogParty({
    required this.label,
    required this.name,
    required this.nameKey,
  });

  final String label;
  final String name;
  final Key nameKey;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    return Row(
      children: [
        Text(
          label,
          style: textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(width: AppSpace.md),
        Expanded(
          child: Text(
            name,
            key: nameKey,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: textTheme.titleSmall?.copyWith(
              fontWeight: AppTheme.headingWeight,
            ),
          ),
        ),
      ],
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
