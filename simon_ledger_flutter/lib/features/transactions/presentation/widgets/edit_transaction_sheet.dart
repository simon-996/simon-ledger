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
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_components.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../people_pool/presentation/providers/person_provider.dart';
import '../providers/transaction_provider.dart';
import 'transaction_form_components.dart';
import 'transaction_split_draft.dart';
import 'transaction_split_editor.dart';
import '../../../../core/widgets/app_inputs.dart';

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
  late String _accountingMode;
  final _split = TransactionSplitDraft();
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
    if (_selectedPersonIds.isEmpty) {
      return _isRecordOnly ? '请至少选择一个关联人员' : '请至少选择一个参与人员';
    }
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
      !_isRecordOnly &&
      _split.mode != 'EQUAL' &&
      _selectedPersonIds.length >= 2;

  String? get _splitError => _usesCustomSplit
      ? _split.error(
          _selectedPersonIds,
          double.tryParse(_amountController.text),
        )
      : null;

  void _setSplitMode(String mode) => setState(
    () => _split.select(
      mode,
      _selectedPersonIds,
      double.tryParse(_amountController.text),
    ),
  );

  void _syncSplitInputs() =>
      _split.sync(_selectedPersonIds, double.tryParse(_amountController.text));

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
    _accountingMode = widget.transaction.accountingMode;
    _selectedCategory = _categoryOrDefault(widget.transaction.category);
    _selectedPersonIds.addAll(widget.transaction.personUuids);
    _split.restore(widget.transaction);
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
      if (type == 2) {
        _accountingMode = TransactionRecord.accountingModeSettle;
        _split.reset();
      }
      if (_transactionType == 1 || _isRecordOnly) {
        _payerPersonUuid = null;
      }
      _selectedCategory = _currentCategories.first;
    });
  }

  void _selectPaymentMode(
    TransactionPaymentMode mode,
    List<String> visiblePersonIds,
  ) {
    final leavingRecordOnly =
        _isRecordOnly && mode != TransactionPaymentMode.recordOnly;
    setState(() {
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
              _selectedPersonIds.firstOrNull ?? visiblePersonIds.firstOrNull;
          if (leavingRecordOnly) _split.reset();
      }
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
    final oldAccountingMode = widget.transaction.accountingMode;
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
    widget.transaction.accountingMode = _isRecordOnly
        ? TransactionRecord.accountingModeRecordOnly
        : TransactionRecord.accountingModeSettle;
    widget.transaction.payerPersonUuid = !_isRecordOnly && _transactionType == 0
        ? _payerPersonUuid
        : null;
    widget.transaction.category = _selectedCategory;
    widget.transaction.note = _noteController.text.trim();
    widget.transaction.personUuids = _selectedPersonIds.toList();
    if (_isRecordOnly) {
      widget.transaction
        ..splitMode = 'EQUAL'
        ..personShareAmounts = null
        ..personShareRatios = null;
    } else {
      _split.apply(widget.transaction);
    }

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
      widget.transaction.accountingMode = oldAccountingMode;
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

    return AnimatedTheme(
      duration: AppMotion.fast,
      curve: AppMotion.standard,
      data: transactionAccentTheme(context, _transactionType),
      child: Padding(
        padding: EdgeInsets.only(
          left: AppSpace.modal,
          right: AppSpace.modal,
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
                const SizedBox(height: AppSpace.controlInset),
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
                              const SizedBox(height: AppSpace.controlInset),
                              TransactionResponsivePair(
                                breakpoint: 0,
                                first: SizedBox(
                                  height: _amountError == null
                                      ? transactionAmountControlHeight
                                      : 118,
                                  child: AppTextField(
                                    fieldKey: _amountAnchor,
                                    focusNode: _amountFocus,
                                    controller: _amountController,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                          decimal: true,
                                        ),
                                    style: Theme.of(
                                      context,
                                    ).textTheme.headlineSmall,
                                    label: '金额',
                                    errorText: _amountError,
                                    errorMaxLines: 3,
                                    hint: '0.00',
                                    hintStyle: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                    prefixText: '$_selectedCurrency ',
                                    prefixStyle: Theme.of(context)
                                        .textTheme
                                        .labelLarge
                                        ?.copyWith(
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                    onChanged: (value) {
                                      _limitAmountPrecision(value);
                                      if (_usesCustomSplit) _syncSplitInputs();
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
                        const SizedBox(height: AppSpace.controlInset),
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
                              const SizedBox(height: AppSpace.md),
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
                        const SizedBox(height: AppSpace.controlInset),
                        peopleAsyncValue.when(
                          loading: () => const AppSectionCard(
                            child: Center(
                              child: SizedBox.square(
                                dimension: AppSpace.modal,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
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
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    TransactionAnimatedVisibility(
                                      visible: _transactionType != 2,
                                      visibleKey: 'edit-payment-mode-panel',
                                      hiddenKey: 'edit-payment-mode-empty',
                                      child: Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: AppSpace.compactInset,
                                        ),
                                        child: PaymentModePanel(
                                          mode: _paymentMode,
                                          isIncome: _transactionType == 1,
                                          description: _paymentModeDescription,
                                          onChanged: (mode) =>
                                              _selectPaymentMode(
                                                mode,
                                                visiblePersonIds,
                                              ),
                                        ),
                                      ),
                                    ),
                                    AppSectionHeader(
                                      title: _isRecordOnly
                                          ? '关联成员'
                                          : _transactionType == 0
                                          ? '谁分摊'
                                          : '谁收款',
                                      trailing: AppButton.text(
                                        label:
                                            _selectedPersonIds.length ==
                                                visiblePersonIds.length
                                            ? '取消全选'
                                            : '全选',
                                        alignment: Alignment.centerRight,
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
                                      ),
                                    ),
                                    const SizedBox(
                                      height: AppSpace.compactInset,
                                    ),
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
                                    if (!_isRecordOnly)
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
                                        totalAmount: double.tryParse(
                                          _amountController.text,
                                        ),
                                        currencyCode: _selectedCurrency,
                                        enabled: !_saving,
                                        onModeChanged: _setSplitMode,
                                        onAmountChanged: (id, value) =>
                                            setState(() {
                                              _split.amounts[id] = value;
                                              _maybeFillTotalFromShares();
                                            }),
                                        onRatioChanged: (id, value) => setState(
                                          () => _split.ratios[id] = value,
                                        ),
                                        errorText: _splitError,
                                      ),
                                    TransactionFieldError(
                                      message: _peopleError,
                                    ),
                                    if (!_isRecordOnly)
                                      TransactionSplitSummary(
                                        showAverage: !_usesCustomSplit,
                                        ledger: widget.ledger,
                                        type: _transactionType,
                                        amount: double.tryParse(
                                          _amountController.text,
                                        ),
                                        currency: _selectedCurrency,
                                        participantCount:
                                            _selectedPersonIds.length,
                                        payerName: _payerPersonUuid == null
                                            ? null
                                            : personMap[_payerPersonUuid]?.name,
                                      ),
                                    TransactionAnimatedVisibility(
                                      visible:
                                          _transactionType == 0 &&
                                          !_isRecordOnly &&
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
                                            borderRadius:
                                                AppBorderRadius.control,
                                            border: Border.all(
                                              color: colorScheme.borderSubtle,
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
                                                const SizedBox(
                                                  height: AppSpace.sm,
                                                ),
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
                        KeyedSubtree(
                          key: _noteAnchor,
                          child: AppTextField(
                            controller: _noteController,
                            maxLength: 512,
                            maxLengthEnforcement: MaxLengthEnforcement.none,
                            label: '备注（选填）',
                            errorText: _noteError,
                            prefixIcon: Icons.notes_outlined,
                            maxLines: 2,
                            minLines: 1,
                          ),
                        ),
                        const SizedBox(height: AppSpace.page),
                      ],
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceCard,
                    border: Border(
                      top: BorderSide(color: colorScheme.borderSubtle),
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
              Text('编辑明细', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: AppSpace.xxs),
              Text(
                '${ledger.name} · ${ledger.isLocalOnly ? '本机账本' : '多端同步'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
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
