import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:simon_ledger_flutter/core/theme/app_tokens.dart';
import 'package:simon_ledger_flutter/core/widgets/app_ai_processing_overlay.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/models/ai_draft.dart';
import '../../../../core/models/ledger.dart';
import '../../../../core/models/money.dart';
import '../../../../core/models/person.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/friendly_error.dart';
import '../../../../core/preferences/transaction_category_preference.dart';
import '../../../../core/repositories/ai_bookkeeping_repository.dart';
import '../../../../core/services/ai_draft_queue.dart';
import '../../../../core/services/ai_draft_readiness.dart';
import '../../../../core/services/ai_draft_identity_mapper.dart';
import '../../../../core/services/ai_audio_recorder.dart';
import '../../../../core/services/ai_receipt_image.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_components.dart';
import 'ai_draft_overview.dart';
import 'ai_draft_review.dart';
import 'ai_draft_summary.dart';
import '../../../../core/widgets/app_inputs.dart';

bool isAiBookkeepingEligible(Ledger ledger, bool signedIn) =>
    signedIn && ledger.isCloudManaged && ledger.canRecordTransactions;

String currentAiTimeZone() {
  final offset = DateTime.now().timeZoneOffset;
  final sign = offset.isNegative ? '-' : '+';
  final minutes = offset.inMinutes.abs();
  return '$sign${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';
}

String aiBookkeepingErrorMessage(Object error, {String fallback = '操作失败'}) {
  if (error is ApiException &&
      error.code == 403001 &&
      error.message.contains('次数')) {
    return '今日 AI 记账次数已用完';
  }
  return FriendlyError.message(error, fallback: fallback);
}

class AiBookkeepingFlow extends StatefulWidget {
  const AiBookkeepingFlow({
    super.key,
    required this.ledger,
    required this.people,
    required this.queue,
    required this.repository,
    required this.onSave,
    this.canParse = true,
    this.canTranscribe = false,
    this.canParseImage = false,
    this.draftSchemaVersion = 1,
    this.remainingParse = 0,
    this.remainingTranscribe = 0,
    this.remainingImage = 0,
    this.dailyLimit = 0,
    this.imageDailyLimit = 0,
    this.recorder,
    this.imagePicker,
    this.onCreatePerson,
  });

  final Ledger ledger;
  final List<Person> people;
  final AiDraftQueue queue;
  final AiBookkeepingRepository repository;
  final Future<void> Function(AiDraftItem item, AiDraft draft) onSave;
  final bool canParse;
  final bool canTranscribe;
  final bool canParseImage;
  final int draftSchemaVersion;
  final int remainingParse;
  final int remainingTranscribe;
  final int remainingImage;
  final int dailyLimit;
  final int imageDailyLimit;
  final AiAudioRecorder? recorder;
  final AiReceiptImagePicker? imagePicker;
  final Future<Person?> Function(String name)? onCreatePerson;

  @override
  State<AiBookkeepingFlow> createState() => _AiBookkeepingFlowState();
}

class _AiBookkeepingFlowState extends State<AiBookkeepingFlow> {
  final _text = TextEditingController();
  List<AiDraftItem> _items = [];
  String? _activeUuid;
  String? _detailField;
  List<String> _expenseCategories =
      TransactionCategoryPreference.defaultExpenseCategories;
  List<String> _incomeCategories =
      TransactionCategoryPreference.defaultIncomeCategories;
  final Set<String> _saveFailedUuids = {};
  final Set<String> _editFailedUuids = {};
  final Map<String, int> _editRevisionByUuid = {};
  bool _busy = false;
  bool _parsing = false;
  bool _loaded = false;
  bool _restoreFailed = false;
  String? _error;
  late final AiAudioRecorder _recorder;
  bool _recording = false;
  bool _voiceBusy = false;
  bool _receiptBusy = false;
  bool _minorityLanguage = false;
  int _recordingSeconds = 0;
  String? _recordingHint;
  Uint8List? _retryAudio;
  late int _remainingParse;
  late int _remainingTranscribe;
  late int _remainingImage;
  final List<Person> _createdPeople = [];
  Timer? _recordingTicker;
  Future<void> _pendingEdit = Future<void>.value();
  Future<void> _pendingInput = Future<void>.value();
  bool _inputSaveFailed = false;
  int _inputRevision = 0;
  bool _closing = false;
  bool _allowPop = false;

  AiDraftItem? get _activeItem {
    if (_items.isEmpty) return null;
    return _items.where((item) => item.uuid == _activeUuid).firstOrNull ??
        _items.first;
  }

  @override
  void initState() {
    super.initState();
    _recorder = widget.recorder ?? AiAudioRecorder();
    _remainingParse = widget.remainingParse;
    _remainingTranscribe = widget.remainingTranscribe;
    _remainingImage = widget.remainingImage;
    _loadMinorityLanguage();
    _restore();
  }

