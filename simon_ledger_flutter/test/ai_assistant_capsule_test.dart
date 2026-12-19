import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/database/local_data_scope.dart';
import 'package:simon_ledger_flutter/core/models/ai_draft.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';
import 'package:simon_ledger_flutter/core/network/api_client.dart';
import 'package:simon_ledger_flutter/core/network/api_exception.dart';
import 'package:simon_ledger_flutter/core/network/token_store.dart';
import 'package:simon_ledger_flutter/core/repositories/ai_bookkeeping_repository.dart';
import 'package:simon_ledger_flutter/core/services/ai_audio_recorder.dart';
import 'package:simon_ledger_flutter/core/services/ai_draft_queue.dart';
import 'package:simon_ledger_flutter/core/services/ai_receipt_image.dart';
import 'package:simon_ledger_flutter/features/transactions/presentation/widgets/ai_assistant_capsule.dart';
import 'package:simon_ledger_flutter/features/transactions/presentation/widgets/ai_assistant_camera_sheet.dart';
import 'package:simon_ledger_flutter/features/transactions/presentation/widgets/ai_assistant_voice_sheet.dart';

class _FakeRepository extends AiBookkeepingRepository {
  _FakeRepository() : super(ApiClient(tokenStore: TokenStore()));

  int transcribeCalls = 0;
  int parseCalls = 0;
  int imageCalls = 0;
  String? lastTranscript;
  bool transcribeFailure = false;
  bool parseFailure = false;

  @override
  Future<String> transcribe(String ledgerUuid, Uint8List audio) async {
    transcribeCalls++;
    if (transcribeFailure) {
      throw const ApiException(code: 503001, message: '语音识别暂不可用');
    }
    return '早餐18元';
  }

  @override
  Future<List<AiDraft>> parse(
    String ledgerUuid,
    String text,
    String zone, {
    int schemaVersion = 1,
    List<String>? expenseCategories,
    List<String>? incomeCategories,
  }) async {
    parseCalls++;
    lastTranscript = text;
    if (parseFailure) throw const ApiException(code: 503001, message: '解析失败');
    return [_draft(text)];
  }

  @override
  Future<List<AiDraft>> parseImage(
    String ledgerUuid,
    Uint8List image,
    String zone, {
    List<String>? expenseCategories,
    List<String>? incomeCategories,
    bool minorityLanguages = false,
  }) async {
    imageCalls++;
    return [_draft('小票')];
  }
}

class _FakePicker implements AiReceiptImagePicker {
  _FakePicker(this.bytes);

  final Uint8List bytes;
  int calls = 0;
  AiReceiptImageSource? lastSource;

  @override
  Future<Uint8List?> pick(AiReceiptImageSource source) async {
    calls++;
    lastSource = source;
    return Uint8List.fromList(bytes);
  }
}

class _FakeVoiceDevice implements AiRecorderDevice {
  final chunks = StreamController<Uint8List>.broadcast();
  final levels = StreamController<double>.broadcast();

  @override
  Future<bool> hasPermission() async => true;

  @override
  Future<Stream<Uint8List>> startAudioStream() async => chunks.stream;

  @override
  Stream<double> amplitudeStream(Duration interval) => levels.stream;

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {
    await chunks.close();
    await levels.close();
  }
}

AiDraft _draft(String source) => AiDraft(
      sourceText: source,
      type: 0,
      amount: 18,
      currencyCode: 'CNY',
      personUuids: const [],
      unresolvedNames: const [],
      paymentMode: 'SHARED_POOL',
      participantScope: 'SPECIFIED',
    );

class _Harness {
  _Harness({
    required this.repository,
    required this.queue,
    this.picker,
    this.recorder,
    this.canTranscribe = true,
    this.canParseImage = true,
    this.pendingCount = 0,
  });

