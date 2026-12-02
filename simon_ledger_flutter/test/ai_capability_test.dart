import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/repositories/ai_bookkeeping_repository.dart';

void main() {
  test('capability parses remaining quota without breaking older payloads', () {
    final capability = AiCapability.fromJson({
      'textAvailable': true,
      'voiceAvailable': true,
      'imageAvailable': true,
      'draftSchemaVersion': 2,
      'remainingParse': 28,
      'remainingTranscribe': 30,
      'remainingImage': 8,
      'dailyLimit': 30,
      'imageDailyLimit': 10,
    });
    expect(capability.remainingParse, 28);
    expect(capability.remainingTranscribe, 30);
    expect(capability.remainingImage, 8);
    expect(capability.imageAvailable, isTrue);
    expect(capability.dailyLimit, 30);
    expect(capability.imageDailyLimit, 10);

    final legacy = AiCapability.fromJson({
      'textAvailable': true,
      'voiceAvailable': false,
      'draftSchemaVersion': 1,
    });
    expect(legacy.remainingParse, 0);
    expect(legacy.remainingTranscribe, 0);
    expect(legacy.remainingImage, 0);
    expect(legacy.imageAvailable, isFalse);
    expect(legacy.dailyLimit, 0);
    expect(legacy.imageDailyLimit, 0);
  });
}
