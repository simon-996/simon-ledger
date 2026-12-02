import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/models/ledger.dart';
import '../../../../core/models/money.dart';
import '../../../../core/models/person_lookup.dart';
import '../../../../core/models/transaction_date_precision.dart';
import '../../../../core/models/transaction_record.dart';
import '../../../../core/network/friendly_error.dart';
import '../../../../core/preferences/transaction_category_preference.dart';
import '../../../../core/widgets/app_components.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../people_pool/presentation/providers/person_provider.dart';
import '../providers/transaction_provider.dart';
import 'transaction_form_components.dart';
import 'transaction_split_editor.dart';

class EditTransactionSheet extends ConsumerStatefulWidget {
  const EditTransactionSheet({
    super.key,
    required this.transaction,
    required this.ledger,
  });

  final TransactionRecord transaction;
  final Ledger ledger;

  @override
  ConsumerState<EditTransactionSheet> createState() =>
      _EditTransactionSheetState();
}

class _EditTransactionSheetState extends ConsumerState<EditTransactionSheet> {
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;

  late int _transactionType;
  late String _selectedCategory;
  late String _selectedCurrency;
  String? _payerPersonUuid;
  String _splitMode = 'EQUAL';
  final Map<String, String> _shareAmounts = {};
  final Map<String, String> _shareRatios = {};
  final Set<String> _selectedPersonIds = {};
  bool _saving = false;
  bool _validationActive = false;
  late DateTime _date;
  late String _datePrecision;
  final _amountFocus = FocusNode();
  final _amountAnchor = GlobalKey();
  final _noteAnchor = GlobalKey();
  final _categoryAnchor = GlobalKey();
  final _peopleAnchor = GlobalKey();
  String? get _amountError {
    final amount = double.tryParse(_amountController.text);
    return _validationActive ? transactionAmountError(amount) : null;
  }

  String? get _peopleError {
    if (!_validationActive) return null;
    if (_selectedPersonIds.isEmpty) return '请至少选择一个参与人员';
    final people = ref
        .read(
          personProvider(includeDeleted: true, ledgerUuid: widget.ledger.uuid),
        )
        .value;
    if (people != null) {
      final ids = people.map((person) => person.uuid).toSet();
      if (!_selectedPersonIds.every(ids.contains) ||
          (_payerPersonUuid != null && !ids.contains(_payerPersonUuid))) {
        return '请重新确认无法识别的人员';
      }
    }
    return null;
  }

  String? get _categoryError =>
      _validationActive && _selectedCategory.trim().isEmpty ? '请选择分类' : null;

  bool get _usesCustomSplit =>
      _splitMode != 'EQUAL' && _selectedPersonIds.length >= 2;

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
      final amount = double.tryParse(_amountController.text);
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
        final amount = double.tryParse(_amountController.text);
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

  String? get _noteError =>
      _validationActive && _noteController.text.trim().length > 512
      ? '备注最多 512 个字符'
      : null;