  final _FakeRepository repository;
  final AiDraftQueue queue;
  final AiReceiptImagePicker? picker;
  final AiAudioRecorder? recorder;
  final bool canTranscribe;
  final bool canParseImage;
  final int pendingCount;
  int flowOpens = 0;

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AiAssistantCapsule(
            ledger: Ledger()
              ..uuid = 'ledger-1'
              ..name = '共享账本'
              ..baseCurrencyCode = 'CNY',
            people: const [],
            queue: queue,
            repository: repository,
            canParse: true,
            canTranscribe: canTranscribe,
            canParseImage: canParseImage,
            draftSchemaVersion: 2,
            pendingCount: pendingCount,
            bottomReserve: 140,
            recorder: recorder,
            imagePicker: picker,
            onOpenFlow: () => flowOpens++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'ai_bookkeeping_disclosure.v2.account.alice.image': true,
      'ai_bookkeeping_disclosure.v2.account.alice.text': true,
    });
  });

  AiDraftQueue newQueue() => AiDraftQueue(
        scope: const LocalDataScope.account('alice'),
        loadTransactions: (_) async => [],
      );

  testWidgets('badge shows pending count and tap opens review flow', (
    tester,
  ) async {
    final harness = _Harness(
      repository: _FakeRepository(),
      queue: newQueue(),
      pendingCount: 2,
    );
    await harness.pump(tester);

    expect(find.byKey(const ValueKey('ai-capsule-pending-badge')), findsOneWidget);
    expect(find.text('2'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('ai-capsule-pending-badge')));
    await tester.pumpAndSettle();

    expect(harness.flowOpens, 1);
  });

  testWidgets('no badge when there are no pending drafts', (tester) async {
    final harness = _Harness(
      repository: _FakeRepository(),
      queue: newQueue(),
    );
    await harness.pump(tester);

    expect(
      find.byKey(const ValueKey('ai-capsule-pending-badge')),
      findsNothing,
    );
  });

  testWidgets('camera sheet offers camera and gallery; gallery recognition opens flow', (
    tester,
  ) async {
    final picker = _FakePicker(
      Uint8List.fromList(img.encodeJpg(img.Image(width: 8, height: 8))),
    );
    final harness = _Harness(
      repository: _FakeRepository(),
      queue: newQueue(),
      picker: picker,
    );
    await harness.pump(tester);

    await tester.tap(find.byKey(const ValueKey('ai-capsule-camera-circle')));
    await tester.pumpAndSettle();

    expect(find.byType(AiAssistantCameraSheet), findsOneWidget);
    expect(
      find.byKey(const ValueKey('ai-capsule-receipt-camera')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('ai-capsule-receipt-gallery')),
      findsOneWidget,
    );

    await tester.tap(
      find.byKey(const ValueKey('ai-capsule-receipt-gallery')),
    );
    await tester.pumpAndSettle();

    expect(picker.calls, 1);
    expect(picker.lastSource, AiReceiptImageSource.gallery);
    expect(harness.repository.imageCalls, 1);
    expect(await harness.queue.load('ledger-1'), hasLength(1));
    expect(harness.flowOpens, 1);
  });

  testWidgets('camera circle is disabled without image capability', (tester) async {
    final picker = _FakePicker(
      Uint8List.fromList(img.encodeJpg(img.Image(width: 8, height: 8))),
    );
    final harness = _Harness(
      repository: _FakeRepository(),
      queue: newQueue(),
      picker: picker,
      canParseImage: false,
    );
    await harness.pump(tester);

    await tester.tap(find.byKey(const ValueKey('ai-capsule-camera-circle')));
    await tester.pumpAndSettle();

    expect(find.byType(AiAssistantCameraSheet), findsNothing);
    expect(picker.calls, 0);
    expect(harness.repository.imageCalls, 0);
  });

  testWidgets('voice press-and-hold transcribes and parses then opens flow', (
    tester,
  ) async {
    final device = _FakeVoiceDevice();
    final recorder = AiAudioRecorder(device: device);
    final harness = _Harness(
      repository: _FakeRepository(),
      queue: newQueue(),
      recorder: recorder,
    );
    await harness.pump(tester);

    await tester.tap(find.byKey(const ValueKey('ai-capsule-mic-circle')));
    await tester.pumpAndSettle();

    expect(find.byType(AiAssistantVoiceSheet), findsOneWidget);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('ai-capsule-voice-button'))),
    );
    await tester.pump(const Duration(milliseconds: 100));
    device.chunks.add(Uint8List.fromList([1, 2, 3, 4]));
    await tester.pump();
    expect(
      find.byKey(const ValueKey('ai-capsule-voice-level')),
      findsOneWidget,
    );
    await gesture.up();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pumpAndSettle();

    expect(harness.repository.transcribeCalls, 1);
    expect(harness.repository.parseCalls, 1);
    expect(await harness.queue.load('ledger-1'), hasLength(1));
    expect(harness.flowOpens, 1);
  });

  testWidgets('voice up-swipe cancels without transcribing', (tester) async {
    final recorder = AiAudioRecorder(device: _FakeVoiceDevice());
    final harness = _Harness(
      repository: _FakeRepository(),
      queue: newQueue(),
      recorder: recorder,
    );
    await harness.pump(tester);

    await tester.tap(find.byKey(const ValueKey('ai-capsule-mic-circle')));
    await tester.pumpAndSettle();

    final button = find.byKey(const ValueKey('ai-capsule-voice-button'));
    final gesture = await tester.startGesture(tester.getCenter(button));
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.moveBy(const Offset(0, -160));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('松开取消'), findsOneWidget);
    await gesture.up();
    await tester.pumpAndSettle();

    expect(harness.repository.transcribeCalls, 0);
    expect(harness.repository.parseCalls, 0);
    expect(await harness.queue.load('ledger-1'), isEmpty);
    expect(harness.flowOpens, 0);
  });

  testWidgets('transcribe failure keeps the flow closed and shows error', (
    tester,
  ) async {
    final device = _FakeVoiceDevice();
    final recorder = AiAudioRecorder(device: device);
    final repository = _FakeRepository()..transcribeFailure = true;
    final harness = _Harness(
      repository: repository,
      queue: newQueue(),
      recorder: recorder,
    );
    await harness.pump(tester);

    await tester.tap(find.byKey(const ValueKey('ai-capsule-mic-circle')));
    await tester.pumpAndSettle();

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('ai-capsule-voice-button'))),
    );
    await tester.pump(const Duration(milliseconds: 100));
    device.chunks.add(Uint8List.fromList([1, 2, 3, 4]));
    await tester.pump();
    await gesture.up();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pumpAndSettle();

    expect(repository.transcribeCalls, 1);
    expect(repository.parseCalls, 0);
    expect(harness.flowOpens, 0);
    expect(find.textContaining('语音识别暂不可用'), findsOneWidget);
  });

  testWidgets('parse failure retains transcript in queue input', (tester) async {
    final device = _FakeVoiceDevice();
    final recorder = AiAudioRecorder(device: device);
    final repository = _FakeRepository()..parseFailure = true;
    final queue = newQueue();
    final harness = _Harness(
      repository: repository,
      queue: queue,
      recorder: recorder,
    );
    await harness.pump(tester);

    await tester.tap(find.byKey(const ValueKey('ai-capsule-mic-circle')));
    await tester.pumpAndSettle();

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('ai-capsule-voice-button'))),
    );
    await tester.pump(const Duration(milliseconds: 100));
    device.chunks.add(Uint8List.fromList([1, 2, 3, 4]));
    await tester.pump();
    await gesture.up();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pumpAndSettle();

    expect(repository.parseCalls, 1);
    expect(harness.flowOpens, 0);
    expect(await queue.readInput('ledger-1'), '早餐18元');
  });

  testWidgets('60s limit auto-sends the recording', (tester) async {
    final device = _FakeVoiceDevice();
    final recorder = AiAudioRecorder(
      device: device,
      maxDuration: const Duration(milliseconds: 300),
    );
    final harness = _Harness(
      repository: _FakeRepository(),
      queue: newQueue(),
      recorder: recorder,
    );
    await harness.pump(tester);

    await tester.tap(find.byKey(const ValueKey('ai-capsule-mic-circle')));
    await tester.pumpAndSettle();

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('ai-capsule-voice-button'))),
    );
    await tester.pump(const Duration(milliseconds: 100));
    device.chunks.add(Uint8List.fromList([1, 2, 3, 4]));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pumpAndSettle();

    expect(harness.repository.transcribeCalls, 1);
    expect(harness.repository.parseCalls, 1);
    expect(harness.flowOpens, 1);
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('capsule drags vertically and snaps to the left edge', (
    tester,
  ) async {
    final harness = _Harness(
      repository: _FakeRepository(),
      queue: newQueue(),
    );
    await harness.pump(tester);

    final before = tester.getTopLeft(
      find.byKey(const ValueKey('ai-capsule-camera-circle')),
    );
    await tester.drag(
      find.byKey(const ValueKey('ai-capsule-panel')),
      const Offset(-240, 80),
    );
    await tester.pumpAndSettle();

    final after = tester.getTopLeft(
      find.byKey(const ValueKey('ai-capsule-camera-circle')),
    );
    expect(after.dx, lessThan(60));
    expect(after.dy, greaterThan(before.dy));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('ai_assistant_capsule.v1.side'), 'left');
    expect(harness.flowOpens, 0);
  });

  testWidgets('voice circle is disabled without voice or parse capability', (
    tester,
  ) async {
    final harness = _Harness(
      repository: _FakeRepository(),
      queue: newQueue(),
      canTranscribe: false,
    );
    await harness.pump(tester);

    await tester.tap(find.byKey(const ValueKey('ai-capsule-mic-circle')));
    await tester.pumpAndSettle();

    expect(find.byType(AiAssistantVoiceSheet), findsNothing);
    expect(harness.repository.transcribeCalls, 0);
  });
}
