import 'package:flutter/material.dart';
import 'package:simon_ledger_flutter/core/widgets/app_buttons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/di/providers.dart';
import '../../../../core/models/ledger.dart';
import '../../../../core/models/local_profile.dart';
import '../../../../core/models/person.dart';
import '../../../../core/models/currency_reference.dart';
import '../../../../core/network/friendly_error.dart';
import '../../../../core/repositories/auth_repository.dart';
import '../../../../core/widgets/app_components.dart';
import '../../../../core/widgets/currency_widgets.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../people_pool/presentation/widgets/person_edit_dialog.dart';
import '../../../people_pool/presentation/providers/person_provider.dart';

double? _validEnteredRate(String text) {
  final value = double.tryParse(text.trim());
  if (value == null || !value.isFinite || value <= 0) return null;
  final reciprocal = 1 / value;
  return reciprocal.isFinite && reciprocal > 0 ? value : null;
}

String _rateEquation(String from, String to, double value) {
  final display = value >= 0.000001 && value < 1000000000
      ? value.toStringAsFixed(6).replaceFirst(RegExp(r'\.?0+$'), '')
      : value.toStringAsPrecision(6);
  final relation = double.tryParse(display) == value ? '=' : '≈';
  return '1 $from $relation $display $to';
}

class CreateLedgerResult {
  const CreateLedgerResult({
    required this.name,
    required this.baseCurrencyCode,
    required this.exchangeRateToCNY,
    this.currencyRatesToCny = const {},
    required this.personIds,
    required this.people,
    required this.includeSelf,
    this.syncToCloud = false,
  });

  final String name;
  final String baseCurrencyCode;
  final double exchangeRateToCNY;
  final Map<String, double> currencyRatesToCny;
  final List<String> personIds;
  final List<Person> people;
  final bool includeSelf;
  final bool syncToCloud;
}

class CreateLedgerSheet extends ConsumerStatefulWidget {
  const CreateLedgerSheet({super.key, this.existingLedger});

  final Ledger? existingLedger;

  @override
  ConsumerState<CreateLedgerSheet> createState() => _CreateLedgerSheetState();
}

class _CreateLedgerSheetState extends ConsumerState<CreateLedgerSheet> {
  static const _draftSelfPersonUuid = '__self__';

  late final TextEditingController _nameController;
  late final TextEditingController _rateController;
  final FocusNode _nameFocus = FocusNode();
  final FocusNode _rateFocus = FocusNode();
  final GlobalKey _rateFieldKey = GlobalKey();
  String? _rateError;
  bool _rateIsInverse = false;
  late String _baseCurrencyCode;
  final Map<String, TextEditingController> _retainedRateControllers = {};
  final Map<String, String> _retainedRateErrors = {};
  String? _historyCurrencyError;
  bool _loadingHistoricalCurrencies = false;
  bool _referenceLoading = false;
  String? _referenceNotice;

