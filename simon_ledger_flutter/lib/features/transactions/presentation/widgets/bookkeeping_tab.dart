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
import '../../../../core/widgets/app_sheets.dart';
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

const String _sharedWalletRecipientId = '__shared_wallet__';

typedef _Repayment = ({
  String ledger,
  String payer,
  String recipient,
  String currency,
  int cents,
});

class _Debts {
  const _Debts(this.rows) : message = null;
  const _Debts.unavailable(this.message) : rows = const {};

  final Map<String, _Repayment> rows;
  final String? message;
}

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
  String _accountingMode = TransactionRecord.accountingModeSettle;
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
  _Repayment? _repayment;

  String? get _amountError {
    if (_transactionType == 2) return null;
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

  bool get _isRecordOnly =>
      _accountingMode == TransactionRecord.accountingModeRecordOnly;

  TransactionPaymentMode get _paymentMode {
    if (_isRecordOnly) return TransactionPaymentMode.recordOnly;
    if (_transactionType == 0 && _payerPersonUuid != null) {
      return TransactionPaymentMode.advance;
    }
    return TransactionPaymentMode.shared;
  }

  String get _paymentModeDescription {
    if (_isRecordOnly) {
      return '计入${_transactionType == 1 ? '总收入' : '总支出'}与分类统计，'
          '不参与成员余额、共同钱包与结清计算';
    }
    if (_transactionType == 1) return '计入总收入与共同钱包，参与成员结算';
    return _payerPersonUuid == null ? '谁付款 · 共同支出' : '谁付款 · 选择垫付成员';
  }

  String? get _peopleError {
    if (!_validationActive) return null;
    if (_transactionType == 2) return null;
    if (_selectedPersonIds.isEmpty) {
      return _isRecordOnly ? '请至少选择一个关联人员' : '请至少选择一个参与人员';
    }
    return null;
  }

  bool get _usesCustomSplit =>
      _transactionType != 2 &&
      !_isRecordOnly &&
      _split.mode != 'EQUAL' &&
      _selectedPersonIds.length >= 2;

  void _selectPaymentMode(
    TransactionPaymentMode mode,
    List<String> activePersonIds,
  ) {
    final leavingRecordOnly =
        _isRecordOnly && mode != TransactionPaymentMode.recordOnly;
    _setAndPersist(() {
      _repayment = null;
      switch (mode) {
        case TransactionPaymentMode.recordOnly:
          _accountingMode = TransactionRecord.accountingModeRecordOnly;
          _payerPersonUuid = null;
          _split.reset();
        case TransactionPaymentMode.shared:
          _accountingMode = TransactionRecord.accountingModeSettle;
          _payerPersonUuid = null;
          if (leavingRecordOnly) _split.reset();
        case TransactionPaymentMode.advance:
          _accountingMode = TransactionRecord.accountingModeSettle;
          _payerPersonUuid ??=
              _selectedPersonIds.firstOrNull ?? activePersonIds.firstOrNull;
          if (leavingRecordOnly) _split.reset();
      }
    });
  }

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

    _sanitizeCurrentSelection(currentLedger);
    _persistDraft();
  }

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
        _accountingMode = draft.accountingMode;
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
    _amountController.clear();
    _noteController.clear();
    _date = null;
    _datePrecision = TransactionDatePrecision.time;
    _validationActive = false;
    _repayment = null;
  }

  Future<void> _switchSelectedLedger(String ledgerUuid) async {
    if (ledgerUuid == _selectedLedgerUuid) return;
    final hadLedger = _selectedLedgerUuid != null;
    if (hadLedger && _hasUnsavedEntry) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AppAlertDialog(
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
    if (_transactionType == 2) {
      _accountingMode = TransactionRecord.accountingModeSettle;
    }
    if (_transactionType == 1 || _isRecordOnly) {
      _payerPersonUuid = null;
    } else if (!ledger.personUuids.contains(_payerPersonUuid)) {
      _payerPersonUuid = null;
    }
    _selectedPersonIds.retainWhere(ledger.personUuids.contains);
    if (_transactionType == 2) {
      _payerPersonUuid ??= ledger.personUuids.firstOrNull;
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
        payerPersonUuid:
            !_isRecordOnly && (_transactionType == 0 || _transactionType == 2)
            ? _payerPersonUuid
            : null,
        accountingMode: _transactionType == 2
            ? TransactionRecord.accountingModeSettle
            : _accountingMode,
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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
    _amountController.text = record.type == 2
        ? ''
        : record.amount.toStringAsFixed(2);
    _noteController.text = record.note;
    _selectedPersonIds
      ..clear()
      ..addAll(record.personUuids);
    _split.restore(record);
    _accountingMode = record.type == 2
        ? TransactionRecord.accountingModeSettle
        : record.accountingMode;
    _payerPersonUuid = !_isRecordOnly && (record.type == 0 || record.type == 2)
        ? record.payerPersonUuid
        : null;
    _repayment = null;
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

  void _saveTransaction(_Repayment? payment) async {
    if (_savingTransaction) return;

    setState(() => _validationActive = true);
    if (_transactionType == 2 && payment == null) return;
    final amount = payment == null ? _amountValue : payment.cents / 100;
    if (payment == null && amount != null) {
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

    final wallet = payment?.recipient == _sharedWalletRecipientId;
    final category = _transactionType == 2
        ? (wallet ? TransactionRecord.walletSettlementCategory : '结清')
        : (_selectedCategory ?? '默认');
    final currency = _selectedCurrency ?? 'CNY';
    final ledgerId = _selectedLedgerUuid;

    if (ledgerId == null) {
      AppNotice.error(context, '请先选择一个所属账本');
      return;
    }

    final transactionType = _transactionType;
    final recordOnly =
        transactionType != 2 &&
        _accountingMode == TransactionRecord.accountingModeRecordOnly;
    final currentUser = ref.read(currentUserProvider).value;
    final savedScope = ref.read(activeLocalDataScopeProvider);
    final notifier = ref.read(transactionProvider(ledgerId).notifier);
    final savedRecord = TransactionRecord()
      ..uuid = DateTime.now().microsecondsSinceEpoch.toString()
      ..ledgerUuid = ledgerId
      ..type = transactionType
      ..accountingMode = recordOnly
          ? TransactionRecord.accountingModeRecordOnly
          : TransactionRecord.accountingModeSettle
      ..payerPersonUuid =
          !recordOnly && (transactionType == 0 || transactionType == 2)
          ? _payerPersonUuid
          : null
      ..amount = amount!
      ..currencyCode = currency
      ..category = category
      ..personUuids = payment == null
          ? _selectedPersonIds.toList()
          : [if (!wallet) payment.recipient]
      ..note = _noteController.text.trim()
      ..datePrecision = _datePrecision
      ..createdAt = TransactionDatePrecision.apply(
        _date ?? DateTime.now(),
        _datePrecision,
      );
    if (!recordOnly) _split.apply(savedRecord);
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

      if (payment != null &&
          (_repayment != payment ||
              _currentDebts().rows[payment.recipient] != payment)) {
        setState(() => _repayment = null);
        AppNotice.info(context, '欠款已变化，请重新选择收款方');
        return;
      }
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
    _amountController.clear();
    _noteController.clear();
    setState(() {
      _date = null;
      _datePrecision = TransactionDatePrecision.time;
      _validationActive = false;
      _split.reset();
      _repayment = null;
    });
    // Keep the next entry one keystroke away: reopen the amount field and make
    // sure it is not left under the keyboard or off-screen.
    if (widget.isActive && transactionType != 2) {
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
    await showAppSheet<void>(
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
    final settling = _transactionType == 2;
    if (settling && selectedLedger != null && peopleAsyncValue.hasValue) {
      final available = peopleByUuid(peopleAsyncValue.value!);
      final active = selectedLedger.personUuids.where(available.containsKey);
      if (!active.contains(_payerPersonUuid)) {
        _payerPersonUuid = active.firstOrNull;
      }
    }
    final debts = settling ? _currentDebts() : const _Debts({});
    if (_repayment != null && debts.rows[_repayment!.recipient] != _repayment) {
      _repayment = null;
    }
    final payment = _repayment;
    final syncStatus = selectedLedger == null
        ? null
        : ref.watch(ledgerSyncStatusProvider(selectedLedger.uuid)).value;
    return AnimatedTheme(
      duration: AppMotion.fast,
      curve: AppMotion.standard,
      data: _bookkeepingAccentTheme(context),
      child: Builder(
        builder: (context) {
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
                          syncStatus: syncStatus,
                          highlight: _highlightLedgerSelector,
                          onLedgerChanged: (ledgerUuid) {
                            _switchSelectedLedger(ledgerUuid);
                          },
                        ),
                        if (aiEligible &&
                            (aiCapability?.textAvailable == true ||
                                aiPending.isNotEmpty)) ...[
                          const SizedBox(height: AppSpace.compactInset),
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
                          const SizedBox(height: AppSpace.compactInset),
                          _BookkeepingSyncBanner(status: syncStatus!),
                        ],
                        const SizedBox(height: AppSpace.controlInset),
                        _BookkeepingAmountPanel(
                          key: _amountAnchor,
                          errorText: _amountError,
                          enabled: !_savingTransaction,
                          selectedType: _transactionType,
                          onTypeChanged: (type) {
                            if (type == _transactionType ||
                                _savingTransaction) {
                              return;
                            }
                            FocusScope.of(context).unfocus();
                            _setAndPersist(() {
                              final leavingSettlement = _transactionType == 2;
                              _transactionType = type;
                              _repayment = null;
                              _validationActive = false;
                              final ledger = _selectedLedger;
                              if (type == 2) {
                                _accountingMode =
                                    TransactionRecord.accountingModeSettle;
                                _split.reset();
                                _amountController.clear();
                                _payerPersonUuid =
                                    ledger?.personUuids.firstOrNull;
                                _selectedPersonIds.clear();
                              } else if (type == 1 || leavingSettlement) {
                                _payerPersonUuid = null;
                              }
                              _selectedCategory = _currentCategories.first;
                              if (ledger != null) {
                                _sanitizeCurrentSelection(ledger);
                              }
                            });
                          },
                          amountController: _amountController,
                          amountFocusNode: _amountFocusNode,
                          selectedCurrency: _selectedCurrency ?? 'CNY',
                          currencies: currencyOptions,
                          onCurrencyChanged: (currency) {
                            if (_savingTransaction) return;
                            _setAndPersist(() {
                              _selectedCurrency = currency;
                              _repayment = null;
                            });
                          },
                          onAmountChanged: (value) {
                            _limitAmountPrecision(value);
                            if (_usesCustomSplit) _syncSplitInputs();
                            setState(() {});
                          },
                          tapRegionGroup: _entryTapRegionGroup,
                        ),
                        const SizedBox(height: AppSpace.controlInset),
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
                                const SizedBox(height: AppSpace.md),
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
                        const SizedBox(height: AppSpace.controlInset),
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
                                          options: debts,
                                          selected: payment,
                                          onPayerChanged: (pid) {
                                            if (_savingTransaction ||
                                                pid == _payerPersonUuid) {
                                              return;
                                            }
                                            _setAndPersist(() {
                                              _payerPersonUuid = pid;
                                              _repayment = null;
                                            });
                                          },
                                          onRecipientChanged: (row) {
                                            if (!_savingTransaction) {
                                              setState(() => _repayment = row);
                                            }
                                          },
                                        )
                                      else ...[
                                        TransactionAnimatedVisibility(
                                          visible: _transactionType != 2,
                                          visibleKey: 'payment-mode-panel',
                                          hiddenKey: 'payment-mode-empty',
                                          child: Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: AppSpace.compactInset,
                                            ),
                                            child: PaymentModePanel(
                                              mode: _paymentMode,
                                              isIncome: _transactionType == 1,
                                              description:
                                                  _paymentModeDescription,
                                              onChanged: (mode) =>
                                                  _selectPaymentMode(
                                                    mode,
                                                    activePersonIds,
                                                  ),
                                            ),
                                          ),
                                        ),
                                        TransactionAnimatedVisibility(
                                          visible:
                                              _transactionType == 0 &&
                                              !_isRecordOnly &&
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
                                                    const SizedBox(
                                                      height: AppSpace.sm,
                                                    ),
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
                                                  const SizedBox(
                                                    width: AppSpace.sm,
                                                  ),
                                                  Expanded(
                                                    child: Text(
                                                      _isRecordOnly
                                                          ? '关联 ${personMap[activePersonIds.first]!.name} · 单人账本'
                                                          : _transactionType ==
                                                                0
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
                                            title: _isRecordOnly
                                                ? '关联成员'
                                                : _transactionType == 0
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
                                          const SizedBox(
                                            height: AppSpace.compactInset,
                                          ),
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
                                          if (!_isRecordOnly)
                                            TransactionSplitEditor(
                                              selectionOrder: _selectedPersonIds
                                                  .toList(),
                                              splitMode: _split.mode,
                                              people: personChoices
                                                  .where(
                                                    (person) =>
                                                        _selectedPersonIds
                                                            .contains(
                                                              person.id,
                                                            ),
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
                                                    () => _split.ratios[id] =
                                                        value,
                                                  ),
                                              errorText: _splitError,
                                            ),
                                          TransactionFieldError(
                                            message: _peopleError,
                                          ),
                                          if (!_isRecordOnly &&
                                              _amountController.text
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
                        if (selectedLedger != null)
                          const SizedBox(height: AppSpace.controlInset),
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
                          const SizedBox(height: AppSpace.lg),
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
                              title: Text(
                                record.isRecordOnly
                                    ? '${record.category} · 纯记账'
                                    : record.category,
                              ),
                              subtitle: Text(
                                '${_recentTransactionDateTime(record.createdAt, record.datePrecision)}${record.note.isEmpty ? '' : ' · ${record.note}'}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: Text(
                                '${record.type == 1 ? '+' : '−'} ${record.currencyCode} ${record.amount.toStringAsFixed(2)}',
                              ),
                              onTap: () {
                                showAppSheet<void>(
                                  context: context,
                                  isScrollControlled: true,
                                  useSafeArea: false,
                                  showDragHandle: false,
                                  transparent: true,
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
                        const SizedBox(height: AppSpace.xl),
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
                        !settling &&
                        widget.isActive &&
                        selectedLedger != null &&
                        recentTransactions.isEmpty,
                    child: TransactionSaveButton(
                      key: const ValueKey('save-enabled'),
                      onPressed:
                          _savingTransaction ||
                              (settling &&
                                  payment == null &&
                                  selectedLedger != null)
                          ? null
                          : () {
                              if (_initializingEntry ||
                                  (selectedLedger != null &&
                                      peopleAsyncValue.value == null)) {
                                AppNotice.info(context, '请等待账本成员加载完成');
                              } else if (selectedLedger == null) {
                                _requestLedgerSelectionAttention();
                              } else {
                                _saveTransaction(payment);
                              }
                            },
                      loading: _savingTransaction,
                      readyLabel: settling ? '确认结清' : '保存记账',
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

  _Debts _currentDebts() {
    final ledger = _selectedLedger;
    if (ledger == null) return const _Debts.unavailable('请先选择账本');
    final records = ref.read(transactionProvider(ledger.uuid));
    final members = ref.read(
      personProvider(includeDeleted: false, ledgerUuid: ledger.uuid),
    );
    if (records.hasError || members.hasError) {
      return const _Debts.unavailable('无法读取欠款，请刷新后重试');
    }
    if (records.isLoading ||
        members.isLoading ||
        records.value == null ||
        members.value == null) {
      return const _Debts.unavailable('正在核对欠款…');
    }
    final lookup = peopleByUuid(members.value!);
    final payer = _payerPersonUuid;
    if (payer == null || !lookup.containsKey(payer)) {
      return const _Debts.unavailable('请选择还款人');
    }
    String canonical(String id) => canonicalPersonUuidFor(lookup[id], id);
    final currency = _selectedCurrency ?? 'CNY';
    try {
      final stats = calculatePersonTransactionStats(
        records.value!.where((row) => !row.isDeleted),
        amountOf: (row) => transactionAmountForDisplay(row, ledger, currency),
        canonicalPersonUuidOf: canonical,
      );
      final from = canonical(payer);
      final amounts = {
        for (final debt in stats.settlements)
          if (debt.fromPersonUuid == from && debt.toPersonUuid != from)
            debt.toPersonUuid: debt.amount,
      };
      final rows = <String, _Repayment>{};
      void add(String id, double? amount) {
        if (amount == null || amount <= 0) return;
        rows[id] = (
          ledger: ledger.uuid,
          payer: payer,
          recipient: id,
          currency: currency,
          cents: moneyMinorUnits(amount),
        );
      }

      for (final id in ledger.personUuids.where(lookup.containsKey)) {
        add(id, amounts.remove(canonical(id)));
      }
      add(_sharedWalletRecipientId, stats.walletDebts[from]);
      if (rows.isEmpty && amounts.isNotEmpty) {
        return const _Debts.unavailable('收款人已不在账本中，请先核对成员');
      }
      return _Debts(rows);
    } on FormatException catch (error) {
      return _Debts.unavailable(error.message);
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
