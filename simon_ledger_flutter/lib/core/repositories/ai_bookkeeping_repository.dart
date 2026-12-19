import 'dart:typed_data';

import '../models/ai_draft.dart';
import '../preferences/transaction_category_preference.dart';
import '../network/api_client.dart';

class AiCapability {
  const AiCapability({
    required this.textAvailable,
    required this.voiceAvailable,
    this.imageAvailable = false,
    this.reason,
    this.draftSchemaVersion = 1,
    this.remainingParse = 0,
    this.remainingTranscribe = 0,
    this.remainingImage = 0,
    this.dailyLimit = 0,
    this.imageDailyLimit = 0,
  });

  final bool textAvailable;
  final bool voiceAvailable;
  final bool imageAvailable;
  final String? reason;
  final int draftSchemaVersion;
  final int remainingParse;
  final int remainingTranscribe;
  final int remainingImage;
  final int dailyLimit;
  final int imageDailyLimit;

  factory AiCapability.fromJson(Map<String, dynamic> json) {
    final version = json['draftSchemaVersion'];
    return AiCapability(
      textAvailable: json['textAvailable'] == true,
      voiceAvailable: json['voiceAvailable'] == true,
      imageAvailable: json['imageAvailable'] == true,
      reason: json['reason'] as String?,
      draftSchemaVersion: version is num && version.toInt() == 2 ? 2 : 1,
      remainingParse: (json['remainingParse'] as num?)?.toInt() ?? 0,
      remainingTranscribe: (json['remainingTranscribe'] as num?)?.toInt() ?? 0,
      remainingImage: (json['remainingImage'] as num?)?.toInt() ?? 0,
      dailyLimit: (json['dailyLimit'] as num?)?.toInt() ?? 0,
      imageDailyLimit: (json['imageDailyLimit'] as num?)?.toInt() ?? 0,
    );
  }
}

class AiPersonAliasFeedback {
  const AiPersonAliasFeedback({
    required this.sourceName,
    required this.personUuid,
    required this.personName,
  });

  final String sourceName;
  final String personUuid;
  final String personName;

  Map<String, dynamic> toJson() => {
    'sourceName': sourceName,
    'personUuid': personUuid,
    'personName': personName,
  };
}

class AiBookkeepingRepository {
  const AiBookkeepingRepository(this.apiClient);

  final ApiClient apiClient;

  String _path(String ledgerUuid) =>
      '/api/ledgers/${Uri.encodeComponent(ledgerUuid)}/ai-bookkeeping';

  Future<AiCapability> capability(String ledgerUuid) =>
      apiClient.get<AiCapability>(
        '${_path(ledgerUuid)}/capability',
        fromJson: (json) => AiCapability.fromJson(json as Map<String, dynamic>),
      );

  Future<List<AiDraft>> parse(
    String ledgerUuid,
    String text,
    String zone, {
    int schemaVersion = 1,
    List<String>? expenseCategories,
    List<String>? incomeCategories,
  }) async {
    final categories = await TransactionCategoryPreference.read();
    return apiClient.post<List<AiDraft>>(
      '${_path(ledgerUuid)}/parse',
      data: {
        'text': text,
        'zone': zone,
        if (schemaVersion >= 2) 'schemaVersion': 2,
        'expenseCategories': expenseCategories ?? categories.expense,
        'incomeCategories': incomeCategories ?? categories.income,
      },
      fromJson: (json) =>
          ((json as Map<String, dynamic>)['entries'] as List<dynamic>)
              .map((entry) => AiDraft.fromJson(entry as Map<String, dynamic>))
              .toList(),
    );
  }

  Future<String> transcribe(String ledgerUuid, Uint8List audio) =>
      apiClient.postBytes<String>(
        '${_path(ledgerUuid)}/transcribe',
        data: audio,
        queryParameters: const {'sampleRate': 22050},
        contentType: 'application/octet-stream',
        fromJson: (json) => (json as Map<String, dynamic>)['text'] as String,
      );

  Future<List<AiDraft>> parseImage(
    String ledgerUuid,
    Uint8List image,
    String zone, {
    List<String>? expenseCategories,
    List<String>? incomeCategories,
    bool minorityLanguages = false,
  }) async {
    final categories = await TransactionCategoryPreference.read();
    final query = <String, dynamic>{
      'zone': zone,
      'expenseCategories': expenseCategories ?? categories.expense,
      'incomeCategories': incomeCategories ?? categories.income,
      'minorityLanguages': minorityLanguages,
    };
    return apiClient.postBytes<List<AiDraft>>(
      '${_path(ledgerUuid)}/parse-image',
      data: image,
      contentType: 'image/jpeg',
      queryParameters: query,
      receiveTimeout: const Duration(seconds: 90),
      fromJson: (json) =>
          ((json as Map<String, dynamic>)['entries'] as List<dynamic>)
              .map((entry) => AiDraft.fromJson(entry as Map<String, dynamic>))
              .toList(),
    );
  }

  /// Best-effort feedback report for a confirmed or skipped draft. Failures
  /// are intentionally swallowed by callers so they never roll back a saved
  /// transaction or removal.
  Future<void> submitFeedback(
    String ledgerUuid, {
    required String outcome,
    required bool edited,
    String? categoryOriginal,
    String? categoryFinal,
    List<AiPersonAliasFeedback> personAliases = const [],
  }) =>
      apiClient.postVoid(
        '${_path(ledgerUuid)}/feedback',
        data: {
          'outcome': outcome,
          'edited': edited,
          'categoryOriginal': categoryOriginal,
          'categoryFinal': categoryFinal,
          'personAliases': personAliases
              .map((alias) => alias.toJson())
              .toList(growable: false),
        },
      );
}