  Future<void> _loadMinorityLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _minorityLanguage =
          prefs.getBool('ai_bookkeeping_ocr_minority_language') ?? false;
    });
  }

  Future<void> _setMinorityLanguage(bool value) async {
    setState(() => _minorityLanguage = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('ai_bookkeeping_ocr_minority_language', value);
  }

  Future<void> _showMinorityLanguageInfo() async {
    await showDialog<void>(
      context: context,
      builder: (context) => AppAlertDialog(
        title: const Text('小众语言识别'),
        content: const Text(
          '默认只识别中文和英文。勾选后启用腾讯云多语种 OCR，支持泰语、越南语、印尼语、马来语、高棉语、老挝语、他加禄语、俄语、阿拉伯语、印地语等 100+ 语种。\n\n'
          '多语种识别会增加识别耗时，建议只在小票包含这些语言时勾选。',
        ),
        actions: [
          AppButton.text(label: '知道了', onPressed: () => Navigator.pop(context)),
        ],
      ),
    );
  }

  Future<void> _restore() async {
    setState(() {
      _restoreFailed = false;
      _error = null;
    });
    try {
      final text = await widget.queue.readInput(widget.ledger.uuid);
      final items = await widget.queue.load(widget.ledger.uuid);
      final categories = await TransactionCategoryPreference.read();
      final restored = <AiDraftItem>[];
      for (final item in items) {
        final draft = normalizeAiDraftPeople(item.draft, _activePeople);
        if (jsonEncode(draft.toJson()) != jsonEncode(item.draft.toJson())) {
          await widget.queue.update(
            widget.ledger.uuid,
            item.uuid,
            draft,
            amountInput: item.amountInput,
          );
        }
        restored.add(item.withDraft(draft));
      }
      if (!mounted) return;
      _text.text = text;
      setState(() {
        _items = restored;
        _activeUuid = restored.firstOrNull?.uuid;
        _expenseCategories = categories.expense;
        _incomeCategories = categories.income;
        _loaded = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _restoreFailed = true;
        _error = '草稿恢复失败，请重试；原草稿未删除';
      });
    }
  }

  List<Person> get _activePeople {
    final ledgerPeople = widget.people.where(
      (person) =>
          !person.isDeleted && widget.ledger.personUuids.contains(person.uuid),
    );
    final createdPeople = _createdPeople.where((person) => !person.isDeleted);
    return {
      for (final person in [...ledgerPeople, ...createdPeople])
        person.uuid: person,
    }.values.toList();
  }

  Future<bool> _confirmDisclosure() async {
    final prefs = await SharedPreferences.getInstance();
    final key =
        'ai_bookkeeping_disclosure.v2.${widget.queue.scope.storageKey}.text';
    if (prefs.getBool(key) == true) return true;
    if (!mounted) return false;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AppAlertDialog(
        title: const Text('使用 AI 记账'),
        content: const Text(
          '你的记账描述、当前账本人员姓名和现有分类名称会发送给第三方 AI 服务解析。系统只生成草稿；请核对金额、人员和分类后逐笔确认。',
        ),
        actions: [
          AppButton.text(
            label: '取消',
            onPressed: () => Navigator.pop(context, false),
          ),
          AppButton.primary(
            label: '同意并继续',
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (accepted != true) return false;
    await prefs.setBool(key, true);
    return true;
  }

  Future<bool> _confirmImageDisclosure() async {
    final prefs = await SharedPreferences.getInstance();
    final key =
        'ai_bookkeeping_disclosure.v2.${widget.queue.scope.storageKey}.image';
    if (prefs.getBool(key) == true) return true;
    if (!mounted) return false;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AppAlertDialog(
        title: const Text('识别小票图片'),
        content: const Text(
          '小票图片会发送给第三方 OCR 服务提取文字，再交给 AI 解析。默认识别中文和英文；小票含泰语等其他语言时，请先勾选「小众语言」。图片仅用于本次识别，不保存到服务器。识别结果只生成草稿，请核对金额、币种、人员和分类后确认。',
        ),
        actions: [
          AppButton.text(
            label: '取消',
            onPressed: () => Navigator.pop(context, false),
          ),
          AppButton.primary(
            label: '同意并继续',
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (accepted != true) return false;
    await prefs.setBool(key, true);
    return true;
  }

  Future<void> _pickReceipt(AiReceiptImageSource source) async {
    if (_busy ||
        _voiceBusy ||
        _receiptBusy ||
        _recording ||
        !widget.canParseImage) {
      return;
    }
    if (!await _confirmImageDisclosure()) return;
    if (!mounted) return;
    setState(() {
      _receiptBusy = true;
      _error = null;
    });
    Uint8List? prepared;
    try {
      final picker = widget.imagePicker ?? PlatformAiReceiptImagePicker();
      final raw = await picker.pick(source);
      if (raw == null) return;
      prepared = prepareAiReceiptImage(raw);
      raw.fillRange(0, raw.length, 0);
      final categories = await TransactionCategoryPreference.read();
      final drafts = await widget.repository.parseImage(
        widget.ledger.remoteSyncUuid,
        prepared,
        currentAiTimeZone(),
        expenseCategories: categories.expense,
        incomeCategories: categories.income,
        minorityLanguages: _minorityLanguage,
      );
      final items = await widget.queue.add(
        widget.ledger.uuid,
        drafts
            .map((draft) => normalizeAiDraftPeople(draft, _activePeople))
            .toList(),
      );
      if (!mounted) return;
      setState(() {
        _items = items;
        _activeUuid = items.firstOrNull?.uuid;
        _detailField = null;
        _expenseCategories = categories.expense;
        _incomeCategories = categories.income;
        _remainingImage = _remainingImage > 0 ? _remainingImage - 1 : 0;
      });
      AppNotice.success(context, '已识别 ${items.length} 笔待复核草稿');
    } on AiReceiptImageException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error =
              '${aiBookkeepingErrorMessage(error, fallback: '小票识别失败')}；图片未保存',
        );
      }
    } finally {
      prepared?.fillRange(0, prepared.length, 0);
      if (mounted) setState(() => _receiptBusy = false);
    }
  }

  Future<void> _startRecording() async {
    if (_busy ||
        _voiceBusy ||
        _receiptBusy ||
        _recording ||
        !widget.canTranscribe) {
      return;
    }
    _clearRetryAudio();
    try {
      final allowed = await _recorder.start(
        onAutoStop: (bytes) {
          if (!mounted) {
            bytes.fillRange(0, bytes.length, 0);
            return;
          }
          _stopRecordingTicker();
          setState(() => _recording = false);
          unawaited(_upload(bytes));
        },
        onAutoStopError: () {
          _stopRecordingTicker();
          if (mounted) {
            setState(() {
              _recording = false;
              _recordingHint = null;
              _error = '录音结束失败，可继续使用文字输入';
            });
          }
        },
      );
      if (!mounted) return;
      setState(() {
        _recording = allowed;
        _recordingSeconds = 0;
        _recordingHint = null;
        _error = allowed ? null : '未获得麦克风权限，可继续使用文字输入';
      });
      if (allowed) {
        _recordingTicker = Timer.periodic(const Duration(seconds: 1), (_) {
          if (!mounted || !_recording) return;
          final seconds = _recordingSeconds + 1;
          setState(() {
            _recordingSeconds = seconds;
            if (seconds >= 50 && _recordingHint == null) {
              _recordingHint = '录音将在 10 秒后自动结束，可提前点“结束录音并转写”。';
            }
          });
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = '无法开始录音，可继续使用文字输入');
    }
  }

  Future<void> _stopAndTranscribe() async {
    if (!_recording || _voiceBusy) return;
    _stopRecordingTicker();
    try {
      final bytes = await _recorder.stop();
      if (mounted) {
        setState(() {
          _recording = false;
          _recordingHint = null;
        });
      }
      await _upload(bytes);
    } catch (_) {
      if (mounted) {
        setState(() {
          _recording = false;
          _error = '录音结束失败，可继续使用文字输入';
        });
      }
    }
  }

  Future<void> _cancelRecording() async {
    if (!_recording) return;
    _stopRecordingTicker();
    try {
      final bytes = await _recorder.stop();
      bytes.fillRange(0, bytes.length, 0);
    } catch (_) {
      if (mounted) setState(() => _error = '取消录音失败，可继续使用文字输入');
    } finally {
      if (mounted) {
        setState(() {
          _recording = false;
          _recordingHint = null;
        });
      }
    }
  }

  void _stopRecordingTicker() {
    _recordingTicker?.cancel();
    _recordingTicker = null;
  }

  void _clearRetryAudio() {
    final audio = _retryAudio;
    if (audio != null) audio.fillRange(0, audio.length, 0);
    _retryAudio = null;
  }

  Future<void> _upload(Uint8List bytes) async {
    if (_voiceBusy) {
      bytes.fillRange(0, bytes.length, 0);
      return;
    }
    if (bytes.isEmpty) {
      if (mounted) setState(() => _error = '录音为空，请重试');
      return;
    }
    final previousRetry = _retryAudio;
    if (previousRetry != null && !identical(previousRetry, bytes)) {
      previousRetry.fillRange(0, previousRetry.length, 0);
      _retryAudio = null;
    }
    if (mounted) {
      setState(() {
        _voiceBusy = true;
        _error = null;
      });
    }
    var succeeded = false;
    try {
      final transcript = await widget.repository.transcribe(
        widget.ledger.remoteSyncUuid,
        bytes,
      );
      succeeded = true;
      if (!mounted) return;
      var nextText = transcript;
      final currentText = _text.text.trim();
      if (currentText.isNotEmpty && currentText != transcript.trim()) {
        final choice = await showDialog<String>(
          context: context,
          builder: (context) => AppAlertDialog(
            title: const Text('替换已有文字？'),
            content: const Text('语音已转成文字。你可以替换、追加，或保留当前输入。'),
            actions: [
              AppButton.text(
                label: '保留原文',
                onPressed: () => Navigator.pop(context, 'keep'),
              ),
              AppButton.text(
                label: '追加转写',
                onPressed: () => Navigator.pop(context, 'append'),
              ),
              AppButton.primary(
                label: '使用转写',
                onPressed: () => Navigator.pop(context, 'replace'),
              ),
            ],
          ),
        );
        if (choice == 'keep' || choice == null || !mounted) return;
        if (choice == 'append') nextText = '$currentText\n$transcript';
      }
      _text.text = nextText;
      setState(() {
        _remainingTranscribe = _remainingTranscribe > 0
            ? _remainingTranscribe - 1
            : 0;
      });
      await _persistInput(nextText);
    } catch (error) {
      if (mounted) {
        final retained = Uint8List.fromList(bytes);
        setState(() {
          _retryAudio = retained;
          _error =
              '${aiBookkeepingErrorMessage(error, fallback: '语音转写失败')}；录音已保留，可点“重试转写”';
        });
      }
    } finally {
      bytes.fillRange(0, bytes.length, 0);
      if (mounted) {
        setState(() {
          _voiceBusy = false;
          if (succeeded) _clearRetryAudio();
        });
      } else if (succeeded) {
        _clearRetryAudio();
      }
    }
  }

  Future<void> _retryTranscribe() async {
    final audio = _retryAudio;
    if (audio == null || _voiceBusy || _busy) return;
    await _upload(audio);
  }

  Future<void> _parse() async {
    if (_busy || _voiceBusy || _receiptBusy || _recording || !widget.canParse) {
      return;
    }
    final input = _text.text.trim();
    if (input.isEmpty || input.runes.length > 1000) {
      setState(() => _error = '请输入 1 到 1000 字的记账描述');
      return;
    }
    if (!await _confirmDisclosure()) return;
    setState(() {
      _busy = true;
      _parsing = true;
      _error = null;
    });
    try {
      await _persistInput(input);
      if (_inputSaveFailed) {
        if (mounted) setState(() => _error = '文字输入暂未保存，请重试生成草稿');
        return;
      }
      final categories = await TransactionCategoryPreference.read();
      if (mounted) {
        setState(() {
          _expenseCategories = categories.expense;
          _incomeCategories = categories.income;
        });
      }
      final drafts = await widget.repository.parse(
        widget.ledger.remoteSyncUuid,
        input,
        currentAiTimeZone(),
        schemaVersion: widget.draftSchemaVersion,
        expenseCategories: categories.expense,
        incomeCategories: categories.income,
      );
      final items = await widget.queue.add(
        widget.ledger.uuid,
        drafts
            .map((draft) => normalizeAiDraftPeople(draft, _activePeople))
            .toList(),
      );
      if (!mounted) return;
      _text.clear();
      setState(() {
        _items = items;
        _activeUuid = items.firstOrNull?.uuid;
        _detailField = null;
        _remainingParse = _remainingParse > 0 ? _remainingParse - 1 : 0;
      });
      try {
        await _persistInput('');
        if (_inputSaveFailed) throw StateError('输入记录清理失败');
      } catch (_) {
        if (mounted) {
          setState(() => _error = '草稿已生成，但输入记录清理失败；下次进入可能显示旧描述');
        }
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _error =
              '${aiBookkeepingErrorMessage(error, fallback: '解析失败')}；输入已保留',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _parsing = false;
        });
      }
    }
  }

  Future<void> _removeDraft(String itemUuid) {
    final removal = _pendingEdit.then(
      (_) => widget.queue.remove(widget.ledger.uuid, itemUuid),
    );
    _pendingEdit = removal.catchError((_) {});
    return removal;
  }

  Future<void> _confirm(AiDraft draft) async {
    final item = _activeItem;
    if (_busy || item == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _pendingEdit;
      if (_editFailedUuids.contains(item.uuid)) {
        throw StateError('草稿修改未保存');
      }
      if (!await widget.queue.isSaved(widget.ledger.uuid, item)) {
        await widget.onSave(item, draft);
      }
      await _removeDraft(item.uuid);
      _reportFeedback(item, 'CONFIRMED');
      final remaining = await widget.queue.load(widget.ledger.uuid);
      if (!mounted) return;
      setState(() {
        _items = remaining;
        _activeUuid = remaining.firstOrNull?.uuid;
        _detailField = null;
        _saveFailedUuids.remove(item.uuid);
      });
    } catch (error) {
      var saved = false;
      try {
        saved = await widget.queue.isSaved(widget.ledger.uuid, item);
      } catch (_) {
        // Keep the draft visible when local lookup is also unavailable.
      }
      _saveFailedUuids.add(item.uuid);
      if (mounted) {
        setState(
          () => _error = saved
              ? '流水已保存，草稿整理失败；重试会先核对已保存流水'
              : '${aiBookkeepingErrorMessage(error, fallback: '保存失败')}；草稿已保留',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _skip() async {
    if (_busy || _items.isEmpty) return;
    final skip = await showDialog<bool>(
      context: context,
      builder: (context) => AppAlertDialog(
        title: const Text('确定跳过这笔草稿？'),
        content: const Text('跳过后这笔草稿会从待确认列表移除，不会记账。'),
        actions: [
          AppButton.text(
            label: '继续复核',
            onPressed: () => Navigator.pop(context, false),
          ),
          AppButton.primary(
            label: '确定跳过',
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (skip != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await _pendingEdit;
      final item = _activeItem;
      if (item == null) return;
      if (_editFailedUuids.contains(item.uuid)) {
        throw StateError('草稿修改未保存');
      }
      await _removeDraft(item.uuid);
      _reportFeedback(item, 'SKIPPED');
      final remaining = await widget.queue.load(widget.ledger.uuid);
      if (!mounted) return;
      setState(() {
        _items = remaining;
        _activeUuid = remaining.firstOrNull?.uuid;
        _detailField = null;
        _saveFailedUuids.remove(item.uuid);
      });
    } catch (_) {
      if (mounted) setState(() => _error = '跳过失败，草稿仍保留，请重试');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<String> _blockersFor(AiDraftItem item) {
    return aiDraftBlockingFields(
      item.draft,
      activePersonIds: _activePeople.map((person) => person.uuid).toSet(),
      categories: item.draft.type == 1 ? _incomeCategories : _expenseCategories,
      supportedCurrencies: supportedCurrenciesForLedger(widget.ledger),
      today: DateTime.now(),
      amountInput: item.amountInput,
    );
  }

  List<AiDraftItem> get _readyItems => _items
      .where(
        (item) =>
            !_editFailedUuids.contains(item.uuid) && _blockersFor(item).isEmpty,
      )
      .toList();

  Future<void> _confirmAll() async {
    if (_busy || _voiceBusy || _receiptBusy || _items.isEmpty) return;
    final ready = _readyItems;
    if (ready.isEmpty) {
      setState(() => _error = '当前没有可直接确认的草稿，请先补充待确认信息');
      return;
    }
    final skipped = _items.length - ready.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AppAlertDialog(
        title: const Text('一键确认全部可用草稿'),
        content: Text(
          skipped == 0
              ? '将保存 ${ready.length} 笔流水。每笔都使用草稿生成时的操作 ID，重复提交不会重复记账。'
              : '将保存 ${ready.length} 笔流水，另有 $skipped 笔仍需补充信息会继续保留。每笔都使用草稿生成时的操作 ID，重复提交不会重复记账。',
        ),
        actions: [
          AppButton.text(
            label: '先复核',
            onPressed: () => Navigator.pop(context, false),
          ),
          AppButton.primary(
            buttonKey: const ValueKey('ai-confirm-all-dialog-confirm'),
            label: '全部确认',
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    var saved = 0;
    var failed = 0;
    try {
      await _pendingEdit;
      for (final item in ready) {
        try {
          if (_editFailedUuids.contains(item.uuid)) {
            throw StateError('草稿修改未保存');
          }
          if (!await widget.queue.isSaved(widget.ledger.uuid, item)) {
            await widget.onSave(item, item.draft);
          }
          try {
            await widget.queue.remove(widget.ledger.uuid, item.uuid);
          } catch (_) {
            if (!await widget.queue.isSaved(widget.ledger.uuid, item)) rethrow;
          }
          _reportFeedback(item, 'CONFIRMED');
          saved++;
        } catch (_) {
          failed++;
        }
      }
      final remaining = await widget.queue.load(widget.ledger.uuid);
      if (!mounted) return;
      setState(() {
        _items = remaining;
        _activeUuid = remaining.firstOrNull?.uuid;
        _detailField = null;
        _saveFailedUuids.removeWhere(
          (uuid) => !remaining.any((item) => item.uuid == uuid),
        );
      });
      if (saved > 0) {
        AppNotice.success(
          context,
          failed == 0 ? '已保存 $saved 笔流水' : '已保存 $saved 笔，$failed 笔失败并保留在草稿中',
        );
      } else {
        AppNotice.error(context, '批量确认失败，草稿已保留，请重试');
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _error =
              '${aiBookkeepingErrorMessage(error, fallback: '批量确认失败')}；草稿已保留',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Best-effort feedback report. Any failure is swallowed so it can never
  /// roll back a saved transaction, a queue removal, or the UI state.
  void _reportFeedback(AiDraftItem item, String outcome) {
    try {
      final draft = item.draft;
      final edited = draft.fieldSources.values.any(
        (value) => value == 'USER',
      );
      final aliases = draft.personMatches
          .where(
            (match) =>
                match.personUuid != null &&
                match.personUuid!.trim().isNotEmpty &&
                match.sourceName.trim().isNotEmpty &&
                (match.matchedName?.trim().isNotEmpty ?? false) &&
                match.matchedName!.trim() != match.sourceName.trim(),
          )
          .map(
            (match) => AiPersonAliasFeedback(
              sourceName: match.sourceName.trim(),
              personUuid: match.personUuid!.trim(),
              personName: match.matchedName!.trim(),
            ),
          )
          .toList(growable: false);
      unawaited(
        widget.repository
            .submitFeedback(
              widget.ledger.uuid,
              outcome: outcome,
              edited: edited,
              categoryOriginal: draft.categoryOriginalSuggestion,
              categoryFinal: draft.categorySuggestion,
              personAliases: aliases,
            )
            .catchError((_) {}),
      );
    } catch (_) {
      // Keep the draft flow unaffected when feedback reporting fails.
    }
  }

  Future<void> _requestClose() async {
    if (_closing || _busy || _voiceBusy || _receiptBusy) return;
    _closing = true;
    try {
      if (_recording) await _cancelRecording();
      await _pendingEdit;
      await _pendingInput;
      if (_editFailedUuids.isNotEmpty) {
        if (mounted) setState(() => _error = '修改暂未保存，请重试后再关闭');
        return;
      }
      if (_inputSaveFailed) {
        if (mounted) setState(() => _error = '文字输入暂未保存，请修改后重试关闭');
        return;
      }
      _clearRetryAudio();
      if (mounted) {
        setState(() => _allowPop = true);
        Navigator.of(context).pop();
      }
    } finally {
      _closing = false;
    }
  }

  void _editDraft(String itemUuid, AiDraft draft, String amountInput) {
    final index = _items.indexWhere((item) => item.uuid == itemUuid);
    if (index < 0) return;
    final item = _items[index];
    final revision = (_editRevisionByUuid[itemUuid] ?? 0) + 1;
    _editRevisionByUuid[itemUuid] = revision;
    setState(() {
      _items[index] = item.withDraft(draft, amountInput: amountInput);
      _editFailedUuids.remove(itemUuid);
    });
    _pendingEdit = _pendingEdit
        .then(
          (_) => widget.queue.update(
            widget.ledger.uuid,
            item.uuid,
            draft,
            amountInput: amountInput,
          ),
        )
        .then(
          (_) {
            if (_editRevisionByUuid[itemUuid] != revision) return;
            _editFailedUuids.remove(itemUuid);
            if (mounted) setState(() => _error = null);
          },
          onError: (Object _) {
            if (_editRevisionByUuid[itemUuid] != revision) return;
            _editFailedUuids.add(itemUuid);
            if (mounted) {
              setState(() => _error = '修改暂未保存，请重试编辑或保持页面开启');
            }
          },
        );
  }

  Future<void> _selectDraft(String uuid) async {
    if (_busy || _activeUuid == uuid) return;
    await _pendingEdit;
    if (!mounted) return;
    setState(() {
      _activeUuid = uuid;
      _detailField = null;
      _error = _editFailedUuids.contains(uuid)
          ? '修改暂未保存，请重试编辑或保持页面开启'
          : _saveFailedUuids.contains(uuid)
          ? '上次保存未完成，可核对后重试'
          : null;
    });
  }

  void _openDetail(String field) => setState(() => _detailField = field);

  void _returnToSummary() => setState(() => _detailField = null);

  Future<void> _persistInput(String value) {
    final revision = ++_inputRevision;
    _pendingInput = _pendingInput
        .then((_) => widget.queue.writeInput(widget.ledger.uuid, value))
        .then(
          (_) {
            if (revision != _inputRevision) return;
            _inputSaveFailed = false;
          },
          onError: (Object _) {
            if (revision != _inputRevision) return;
            _inputSaveFailed = true;
            if (mounted) setState(() => _error = '文字输入暂未保存，请修改后重试');
          },
        );
    return _pendingInput;
  }

  @override
  void dispose() {
    _stopRecordingTicker();
    _clearRetryAudio();
    _text.dispose();
    unawaited(_recorder.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeItem = _activeItem;
    final quotaParts = <String>[
      if (widget.canParse) '文字 $_remainingParse/${widget.dailyLimit}',
      if (widget.canTranscribe) '语音 $_remainingTranscribe/${widget.dailyLimit}',
      if (widget.canParseImage) '图片 $_remainingImage/${widget.imageDailyLimit}',
    ];
    final processing = _receiptBusy || _voiceBusy || _parsing;
    final processingTitle = _receiptBusy
        ? '正在识别小票'
        : _voiceBusy
        ? '正在转写语音'
        : '正在解析记账描述';
    final processingSubtitle = _receiptBusy
        ? '图片仅用于识别，不会保存'
        : _voiceBusy
        ? '录音仅用于转写，完成后即清除'
        : '正在整理金额、分类和参与人';
    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_requestClose());
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpace.modal,
                    AppSpace.xs,
                    AppSpace.md,
                    AppSpace.xs,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'AI 记账 · ${widget.ledger.name}',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        tooltip: '关闭 AI 记账',
                        onPressed: _busy || _voiceBusy || _receiptBusy
                            ? null
                            : _requestClose,
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                if ((widget.canParse ||
                        widget.canTranscribe ||
                        widget.canParseImage) &&
                    (widget.dailyLimit > 0 || widget.imageDailyLimit > 0))
                  Padding(
                    key: const ValueKey('ai-quota-remaining'),
                    padding: const EdgeInsets.fromLTRB(
                      AppSpace.modal,
                      0,
                      AppSpace.modal,
                      AppSpace.xsPlus,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.bolt_rounded,
                          size: 16,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: AppSpace.xsPlus),
                        Expanded(
                          child: Text(
                            '今日剩余：${quotaParts.join(' · ')}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpace.modal,
                      0,
                      AppSpace.modal,
                      AppSpace.sm,
                    ),
                    child: Text(
                      _error!,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                if (!_loaded)
                  Expanded(
                    child: Center(
                      child: _restoreFailed
                          ? AppButton.secondary(
                              onPressed: _restore,
                              label: '重试恢复草稿',
                            )
                          : const CircularProgressIndicator(),
                    ),
                  ),
                if (_loaded && activeItem != null)
                  Expanded(child: _buildDraftReview(activeItem)),
                if (_loaded && _items.isEmpty)
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(AppSpace.modal),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text('描述一笔或多笔流水，生成后逐笔复核。'),
                          const SizedBox(height: AppSpace.md),
                          AppTextField(
                            controller: _text,
                            enabled: !_busy,
                            maxLines: 4,
                            maxLength: 1000,
                            onChanged: _persistInput,
                            label: '描述要记的流水',
                            hint:
                                '例如：张三吃早餐花了20元，所有人一起坐地铁花了30泰铢，所有人吃零食花了80元，李四垫付的',
                          ),
                          const SizedBox(height: AppSpace.md),
                          if (widget.canParseImage) ...[
                            Row(
                              children: [
                                Expanded(
                                  child: AppButton.secondary(
                                    key: const ValueKey('ai-receipt-camera'),
                                    onPressed:
                                        _busy || _voiceBusy || _receiptBusy
                                        ? null
                                        : () => _pickReceipt(
                                            AiReceiptImageSource.camera,
                                          ),
                                    icon: Icons.photo_camera_outlined,
                                    label: '拍小票',
                                  ),
                                ),
                                const SizedBox(width: AppSpace.sm),
                                Expanded(
                                  child: AppButton.secondary(
                                    key: const ValueKey('ai-receipt-gallery'),
                                    onPressed:
                                        _busy || _voiceBusy || _receiptBusy
                                        ? null
                                        : () => _pickReceipt(
                                            AiReceiptImageSource.gallery,
                                          ),
                                    icon: Icons.photo_library_outlined,
                                    label: '相册选图',
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpace.sm),
                            CheckboxListTile(
                              key: const ValueKey(
                                'ai-receipt-minority-language',
                              ),
                              value: _minorityLanguage,
                              onChanged: _busy || _voiceBusy || _receiptBusy
                                  ? null
                                  : (value) =>
                                        _setMinorityLanguage(value ?? false),
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              controlAffinity: ListTileControlAffinity.leading,
                              visualDensity: VisualDensity.compact,
                              title: Row(
                                children: [
                                  const Text('小众语言'),
                                  IconButton(
                                    key: const ValueKey(
                                      'ai-receipt-minority-info',
                                    ),
                                    onPressed: _showMinorityLanguageInfo,
                                    tooltip: '查看支持的小众语言',
                                    visualDensity: VisualDensity.compact,
                                    iconSize: AppIconSize.sm,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(
                                      minWidth: AppSpace.xxl,
                                      minHeight: AppSpace.xxl,
                                    ),
                                    icon: const Icon(
                                      Icons.error_outline_rounded,
                                    ),
                                  ),
                                ],
                              ),
                              subtitle: const Text('默认中英文；勾选会增加识别耗时'),
                            ),
                            const SizedBox(height: AppSpace.md),
                          ],
                          if (widget.canTranscribe) ...[
                            if (_recording) ...[
                              Text(
                                '录音中 ${(_recordingSeconds ~/ 60).toString().padLeft(2, '0')}:${(_recordingSeconds % 60).toString().padLeft(2, '0')} / 01:00',
                              ),
                              const SizedBox(height: AppSpace.sm),
                              Row(
                                children: [
                                  Icon(
                                    Icons.mic_rounded,
                                    size: 18,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                  ),
                                  const SizedBox(width: AppSpace.sm),
                                  Expanded(
                                    child: ValueListenableBuilder<double>(
                                      valueListenable: _recorder.level,
                                      builder: (context, level, _) =>
                                          LinearProgressIndicator(
                                            key: const ValueKey(
                                              'ai-recording-level',
                                            ),
                                            value: level,
                                            minHeight: 6,
                                            borderRadius: AppBorderRadius.pill,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                              if (_recordingHint != null) ...[
                                const SizedBox(height: AppSpace.sm),
                                Text(
                                  _recordingHint!,
                                  key: const ValueKey('ai-recording-hint'),
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.tertiary,
                                      ),
                                ),
                              ],
                              const SizedBox(height: AppSpace.sm),
                              AppButton.primary(
                                onPressed: _stopAndTranscribe,
                                label: '结束录音并转写',
                                expand: true,
                              ),
                              AppButton.text(
                                onPressed: _cancelRecording,
                                label: '取消录音',
                              ),
                            ] else ...[
                              AppButton.secondary(
                                onPressed: _voiceBusy || _busy
                                    ? null
                                    : _startRecording,
                                icon: Icons.mic_none_rounded,
                                label: _voiceBusy ? '转写中' : '开始语音输入',
                                expand: true,
                              ),
                              if (_retryAudio != null) ...[
                                const SizedBox(height: AppSpace.sm),
                                AppButton.secondary(
                                  key: const ValueKey('ai-voice-retry'),
                                  onPressed: _voiceBusy || _busy
                                      ? null
                                      : _retryTranscribe,
                                  icon: Icons.replay_rounded,
                                  label: '重试转写上次录音',
                                  expand: true,
                                ),
                              ],
                            ],
                            const SizedBox(height: AppSpace.md),
                          ],
                          if (widget.canParse)
                            AppButton.primary(
                              onPressed:
                                  _busy ||
                                      _voiceBusy ||
                                      _receiptBusy ||
                                      _recording
                                  ? null
                                  : _parse,
                              label: '生成草稿',
                              loadingLabel: '解析中…',
                              loading: _busy,
                              expand: true,
                            )
                          else
                            const Text('当前未获 AI 记账授权，已保存的草稿仍可手动确认。'),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Positioned.fill(
            child: AppAiProcessingOverlay(
              key: const ValueKey('app-ai-processing-overlay'),
              visible: processing,
              title: processingTitle,
              subtitle: processingSubtitle,
            ),
          ),
        ],
      ),
    );
  }

  Future<Person?> _createPerson(String name) async {
    final callback = widget.onCreatePerson;
    if (callback == null) return null;
    final person = await callback(name);
    if (person != null && mounted) {
      setState(() {
        if (!_createdPeople.any((item) => item.uuid == person.uuid)) {
          _createdPeople.add(person);
        }
      });
    }
    return person;
  }

  Widget _buildDraftReview(AiDraftItem item) {
    final people = _activePeople;
    final overview = AiDraftOverview(
      items: _items,
      selectedUuid: item.uuid,
      ledger: widget.ledger,
      people: people,
      expenseCategories: _expenseCategories,
      incomeCategories: _incomeCategories,
      busy: _busy,
      failedUuids: {..._saveFailedUuids, ..._editFailedUuids},
      readyCount: _readyItems.length,
      onConfirmAll: _busy || _voiceBusy ? null : () => unawaited(_confirmAll()),
      onSelect: (uuid) => unawaited(_selectDraft(uuid)),
    );
    void onChanged(AiDraft draft, String amountInput) {
      _editDraft(item.uuid, draft, amountInput);
    }

    if (item.draft.schemaVersion >= 2 && _detailField == null) {
      return Column(
        children: [
          overview,
          Expanded(
            child: AiDraftSummary(
              key: ValueKey('summary-${item.uuid}'),
              item: item,
              ledger: widget.ledger,
              people: people,
              expenseCategories: _expenseCategories,
              incomeCategories: _incomeCategories,
              busy: _busy,
              onEdit: _openDetail,
              onConfirm: () => _confirm(item.draft),
              onSkip: _skip,
            ),
          ),
        ],
      );
    }
    return Column(
      children: [
        overview,
        Expanded(
          child: AiDraftReview(
            key: ValueKey('${item.uuid}:${_detailField ?? 'all'}'),
            draft: item.draft,
            ledger: widget.ledger,
            amountInput: item.amountInput,
            people: people,
            position: item.position,
            total: item.total,
            busy: _busy,
            onConfirm: _confirm,
            onSkip: _skip,
            onChanged: onChanged,
            onCreatePerson: widget.onCreatePerson == null
                ? null
                : (name) => _createPerson(name),
            initialField: item.draft.schemaVersion >= 2 ? _detailField : null,
            onBackToSummary: item.draft.schemaVersion >= 2
                ? _returnToSummary
                : null,
            onCategoriesChanged: (categories) {
              if (!mounted) return;
              setState(() {
                _expenseCategories = categories.expense;
                _incomeCategories = categories.income;
              });
            },
          ),
        ),
      ],
    );
  }
}