  final Set<String> _selectedPersonIds = {};
  final List<Person> _draftPeople = [];
  List<Person> _latestPeoplePool = const [];
  bool _draftSelfDeselected = false;
  bool _submitting = false;
  bool _syncToCloud = true;
  bool _didScheduleInitialFocus = false;
  Animation<double>? _routeAnimation;
  AnimationStatusListener? _routeAnimationListener;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.existingLedger?.name ?? '',
    );
    _baseCurrencyCode = widget.existingLedger?.baseCurrencyCode ?? 'CNY';
    _rateController = TextEditingController(
      text: _baseCurrencyCode == 'CNY'
          ? '1'
          : _formatRateInput(widget.existingLedger?.exchangeRateToCNY),
    );
    for (final entry
        in widget.existingLedger?.effectiveCurrencyRatesToCny.entries ??
            const <MapEntry<String, double>>[]) {
      if (entry.key != 'CNY') {
        _retainedRateControllers[entry.key] = TextEditingController(
          text: _formatRateInput(entry.value),
        );
      }
    }
    if (widget.existingLedger != null) {
      _loadingHistoricalCurrencies = true;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _loadHistoricalCurrencies(),
      );
    }

    if (widget.existingLedger != null) {
      _selectedPersonIds.addAll(widget.existingLedger!.personUuids);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didScheduleInitialFocus || widget.existingLedger != null) return;
    _didScheduleInitialFocus = true;
    final animation = ModalRoute.of(context)?.animation;
    if (animation == null || animation.isCompleted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _nameFocus.requestFocus();
      });
    } else {
      _routeAnimation = animation;
      _routeAnimationListener = (status) {
        if (status == AnimationStatus.completed) {
          animation.removeStatusListener(_routeAnimationListener!);
          _routeAnimationListener = null;
          _routeAnimation = null;
          if (mounted) _nameFocus.requestFocus();
        }
      };
      animation.addStatusListener(_routeAnimationListener!);
    }
  }

  @override
  void dispose() {
    if (_routeAnimation != null && _routeAnimationListener != null) {
      _routeAnimation!.removeStatusListener(_routeAnimationListener!);
    }
    _nameController.dispose();
    _rateController.dispose();
    for (final controller in _retainedRateControllers.values) {
      controller.dispose();
    }
    _nameFocus.dispose();
    _rateFocus.dispose();
    super.dispose();
  }

  Future<void> _loadHistoricalCurrencies() async {
    try {
      final ledger = widget.existingLedger;
      if (ledger == null) return;
      final records = await ref
          .read(databaseProvider)
          .getTransactionsForLedger(ledger.uuid, includeDeleted: true);
      if (!mounted) return;
      setState(() {
        _historyCurrencyError = null;
        _loadingHistoricalCurrencies = false;
        for (final record in records) {
          final code = record.currencyCode.trim().toUpperCase();
          if (code != 'CNY' &&
              RegExp(r'^[A-Z][A-Z0-9]{2,15}$').hasMatch(code)) {
            _retainedRateControllers.putIfAbsent(
              code,
              () => TextEditingController(
                text: code == _baseCurrencyCode ? _rateController.text : '',
              ),
            );
          }
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loadingHistoricalCurrencies = false;
          _historyCurrencyError = '读取历史币种失败，请重试后保存';
        });
      }
    }
  }

  Future<void> _pickAdditionalCurrency() async {
    final choices = supportedCurrencyCodes
        .where(
          (code) =>
              code != 'CNY' &&
              code != _baseCurrencyCode &&
              !_retainedRateControllers.containsKey(code),
        )
        .toList();
    if (choices.isEmpty) {
      AppNotice.info(context, '16 种常用币种都已添加');
      return;
    }
    final choice = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => _AddCurrencySheet(
        currencies: choices,
        existing: _retainedRateControllers.keys.toList(),
      ),
    );
    if (choice == null || !mounted) return;
    setState(() {
      _retainedRateControllers[choice] = TextEditingController();
      _referenceNotice = null;
    });
  }

  void _removeRetainedCurrency(String code) {
    final controller = _retainedRateControllers.remove(code);
    controller?.dispose();
    _retainedRateErrors.remove(code);
    setState(() => _referenceNotice = null);
  }

  Future<void> _fetchReferenceRates() async {
    if (_referenceLoading) return;
    final token = ref.read(authTokenProvider).value;
    if (token == null || !token.isValid) {
      setState(() => _referenceNotice = '联网登录后可获取参考汇率');
      return;
    }
    setState(() {
      _referenceLoading = true;
      _referenceNotice = null;
    });
    try {
      final reference = await ref
          .read(apiClientProvider)
          .get<CurrencyReference>(
            '/api/currency-rates/reference',
            fromJson: CurrencyReference.fromJson,
          );
      if (!mounted) return;
      setState(() {
        final baseRate = reference.ratesToCny[_baseCurrencyCode];
        if (_baseCurrencyCode != 'CNY' && baseRate != null) {
          _rateIsInverse = false;
          _rateController.text = _formatRateInput(baseRate);
          _rateError = null;
        }
        for (final entry in _retainedRateControllers.entries) {
          final rate = reference.ratesToCny[entry.key];
          if (rate != null) {
            entry.value.text = _formatRateInput(rate);
            _retainedRateErrors.remove(entry.key);
          }
        }
        final local = reference.updatedAt?.toLocal();
        final time = local == null
            ? ''
            : ' · ${local.month}/${local.day} ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
        _referenceNotice =
            '${reference.stale ? '最近缓存' : '参考牌价'}${reference.source.isEmpty ? '' : '（${reference.source}）'}$time · 可手动修改';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _referenceNotice = FriendlyError.message(
          error,
          fallback: '参考汇率获取失败，请手动填写',
        );
      });
    } finally {
      if (mounted) setState(() => _referenceLoading = false);
    }
  }

  double? _normalizedCurrentRate() {
    if (_baseCurrencyCode == 'CNY') return 1;
    final entered = _validEnteredRate(_rateController.text);
    if (entered == null) return null;
    return _roundedRate(_rateIsInverse ? 1 / entered : entered);
  }

  double? _roundedRate(double? rate) {
    if (rate == null || !rate.isFinite || rate < 0.00000001 || rate >= 1e10) {
      return null;
    }
    final rounded = double.parse(rate.toStringAsFixed(8));
    return rounded >= 0.00000001 && rounded < 1e10 ? rounded : null;
  }

  void _changeCurrency(String? value) {
    if (value == null || value == _baseCurrencyCode) return;
    final oldRate = _normalizedCurrentRate();
    if (_baseCurrencyCode != 'CNY' &&
        (oldRate != null ||
            _retainedRateControllers.containsKey(_baseCurrencyCode))) {
      final oldController = _retainedRateControllers.putIfAbsent(
        _baseCurrencyCode,
        () => TextEditingController(),
      );
      oldController.text = oldRate == null ? '' : _formatRateInput(oldRate);
    }
    setState(() {
      _baseCurrencyCode = value;
      _rateError = null;
      _rateIsInverse = false;
      _rateController.text = value == 'CNY'
          ? '1'
          : _retainedRateControllers[value]?.text ?? '';
    });
  }

  String _formatRateInput(double? rate) {
    final value = rate ?? 1.0;
    if (value == value.roundToDouble()) {
      return value.toStringAsFixed(0);
    }
    return value.toString();
  }

  void _changeRateDirection(bool inverse) {
    if (_rateIsInverse == inverse) return;
    final entered = _validEnteredRate(_rateController.text);
    setState(() {
      _rateIsInverse = inverse;
      if (entered != null) {
        _rateController.text = _formatRateInput(1 / entered);
      }
    });
  }

  Future<void> _addNewPerson() async {
    if (_isDraftPeopleMode || widget.existingLedger != null) {
      final result = await showDialog<Person>(
        context: context,
        builder: (context) => const PersonEditDialog(),
      );
      if (result == null || !mounted) return;
      if (!_validateDraftPersonName(result)) return;
      setState(() {
        _draftPeople.add(result);
        _selectedPersonIds.add(result.uuid);
      });
      return;
    }

    final ledgerUuid = _personLedgerUuid;
    final result = await showDialog<Person>(
      context: context,
      builder: (context) => const PersonEditDialog(),
    );

    if (result != null && mounted) {
      try {
        await ref
            .read(
              personProvider(
                includeDeleted: false,
                ledgerUuid: ledgerUuid,
              ).notifier,
            )
            .addOrUpdatePerson(result);

        setState(() {
          _selectedPersonIds.add(result.uuid);
        });
      } catch (e) {
        _showWriteError(e);
      }
    }
  }

  Future<void> _editPerson(Person person) async {
    if (_isDraftPerson(person)) {
      final result = await showDialog<Person>(
        context: context,
        builder: (context) => PersonEditDialog(person: person),
      );
      if (result == null || !mounted) return;
      if (!_validateDraftPersonName(result, currentUuid: person.uuid)) return;
      setState(() {
        final index = _draftPeople.indexWhere(
          (item) => item.uuid == person.uuid,
        );
        if (index != -1) {
          _draftPeople[index] = result;
        }
      });
      return;
    }

    final ledgerUuid = _personLedgerUuid;
    final result = await showDialog<Person>(
      context: context,
      builder: (context) => PersonEditDialog(person: person),
    );

    if (result != null && mounted) {
      try {
        await ref
            .read(
              personProvider(
                includeDeleted: false,
                ledgerUuid: ledgerUuid,
              ).notifier,
            )
            .addOrUpdatePerson(result);
      } catch (e) {
        _showWriteError(e);
      }
    }
  }

  Future<void> _deletePerson(Person person) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除人员'),
        content: Text('确定要删除 ${person.name} 吗？\n\n已有流水中的历史记录会保留，但新记账时不再显示该人员。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          AppButton.destructive(
            label: '删除',
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      if (_isDraftPerson(person)) {
        setState(() {
          _draftPeople.removeWhere((item) => item.uuid == person.uuid);
          _selectedPersonIds.remove(person.uuid);
        });
        return;
      }

      try {
        await ref
            .read(
              personProvider(
                includeDeleted: false,
                ledgerUuid: _personLedgerUuid,
              ).notifier,
            )
            .deletePerson(person.uuid);
        setState(() {
          _selectedPersonIds.remove(person.uuid);
        });
      } catch (e) {
        _showWriteError(e);
      }
    }
  }

  String? get _personLedgerUuid => widget.existingLedger?.uuid;

  bool get _isDraftPeopleMode {
    final token = ref.read(authTokenProvider).value;
    return widget.existingLedger == null && token != null && token.isValid;
  }

  bool _validateDraftPersonName(Person person, {String? currentUuid}) {
    final name = person.name.trim();
    final exists = [
      ..._latestPeoplePool,
      ..._draftPeople,
    ].any((item) => item.uuid != currentUuid && item.name.trim() == name);
    if (!exists) return true;
    AppNotice.error(context, '手动人员名称不能重复');
    return false;
  }

  bool _isDraftPerson(Person person) {
    return _draftPeople.any((item) => item.uuid == person.uuid);
  }

  void _showWriteError(Object error) {
    if (!mounted) return;
    AppNotice.error(
      context,
      FriendlyError.message(error, fallback: '操作失败，请稍后重试。'),
    );
  }

  void _showPersonOptions(Person person) {
    if (person.uuid == _draftSelfPersonUuid || _isLocalSelfPerson(person)) {
      AppNotice.info(context, '请在“我的”页面编辑本人资料');
      return;
    }

    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit),
              title: const Text('编辑'),
              onTap: () {
                Navigator.pop(context);
                _editPerson(person);
              },
            ),
            ListTile(
              leading: Icon(
                Icons.delete,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(
                '删除',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              onTap: () {
                Navigator.pop(context);
                _deletePerson(person);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final canSubmit =
        _nameController.text.trim().isNotEmpty &&
        !_loadingHistoricalCurrencies &&
        _historyCurrencyError == null;
    final viewportHeight = MediaQuery.sizeOf(context).height;
    final sheetHeight = _stableSheetHeight(
      viewportHeight: viewportHeight,
      bottomInset: bottomInset,
    );
    final token = ref.watch(authTokenProvider).value;
    final isCloudMode = token != null && token.isValid;
    final personLedgerUuid = isCloudMode ? widget.existingLedger?.uuid : null;
    final isDraftPeopleMode = isCloudMode && widget.existingLedger == null;
    final canManagePeople =
        !isCloudMode || personLedgerUuid != null || isDraftPeopleMode;
    final localProfileAsync = ref.watch(localProfileProvider);
    final localProfile = localProfileAsync.value;
    final currentUser = ref.watch(currentUserProvider).value;
    final effectiveSelectedPersonIds = _effectiveSelectedPersonIds(
      isDraftPeopleMode,
    );
    final selectedPeopleCount = effectiveSelectedPersonIds.length;
    final peopleAsyncValue = canManagePeople && !isDraftPeopleMode
        ? ref.watch(
            personProvider(includeDeleted: false, ledgerUuid: personLedgerUuid),
          )
        : null;

    return Padding(
      padding: EdgeInsets.only(
        left: AppSpace.lg,
        right: AppSpace.lg,
        top: AppSpace.sm,
        bottom: bottomInset + AppSpace.lg,
      ),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: sheetHeight),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SheetHeader(isEditing: widget.existingLedger != null),
              const SizedBox(height: 16),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppSectionCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            AppSectionHeader(
                              title: '基础信息',
                              trailing: Icon(
                                Icons.tune_rounded,
                                size: 18,
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _nameController,
                              focusNode: _nameFocus,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: '账本名称',
                                hintText: '例如：家庭日常、旅行基金',
                                prefixIcon: Icon(
                                  Icons.drive_file_rename_outline,
                                ),
                              ),
                              onChanged: (_) => setState(() {}),
                            ),
                            const SizedBox(height: 12),
                            _CurrencyRateFields(
                              baseCurrencyCode: _baseCurrencyCode,
                              rateController: _rateController,
                              rateFocus: _rateFocus,
                              rateFieldKey: _rateFieldKey,
                              rateError: _rateError,
                              rateIsInverse: _rateIsInverse,
                              onDirectionChanged: _changeRateDirection,
                              onRateChanged: (_) =>
                                  setState(() => _rateError = null),
                              onCurrencyChanged: _changeCurrency,
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                OutlinedButton.icon(
                                  key: const ValueKey('ledger-reference-rate'),
                                  onPressed: _referenceLoading
                                      ? null
                                      : _fetchReferenceRates,
                                  icon: _referenceLoading
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.currency_exchange_rounded,
                                        ),
                                  label: Text(
                                    _referenceLoading ? '获取中…' : '获取参考汇率',
                                  ),
                                ),
                                TextButton.icon(
                                  key: const ValueKey('ledger-add-currency'),
                                  onPressed: _pickAdditionalCurrency,
                                  icon: const Icon(Icons.add_rounded, size: 18),
                                  label: const Text('添加常用币种'),
                                ),
                              ],
                            ),
                            if (_referenceNotice != null)
                              Padding(
                                padding: const EdgeInsets.only(
                                  top: AppSpace.sm - AppSpace.xxs,
                                ),
                                child: Text(
                                  _referenceNotice!,
                                  key: const ValueKey('ledger-reference-note'),
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: _referenceNotice!.contains('失败')
                                            ? Theme.of(
                                                context,
                                              ).colorScheme.error
                                            : Theme.of(
                                                context,
                                              ).colorScheme.onSurfaceVariant,
                                      ),
                                ),
                              ),
                            if (widget.existingLedger != null) ...[
                              const SizedBox(height: 12),
                              Text(
                                '手动汇率变更会重算全部历史统计与结算',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                            if (widget.existingLedger == null &&
                                isCloudMode) ...[
                              const SizedBox(height: 14),
                              _SyncToCloudSwitch(
                                value: _syncToCloud,
                                onChanged: (value) =>
                                    setState(() => _syncToCloud = value),
                              ),
                            ],
                            for (final entry
                                in _retainedRateControllers.entries)
                              if (entry.key != _baseCurrencyCode) ...[
                                const SizedBox(height: 12),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        key: ValueKey(
                                          'ledger-retained-rate-${entry.key}',
                                        ),
                                        controller: entry.value,
                                        keyboardType:
                                            const TextInputType.numberWithOptions(
                                              decimal: true,
                                            ),
                                        decoration: InputDecoration(
                                          labelText: '${entry.key} 对 CNY 汇率',
                                          prefixText: '1 ${entry.key} = ',
                                          suffixText: 'CNY',
                                          errorText:
                                              _retainedRateErrors[entry.key],
                                        ),
                                        onChanged: (_) => setState(
                                          () => _retainedRateErrors.remove(
                                            entry.key,
                                          ),
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      key: ValueKey(
                                        'ledger-remove-rate-${entry.key}',
                                      ),
                                      tooltip: '移除 ${entry.key}',
                                      onPressed: () =>
                                          _removeRetainedCurrency(entry.key),
                                      icon: const Icon(
                                        Icons.remove_circle_outline_rounded,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            if (_historyCurrencyError != null) ...[
                              Text(
                                _historyCurrencyError!,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                              TextButton(
                                onPressed: _loadHistoricalCurrencies,
                                child: const Text('重试'),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      AppSectionCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            AppSectionHeader(
                              title: '账本人员',
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _CountPill(count: selectedPeopleCount),
                                  const SizedBox(width: 8),
                                  IconButton.filledTonal(
                                    tooltip: '新增人员',
                                    onPressed: canManagePeople
                                        ? _addNewPerson
                                        : null,
                                    icon: const Icon(
                                      Icons.person_add_alt_1_rounded,
                                      size: 18,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            if (isDraftPeopleMode)
                              _DraftPeopleSelector(
                                people: [
                                  _buildDraftSelfPerson(
                                    localProfile,
                                    currentUser,
                                  ),
                                  ..._draftPeople,
                                ],
                                selectedPersonIds: effectiveSelectedPersonIds,
                                onToggle: (person, selected) {
                                  setState(() {
                                    _togglePersonSelection(person, selected);
                                  });
                                },
                                onLongPress: _showPersonOptions,
                              )
                            else if (!canManagePeople)
                              _InfoStrip(
                                icon: Icons.cloud_done_outlined,
                                text: '多端账本创建后，可再次编辑账本人员。',
                              )
                            else
                              peopleAsyncValue!.when(
                                loading: () => _draftPeople.isEmpty
                                    ? const _PeopleLoadingState()
                                    : _buildPeopleSelector(_latestPeoplePool),
                                error: (e, st) => _draftPeople.isEmpty
                                    ? _InfoStrip(
                                        icon: Icons.error_outline_rounded,
                                        text: FriendlyError.message(
                                          e,
                                          fallback: '人员加载失败，请稍后重试。',
                                        ),
                                      )
                                    : _buildPeopleSelector(_latestPeoplePool),
                                data: (peoplePool) {
                                  final visiblePeoplePool =
                                      _applyLocalProfileToLocalSelfPeople(
                                        peoplePool,
                                        localProfile,
                                        useLocalProfileSelf: !isCloudMode,
                                      );
                                  _latestPeoplePool = visiblePeoplePool;
                                  _selectDefaultSelfPerson(
                                    visiblePeoplePool,
                                    localProfile,
                                    currentUser,
                                  );

                                  return _buildPeopleSelector(
                                    visiblePeoplePool,
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              _SubmitButton(
                label: widget.existingLedger == null ? '创建账本' : '保存修改',
                submitting: _submitting,
                onPressed: canSubmit && !_submitting ? _submit : null,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;

    if (_historyCurrencyError != null) return;
    final rate = _normalizedCurrentRate();
    if (rate == null || !rate.isFinite || rate <= 0) {
      setState(() => _rateError = '请输入大于 0 的有效汇率');
      _rateFocus.requestFocus();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final fieldContext = _rateFieldKey.currentContext;
        if (mounted && fieldContext != null) {
          Scrollable.ensureVisible(fieldContext, alignment: 0.35);
        }
      });
      return;
    }

    final rates = <String, double>{'CNY': 1, _baseCurrencyCode: rate};
    _retainedRateErrors.clear();
    for (final entry in _retainedRateControllers.entries) {
      if (entry.key == _baseCurrencyCode) continue;
      final retainedRate = _roundedRate(_validEnteredRate(entry.value.text));
      if (retainedRate == null) {
        _retainedRateErrors[entry.key] = '请补充大于 0 的有效汇率';
      } else {
        rates[entry.key] = retainedRate;
      }
    }
    if (_retainedRateErrors.isNotEmpty) {
      setState(() {});
      return;
    }

    final existing = widget.existingLedger;
    if (existing != null && existing.isCloudManaged) {
      final removedIds = existing.personUuids
          .where((uuid) => !_selectedPersonIds.contains(uuid))
          .toList();
      if (removedIds.isNotEmpty) {
        final names = removedIds
            .map((uuid) {
              for (final person in _latestPeoplePool) {
                if (person.uuid == uuid) return person.name;
              }
              return '该参与人';
            })
            .join('、');
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('移除参与人？'),
            content: Text('移除参与人『$names』后不能再选其分摊，但历史流水仍会保留其名称，确认移除？'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('保留'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('确认移除'),
              ),
            ],
          ),
        );
        if (confirmed != true || !mounted) return;
      }
    }

    setState(() => _submitting = true);
    final List<Person> people;
    try {
      people = await _buildCreatePeople();
    } catch (error) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _showWriteError(error);
      return;
    }
    if (!mounted) return;
    setState(() => _submitting = false);

    Navigator.of(context).pop(
      CreateLedgerResult(
        name: name,
        baseCurrencyCode: _baseCurrencyCode,
        exchangeRateToCNY: rate,
        currencyRatesToCny: rates,
        personIds: _selectedPersonIds.toList(),
        people: people,
        includeSelf: _shouldIncludeSelfFallback,
        syncToCloud: _isDraftPeopleMode && _syncToCloud,
      ),
    );
  }

  double _stableSheetHeight({
    required double viewportHeight,
    required double bottomInset,
  }) {
    final maxHeight = viewportHeight * 0.86;
    final availableHeight = (viewportHeight - bottomInset - 24).clamp(
      280.0,
      viewportHeight,
    );
    if (availableHeight <= 520) {
      return availableHeight.toDouble();
    }
    return availableHeight.clamp(420.0, maxHeight).toDouble();
  }

  Future<List<Person>> _buildCreatePeople() async {
    if (widget.existingLedger != null) {
      return _draftPeople
          .where((person) => _selectedPersonIds.contains(person.uuid))
          .toList();
    }
    if (!_isDraftPeopleMode) {
      return _selectedLocalSelfPeopleToSave();
    }

    final selectedPeople = _draftPeople
        .where((person) => _selectedPersonIds.contains(person.uuid))
        .toList();
    if (_draftSelfDeselected) {
      return selectedPeople;
    }

    final profile = await ref.read(localProfileProvider.future);
    final currentUser = ref.read(currentUserProvider).value;
    final accountUuid = await ref.read(tokenStoreProvider).readAccountUuid();
    return [
      Person()
        ..uuid = 'self-${DateTime.now().microsecondsSinceEpoch}'
        ..isLocalSelf = true
        ..name = _effectiveSelfName(profile, currentUser)
        ..avatar = _effectiveSelfAvatar(profile, currentUser)
        ..linkedUserUuid = currentUser?.uuid ?? accountUuid,
      ...selectedPeople,
    ];
  }

  List<Person> _mergeVisiblePeople(List<Person> peoplePool) {
    return {
      for (final person in peoplePool) person.uuid: person,
      for (final person in _draftPeople) person.uuid: person,
    }.values.toList();
  }

  Widget _buildPeopleSelector(List<Person> peoplePool) {
    return _PeopleSelector(
      people: _mergeVisiblePeople(peoplePool),
      selectedPersonIds: _selectedPersonIds,
      onToggle: (person, selected) {
        setState(() {
          _togglePersonSelection(person, selected);
        });
      },
      onLongPress: _showPersonOptions,
    );
  }

  bool get _shouldIncludeSelfFallback {
    if (widget.existingLedger != null) {
      return false;
    }
    if (_isDraftPeopleMode) {
      return !_draftSelfDeselected;
    }
    return false;
  }

  Set<String> _effectiveSelectedPersonIds(bool isDraftPeopleMode) {
    if (!isDraftPeopleMode || widget.existingLedger != null) {
      return _selectedPersonIds;
    }
    if (_draftSelfDeselected) {
      return _selectedPersonIds;
    }
    return {_draftSelfPersonUuid, ..._selectedPersonIds};
  }

  Person _buildDraftSelfPerson(LocalProfile? profile, AuthUser? user) {
    return Person()
      ..uuid = _draftSelfPersonUuid
      ..isLocalSelf = true
      ..name = _effectiveSelfName(profile, user)
      ..avatar = _effectiveSelfAvatar(profile, user)
      ..linkedUserUuid = user?.uuid;
  }

  Future<List<Person>> _selectedLocalSelfPeopleToSave() async {
    final selectedSelfPeople = _latestPeoplePool
        .where(
          (person) =>
              _selectedPersonIds.contains(person.uuid) &&
              _isLocalSelfPerson(person),
        )
        .toList();
    final selectedSelfUuid = _selectedPersonIds
        .where(_isLocalSelfUuid)
        .firstOrNull;
    if (selectedSelfPeople.isEmpty && selectedSelfUuid == null) return const [];

    final profile = await ref.read(localProfileProvider.future);
    if (selectedSelfPeople.isEmpty) {
      return [
        Person()
          ..uuid = selectedSelfUuid!
          ..isLocalSelf = true
          ..name = profile.normalizedNickname
          ..avatar = profile.personAvatar,
      ];
    }

    return selectedSelfPeople
        .map((person) => _copyWithLocalProfile(person, profile))
        .toList();
  }

  List<Person> _applyLocalProfileToLocalSelfPeople(
    List<Person> people,
    LocalProfile? profile, {
    required bool useLocalProfileSelf,
  }) {
    if (!useLocalProfileSelf) {
      return people;
    }

    final effectiveProfile = profile ?? LocalProfile.defaultProfile;
    return people.map((person) {
      if (!_isLocalSelfPerson(person)) {
        return person;
      }
      return _copyWithLocalProfile(person, effectiveProfile);
    }).toList();
  }

  Person _copyWithLocalProfile(Person person, LocalProfile profile) {
    return Person.copy(person)
      ..name = profile.normalizedNickname
      ..avatar = profile.personAvatar;
  }

  bool _isLocalSelfPerson(Person person) {
    return person.representsLocalSelf;
  }

  bool _isLocalSelfUuid(String uuid) {
    return uuid == 'self' || uuid == 'p1';
  }

  String _effectiveSelfName(LocalProfile? profile, AuthUser? user) {
    if (_shouldPreferAccountProfile(profile, user)) {
      return user!.nickname.trim().isEmpty
          ? LocalProfile.defaultProfile.nickname
          : user.nickname.trim();
    }
    final userNickname = user?.nickname.trim();
    return profile?.normalizedNickname ??
        (userNickname == null || userNickname.isEmpty
            ? LocalProfile.defaultProfile.nickname
            : userNickname);
  }

  String _effectiveSelfAvatar(LocalProfile? profile, AuthUser? user) {
    if (_shouldPreferAccountProfile(profile, user)) {
      final avatar = user!.avatar?.trim();
      return avatar == null || avatar.isEmpty
          ? LocalProfile.defaultProfile.personAvatar
          : avatar;
    }
    final userAvatar = user?.avatar?.trim();
    return profile?.personAvatar ??
        (userAvatar == null || userAvatar.isEmpty
            ? LocalProfile.defaultProfile.personAvatar
            : userAvatar);
  }

  bool _shouldPreferAccountProfile(LocalProfile? profile, AuthUser? user) {
    if (user == null || profile == null || profile.pendingSync) {
      return false;
    }
    return profile.normalizedNickname == LocalProfile.defaultProfile.nickname &&
        profile.avatarIcon == LocalProfile.defaultProfile.avatarIcon;
  }

  void _togglePersonSelection(Person person, bool selected) {
    if (person.uuid == _draftSelfPersonUuid) {
      _draftSelfDeselected = !selected;
      return;
    }
    if (selected) {
      _selectedPersonIds.add(person.uuid);
    } else {
      _selectedPersonIds.remove(person.uuid);
    }
  }

  void _selectDefaultSelfPerson(
    List<Person> peoplePool,
    LocalProfile? localProfile,
    AuthUser? currentUser,
  ) {
    if (widget.existingLedger != null ||
        _isDraftPeopleMode ||
        _selectedPersonIds.isNotEmpty ||
        peoplePool.isEmpty) {
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _selectedPersonIds.isNotEmpty) return;
      final self = _findSelfPerson(peoplePool, localProfile, currentUser);
      if (self == null) return;
      setState(() => _selectedPersonIds.add(self.uuid));
    });
  }

  Person? _findSelfPerson(
    List<Person> peoplePool,
    LocalProfile? localProfile,
    AuthUser? currentUser,
  ) {
    for (final person in peoplePool) {
      final isLinkedUser =
          currentUser != null && person.linkedUserUuid == currentUser.uuid;
      if (person.representsLocalSelf || isLinkedUser) {
        return person;
      }
    }
    return null;
  }
}

class _SheetHeader extends StatelessWidget {
  const _SheetHeader({required this.isEditing});

  final bool isEditing;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    isEditing ? '编辑账本' : '新建账本',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: AppTheme.headingWeight,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isEditing ? '调整名称、币种和人员' : '设置名称、币种和初始参与人',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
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
        ),
      ],
    );
  }
}

class _CountPill extends StatelessWidget {
  const _CountPill({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.sm + AppSpace.hairline,
        vertical: AppSpace.xs + AppSpace.hairline,
      ),
      decoration: BoxDecoration(
        color: colorScheme.primary.withValues(alpha: 0.1),
        borderRadius: AppBorderRadius.pill,
      ),
      child: Text(
        '$count 人',
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: colorScheme.primary,
          fontWeight: AppTheme.headingWeight,
        ),
      ),
    );
  }
}

class _DraftPeopleSelector extends StatelessWidget {
  const _DraftPeopleSelector({
    required this.people,
    required this.selectedPersonIds,
    required this.onToggle,
    required this.onLongPress,
  });

  final List<Person> people;
  final Set<String> selectedPersonIds;
  final void Function(Person person, bool selected) onToggle;
  final ValueChanged<Person> onLongPress;

  @override
  Widget build(BuildContext context) {
    if (people.isEmpty) {
      return const _InfoStrip(
        icon: Icons.touch_app_outlined,
        text: '点击右上角新增手动人员，创建账本时会一起保存。',
      );
    }

    return _PeopleSelector(
      people: people,
      selectedPersonIds: selectedPersonIds,
      onToggle: onToggle,
      onLongPress: onLongPress,
    );
  }
}

class _PeopleSelector extends StatelessWidget {
  const _PeopleSelector({
    required this.people,
    required this.selectedPersonIds,
    required this.onToggle,
    required this.onLongPress,
  });

  final List<Person> people;
  final Set<String> selectedPersonIds;
  final void Function(Person person, bool selected) onToggle;
  final ValueChanged<Person> onLongPress;

  @override
  Widget build(BuildContext context) {
    if (people.isEmpty) {
      return const _InfoStrip(
        icon: Icons.group_add_outlined,
        text: '暂无可选人员，点击右上角新增。',
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 8.0;
        final columns = constraints.maxWidth >= 360 ? 2 : 1;
        final width =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: people.map((person) {
            final selected = selectedPersonIds.contains(person.uuid);
            return SizedBox(
              width: width,
              child: _PersonSelectTile(
                person: person,
                selected: selected,
                onTap: () => onToggle(person, !selected),
                onLongPress: () => onLongPress(person),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}

class _PersonSelectTile extends StatelessWidget {
  const _PersonSelectTile({
    required this.person,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
  });

  final Person person;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: AppBorderRadius.control,
        onTap: onTap,
        onLongPress: onLongPress,
        child: AnimatedContainer(
          key: ValueKey('person-select-tile-${person.name}'),
          duration: AppMotion.fast,
          curve: AppMotion.standard,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.compactInset,
            vertical: AppSpace.sm + AppSpace.hairline,
          ),
          decoration: BoxDecoration(
            color: selected
                ? colorScheme.primary.withValues(alpha: 0.12)
                : colorScheme.surfaceContainerHigh.withValues(alpha: 0.72),
            borderRadius: AppBorderRadius.control,
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 17,
                backgroundColor: selected
                    ? colorScheme.primary.withValues(alpha: 0.12)
                    : colorScheme.surfaceContainerHigh,
                child: Text(person.avatar, style: context.text.appBarTitle),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  person.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: selected
                        ? colorScheme.primary
                        : colorScheme.onSurface,
                    fontWeight: AppTheme.headingWeight,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 21,
                color: selected ? colorScheme.primary : colorScheme.outline,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoStrip extends StatelessWidget {
  const _InfoStrip({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.md,
        vertical: AppSpace.compactInset,
      ),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: AppBorderRadius.control,
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(icon, size: 19, color: colorScheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PeopleLoadingState extends StatelessWidget {
  const _PeopleLoadingState();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      height: 52,
      alignment: Alignment.center,
      child: SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(
          strokeWidth: 2.3,
          color: colorScheme.primary,
        ),
      ),
    );
  }
}

class _SubmitButton extends StatelessWidget {
  const _SubmitButton({
    required this.label,
    required this.submitting,
    required this.onPressed,
  });

  final String label;
  final bool submitting;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return AppPressable(
      enabled: onPressed != null,
      pressedScale: 0.98,
      child: SizedBox(
        height: 52,
        child: FilledButton.icon(
          onPressed: onPressed,
          icon: submitting
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.check_rounded),
          label: Text(label),
        ),
      ),
    );
  }
}

class _SyncToCloudSwitch extends StatelessWidget {
  const _SyncToCloudSwitch({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: colorScheme.primary.withValues(alpha: 0.06),
      shape: RoundedRectangleBorder(
        borderRadius: AppBorderRadius.control,
        side: BorderSide(color: colorScheme.primary.withValues(alpha: 0.12)),
      ),
      clipBehavior: Clip.antiAlias,
      child: SwitchListTile(
        key: const ValueKey('ledger-sync-to-cloud-toggle'),
        contentPadding: const EdgeInsets.only(
          left: AppSpace.md,
          right: AppSpace.xs,
        ),
        dense: true,
        value: value,
        onChanged: onChanged,
        controlAffinity: ListTileControlAffinity.trailing,
        title: Text(
          '同步到多端',
          style: Theme.of(
            context,
          ).textTheme.labelLarge?.copyWith(fontWeight: AppTheme.headingWeight),
        ),
        subtitle: Text(
          value ? '可多端同步并邀请同行伙伴' : '仅保存在当前设备，不上传多端',
          maxLines: 2,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
        ),
      ),
    );
  }
}

class _CurrencyRateFields extends StatelessWidget {
  const _CurrencyRateFields({
    required this.baseCurrencyCode,
    required this.rateController,
    required this.rateFocus,
    required this.rateFieldKey,
    required this.rateError,
    required this.rateIsInverse,
    required this.onDirectionChanged,
    required this.onRateChanged,
    required this.onCurrencyChanged,
  });

  final String baseCurrencyCode;
  final TextEditingController rateController;
  final FocusNode rateFocus;
  final GlobalKey rateFieldKey;
  final String? rateError;
  final bool rateIsInverse;
  final ValueChanged<bool> onDirectionChanged;
  final ValueChanged<String> onRateChanged;
  final ValueChanged<String?> onCurrencyChanged;

  @override
  Widget build(BuildContext context) {
    final isCny = baseCurrencyCode == 'CNY';
    return LayoutBuilder(
      builder: (context, constraints) {
        final currencyField = DropdownButtonFormField<String>(
          key: ValueKey('ledger-currency-$baseCurrencyCode'),
          initialValue: baseCurrencyCode,
          decoration: const InputDecoration(labelText: '默认币种'),
          isExpanded: true,
          items: [
            if (!supportedCurrencyCodes.contains(baseCurrencyCode))
              DropdownMenuItem(
                value: baseCurrencyCode,
                child: Text(baseCurrencyCode),
              ),
            for (final code in supportedCurrencyCodes)
              DropdownMenuItem(
                value: code,
                child: CurrencyLabel(code: code),
              ),
          ],
          onChanged: onCurrencyChanged,
        );

        if (isCny) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              currencyField,
              const SizedBox(height: 8),
              Text(
                '人民币账本汇率固定为 1',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          );
        }

        final from = rateIsInverse ? 'CNY' : baseCurrencyCode;
        final to = rateIsInverse ? baseCurrencyCode : 'CNY';
        final entered = _validEnteredRate(rateController.text);
        final rateField = KeyedSubtree(
          key: rateFieldKey,
          child: TextField(
            key: const ValueKey('ledger-exchange-rate-input'),
            controller: rateController,
            focusNode: rateFocus,
            onChanged: onRateChanged,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: '$from 对 $to 汇率',
              prefixText: '1 $from = ',
              suffixText: to,
              errorText: rateError,
              helper: DefaultTextStyle(
                style: Theme.of(context).textTheme.bodySmall!.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                child: Text(
                  entered == null
                      ? '输入大于 0 的有效汇率后显示换算结果'
                      : _rateEquation(to, from, 1 / entered),
                ),
              ),
              errorMaxLines: 2,
            ),
          ),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            currencyField,
            const SizedBox(height: 12),
            Text('汇率填写方式', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _RateDirectionOption(
                  key: const ValueKey('rate-direction-forward'),
                  label: '$baseCurrencyCode → CNY',
                  selected: !rateIsInverse,
                  onPressed: () => onDirectionChanged(false),
                ),
                _RateDirectionOption(
                  key: const ValueKey('rate-direction-inverse'),
                  label: 'CNY → $baseCurrencyCode',
                  selected: rateIsInverse,
                  onPressed: () => onDirectionChanged(true),
                ),
              ],
            ),
            const SizedBox(height: 12),
            rateField,
          ],
        );
      },
    );
  }
}

class _RateDirectionOption extends StatelessWidget {
  const _RateDirectionOption({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      child: OutlinedButton(
        onPressed: onPressed,
        style: ButtonStyle(
          foregroundColor: WidgetStatePropertyAll(
            selected ? colors.primary : colors.onSurfaceVariant,
          ),
          backgroundColor: WidgetStatePropertyAll(
            selected ? colors.primaryContainer : colors.surfaceContainerLowest,
          ),
          side: const WidgetStatePropertyAll(BorderSide.none),
          minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(
              horizontal: AppSpace.lg,
              vertical: AppSpace.md,
            ),
          ),
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: AppBorderRadius.control),
          ),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          softWrap: true,
          overflow: TextOverflow.visible,
          style: const TextStyle(height: 1.4),
        ),
      ),
    );
  }
}

class _AddCurrencySheet extends StatefulWidget {
  const _AddCurrencySheet({required this.currencies, required this.existing});

  final List<String> currencies;
  final List<String> existing;

  @override
  State<_AddCurrencySheet> createState() => _AddCurrencySheetState();
}

class _AddCurrencySheetState extends State<_AddCurrencySheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final choices = widget.currencies
        .where(
          (code) => currencyDisplayLabel(
            code,
          ).toLowerCase().contains(_query.trim().toLowerCase()),
        )
        .toList();
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpace.xl - AppSpace.xs,
        0,
        AppSpace.xl - AppSpace.xs,
        MediaQuery.viewInsetsOf(context).bottom + AppSpace.xl - AppSpace.xs,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('添加常用币种', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            '已添加 ${widget.existing.isEmpty ? '无' : widget.existing.join('、')}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          TextField(
            autofocus: true,
            decoration: const InputDecoration(
              labelText: '搜索币种',
              hintText: '名称、代码或符号',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (value) => setState(() => _query = value),
          ),
          const SizedBox(height: 8),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final code in choices)
                  ListTile(
                    leading: CurrencyFlag(code: code),
                    title: Text(currencyDisplayLabel(code)),
                    trailing: const Icon(Icons.add_rounded),
                    onTap: () => Navigator.pop(context, code),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