  List<String> _expenseCategories =
      TransactionCategoryPreference.defaultExpenseCategories;
  List<String> _incomeCategories =
      TransactionCategoryPreference.defaultIncomeCategories;

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(
      text: _editableAmount(widget.transaction.amount),
    );
    _noteController = TextEditingController(text: widget.transaction.note);
    _date = widget.transaction.createdAt;
    _datePrecision = TransactionDatePrecision.normalize(
      widget.transaction.datePrecision,
    );
    _transactionType = widget.transaction.type == 1 ? 1 : 0;
    _selectedCurrency = widget.transaction.currencyCode.trim().toUpperCase();
    _payerPersonUuid = widget.transaction.payerPersonUuid;
    _selectedCategory = _categoryOrDefault(widget.transaction.category);
    _selectedPersonIds.addAll(widget.transaction.personUuids);
    _splitMode = widget.transaction.splitMode;
    _shareAmounts.addAll({
      for (final entry in (widget.transaction.personShareAmounts ?? {}).entries)
        entry.key: entry.value.toStringAsFixed(2),
    });
    _shareRatios.addAll({
      for (final entry in (widget.transaction.personShareRatios ?? {}).entries)
        entry.key: entry.value.toString(),
    });
    if (_splitMode != 'EQUAL' && _selectedPersonIds.length < 2) {
      _splitMode = 'EQUAL';
    }
    _loadCategories();
  }

  @override
  void dispose() {
    _amountFocus.dispose();
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  List<String> get _currentCategories {
    return _transactionType == 0 ? _expenseCategories : _incomeCategories;
  }

  String _categoryOrDefault(String? category) {
    final value = category?.trim();
    if (value != null && value.isNotEmpty) {
      return value;
    }
    return _currentCategories.first;
  }

  Future<void> _loadCategories() async {
    final categories = await TransactionCategoryPreference.read();
    if (!mounted) return;
    setState(() {
      _expenseCategories = categories.expense;
      _incomeCategories = categories.income;
      _selectedCategory = _categoryOrDefault(_selectedCategory);
    });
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
    if (!mounted) return;
    setState(() {
      _expenseCategories = categories.expense;
      _incomeCategories = categories.income;
      if (_transactionType == transactionType) {
        _selectedCategory = category;
      }
    });
    AppNotice.success(context, '已添加分类');
  }

  void _setTransactionType(int type) {
    if (_transactionType == type) return;
    setState(() {
      _transactionType = type;
      if (_transactionType == 1) {
        _payerPersonUuid = null;
      }
      _selectedCategory = _currentCategories.first;
    });
  }

  void _limitAmountPrecision(String value) {
    if (!value.contains('.')) return;
    final parts = value.split('.');
    if (parts.length <= 1 || parts[1].length <= 2) return;

    _amountController.text = '${parts[0]}.${parts[1].substring(0, 2)}';
    _amountController.selection = TextSelection.fromPosition(
      TextPosition(offset: _amountController.text.length),
    );
  }

  Future<void> _saveChanges() async {
    if (_saving) return;

    setState(() => _validationActive = true);
    final amount = double.tryParse(_amountController.text);
    if (_amountError != null) {
      revealTransactionField(_amountAnchor, focus: _amountFocus);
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

    final oldDate = widget.transaction.createdAt;
    final oldDatePrecision = widget.transaction.datePrecision;
    final oldAmount = widget.transaction.amount;
    final oldCurrencyCode = widget.transaction.currencyCode;
    final oldType = widget.transaction.type;
    final oldPayerPersonUuid = widget.transaction.payerPersonUuid;
    final oldCategory = widget.transaction.category;
    final oldNote = widget.transaction.note;
    final oldPersonUuids = List<String>.from(widget.transaction.personUuids);
    final oldSplitMode = widget.transaction.splitMode;
    final oldShareAmounts = widget.transaction.personShareAmounts;
    final oldShareRatios = widget.transaction.personShareRatios;

    widget.transaction.createdAt = TransactionDatePrecision.apply(
      _date,
      _datePrecision,
    );
    widget.transaction.datePrecision = _datePrecision;
    widget.transaction.amount = amount!;
    widget.transaction.currencyCode = _selectedCurrency;
    widget.transaction.type = _transactionType;
    widget.transaction.payerPersonUuid = _transactionType == 0
        ? _payerPersonUuid
        : null;
    widget.transaction.category = _selectedCategory;
    widget.transaction.note = _noteController.text.trim();
    widget.transaction.personUuids = _selectedPersonIds.toList();
    widget.transaction.splitMode = _usesCustomSplit ? _splitMode : 'EQUAL';
    widget.transaction.personShareAmounts =
        _usesCustomSplit && _splitMode == 'EXACT'
        ? {
            for (final id in _selectedPersonIds)
              id: double.parse(_shareAmounts[id]!),
          }
        : null;
    widget.transaction.personShareRatios =
        _usesCustomSplit && _splitMode == 'SHARES'
        ? {
            for (final id in _selectedPersonIds)
              id: double.parse(_shareRatios[id]!),
          }
        : null;

    setState(() => _saving = true);
    try {
      await ref
          .read(transactionProvider(widget.ledger.uuid).notifier)
          .updateTransaction(widget.transaction);
      await _rememberCategory(_transactionType, _selectedCategory);
    } catch (e) {
      widget.transaction.createdAt = oldDate;
      widget.transaction.datePrecision = oldDatePrecision;
      widget.transaction.amount = oldAmount;
      widget.transaction.currencyCode = oldCurrencyCode;
      widget.transaction.type = oldType;
      widget.transaction.payerPersonUuid = oldPayerPersonUuid;
      widget.transaction.category = oldCategory;
      widget.transaction.note = oldNote;
      widget.transaction.personUuids = oldPersonUuids;
      widget.transaction.splitMode = oldSplitMode;
      widget.transaction.personShareAmounts = oldShareAmounts;
      widget.transaction.personShareRatios = oldShareRatios;
      if (!mounted) return;
      AppNotice.error(
        context,
        FriendlyError.message(e, fallback: '保存失败，请稍后重试。'),
      );
      setState(() => _saving = false);
      return;
    }

    if (!mounted) return;
    setState(() => _saving = false);
    Navigator.of(context).pop(true);
  }

  Future<void> _rememberCategory(int transactionType, String category) async {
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
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final viewportHeight = MediaQuery.sizeOf(context).height;
    final sheetHeight = _stableSheetHeight(
      viewportHeight: viewportHeight,
      bottomInset: bottomInset,
    );
    final colorScheme = Theme.of(context).colorScheme;
    final currencyOptions = <String>{
      ...supportedCurrenciesForLedger(widget.ledger),
      widget.transaction.currencyCode.trim().toUpperCase(),
      _selectedCurrency,
    }.toList();
    final peopleAsyncValue = ref.watch(
      personProvider(includeDeleted: true, ledgerUuid: widget.ledger.uuid),
    );

    return Padding(
      padding: EdgeInsets.only(
        left: AppSpace.lg,
        right: AppSpace.lg,
        top: AppSpace.sm,
        bottom: bottomInset + AppSpace.lg,
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: sheetHeight,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _EditSheetHeader(ledger: widget.ledger),
              const SizedBox(height: 14),
              Flexible(
                child: SingleChildScrollView(
                  clipBehavior: Clip.hardEdge,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppSectionCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TransactionTypeSelector(
                              selectedType: _transactionType,
                              onChanged: _setTransactionType,
                            ),
                            const SizedBox(height: 14),
                            TransactionResponsivePair(
                              breakpoint: 0,
                              first: SizedBox(
                                height: _amountError == null
                                    ? transactionAmountControlHeight
                                    : 118,
                                child: TextField(
                                  key: _amountAnchor,
                                  focusNode: _amountFocus,
                                  controller: _amountController,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall
                                      ?.copyWith(
                                        fontWeight: AppTheme.emphasisWeight,
                                      ),
                                  decoration: InputDecoration(
                                    labelText: '金额',
                                    errorText: _amountError,
                                    errorMaxLines: 3,
                                    hintText: '0.00',
                                    hintStyle: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                          color: colorScheme.onSurfaceVariant
                                              .withValues(alpha: 0.62),
                                          fontWeight: FontWeight.w700,
                                        ),
                                    prefixText: '$_selectedCurrency ',
                                    prefixStyle: Theme.of(context)
                                        .textTheme
                                        .labelLarge
                                        ?.copyWith(
                                          color: colorScheme.onSurfaceVariant,
                                          fontWeight: AppTheme.emphasisWeight,
                                        ),
                                  ),
                                  onChanged: (value) {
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
                              ),
                              second: CurrencySelector(
                                currencies: currencyOptions,
                                selectedCurrency: _selectedCurrency,
                                onChanged: (currency) {
                                  setState(() {
                                    _selectedCurrency = currency;
                                  });
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      AppSectionCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            AppAnimatedSwitcher(
                              child: AppSectionHeader(
                                key: ValueKey(
                                  'edit-category-header-$_transactionType',
                                ),
                                title: '分类',
                                trailing: Icon(
                                  _transactionType == 0
                                      ? Icons.trending_down_rounded
                                      : Icons.trending_up_rounded,
                                  color: transactionAccentColor(
                                    context,
                                    _transactionType,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            CategorySelector(
                              key: _categoryAnchor,
                              categories: _currentCategories,
                              selectedCategory: _selectedCategory,
                              isIncome: _transactionType == 1,
                              onChanged: (category) {
                                setState(() {
                                  _selectedCategory = category;
                                });
                              },
                              onAddCategory: _addCurrentCategory,
                            ),
                            TransactionFieldError(message: _categoryError),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      peopleAsyncValue.when(
                        loading: () => const AppSectionCard(
                          child: Center(
                            child: SizedBox.square(
                              dimension: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                        ),
                        error: (err, st) => AppSectionCard(
                          child: Text(
                            FriendlyError.message(
                              err,
                              fallback: '人员加载失败，请稍后重试。',
                            ),
                          ),
                        ),
                        data: (peoplePool) {
                          final visiblePersonIds = _visiblePersonIds();
                          if (visiblePersonIds.isEmpty) {
                            return const SizedBox.shrink();
                          }

                          final personMap = peopleByUuid(peoplePool);
                          final personChoices = visiblePersonIds.map((pid) {
                            final person = personOrFallback(personMap, pid);
                            return AppPersonChoiceItem(
                              id: pid,
                              name: person.isDeleted
                                  ? '${person.name}（已删除）'
                                  : person.name,
                              avatar: person.avatar,
                            );
                          }).toList();

                          return AppAnimatedSwitcher(
                            child: AppSectionCard(
                              key: _peopleAnchor,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  TransactionAnimatedVisibility(
                                    visible: _transactionType == 0,
                                    visibleKey: 'edit-payment-mode-panel',
                                    hiddenKey: 'edit-payment-mode-empty',
                                    child: Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: AppSpace.compactInset,
                                      ),
                                      child: PaymentModePanel(
                                        paidByPerson: _payerPersonUuid != null,
                                        description: _payerPersonUuid == null
                                            ? '谁付款 · 共同支出'
                                            : '谁付款 · 选择垫付成员',
                                        onChanged: (paidByPerson) {
                                          setState(() {
                                            if (paidByPerson) {
                                              _payerPersonUuid ??=
                                                  _selectedPersonIds.isNotEmpty
                                                  ? _selectedPersonIds.first
                                                  : visiblePersonIds.first;
                                            } else {
                                              _payerPersonUuid = null;
                                            }
                                          });
                                        },
                                      ),
                                    ),
                                  ),
                                  AppSectionHeader(
                                    title: _transactionType == 0
                                        ? '谁分摊'
                                        : '谁收款',
                                    trailing: TextButton(
                                      onPressed: () {
                                        setState(() {
                                          if (_selectedPersonIds.length ==
                                              visiblePersonIds.length) {
                                            _selectedPersonIds.clear();
                                          } else {
                                            _selectedPersonIds
                                              ..clear()
                                              ..addAll(visiblePersonIds);
                                          }
                                          _syncSplitInputs();
                                        });
                                      },
                                      child: Text(
                                        _selectedPersonIds.length ==
                                                visiblePersonIds.length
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
                                      setState(() {
                                        if (selected) {
                                          _selectedPersonIds.add(pid);
                                        } else {
                                          _selectedPersonIds.remove(pid);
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
                                    totalAmount: double.tryParse(
                                      _amountController.text,
                                    ),
                                    currencyCode: _selectedCurrency,
                                    enabled: !_saving,
                                    onModeChanged: _setSplitMode,
                                    onAmountChanged: (id, value) =>
                                        setState(() {
                                          _shareAmounts[id] = value;
                                          _maybeFillTotalFromShares();
                                        }),
                                    onRatioChanged: (id, value) => setState(
                                      () => _shareRatios[id] = value,
                                    ),
                                    errorText: _splitError,
                                  ),
                                  TransactionFieldError(message: _peopleError),
                                  TransactionSplitSummary(
                                    ledger: widget.ledger,
                                    type: _transactionType,
                                    amount: double.tryParse(
                                      _amountController.text,
                                    ),
                                    currency: _selectedCurrency,
                                    participantCount: _selectedPersonIds.length,
                                    payerName: _payerPersonUuid == null
                                        ? null
                                        : personMap[_payerPersonUuid]?.name,
                                  ),
                                  TransactionAnimatedVisibility(
                                    visible:
                                        _transactionType == 0 &&
                                        _payerPersonUuid != null,
                                    visibleKey: 'edit-payer-person-panel',
                                    hiddenKey: 'edit-payer-person-empty',
                                    child: Padding(
                                      padding: const EdgeInsets.only(
                                        top: AppSpace.lg,
                                      ),
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          color:
                                              colorScheme.surfaceContainerLow,
                                          borderRadius: AppBorderRadius.control,
                                          border: Border.all(
                                            color: colorScheme.outlineVariant
                                                .withValues(alpha: 0.72),
                                          ),
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.all(
                                            AppSpace.md,
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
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
                                                selectedId: _payerPersonUuid,
                                                onSelect: (pid) {
                                                  setState(() {
                                                    _payerPersonUuid = pid;
                                                  });
                                                },
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 14),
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
                      const SizedBox(height: 18),
                    ],
                  ),
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colorScheme.surface.withValues(alpha: 0.96),
                  border: Border(
                    top: BorderSide(
                      color: colorScheme.outlineVariant.withValues(alpha: 0.7),
                    ),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  minimum: const EdgeInsets.only(top: AppSpace.md),
                  child: TransactionSaveButton(
                    onPressed: _saving ? null : _saveChanges,
                    loading: _saving,
                    readyLabel: '保存修改',
                    loadingLabel: '保存中',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<String> _visiblePersonIds() {
    return {
      ...widget.ledger.personUuids,
      ...widget.transaction.personUuids,
      if (widget.transaction.payerPersonUuid != null)
        widget.transaction.payerPersonUuid!,
    }.toList();
  }

  String _editableAmount(double value) {
    if (value == value.roundToDouble()) {
      return value.toStringAsFixed(0);
    }
    return value.toStringAsFixed(2);
  }

  double _stableSheetHeight({
    required double viewportHeight,
    required double bottomInset,
  }) {
    final maxHeight = viewportHeight * 0.9;
    final availableHeight = (viewportHeight - bottomInset - 24).clamp(
      280.0,
      viewportHeight,
    );
    if (availableHeight <= 520) {
      return availableHeight.toDouble();
    }
    return availableHeight.clamp(420.0, maxHeight).toDouble();
  }
}

class _EditSheetHeader extends StatelessWidget {
  const _EditSheetHeader({required this.ledger});

  final Ledger ledger;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '编辑明细',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: AppTheme.headingWeight,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${ledger.name} · ${ledger.isLocalOnly ? '本机账本' : '多端同步'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: '关闭',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.close_rounded),
        ),
      ],
    );
  }
}
