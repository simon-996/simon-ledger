import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:simon_ledger_flutter/core/widgets/app_buttons.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/models/ledger.dart';
import '../../../../core/models/ai_draft.dart';
import '../../../../core/models/money.dart';
import '../../../../core/models/person.dart';
import '../../../../core/models/person_lookup.dart';
import '../../../../core/models/person_transaction_stats.dart';
import '../../../../core/models/transaction_date_precision.dart';
import '../../../../core/models/transaction_record.dart';
import '../../../../core/di/providers.dart';
import '../../../../core/network/friendly_error.dart';
import '../../../../core/preferences/bookkeeping_preference.dart';
import '../../../../core/preferences/last_selected_ledger_preference.dart';
import '../../../../core/preferences/ledger_category_seed_preference.dart';
import '../../../../core/preferences/transaction_category_preference.dart';
import '../../../../core/services/ai_draft_queue.dart';
import '../../../../core/services/ai_draft_readiness.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/amount_expression.dart';
import '../../../../core/widgets/app_components.dart';
import '../../../../core/widgets/app_feature_tip.dart';
import '../../../../core/widgets/app_inputs.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../people_pool/presentation/providers/person_provider.dart';
import '../../../people_pool/presentation/widgets/person_edit_dialog.dart';
import '../providers/transaction_provider.dart';
import 'transaction_detail_sheet.dart';
import 'transaction_form_components.dart';
import 'transaction_amount_keypad.dart';
import 'transaction_split_draft.dart';
import 'transaction_split_editor.dart';
import 'category_manager_sheet.dart';
import 'ai_bookkeeping_flow.dart';

part 'bookkeeping_chrome_widgets.dart';
part 'bookkeeping_ledger_picker_sheet.dart';

String _recentTransactionDateTime(DateTime dateTime, String datePrecision) {
  final local = dateTime.toLocal();
  if (TransactionDatePrecision.isDay(datePrecision)) {
    return '${local.month}月${local.day}日';
  }
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '${local.month}月${local.day}日 $hour:$minute';
}

/// Synthetic recipient used only by the settlement picker. A wallet repayment
/// is stored with an empty `personUuids` list, so the UI needs a distinct
/// selection id to tell "common wallet" apart from "no recipient chosen".
const String _sharedWalletRecipientId = '__shared_wallet__';

class BookkeepingTab extends ConsumerStatefulWidget {
  const BookkeepingTab({
    super.key,
    required this.ledgers,
    this.isActive = true,
    this.onCreateLedger,
    this.onOpenLedger,
    this.requestedLedgerUuid,
    this.bottomNavigationReserve = 70,
    this.bottomNavigationVisible,
    this.bottomSafeInset = 0,
  });

  final List<Ledger> ledgers;
  final bool isActive;
  final VoidCallback? onCreateLedger;
  final ValueChanged<Ledger>? onOpenLedger;
  final String? requestedLedgerUuid;
  final double bottomNavigationReserve;

  /// When provided, the save tray follows the floating tab bar as it slides
  /// away, settling above [bottomSafeInset] instead of reserving the whole bar.
  final ValueListenable<bool>? bottomNavigationVisible;
  final double bottomSafeInset;

  @override
  ConsumerState<BookkeepingTab> createState() => _BookkeepingTabState();
}

