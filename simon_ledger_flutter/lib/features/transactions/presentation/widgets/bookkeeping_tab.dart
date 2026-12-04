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
import 'transaction_split_editor.dart';
import 'category_manager_sheet.dart';
import 'ai_bookkeeping_flow.dart';

String _recentTransactionDateTime(DateTime dateTime, String datePrecision) {
  final local = dateTime.toLocal();
  if (TransactionDatePrecision.isDay(datePrecision)) {
    return '${local.month}月${local.day}日';
  }
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '${local.month}月${local.day}日 $hour:$minute';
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
  String _splitMode = 'EQUAL';
  final Map<String, String> _shareAmounts = {};
  final Map<String, String> _shareRatios = {};
  bool _savingTransaction = false;
  DateTime? _date;
  String _datePrecision = TransactionDatePrecision.time;
  bool _validationActive = false;
  final _amountAnchor = GlobalKey();
  final _noteAnchor = GlobalKey();
  final _categoryAnchor = GlobalKey();
  final _peopleAnchor = GlobalKey();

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
      _splitMode != 'EQUAL' &&
      _selectedPersonIds.length >= 2;

  String? get _splitError {
    if (!_usesCustomSplit) return null;
    final ids = _selectedPersonIds.toList();
    if (_splitMode == 'EXACT') {
      var total = 0.0;
      for (final id in ids) {
        final value = double.tryParse(_shareAmounts[id] ?? '');
        final error = transactionAmountError(value);
        if (value == null || error != null) {
          return '请为每位成员填写有效的分摊金额';
        }
        total += value;
      }
      final amount = _amountValue;
      if (amount == null || (total - amount).abs() >= 0.005) {
        return '分摊金额之和必须等于总金额';
      }
      return null;
    }
    for (final id in ids) {
      final value = double.tryParse(_shareRatios[id] ?? '');
      if (value == null || !value.isFinite || value <= 0) {
        return '请为每位成员填写大于 0 的份数';
      }
    }
    return null;
  }

  void _setSplitMode(String mode) {
    setState(() {
      _splitMode = mode;
      _shareAmounts.removeWhere((id, _) => !_selectedPersonIds.contains(id));
      _shareRatios.removeWhere((id, _) => !_selectedPersonIds.contains(id));
      if (mode == 'EXACT') {
        final amount = _amountValue;
        if (amount != null && amount > 0) {
          _fillEqualAmountShares(amount, _selectedPersonIds.toList());
        }
      } else if (mode == 'SHARES') {
        for (final id in _selectedPersonIds) {
          _shareRatios.putIfAbsent(id, () => '1');
        }
      }
    });
  }

  void _fillEqualAmountShares(double amount, List<String> ids) {
    if (ids.isEmpty) return;
    final cents = moneyMinorUnits(amount);
    final base = cents ~/ ids.length;
    final remainder = cents % ids.length;
    for (var index = 0; index < ids.length; index++) {
      final share = base + (index < remainder ? 1 : 0);
      _shareAmounts[ids[index]] = (share / 100).toStringAsFixed(2);
    }
  }

  void _syncSplitInputs() {
    _shareAmounts.removeWhere((id, _) => !_selectedPersonIds.contains(id));
    _shareRatios.removeWhere((id, _) => !_selectedPersonIds.contains(id));
    if (!_usesCustomSplit) return;
    if (_splitMode == 'SHARES') {
      for (final id in _selectedPersonIds) {
        _shareRatios.putIfAbsent(id, () => '1');
      }
    } else if (_splitMode == 'EXACT' &&
        _shareAmounts.values.every((value) => value.trim().isEmpty)) {
      final amount = _amountValue;
      if (amount != null && amount > 0) {
        _fillEqualAmountShares(amount, _selectedPersonIds.toList());
      }
    }
  }

  void _maybeFillTotalFromShares() {
    if (_splitMode != 'EXACT' || _amountController.text.trim().isNotEmpty) {
      return;
    }
    var total = 0.0;
    for (final id in _selectedPersonIds) {
      final value = double.tryParse(_shareAmounts[id] ?? '');
      if (value == null || !value.isFinite || value <= 0) return;
      total += value;
    }
    if (total > 0) {
      _amountController.text = total.toStringAsFixed(2);
      _amountController.selection = TextSelection.fromPosition(
        TextPosition(offset: _amountController.text.length),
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

    setState(() {
      _sanitizeCurrentSelection(currentLedger);
    });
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
    _amountController.clear();
    _noteController.clear();
    _date = null;
    _datePrecision = TransactionDatePrecision.time;
    _validationActive = false;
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
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('切换'),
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
    // Cloud/local ledgers own their category list once one exists. Account-level
    // customs remain the source for "no ledger yet" and as the seed for the
    // first category added to a ledger.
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
    if (category == null) return;

    final categories = await TransactionCategoryPreference.addCategory(
      transactionType: transactionType,
      category: category,
    );
    final ledger = _selectedLedger;
    if (ledger != null) {
      final existing = ledger.customCategoriesFor(transactionType);
      final seed = existing.isNotEmpty
          ? existing
          : _localCustomCategories(transactionType);
      ledger.replaceCustomCategories(transactionType, [...seed, category]);
      await ref.read(ledgerRepositoryProvider).saveLedger(ledger);
    }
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
    final updated = await showTransactionCategoryManagerSheet(
      context: context,
      customCategories: initial,
      isIncome: transactionType == 1,
      ledgerName: ledger?.name,
    );
    if (updated == null || !mounted) return;

    if (ledger != null) {
      ledger.replaceCustomCategories(transactionType, updated);
      await ref.read(ledgerRepositoryProvider).saveLedger(ledger);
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
    AppNotice.success(context, '分类已更新');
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
    if (_transactionType == 2) {
      _payerPersonUuid ??= ledger.personUuids.isNotEmpty
          ? ledger.personUuids.first
          : null;
      final otherPeople = ledger.personUuids
          .where((uuid) => uuid != _payerPersonUuid)
          .toList();
      if (_selectedPersonIds.length != 1 ||
          _selectedPersonIds.contains(_payerPersonUuid)) {
        _selectedPersonIds
          ..clear()
          ..addAll(otherPeople.take(1));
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
    _amountFocusNode.dispose();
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
    _amountController.text = record.amount.toStringAsFixed(2);
    _noteController.text = record.note;
    _selectedPersonIds
      ..clear()
      ..addAll(record.personUuids);
    _payerPersonUuid = record.type == 0 || record.type == 2
        ? record.payerPersonUuid
        : null;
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

  void _saveTransaction(
    List<Person> peoplePool, {
    bool saveAndNext = false,
  }) async {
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

    final category = _transactionType == 2 ? '结清' : (_selectedCategory ?? '默认');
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
      ..personUuids = _selectedPersonIds.toList()
      ..splitMode = _usesCustomSplit ? _splitMode : 'EQUAL'
      ..personShareAmounts = _usesCustomSplit && _splitMode == 'EXACT'
          ? {
              for (final id in _selectedPersonIds)
                id: double.parse(_shareAmounts[id]!),
            }
          : null
      ..personShareRatios = _usesCustomSplit && _splitMode == 'SHARES'
          ? {
              for (final id in _selectedPersonIds)
                id: double.parse(_shareRatios[id]!),
            }
          : null
      ..note = _noteController.text.trim()
      ..datePrecision = _datePrecision
      ..createdAt = TransactionDatePrecision.apply(
        _date ?? DateTime.now(),
        _datePrecision,
      );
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
    _amountController.clear();
    _noteController.clear();
    setState(() {
      _date = null;
      _datePrecision = TransactionDatePrecision.time;
      _validationActive = false;
      _splitMode = 'EQUAL';
      _shareAmounts.clear();
      _shareRatios.clear();
    });
    if (saveAndNext) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _amountFocusNode.requestFocus();
      });
    } else {
      FocusScope.of(context).unfocus();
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
            : FilledButton.icon(
                onPressed: widget.onCreateLedger,
                icon: const Icon(Icons.add_rounded),
                label: Text(widget.ledgers.isEmpty ? '创建第一本账本' : '创建账本'),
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
                              if (type == 1) {
                                _payerPersonUuid = null;
                              } else if (type == 2) {
                                _splitMode = 'EQUAL';
                                _shareAmounts.clear();
                                _shareRatios.clear();
                                _selectedCategory = '结清';
                                _selectedPersonIds.remove(_payerPersonUuid);
                                if (_selectedPersonIds.length > 1) {
                                  final first = _selectedPersonIds.first;
                                  _selectedPersonIds
                                    ..clear()
                                    ..add(first);
                                }
                              } else {
                                _selectedCategory = _currentCategories.first;
                              }
                            });
                          },
                          amountController: _amountController,
                          amountFocusNode: _amountFocusNode,
                          selectedCurrency: _selectedCurrency ?? 'CNY',
                          currencies: currencyOptions,
                          onCurrencyChanged: (currency) {
                            _setAndPersist(() => _selectedCurrency = currency);
                          },
                          onAmountChanged: (value) {
                            _limitAmountPrecision(value);
                            if (_usesCustomSplit &&
                                _splitMode == 'EXACT' &&
                                _shareAmounts.isEmpty) {
                              final amount = double.tryParse(value);
                              if (amount != null && amount > 0) {
                                _fillEqualAmountShares(
                                  amount,
                                  _selectedPersonIds.toList(),
                                );
                              }
                            }
                            setState(() {});
                          },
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
                                    trailing: IconButton(
                                      key: const ValueKey('category-manage'),
                                      tooltip: '管理自定义分类',
                                      visualDensity: VisualDensity.compact,
                                      onPressed: _manageCurrentCategories,
                                      icon: const Icon(
                                        Icons.tune_rounded,
                                        size: 19,
                                      ),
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
                                          onPayerChanged: (pid) {
                                            _setAndPersist(() {
                                              _payerPersonUuid = pid;
                                              if (_selectedPersonIds.contains(
                                                pid,
                                              )) {
                                                final others = activePersonIds
                                                    .where(
                                                      (uuid) => uuid != pid,
                                                    )
                                                    .toList();
                                                _selectedPersonIds
                                                  ..clear()
                                                  ..addAll(others.take(1));
                                              }
                                            });
                                          },
                                          onRecipientChanged: (pid) {
                                            _setAndPersist(() {
                                              _selectedPersonIds
                                                ..clear()
                                                ..add(pid);
                                            });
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
                                            trailing: TextButton(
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
                                              child: Text(
                                                _selectedPersonIds.length ==
                                                        activePersonIds.length
                                                    ? '取消全选'
                                                    : '全选',
                                              ),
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
                                            splitMode: _splitMode,
                                            people: personChoices
                                                .where(
                                                  (person) => _selectedPersonIds
                                                      .contains(person.id),
                                                )
                                                .toList(),
                                            amounts: _shareAmounts,
                                            ratios: _shareRatios,
                                            totalAmount: _amountValue,
                                            currencyCode:
                                                _selectedCurrency ?? 'CNY',
                                            enabled: !_savingTransaction,
                                            onModeChanged: _setSplitMode,
                                            onAmountChanged: (id, value) =>
                                                setState(() {
                                                  _shareAmounts[id] = value;
                                                  _maybeFillTotalFromShares();
                                                }),
                                            onRatioChanged: (id, value) =>
                                                setState(
                                                  () =>
                                                      _shareRatios[id] = value,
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
                        KeyedSubtree(
                          key: _noteAnchor,
                          child: TextField(
                            enabled: !_savingTransaction,
                            controller: _noteController,
                            maxLength: 512,
                            maxLengthEnforcement: MaxLengthEnforcement.none,
                            decoration: InputDecoration(
                              labelText: '备注（选填）',
                              errorText: _noteError,
                              prefixIcon: const Icon(Icons.notes_outlined),
                            ),
                            maxLines: 2,
                            minLines: 1,
                          ),
                        ),
                        if (selectedLedger != null &&
                            recentTransactions.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          AppSectionHeader(
                            title: '最近记录',
                            trailing: widget.onOpenLedger == null
                                ? null
                                : TextButton(
                                    onPressed: () =>
                                        widget.onOpenLedger!(selectedLedger),
                                    child: const Text('查看流水'),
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
                                  backgroundColor: Colors.transparent,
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
                  child: AppAnimatedSwitcher(
                    child: selectedLedger == null
                        ? TransactionSaveButton(
                            key: const ValueKey('save-needs-ledger'),
                            onPressed: _savingTransaction
                                ? null
                                : _requestLedgerSelectionAttention,
                            loading: _savingTransaction,
                            readyLabel: '保存记账',
                            loadingLabel: '保存中',
                          )
                        : peopleAsyncValue.maybeWhen(
                            data: (peoplePool) => Row(
                              children: [
                                Expanded(
                                  child: AppFeatureTip(
                                    tipId: 'add_transaction',
                                    message: '填好金额和分类，就能记下这一笔。',
                                    placement: AppFeatureTipPlacement.above,
                                    enabled:
                                        widget.isActive &&
                                        recentTransactions.isEmpty,
                                    child: TransactionSaveButton(
                                      key: const ValueKey('save-enabled'),
                                      onPressed: _savingTransaction
                                          ? null
                                          : () => _saveTransaction(peoplePool),
                                      loading: _savingTransaction,
                                      readyLabel: '保存记账',
                                      loadingLabel: '保存中',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Tooltip(
                                  message: '保存再记一笔',
                                  child: AppButton.secondary(
                                    key: const ValueKey('save-and-next'),
                                    label: '再记一笔',
                                    onPressed: _savingTransaction
                                        ? null
                                        : () => _saveTransaction(
                                            peoplePool,
                                            saveAndNext: true,
                                          ),
                                  ),
                                ),
                              ],
                            ),
                            orElse: () => const TransactionSaveButton(
                              key: ValueKey('save-loading'),
                              onPressed: null,
                              loading: true,
                              readyLabel: '保存记账',
                              loadingLabel: '准备中',
                            ),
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
          foregroundColor: WidgetStateProperty.all(accent),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: outlinedButtonStyle.copyWith(
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return baseScheme.onSurfaceVariant.withValues(alpha: 0.55);
            }
            return accent;
          }),
        ),
      ),
    );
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

class _SettlementPeopleSection extends StatelessWidget {
  const _SettlementPeopleSection({
    required this.choices,
    required this.payerUuid,
    required this.recipientUuid,
    required this.onPayerChanged,
    required this.onRecipientChanged,
  });

  final List<AppPersonChoiceItem> choices;
  final String? payerUuid;
  final String? recipientUuid;
  final ValueChanged<String> onPayerChanged;
  final ValueChanged<String> onRecipientChanged;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final recipients = choices
        .where((choice) => choice.id != payerUuid)
        .toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.sm),
      child: Column(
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
              Text('谁还钱', style: Theme.of(context).textTheme.titleSmall),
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
          Text('还给谁', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          if (recipients.isEmpty)
            Text(
              '至少需要两位参与人才能结清',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colorScheme.error),
            )
          else
            AppPersonChoiceGrid(
              key: const ValueKey('settlement-recipient-grid'),
              items: recipients,
              selectedId: recipientUuid,
              onSelect: onRecipientChanged,
            ),
          const SizedBox(height: 8),
          Text(
            '结清只冲抵欠款，不计入旅行总支出和分类统计。',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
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
            const SizedBox(height: 16),
            Builder(
              builder: (context) {
                final amountField = SizedBox(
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
              BookkeepingAmountKeypad(
                controller: widget.amountController,
                focusNode: widget.amountFocusNode,
                enabled: widget.enabled,
                showPreview: false,
              ),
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
        color: Colors.transparent,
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

class _LedgerPickerSheet extends StatefulWidget {
  const _LedgerPickerSheet({
    required this.ledgers,
    required this.selectedLedgerUuid,
    required this.peopleById,
  });

  final List<Ledger> ledgers;
  final String? selectedLedgerUuid;
  final Map<String, Person> peopleById;

  @override
  State<_LedgerPickerSheet> createState() => _LedgerPickerSheetState();
}

class _LedgerPickerSheetState extends State<_LedgerPickerSheet> {
  final _searchController = TextEditingController();
  String _keyword = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final visibleLedgers = _keyword.isEmpty
        ? widget.ledgers
        : widget.ledgers.where(_matchesKeyword).toList();

    return FractionallySizedBox(
      heightFactor: 0.78,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.lg,
            0,
            AppSpace.lg,
            AppSpace.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '选择所属账本',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: AppTheme.headingWeight,
                      ),
                    ),
                  ),
                  Text(
                    '${visibleLedgers.length}/${widget.ledgers.length}',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _LedgerPickerSearchField(
                controller: _searchController,
                onChanged: (value) {
                  setState(() => _keyword = value.trim().toLowerCase());
                },
              ),
              const SizedBox(height: 12),
              Expanded(
                child: visibleLedgers.isEmpty
                    ? const AppEmptyState(
                        icon: Icons.search_off_rounded,
                        title: '没有匹配的账本',
                        message: '换个账本名称试试。',
                      )
                    : ListView.separated(
                        clipBehavior: Clip.hardEdge,
                        itemCount: visibleLedgers.length,
                        separatorBuilder: (context, index) =>
                            const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final item = visibleLedgers[index];
                          final selected =
                              item.uuid == widget.selectedLedgerUuid;
                          return _LedgerPickerItem(
                            ledger: item,
                            peopleById: widget.peopleById,
                            selected: selected,
                            onTap: () => Navigator.of(context).pop(item.uuid),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool _matchesKeyword(Ledger ledger) {
    final keyword = _keyword;
    if (keyword.isEmpty) return true;
    return ledger.name.trim().toLowerCase().contains(keyword) ||
        ledger.displayCode.toLowerCase().contains(keyword) ||
        ledger.baseCurrencyCode.toLowerCase().contains(keyword);
  }
}

class _LedgerPickerSearchField extends StatelessWidget {
  const _LedgerPickerSearchField({
    required this.controller,
    required this.onChanged,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return AppSearchField(
      controller: controller,
      hint: '搜索账本名称',
      onChanged: onChanged,
    );
  }
}

class _LedgerPickerItem extends StatelessWidget {
  const _LedgerPickerItem({
    required this.ledger,
    required this.peopleById,
    required this.selected,
    required this.onTap,
  });

  final Ledger ledger;
  final Map<String, Person> peopleById;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final metadataStyle = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: colorScheme.onSurfaceVariant.withValues(alpha: 0.72),
      fontWeight: FontWeight.w500,
    );
    final localManualPeople = ledger.personUuids
        .map((uuid) => personOrFallback(peopleById, uuid, name: '人员'))
        .where((person) => person.linkedUserUuid == null && !person.isDeleted)
        .toList();
    final hasPeople = ledger.members.isNotEmpty || localManualPeople.isNotEmpty;
    final backgroundColor = selected
        ? colorScheme.primaryContainer.withValues(alpha: 0.76)
        : colorScheme.surfaceContainerHigh.withValues(alpha: 0.88);
    final borderColor = selected
        ? colorScheme.primary.withValues(alpha: 0.72)
        : colorScheme.outlineVariant.withValues(alpha: 0.92);

    return AnimatedContainer(
      duration: AppMotion.fast,
      curve: AppMotion.standard,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: AppBorderRadius.control,
        border: Border.all(color: borderColor, width: selected ? 1.3 : 1),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: AppBorderRadius.control,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: AppBorderRadius.control,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.md,
              vertical: AppSpace.compactInset,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        ledger.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: AppTheme.headingWeight),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _LedgerMetaChip(
                      icon: Icons.currency_exchange_rounded,
                      label: ledger.baseCurrencyCode,
                    ),
                    if (ledger.isShared) ...[
                      const SizedBox(width: 6),
                      _LedgerMetaChip(
                        icon: Icons.group_outlined,
                        label: '${ledger.memberCount} 人共享',
                      ),
                    ],
                    if (selected) ...[
                      const SizedBox(width: 8),
                      Icon(
                        Icons.check_circle_rounded,
                        color: colorScheme.primary,
                        size: 20,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  ledger.displayCode,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: metadataStyle,
                ),
                if (hasPeople) ...[
                  const SizedBox(height: 8),
                  AppLedgerPeopleChips(
                    sharedMembers: ledger.members,
                    localManualPeople: localManualPeople,
                    peopleById: peopleById,
                    singleLine: true,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LedgerMetaChip extends StatelessWidget {
  const _LedgerMetaChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.sm,
        vertical: AppSpace.xs,
      ),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.7),
        borderRadius: AppBorderRadius.pill,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: colorScheme.onSurfaceVariant),
          const SizedBox(width: 4),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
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