class _BookkeepingTabState extends ConsumerState<BookkeepingTab>
    with WidgetsBindingObserver {
  String? _selectedLedgerUuid;
  String? _selectedCategory;
  final Set<String> _selectedPersonIds = {};
  String? _selectedCurrency;
  String? _payerPersonUuid;
  int _transactionType = 0;
  final _split = TransactionSplitDraft();
  bool _savingTransaction = false;
  DateTime? _date;
  String _datePrecision = TransactionDatePrecision.time;
  bool _validationActive = false;
  final _amountAnchor = GlobalKey();
  final _noteAnchor = GlobalKey();
  final _categoryAnchor = GlobalKey();
  final _peopleAnchor = GlobalKey();
  final Object _entryTapRegionGroup = Object();
  bool _initializingEntry = true;
  bool _settlementToWallet = false;
  bool _settlementDefaultPending = false;

  String? get _amountError {
    if (bookkeepingAmountHasOperator(_amountController.text)) {
      final value = tryEvaluateBookkeepingAmount(_amountController.text);
      if (value == null) return _validationActive ? '算式有误，请检查' : null;
      return _validationActive ? transactionAmountError(value) : null;
    }
    final amount = double.tryParse(_amountController.text);
    return _validationActive ? transactionAmountError(amount) : null;
  }

  double? get _amountValue =>
      tryEvaluateBookkeepingAmount(_amountController.text);

  String? get _peopleError {
    if (!_validationActive) return null;
    if (_transactionType == 2) {
      if (_payerPersonUuid == null) return '请选择还款人';
      if (_settlementToWallet) return null;
      if (_selectedPersonIds.isEmpty) return '请选择收款人';
      if (_selectedPersonIds.length != 1) return '结清只能选择一位收款人';
      if (_selectedPersonIds.contains(_payerPersonUuid)) {
        return '还款人和收款人不能是同一人';
      }
      return null;
    }
    return _selectedPersonIds.isEmpty ? '请至少选择一个参与人员' : null;
  }

  bool get _usesCustomSplit =>
      _transactionType != 2 &&
      _split.mode != 'EQUAL' &&
      _selectedPersonIds.length >= 2;

  String? get _splitError =>
      _usesCustomSplit ? _split.error(_selectedPersonIds, _amountValue) : null;

  void _setSplitMode(String mode) =>
      setState(() => _split.select(mode, _selectedPersonIds, _amountValue));

  void _syncSplitInputs() => _split.sync(_selectedPersonIds, _amountValue);

  void _maybeFillTotalFromShares() {
    if (_amountController.text.trim().isNotEmpty) return;
    final total = _split.inferredTotal(_selectedPersonIds);
    if (total != null) {
      _amountController.value = TextEditingValue(
        text: total,
        selection: TextSelection.collapsed(offset: total.length),
      );
    }
  }

  String? get _categoryError =>
      _validationActive &&
          _transactionType != 2 &&
          (_selectedCategory == null || _selectedCategory!.trim().isEmpty)
      ? '请选择分类'
      : null;
  String? get _noteError =>
      _validationActive && _noteController.text.trim().length > 512
      ? '备注最多 512 个字符'
      : null;
  bool _highlightLedgerSelector = false;
  int _ledgerSelectorAttentionRequest = 0;
  bool _singlePersonSplitExpanded = false;

  final _amountController = TextEditingController();
  final _noteController = TextEditingController();
  final _amountFocusNode = FocusNode();
  final _noteFocusNode = FocusNode();

  List<String> _expenseCategories =
      TransactionCategoryPreference.defaultExpenseCategories;
  List<String> _incomeCategories =
      TransactionCategoryPreference.defaultIncomeCategories;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _amountController.addListener(_handleAmountControllerChanged);
    _initDefaults();
  }

  @override
  void didUpdateWidget(covariant BookkeepingTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive != oldWidget.isActive) {
      if (widget.isActive) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _refreshAiCapability();
        });
      } else {
        _amountFocusNode.unfocus();
      }
    }
    if (widget.ledgers == oldWidget.ledgers || _selectedLedgerUuid == null) {
      return;
    }

    final currentLedger = _selectedLedger;
    if (currentLedger == null) {
      setState(() {
        _selectedLedgerUuid = null;
        _selectedCurrency = null;
        _payerPersonUuid = null;
        _selectedPersonIds.clear();
        _clearEntry();
      });
      return;
    }

    final previous = _settlementSelection;
    _sanitizeCurrentSelection(currentLedger);
    _persistDraft();
    if (_transactionType == 2 && previous != _settlementSelection) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _resetSettlementAmountForSelection();
      });
    }
  }

  (String?, String?, bool, String?) get _settlementSelection => (
    _payerPersonUuid,
    _selectedPersonIds.firstOrNull,
    _settlementToWallet,
    _selectedCurrency,
  );

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshAiCapability();
    }
  }

  void _refreshAiCapability() {
    if (!mounted || !widget.isActive) return;
    final ledger = _selectedLedger;
    if (ledger == null ||
        !isAiBookkeepingEligible(
          ledger,
          ref.read(activeLocalDataScopeProvider).isAccount,
        )) {
      return;
    }
    ref.invalidate(aiCapabilityProvider(ledger.remoteSyncUuid));
  }

  Ledger? get _selectedLedger {
    final uuid = _selectedLedgerUuid;
    if (uuid == null) return null;
    for (final ledger in _recordableLedgers) {
      if (ledger.uuid == uuid) return ledger;
    }
    return null;
  }

  List<Ledger> get _recordableLedgers {
    return widget.ledgers
        .where((ledger) => ledger.canRecordTransactions)
        .toList();
  }

  Future<void> _initDefaults() async {
    final categories = await TransactionCategoryPreference.read();
    final draft = await BookkeepingDraftPreference.read();
    final lastUuid = await LastSelectedLedgerPreference.getUuid();
    final ledgers = _recordableLedgers;

    if (!mounted) return;

    setState(() {
      _initializingEntry = false;
      _expenseCategories = categories.expense;
      _incomeCategories = categories.income;
      if (ledgers.isEmpty) return;

      final requestedUuid = widget.requestedLedgerUuid;
      if (requestedUuid != null &&
          ledgers.any((ledger) => ledger.uuid == requestedUuid)) {
        _selectedCategory ??= _currentCategories.first;
        _updateSelectedLedger(requestedUuid, persist: false);
      } else if (draft != null &&
          ledgers.any((ledger) => ledger.uuid == draft.ledgerUuid)) {
        _transactionType = draft.transactionType == 1 ? 1 : 0;
        _selectedCategory = _categoryOrDefault(draft.category);
        _selectedCurrency = draft.currencyCode;
        _selectedPersonIds
          ..clear()
          ..addAll(draft.personUuids);
        _payerPersonUuid = draft.payerPersonUuid;
        _updateSelectedLedger(draft.ledgerUuid, persist: false);
      } else if (lastUuid != null &&
          ledgers.any((ledger) => ledger.uuid == lastUuid)) {
        _selectedCategory ??= _currentCategories.first;
        _updateSelectedLedger(lastUuid, persist: false);
      } else if (ledgers.length == 1) {
        _selectedCategory ??= _currentCategories.first;
        _updateSelectedLedger(ledgers.first.uuid, persist: false);
      } else {
        _selectedCategory ??= _currentCategories.first;
        _selectedLedgerUuid = null;
      }
    });
    if (ledgers.isEmpty) return;
    _refreshAiCapability();
    _persistDraft();
    _resetSettlementAmountForSelection();
  }

  void _updateSelectedLedger(String ledgerUuid, {bool persist = true}) {
    _selectedLedgerUuid = ledgerUuid;
    final ledger = _recordableLedgers.firstWhere((l) => l.uuid == ledgerUuid);
    _sanitizeCurrentSelection(ledger);

    LastSelectedLedgerPreference.setUuid(ledgerUuid);
    if (persist) {
      _persistDraft();
    }
    unawaited(_seedLegacyCategories(ledger));
  }

  Future<void> _seedLegacyCategories(Ledger ledger) async {
    if (await LedgerCategorySeedPreference.isSeeded(ledger.uuid)) return;
    final localExpense = _localCustomCategories(0);
    final localIncome = _localCustomCategories(1);
    final ledgerExpense = ledger.customCategoriesFor(0);
    final ledgerIncome = ledger.customCategoriesFor(1);
    final needsExpense = ledgerExpense.isEmpty && localExpense.isNotEmpty;
    final needsIncome = ledgerIncome.isEmpty && localIncome.isNotEmpty;
    if (needsExpense) ledger.replaceCustomCategories(0, localExpense);
    if (needsIncome) ledger.replaceCustomCategories(1, localIncome);
    if (needsExpense || needsIncome) {
      try {
        await ref.read(ledgerRepositoryProvider).saveLedger(ledger);
      } catch (_) {
        // Keep the flag unset so the migration retries next time this ledger
        // is selected instead of silently losing the existing categories.
        return;
      }
    }
    await LedgerCategorySeedPreference.markSeeded(ledger.uuid);
    if (!mounted || _selectedLedgerUuid != ledger.uuid) return;
    setState(() {
      _selectedCategory = _categoryOrDefault(_selectedCategory);
    });
    _persistDraft();
  }

  bool get _hasUnsavedEntry =>
      _amountController.text.trim().isNotEmpty ||
      _noteController.text.trim().isNotEmpty ||
      _date != null;

  void _clearEntry() {
    _split.reset();
    _setAmountText('');
    _noteController.clear();
    _date = null;
    _datePrecision = TransactionDatePrecision.time;
    _validationActive = false;
    _settlementToWallet = false;
    _settlementDefaultPending = false;
  }

  Future<void> _switchSelectedLedger(String ledgerUuid) async {
    if (ledgerUuid == _selectedLedgerUuid) return;
    final hadLedger = _selectedLedgerUuid != null;
    if (hadLedger && _hasUnsavedEntry) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('切换账本？'),
          content: const Text('当前输入的金额、备注和日期会被清空，避免带到另一个账本。'),
          actions: [
            AppButton.text(
              label: '取消',
              onPressed: () => Navigator.pop(context, false),
            ),
            AppButton.primary(
              label: '切换',
              onPressed: () => Navigator.pop(context, true),
            ),
          ],
        ),
      );
      if (discard != true || !mounted) return;
    }
    setState(() {
      _highlightLedgerSelector = false;
      if (hadLedger) _clearEntry();
      _updateSelectedLedger(ledgerUuid);
    });
    _resetSettlementAmountForSelection();
  }

  List<String> get _currentCategories => _categoriesFor(_transactionType);

  List<String> _categoriesFor(int transactionType) {
    if (transactionType == 2) return const ['结清'];
    final defaults = transactionType == 1
        ? TransactionCategoryPreference.defaultIncomeCategories
        : TransactionCategoryPreference.defaultExpenseCategories;
    final ledger = _selectedLedger;
    final ledgerCustom =
        ledger?.customCategoriesFor(transactionType) ?? const [];
    final local = transactionType == 1 ? _incomeCategories : _expenseCategories;
    // Legacy preferences are copied once in _seedLegacyCategories.
    final custom = ledger != null
        ? ledgerCustom
        : local.where((name) => !defaults.contains(name)).toList();
    return Ledger.normalizeCategoryNames([...defaults, ...custom]);
  }

  List<String> _localCustomCategories(int transactionType) {
    final defaults = transactionType == 1
        ? TransactionCategoryPreference.defaultIncomeCategories
        : TransactionCategoryPreference.defaultExpenseCategories;
    final local = transactionType == 1 ? _incomeCategories : _expenseCategories;
    return local.where((name) => !defaults.contains(name)).toList();
  }

  Future<void> _addCurrentCategory() async {
    final transactionType = _transactionType;
    final category = await showTransactionCategoryCreateSheet(
      context: context,
      categories: _currentCategories,
      isIncome: transactionType == 1,
    );
    if (category == null || !mounted) return;
    final ledger = _selectedLedger;
    try {
      if (ledger != null) {
        await _saveLedgerCategories(ledger, transactionType, [
          ...ledger.customCategoriesFor(transactionType),
          category,
        ]);
      } else {
        await TransactionCategoryPreference.addCategory(
          transactionType: transactionType,
          category: category,
        );
      }
    } catch (error) {
      if (mounted) {
        AppNotice.error(
          context,
          FriendlyError.message(error, fallback: '添加分类失败'),
        );
      }
      return;
    }
    final categories = await TransactionCategoryPreference.read();
    if (!mounted) return;
    setState(() {
      _expenseCategories = categories.expense;
      _incomeCategories = categories.income;
      if (_transactionType == transactionType) {
        _selectedCategory = category;
      }
    });
    _persistDraft();
    AppNotice.success(context, '已添加分类');
  }

  Future<void> _manageCurrentCategories() async {
    final transactionType = _transactionType;
    if (transactionType == 2) return;
    final ledger = _selectedLedger;
    final initial = ledger != null
        ? ledger.customCategoriesFor(transactionType)
        : _localCustomCategories(transactionType);
    // The sheet persists every add/rename/delete/reorder through this callback,
    // so dismissing it later must not roll the applied changes back. Failures
    // are not caught here: they abort the sheet action and stay visible.
    await showTransactionCategoryManagerSheet(
      context: context,
      customCategories: initial,
      isIncome: transactionType == 1,
      ledgerName: ledger?.name,
      onChanged: (updated) =>
          _applyManagedCategories(ledger, transactionType, updated),
    );
  }

  Future<void> _saveLedgerCategories(
    Ledger ledger,
    int type,
    List<String> next,
  ) async {
    final previous = ledger.customCategoriesFor(type);
    ledger.replaceCustomCategories(type, next);
    try {
      await ref.read(ledgerRepositoryProvider).saveLedger(ledger);
    } catch (_) {
      ledger.replaceCustomCategories(type, previous);
      rethrow;
    }
  }

  Future<void> _applyManagedCategories(
    Ledger? source,
    int transactionType,
    List<String> updated,
  ) async {
    final ledger = _selectedLedger;
    if (ledger?.uuid != source?.uuid) throw StateError('账本已切换，请重新打开分类管理');
    if (ledger != null) {
      await _saveLedgerCategories(ledger, transactionType, updated);
    } else {
      await TransactionCategoryPreference.setCustomCategories(
        transactionType: transactionType,
        categories: updated,
      );
    }
    final categories = await TransactionCategoryPreference.read();
    if (!mounted) return;
    setState(() {
      _expenseCategories = categories.expense;
      _incomeCategories = categories.income;
      if (_transactionType == transactionType) {
        _selectedCategory = _categoryOrDefault(_selectedCategory);
      }
    });
    _persistDraft();
  }

  String _categoryOrDefault(String? category) {
    final value = category?.trim();
    if (value != null && _currentCategories.contains(value)) {
      return value;
    }
    return _currentCategories.first;
  }

  void _sanitizeCurrentSelection(Ledger ledger) {
    final currencies = supportedCurrenciesForLedger(ledger);
    _selectedCurrency = currencies.contains(_selectedCurrency)
        ? _selectedCurrency
        : currencies.last;
    _selectedCategory = _categoryOrDefault(_selectedCategory);
    if (_transactionType == 1) {
      _payerPersonUuid = null;
    } else if (!ledger.personUuids.contains(_payerPersonUuid)) {
      _payerPersonUuid = null;
    }
    _selectedPersonIds.retainWhere(ledger.personUuids.contains);
    if (_transactionType != 2) _settlementToWallet = false;
    if (_transactionType == 2) {
      _payerPersonUuid ??= ledger.personUuids.isNotEmpty
          ? ledger.personUuids.first
          : null;
      final otherPeople = ledger.personUuids
          .where((uuid) => uuid != _payerPersonUuid)
          .toList();
      if (_settlementToWallet) {
        _selectedPersonIds.clear();
      } else if (_selectedPersonIds.length != 1 ||
          _selectedPersonIds.contains(_payerPersonUuid)) {
        _selectedPersonIds
          ..clear()
          ..addAll(otherPeople.take(1));
        if (_selectedPersonIds.isEmpty && otherPeople.isEmpty) {
          _settlementToWallet = true;
        }
      }
    } else if (_selectedPersonIds.isEmpty && ledger.personUuids.isNotEmpty) {
      _selectedPersonIds.add(ledger.personUuids.first);
    }
    if (ledger.personUuids.isEmpty) {
      _selectedPersonIds.clear();
      _payerPersonUuid = null;
    }
  }

  void _setAndPersist(VoidCallback update) {
    setState(update);
    _persistDraft();
  }

  void _requestLedgerSelectionAttention() {
    AppNotice.error(context, '请先选择一个所属账本');
    final request = _ledgerSelectorAttentionRequest + 1;
    setState(() {
      _ledgerSelectorAttentionRequest = request;
      _highlightLedgerSelector = true;
    });
    Future.delayed(const Duration(milliseconds: 760), () {
      if (!mounted || _ledgerSelectorAttentionRequest != request) {
        return;
      }
      setState(() => _highlightLedgerSelector = false);
    });
  }

  void _persistDraft() {
    final ledgerUuid = _selectedLedgerUuid;
    if (ledgerUuid == null) return;
    BookkeepingDraftPreference.write(
      BookkeepingDraft(
        ledgerUuid: ledgerUuid,
        transactionType: _transactionType,
        category: _selectedCategory ?? _currentCategories.first,
        currencyCode: _selectedCurrency ?? 'CNY',
        personUuids: _selectedPersonIds.toList(),
        payerPersonUuid: _transactionType == 0 || _transactionType == 2
            ? _payerPersonUuid
            : null,
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _amountController.removeListener(_handleAmountControllerChanged);
    _amountFocusNode.dispose();
    _noteFocusNode.dispose();
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _restoreEntry(TransactionRecord record) {
    if (_recordableLedgers.any((ledger) => ledger.uuid == record.ledgerUuid)) {
      _updateSelectedLedger(record.ledgerUuid, persist: false);
    }
    _transactionType = record.type;
    _selectedCategory = record.category;
    _selectedCurrency = record.currencyCode;
    _setAmountText(record.amount.toStringAsFixed(2));
    _noteController.text = record.note;
    _selectedPersonIds
      ..clear()
      ..addAll(record.personUuids);
    _split.restore(record);
    _payerPersonUuid = record.type == 0 || record.type == 2
        ? record.payerPersonUuid
        : null;
    _settlementToWallet = record.isWalletSettlement;
    _settlementDefaultPending = false;
    _date = record.createdAt;
    _datePrecision = record.datePrecision;
    _singlePersonSplitExpanded = false;
    _validationActive = false;
    _persistDraft();
  }

  void _showSavedNotice(TransactionRecord record) {
    final savedScope = ref.read(activeLocalDataScopeProvider);
    AppNotice.show(
      context,
      '${record.type == 1
          ? '收入已记下'
          : record.type == 2
          ? '结清已记下'
          : '支出已记下'} · ${record.category} ${record.currencyCode} ${record.amount.toStringAsFixed(2)}',
      type: AppNoticeType.success,
      duration: const Duration(seconds: 6),
      actionLabel: '撤销',
      onAction: () async {
        if (!mounted) return;
        if (ref.read(activeLocalDataScopeProvider) != savedScope) {
          AppNotice.error(context, '当前账户已变化，请在原账户查看这笔记录。');
          return;
        }
        try {
          await ref
              .read(transactionProvider(record.ledgerUuid).notifier)
              .deleteTransaction(record.uuid);
          if (mounted && ref.read(activeLocalDataScopeProvider) == savedScope) {
            ref.invalidate(transactionProvider(record.ledgerUuid));
            setState(() => _restoreEntry(record));
            AppNotice.success(context, '已撤销记账，内容已填回');
          }
        } catch (error) {
          if (mounted) {
            AppNotice.error(
              context,
              FriendlyError.message(error, fallback: '撤销失败，请稍后重试。'),
            );
          }
        }
      },
    );
  }

  void _saveTransaction() async {
    if (_savingTransaction) return;

    setState(() => _validationActive = true);
    final amount = _amountValue;
    if (amount != null) {
      final evaluated = amount.toStringAsFixed(2);
      if (bookkeepingAmountHasOperator(_amountController.text)) {
        _amountController.value = TextEditingValue(
          text: evaluated,
          selection: TextSelection.collapsed(offset: evaluated.length),
        );
      }
    }
    if (_amountError != null) {
      revealTransactionField(_amountAnchor, focus: _amountFocusNode);
      return;
    }
    if (_peopleError != null) {
      revealTransactionField(_peopleAnchor);
      return;
    }
    if (_splitError != null) {
      revealTransactionField(_peopleAnchor);
      return;
    }
    if (_categoryError != null) {
      revealTransactionField(_categoryAnchor);
      return;
    }
    if (_noteError != null) {
      revealTransactionField(_noteAnchor);
      return;
    }

    final category = _transactionType == 2
        ? (_settlementToWallet
              ? TransactionRecord.walletSettlementCategory
              : '结清')
        : (_selectedCategory ?? '默认');
    final currency = _selectedCurrency ?? 'CNY';
    final ledgerId = _selectedLedgerUuid;

    if (ledgerId == null) {
      AppNotice.error(context, '请先选择一个所属账本');
      return;
    }

    final transactionType = _transactionType;
    final currentUser = ref.read(currentUserProvider).value;
    final savedScope = ref.read(activeLocalDataScopeProvider);
    final notifier = ref.read(transactionProvider(ledgerId).notifier);
    final savedRecord = TransactionRecord()
      ..uuid = DateTime.now().microsecondsSinceEpoch.toString()
      ..ledgerUuid = ledgerId
      ..type = transactionType
      ..payerPersonUuid = transactionType == 0 || transactionType == 2
          ? _payerPersonUuid
          : null
      ..amount = amount!
      ..currencyCode = currency
      ..category = category
      ..personUuids = transactionType == 2 && _settlementToWallet
          ? const <String>[]
          : _selectedPersonIds.toList()
      ..note = _noteController.text.trim()
      ..datePrecision = _datePrecision
      ..createdAt = TransactionDatePrecision.apply(
        _date ?? DateTime.now(),
        _datePrecision,
      );
    _split.apply(savedRecord);
    setState(() => _savingTransaction = true);
    FocusScope.of(context).unfocus();
    try {
      final profile = await ref.read(localProfileProvider.future);
      final accountUuid = ref.read(authAccountUuidProvider).value;
      if (!mounted || ref.read(activeLocalDataScopeProvider) != savedScope) {
        return;
      }
      savedRecord
        ..createdByUserUuid = currentUser?.uuid ?? accountUuid
        ..createdByNickname =
            currentUser?.nickname ?? profile.normalizedNickname
        ..createdByAvatar = currentUser?.avatar ?? profile.personAvatar;

      await notifier.addTransaction(savedRecord);
      await _rememberCategory(transactionType, category);
    } catch (e) {
      if (!mounted || ref.read(activeLocalDataScopeProvider) != savedScope) {
        return;
      }
      if (await _isTransactionSavedLocally(savedRecord)) {
        await _rememberCategory(transactionType, category);
        ref.invalidate(transactionProvider(ledgerId));
        ref.invalidate(ledgerSyncStatusProvider(ledgerId));
      } else {
        if (!mounted) return;
        AppNotice.error(
          context,
          FriendlyError.message(e, fallback: '保存失败，请稍后重试。'),
        );
        return;
      }
    } finally {
      if (mounted) {
        setState(() => _savingTransaction = false);
      }
    }

    if (!mounted || ref.read(activeLocalDataScopeProvider) != savedScope) {
      return;
    }
    _showSavedNotice(savedRecord);
    _setAmountText('');
    _noteController.clear();
    setState(() {
      _date = null;
      _datePrecision = TransactionDatePrecision.time;
      _validationActive = false;
      _split.reset();
      _settlementDefaultPending = false;
    });
    // Keep the next entry one keystroke away: reopen the amount field and make
    // sure it is not left under the keyboard or off-screen.
    if (widget.isActive) {
      revealTransactionField(_amountAnchor, focus: _amountFocusNode);
    }
  }

  Future<bool> _isTransactionSavedLocally(TransactionRecord record) async {
    final transactions = await ref
        .read(databaseProvider)
        .getTransactionsForLedger(record.ledgerUuid, includeDeleted: true);
    return transactions.any((transaction) {
      if (transaction.uuid == record.uuid) return true;
      final operationId = record.clientOperationId;
      return operationId != null &&
          operationId.isNotEmpty &&
          transaction.clientOperationId == operationId;
    });
  }

  Future<void> _openAiFlow(
    Ledger ledger, {
    required bool canParse,
    required bool canTranscribe,
    required bool canParseImage,
    required int draftSchemaVersion,
    required int remainingParse,
    required int remainingTranscribe,
    required int remainingImage,
    required int dailyLimit,
    required int imageDailyLimit,
  }) async {
    final List<Person> people;
    try {
      people = await ref.read(
        personProvider(includeDeleted: false, ledgerUuid: ledger.uuid).future,
      );
    } catch (error) {
      if (mounted) {
        AppNotice.error(
          context,
          FriendlyError.message(error, fallback: '无法读取账本人员，请稍后重试。'),
        );
      }
      return;
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      isDismissible: false,
      enableDrag: false,
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: FractionallySizedBox(
          heightFactor: 0.9,
          child: AiBookkeepingFlow(
            ledger: ledger,
            people: people,
            queue: ref.read(aiDraftQueueProvider),
            repository: ref.read(aiBookkeepingRepositoryProvider),
            canParse: canParse,
            canTranscribe: canTranscribe,
            canParseImage: canParseImage,
            draftSchemaVersion: draftSchemaVersion,
            remainingParse: remainingParse,
            remainingTranscribe: remainingTranscribe,
            remainingImage: remainingImage,
            dailyLimit: dailyLimit,
            imageDailyLimit: imageDailyLimit,
            onCreatePerson: (name) => _createAiPerson(ledger, name),
            onSave: (item, draft) => _saveAiDraft(ledger, item, draft),
          ),
        ),
      ),
    );
    ref.invalidate(aiPendingDraftsProvider(ledger.uuid));
    ref.invalidate(aiCapabilityProvider(ledger.remoteSyncUuid));
  }

  Future<Person?> _createAiPerson(Ledger ledger, String name) async {
    if (!mounted) return null;
    final person = await showDialog<Person>(
      context: context,
      builder: (context) => PersonEditDialog(initialName: name),
    );
    if (person == null || !mounted) return null;
    try {
      await ref
          .read(
            personProvider(
              includeDeleted: false,
              ledgerUuid: ledger.uuid,
            ).notifier,
          )
          .addOrUpdatePerson(person);
      return person;
    } catch (error) {
      if (mounted) {
        AppNotice.error(
          context,
          FriendlyError.message(error, fallback: '新建参与人失败，请稍后重试。'),
        );
      }
      return null;
    }
  }

  Future<void> _saveAiDraft(
    Ledger ledger,
    AiDraftItem item,
    AiDraft draft,
  ) async {
    final currentLedgers = await ref.read(databaseProvider).getAllLedgers();
    final current = currentLedgers
        .where((value) => value.uuid == ledger.uuid)
        .firstOrNull;
    if (current == null ||
        !isAiBookkeepingEligible(
          current,
          ref.read(activeLocalDataScopeProvider).isAccount,
        )) {
      throw StateError('账本记账权限已变化');
    }
    final activePeople = await ref.read(databaseProvider).getAllPeople();
    final activeIds = activePeople
        .where(
          (person) =>
              !person.isDeleted && current.personUuids.contains(person.uuid),
        )
        .map((person) => person.uuid)
        .toSet();
    final categories = await TransactionCategoryPreference.read();
    final blockers = aiDraftBlockingFields(
      draft,
      activePersonIds: activeIds,
      categories: draft.type == 1 ? categories.income : categories.expense,
      supportedCurrencies: supportedCurrenciesForLedger(current),
      today: DateTime.now(),
    );
    if (blockers.isNotEmpty) {
      throw StateError(
        '请先处理草稿待确认内容：${blockers.map(aiDraftFieldLabel).join('、')}',
      );
    }
    final profile = await ref.read(localProfileProvider.future);
    final user = ref.read(currentUserProvider).value;
    final accountUuid = ref.read(authAccountUuidProvider).value;
    final record = TransactionRecord()
      ..uuid = item.uuid
      ..clientOperationId = item.operationId
      ..ledgerUuid = ledger.uuid
      ..type = draft.type
      ..payerPersonUuid = draft.type == 0 ? draft.payerPersonUuid : null
      ..amount = draft.amount
      ..currencyCode = draft.currencyCode
      ..category = draft.categorySuggestion!.trim()
      ..personUuids = draft.personUuids
      ..note = draft.note ?? ''
      ..datePrecision = TransactionDatePrecision.normalize(draft.datePrecision)
      ..createdByUserUuid = user?.uuid ?? accountUuid
      ..createdByNickname = user?.nickname ?? profile.normalizedNickname
      ..createdByAvatar = user?.avatar ?? profile.personAvatar
      ..createdAt = TransactionDatePrecision.apply(
        draft.happenedAt ?? DateTime.now(),
        draft.datePrecision,
      );
    try {
      await ref
          .read(transactionProvider(ledger.uuid).notifier)
          .addTransaction(record);
    } catch (_) {
      if (!await _isTransactionSavedLocally(record)) rethrow;
    }
    await _rememberCategory(draft.type, record.category);
  }

  Future<void> _rememberCategory(int transactionType, String category) async {
    if (transactionType == 2) return;
    try {
      final categories = await TransactionCategoryPreference.markRecentlyUsed(
        transactionType: transactionType,
        category: category,
      );
      if (!mounted) return;
      setState(() {
        _expenseCategories = categories.expense;
        _incomeCategories = categories.income;
      });
    } catch (_) {
      // Recent category order is a convenience cache; it must not affect saving.
    }
  }

  @override
  Widget build(BuildContext context) {
    final recordableLedgers = _recordableLedgers;
    if (recordableLedgers.isEmpty) {
      return AppEmptyState(
        icon: Icons.edit_note_rounded,
        title: widget.ledgers.isEmpty ? '先创建一本账本' : '当前没有可记账的账本',
        message: widget.ledgers.isEmpty
            ? '创建账本后，即可记录第一笔收支。'
            : '你对现有共享账本只有查看权限，可以联系管理员调整权限，或创建自己的账本。',
        action: widget.onCreateLedger == null
            ? null
            : AppButton.primary(
                onPressed: widget.onCreateLedger,
                icon: Icons.add_rounded,
                label: widget.ledgers.isEmpty ? '创建第一本账本' : '创建账本',
              ),
      );
    }

    final selectedLedger = _selectedLedger;
    final aiEligible =
        selectedLedger != null &&
        isAiBookkeepingEligible(
          selectedLedger,
          ref.watch(activeLocalDataScopeProvider).isAccount,
        );
    final aiCapability = aiEligible
        ? ref.watch(aiCapabilityProvider(selectedLedger.remoteSyncUuid)).value
        : null;
    final aiPending = aiEligible
        ? ref.watch(aiPendingDraftsProvider(selectedLedger.uuid)).value ??
              const <AiDraftItem>[]
        : const <AiDraftItem>[];
    final currencyOptions = selectedLedger == null
        ? const ['CNY']
        : supportedCurrenciesForLedger(selectedLedger);
    if (!currencyOptions.contains(_selectedCurrency)) {
      _selectedCurrency = currencyOptions.last;
    }
    final peopleAsyncValue = ref.watch(
      personProvider(includeDeleted: false, ledgerUuid: selectedLedger?.uuid),
    );
    final ledgerPeopleById = ref
        .watch(cachedPeopleProvider)
        .maybeWhen(data: peopleByUuid, orElse: () => const <String, Person>{});
    final recentTransactions =
        selectedLedger == null
              ? <TransactionRecord>[]
              : (ref.watch(transactionProvider(selectedLedger.uuid)).value ??
                        const <TransactionRecord>[])
                    .where((record) => !record.isDeleted)
                    .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final syncStatus = selectedLedger == null
        ? null
        : ref.watch(ledgerSyncStatusProvider(selectedLedger.uuid)).value;
    return AnimatedTheme(
      duration: AppMotion.fast,
      curve: AppMotion.standard,
      data: _bookkeepingAccentTheme(context),
      child: Builder(
        builder: (context) {
          _scheduleSettlementDefaultSync();
          final colorScheme = Theme.of(context).colorScheme;
          final navigationReserve = widget.bottomNavigationReserve;
          final keyboardBottom = MediaQuery.viewInsetsOf(context).bottom;
          final scrollBottomInset = _BookkeepingSaveTray.scrollBottomInset(
            navigationReserve: navigationReserve,
            bottomSafeInset: widget.bottomSafeInset,
            keyboardBottom: keyboardBottom,
          );

          return Stack(
            children: [
              Positioned.fill(
                child: AbsorbPointer(
                  absorbing: _savingTransaction,
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      AppTheme.pagePadding,
                      AppTheme.pagePadding,
                      AppTheme.pagePadding,
                      scrollBottomInset,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _QuickEntryHeader(
                          key: ValueKey(
                            'quick-header-${selectedLedger?.uuid}-$_transactionType',
                          ),
                          ledgers: recordableLedgers,
                          ledger: selectedLedger,
                          peopleById: ledgerPeopleById,
                          currencyCode: _selectedCurrency,
                          highlight: _highlightLedgerSelector,
                          onLedgerChanged: (ledgerUuid) {
                            _switchSelectedLedger(ledgerUuid);
                          },
                        ),
                        if (aiEligible &&
                            (aiCapability?.textAvailable == true ||
                                aiPending.isNotEmpty)) ...[
                          const SizedBox(height: 10),
                          AppButton.secondary(
                            onPressed: () => _openAiFlow(
                              selectedLedger,
                              canParse: aiCapability?.textAvailable == true,
                              canTranscribe:
                                  aiCapability?.voiceAvailable == true,
                              canParseImage:
                                  aiCapability?.imageAvailable == true,
                              draftSchemaVersion:
                                  aiCapability?.draftSchemaVersion ?? 1,
                              remainingParse: aiCapability?.remainingParse ?? 0,
                              remainingTranscribe:
                                  aiCapability?.remainingTranscribe ?? 0,
                              remainingImage: aiCapability?.remainingImage ?? 0,
                              dailyLimit: aiCapability?.dailyLimit ?? 0,
                              imageDailyLimit:
                                  aiCapability?.imageDailyLimit ?? 0,
                            ),
                            icon: Icons.auto_awesome_outlined,
                            label: aiPending.isNotEmpty
                                ? '继续确认 ${aiPending.length} 笔 AI 草稿'
                                : 'AI 记账',
                          ),
                        ],
                        if (syncStatus?.hasPending == true) ...[
                          const SizedBox(height: 10),
                          _BookkeepingSyncBanner(status: syncStatus!),
                        ],
                        const SizedBox(height: 14),
                        _BookkeepingAmountPanel(
                          key: _amountAnchor,
                          errorText: _amountError,
                          enabled: !_savingTransaction,
                          selectedType: _transactionType,
                          onTypeChanged: (type) {
                            _setAndPersist(() {
                              _transactionType = type;
                              if (type != 2) _settlementToWallet = false;
                              if (type == 1) {
                                _payerPersonUuid = null;
                              } else if (type == 2) {
                                _split.reset();
                                _selectedCategory = '结清';
                                final people =
                                    _selectedLedger?.personUuids ??
                                    const <String>[];
                                _payerPersonUuid ??= people.isNotEmpty
                                    ? people.first
                                    : null;
                                if (_settlementToWallet) {
                                  _selectedPersonIds.clear();
                                } else {
                                  _selectedPersonIds.remove(_payerPersonUuid);
                                  if (_selectedPersonIds.length > 1) {
                                    final first = _selectedPersonIds.first;
                                    _selectedPersonIds
                                      ..clear()
                                      ..add(first);
                                  }
                                  if (_selectedPersonIds.isEmpty) {
                                    final others = people
                                        .where(
                                          (uuid) => uuid != _payerPersonUuid,
                                        )
                                        .toList();
                                    if (others.isNotEmpty) {
                                      _selectedPersonIds.add(others.first);
                                    } else if (_payerPersonUuid != null) {
                                      _settlementToWallet = true;
                                    }
                                  }
                                }
                              } else {
                                _selectedCategory = _currentCategories.first;
                                if (_selectedPersonIds.isEmpty) {
                                  final people =
                                      _selectedLedger?.personUuids ??
                                      const <String>[];
                                  if (people.isNotEmpty) {
                                    _selectedPersonIds.add(people.first);
                                  }
                                }
                              }
                            });
                            _resetSettlementAmountForSelection();
                          },
                          amountController: _amountController,
                          amountFocusNode: _amountFocusNode,
                          selectedCurrency: _selectedCurrency ?? 'CNY',
                          currencies: currencyOptions,
                          onCurrencyChanged: (currency) {
                            _setAndPersist(() => _selectedCurrency = currency);
                            _resetSettlementAmountForSelection();
                          },
                          onAmountChanged: (value) {
                            _limitAmountPrecision(value);
                            if (_usesCustomSplit) _syncSplitInputs();
                            setState(() {});
                          },
                          tapRegionGroup: _entryTapRegionGroup,
                        ),
                        const SizedBox(height: 14),
                        if (_transactionType != 2)
                          AppSectionCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                AppAnimatedSwitcher(
                                  child: AppSectionHeader(
                                    key: ValueKey(
                                      'category-header-$_transactionType',
                                    ),
                                    title: '分类',
                                    trailing: AppIconButton(
                                      key: const ValueKey('category-manage'),
                                      tooltip: '管理自定义分类',
                                      icon: Icons.tune_rounded,
                                      onPressed: _manageCurrentCategories,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                CategorySelector(
                                  key: _categoryAnchor,
                                  categories: _currentCategories,
                                  selectedCategory:
                                      _selectedCategory ??
                                      _currentCategories.first,
                                  isIncome: _transactionType == 1,
                                  onChanged: (category) {
                                    _setAndPersist(
                                      () => _selectedCategory = category,
                                    );
                                  },
                                  onAddCategory: _addCurrentCategory,
                                ),
                                TransactionFieldError(message: _categoryError),
                              ],
                            ),
                          ),
                        const SizedBox(height: 14),
                        if (selectedLedger != null)
                          peopleAsyncValue.when(
                            loading: () => const AppSectionCard(
                              child: Center(child: CircularProgressIndicator()),
                            ),
                            error: (e, st) => AppSectionCard(
                              child: Text(
                                FriendlyError.message(
                                  e,
                                  fallback: '人员加载失败，请稍后重试。',
                                ),
                              ),
                            ),
                            data: (peoplePool) {
                              if (selectedLedger.personUuids.isEmpty) {
                                return Column(
                                  key: _peopleAnchor,
                                  children: [
                                    const Text('先添加人员'),
                                    TransactionFieldError(
                                      message: _peopleError,
                                    ),
                                  ],
                                );
                              }

                              final personMap = peopleByUuid(peoplePool);
                              final activePersonIds = selectedLedger.personUuids
                                  .where(personMap.containsKey)
                                  .toList();
                              if (activePersonIds.isEmpty) {
                                return Column(
                                  key: _peopleAnchor,
                                  children: [
                                    const Text('人员信息无效'),
                                    TransactionFieldError(
                                      message: _peopleError,
                                    ),
                                  ],
                                );
                              }
                              _sanitizeVisiblePeopleSelection(activePersonIds);
                              final personChoices = activePersonIds.map((pid) {
                                final person = personMap[pid]!;
                                return AppPersonChoiceItem(
                                  id: pid,
                                  name: person.name,
                                  avatar: person.avatar,
                                );
                              }).toList();
                              return AppAnimatedSwitcher(
                                child: AppSectionCard(
                                  key: _peopleAnchor,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (_transactionType == 2)
                                        _SettlementPeopleSection(
                                          choices: personChoices,
                                          payerUuid: _payerPersonUuid,
                                          recipientUuid:
                                              _selectedPersonIds.length == 1
                                              ? _selectedPersonIds.first
                                              : null,
                                          walletSelected: _settlementToWallet,
                                          onPayerChanged: (pid) {
                                            _setAndPersist(() {
                                              _payerPersonUuid = pid;
                                              if (_settlementToWallet) {
                                                _selectedPersonIds.clear();
                                              } else if (_selectedPersonIds
                                                  .contains(pid)) {
                                                final others = activePersonIds
                                                    .where(
                                                      (uuid) => uuid != pid,
                                                    )
                                                    .toList();
                                                _selectedPersonIds.clear();
                                                if (others.isEmpty) {
                                                  _settlementToWallet = true;
                                                } else {
                                                  _selectedPersonIds.add(
                                                    others.first,
                                                  );
                                                }
                                              }
                                            });
                                            _resetSettlementAmountForSelection();
                                          },
                                          onRecipientChanged: (pid) {
                                            _setAndPersist(() {
                                              _settlementToWallet = false;
                                              _selectedPersonIds
                                                ..clear()
                                                ..add(pid);
                                            });
                                            _resetSettlementAmountForSelection();
                                          },
                                          onWalletSelected: () {
                                            _setAndPersist(() {
                                              _settlementToWallet = true;
                                              _selectedPersonIds.clear();
                                            });
                                            _resetSettlementAmountForSelection();
                                          },
                                        )
                                      else ...[
                                        TransactionAnimatedVisibility(
                                          visible: _transactionType == 0,
                                          visibleKey: 'payment-mode-panel',
                                          hiddenKey: 'payment-mode-empty',
                                          child: Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: AppSpace.compactInset,
                                            ),
                                            child: PaymentModePanel(
                                              paidByPerson:
                                                  _payerPersonUuid != null,
                                              description:
                                                  _payerPersonUuid == null
                                                  ? '谁付款 · 共同支出'
                                                  : '谁付款 · 选择垫付成员',
                                              onChanged: (paidByPerson) {
                                                _setAndPersist(() {
                                                  if (paidByPerson) {
                                                    _payerPersonUuid ??=
                                                        _selectedPersonIds
                                                            .isNotEmpty
                                                        ? _selectedPersonIds
                                                              .first
                                                        : activePersonIds.first;
                                                  } else {
                                                    _payerPersonUuid = null;
                                                  }
                                                });
                                              },
                                            ),
                                          ),
                                        ),
                                        TransactionAnimatedVisibility(
                                          visible:
                                              _transactionType == 0 &&
                                              _payerPersonUuid != null,
                                          visibleKey: 'payer-person-panel',
                                          hiddenKey: 'payer-person-empty',
                                          child: Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: AppSpace.compactInset,
                                            ),
                                            child: DecoratedBox(
                                              decoration: BoxDecoration(
                                                color: colorScheme
                                                    .surfaceContainerLow,
                                                borderRadius:
                                                    AppBorderRadius.control,
                                                border: Border.all(
                                                  color: colorScheme
                                                      .outlineVariant
                                                      .withValues(alpha: 0.72),
                                                ),
                                              ),
                                              child: Padding(
                                                padding: const EdgeInsets.all(
                                                  AppSpace.md,
                                                ),
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment
                                                          .stretch,
                                                  children: [
                                                    Text(
                                                      '谁付款',
                                                      style: Theme.of(
                                                        context,
                                                      ).textTheme.titleSmall,
                                                    ),
                                                    const SizedBox(height: 8),
                                                    AppPersonChoiceGrid(
                                                      items: personChoices,
                                                      selectedId:
                                                          _payerPersonUuid,
                                                      onSelect: (pid) {
                                                        _setAndPersist(() {
                                                          _payerPersonUuid =
                                                              pid;
                                                        });
                                                      },
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        if (activePersonIds.length == 1 &&
                                            !_singlePersonSplitExpanded)
                                          InkWell(
                                            key: const ValueKey(
                                              'single-person-split-collapsed',
                                            ),
                                            borderRadius:
                                                AppBorderRadius.control,
                                            onTap: () => setState(
                                              () => _singlePersonSplitExpanded =
                                                  true,
                                            ),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: AppSpace.md,
                                                    vertical: AppSpace.md,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: colorScheme
                                                    .surfaceContainerLow,
                                                borderRadius:
                                                    AppBorderRadius.control,
                                                border: Border.all(
                                                  color: colorScheme
                                                      .outlineVariant
                                                      .withValues(alpha: 0.6),
                                                ),
                                              ),
                                              child: Row(
                                                children: [
                                                  Icon(
                                                    Icons.person_outline,
                                                    size: 18,
                                                    color: colorScheme.primary,
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: Text(
                                                      _transactionType == 0
                                                          ? '由 ${personMap[activePersonIds.first]!.name} 承担 · 单人账本'
                                                          : '由 ${personMap[activePersonIds.first]!.name} 收款 · 单人账本',
                                                      style: Theme.of(
                                                        context,
                                                      ).textTheme.bodySmall,
                                                    ),
                                                  ),
                                                  Icon(
                                                    Icons.expand_more_rounded,
                                                    size: 18,
                                                    color: colorScheme
                                                        .onSurfaceVariant,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          )
                                        else ...[
                                          AppSectionHeader(
                                            title: _transactionType == 0
                                                ? '谁分摊'
                                                : '谁收款',
                                            trailing: AppButton.text(
                                              onPressed: () {
                                                _setAndPersist(() {
                                                  if (_selectedPersonIds
                                                          .length ==
                                                      activePersonIds.length) {
                                                    _selectedPersonIds.clear();
                                                  } else {
                                                    _selectedPersonIds.addAll(
                                                      activePersonIds,
                                                    );
                                                  }
                                                  _syncSplitInputs();
                                                });
                                              },
                                              label:
                                                  _selectedPersonIds.length ==
                                                      activePersonIds.length
                                                  ? '取消全选'
                                                  : '全选',
                                            ),
                                          ),
                                          const SizedBox(height: 10),
                                          AppPersonChoiceGrid(
                                            items: personChoices,
                                            selectedIds: _selectedPersonIds,
                                            onToggle: (pid, selected) {
                                              _setAndPersist(() {
                                                if (selected) {
                                                  _selectedPersonIds.add(pid);
                                                } else {
                                                  _selectedPersonIds.remove(
                                                    pid,
                                                  );
                                                }
                                                _syncSplitInputs();
                                              });
                                            },
                                          ),
                                          TransactionSplitEditor(
                                            selectionOrder: _selectedPersonIds
                                                .toList(),
                                            splitMode: _split.mode,
                                            people: personChoices
                                                .where(
                                                  (person) => _selectedPersonIds
                                                      .contains(person.id),
                                                )
                                                .toList(),
                                            amounts: _split.amounts,
                                            ratios: _split.ratios,
                                            totalAmount: _amountValue,
                                            currencyCode:
                                                _selectedCurrency ?? 'CNY',
                                            enabled: !_savingTransaction,
                                            onModeChanged: _setSplitMode,
                                            onAmountChanged: (id, value) =>
                                                setState(() {
                                                  _split.amounts[id] = value;
                                                  _maybeFillTotalFromShares();
                                                }),
                                            onRatioChanged: (id, value) =>
                                                setState(
                                                  () =>
                                                      _split.ratios[id] = value,
                                                ),
                                            errorText: _splitError,
                                          ),
                                          TransactionFieldError(
                                            message: _peopleError,
                                          ),
                                          if (_amountController.text
                                              .trim()
                                              .isNotEmpty)
                                            TransactionSplitSummary(
                                              showAverage: !_usesCustomSplit,
                                              ledger: selectedLedger,
                                              type: _transactionType,
                                              amount: _amountValue,
                                              currency:
                                                  _selectedCurrency ?? 'CNY',
                                              participantCount:
                                                  _selectedPersonIds.length,
                                              payerName:
                                                  _payerPersonUuid == null
                                                  ? null
                                                  : personMap[_payerPersonUuid]
                                                        ?.name,
                                            ),
                                        ],
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        if (selectedLedger != null) const SizedBox(height: 14),
                        TransactionDateControl(
                          date: _date,
                          hasTime: !TransactionDatePrecision.isDay(
                            _datePrecision,
                          ),
                          onTimePrecisionChanged: (hasTime) {
                            setState(() {
                              _datePrecision = hasTime
                                  ? TransactionDatePrecision.time
                                  : TransactionDatePrecision.day;
                            });
                          },
                          onChanged: (date) => setState(() => _date = date),
                        ),
                        TapRegion(
                          groupId: _entryTapRegionGroup,
                          onTapOutside: (_) => FocusScope.of(context).unfocus(),
                          child: KeyedSubtree(
                            key: _noteAnchor,
                            child: AppTextField(
                              enabled: !_savingTransaction,
                              controller: _noteController,
                              focusNode: _noteFocusNode,
                              label: '备注（选填）',
                              errorText: _noteError,
                              prefixIcon: Icons.notes_outlined,
                              maxLength: 512,
                              maxLengthEnforcement: MaxLengthEnforcement.none,
                              maxLines: 2,
                              minLines: 1,
                            ),
                          ),
                        ),
                        if (selectedLedger != null &&
                            recentTransactions.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          AppSectionHeader(
                            title: '最近记录',
                            trailing: widget.onOpenLedger == null
                                ? null
                                : AppButton.text(
                                    label: '查看流水',
                                    onPressed: () =>
                                        widget.onOpenLedger!(selectedLedger),
                                  ),
                          ),
                          for (final record in recentTransactions.take(3))
                            ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(record.category),
                              subtitle: Text(
                                '${_recentTransactionDateTime(record.createdAt, record.datePrecision)}${record.note.isEmpty ? '' : ' · ${record.note}'}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: Text(
                                '${record.type == 1 ? '+' : '−'} ${record.currencyCode} ${record.amount.toStringAsFixed(2)}',
                              ),
                              onTap: () {
                                showModalBottomSheet<void>(
                                  context: context,
                                  isScrollControlled: true,
                                  backgroundColor: AppPalette.transparent,
                                  builder: (context) => TransactionDetailSheet(
                                    transaction: record,
                                    peoplePool:
                                        peopleAsyncValue.value ?? const [],
                                    ledger: selectedLedger,
                                  ),
                                );
                              },
                            ),
                        ],
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _BookkeepingSaveTray(
                  navigationReserve: navigationReserve,
                  bottomSafeInset: widget.bottomSafeInset,
                  navigationVisible: widget.bottomNavigationVisible,
                  surfaceColor: colorScheme.surface,
                  child: AppFeatureTip(
                    tipId: 'add_transaction',
                    message: '填好金额和分类，就能记下这一笔。',
                    placement: AppFeatureTipPlacement.above,
                    enabled:
                        widget.isActive &&
                        selectedLedger != null &&
                        recentTransactions.isEmpty,
                    child: TransactionSaveButton(
                      key: const ValueKey('save-enabled'),
                      onPressed: _savingTransaction
                          ? null
                          : () {
                              if (_initializingEntry ||
                                  (selectedLedger != null &&
                                      peopleAsyncValue.value == null)) {
                                AppNotice.info(context, '请等待账本成员加载完成');
                              } else if (selectedLedger == null) {
                                _requestLedgerSelectionAttention();
                              } else {
                                _saveTransaction();
                              }
                            },
                      loading: _savingTransaction,
                      readyLabel: '保存记账',
                      loadingLabel: '保存中',
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  ThemeData _bookkeepingAccentTheme(BuildContext context) {
    final baseTheme = Theme.of(context);
    final baseScheme = baseTheme.colorScheme;
    final isDark = baseTheme.brightness == Brightness.dark;
    final accent = isDark && _transactionType == 0
        ? baseScheme.primary
        : transactionAccentColor(context, _transactionType);
    final onAccent = isDark && _transactionType == 0
        ? baseScheme.onPrimary
        : transactionOnAccentColor(context, _transactionType);
    final colorScheme = baseScheme.copyWith(
      primary: accent,
      onPrimary: onAccent,
      primaryContainer: Color.alphaBlend(
        accent.withValues(alpha: 0.14),
        baseScheme.surfaceContainerLowest,
      ),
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

  void _handleAmountControllerChanged() {
    // Keyboard and calculator edits both use this controller.
    if (_amountController.text.isNotEmpty) _settlementDefaultPending = false;
  }

  void _setAmountText(String text) {
    _amountController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  void _resetSettlementAmountForSelection() {
    if (_transactionType != 2) return;
    final amount = _suggestedSettlement();
    _settlementDefaultPending = amount == null;
    _setAmountText(amount ?? '');
  }

  void _scheduleSettlementDefaultSync() {
    if (!_settlementDefaultPending || _transactionType != 2) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_settlementDefaultPending || _transactionType != 2) {
        return;
      }
      _resetSettlementAmountForSelection();
      if (_validationActive && !_settlementDefaultPending) setState(() {});
    });
  }

  // null means the providers are still loading. No debt leaves the field blank.
  String? _suggestedSettlement() {
    final ledger = _selectedLedger;
    final payer = _payerPersonUuid;
    if (ledger == null || payer == null) return '';
    final transactions = ref.read(transactionProvider(ledger.uuid)).value;
    final people = ref
        .read(personProvider(includeDeleted: false, ledgerUuid: ledger.uuid))
        .value;
    if (transactions == null || people == null) return null;
    final lookup = peopleByUuid(people);
    String canonical(String id) => canonicalPersonUuidFor(lookup[id], id);
    try {
      final stats = calculatePersonTransactionStats(
        transactions.where((row) => !row.isDeleted),
        amountOf: (row) => transactionAmountForDisplay(
          row,
          ledger,
          _selectedCurrency ?? 'CNY',
        ),
        canonicalPersonUuidOf: canonical,
      );
      final from = canonical(payer);
      final recipient = _selectedPersonIds.firstOrNull;
      final to = recipient == null ? null : canonical(recipient);
      final amount = _settlementToWallet
          ? stats.walletDebts[from]
          : stats.settlements
                .where(
                  (debt) =>
                      debt.fromPersonUuid == from && debt.toPersonUuid == to,
                )
                .firstOrNull
                ?.amount;
      return amount != null && amount > 0 ? amount.toStringAsFixed(2) : '';
    } on FormatException {
      // Never suggest an amount when currency conversion or split data is incomplete.
      return '';
    }
  }

  void _limitAmountPrecision(String value) {
    final limited = value.replaceAllMapped(RegExp(r'\d+\.\d+'), (match) {
      final parts = match.group(0)!.split('.');
      if (parts.length != 2 || parts[1].length <= 2) return match.group(0)!;
      return '${parts[0]}.${parts[1].substring(0, 2)}';
    });
    if (limited == value) return;
    _amountController.value = TextEditingValue(
      text: limited,
      selection: TextSelection.fromPosition(
        TextPosition(offset: limited.length),
      ),
    );
  }

  void _sanitizeVisiblePeopleSelection(List<String> activePersonIds) {
    final activePersonIdSet = activePersonIds.toSet();
    var changed = false;

    final beforeCount = _selectedPersonIds.length;
    _selectedPersonIds.retainWhere(activePersonIdSet.contains);
    changed = changed || beforeCount != _selectedPersonIds.length;

    if (_payerPersonUuid != null &&
        !activePersonIdSet.contains(_payerPersonUuid)) {
      _payerPersonUuid = null;
      changed = true;
    }

    if (changed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _persistDraft();
      });
    }
  }
}
