import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/network/api_client.dart';
import 'package:simon_ledger_flutter/core/network/token_store.dart';
import 'package:simon_ledger_flutter/core/repositories/ai_bookkeeping_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('uploads a receipt as JPEG and forwards category filters', () async {
    SharedPreferences.setMockInitialValues({});
    final tokens = TokenStore();
    await tokens.save(
      const AuthToken(name: 'simon-ledger', value: 'test-token'),
    );
    final dio = Dio(
      BaseOptions(
        baseUrl: 'https://example.test',
        contentType: Headers.jsonContentType,
      ),
    );
    final api = ApiClient(tokenStore: tokens, dio: dio);
    RequestOptions? captured;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          captured = options;
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: {
                'code': 0,
                'message': 'ok',
                'data': {
                  'entries': [
                    {
                      'sourceText': '便利店小票',
                      'type': 0,
                      'amount': 100,
                      'currencyCode': 'CNY',
                      'personUuids': <String>[],
                      'unresolvedNames': <String>[],
                      'schemaVersion': 2,
                    },
                  ],
                },
              },
            ),
          );
        },
      ),
    );

    final drafts = await AiBookkeepingRepository(api).parseImage(
      'ledger-1',
      Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0]),
      '+08:00',
      expenseCategories: const ['餐饮', '交通'],
      incomeCategories: const [],
      minorityLanguages: true,
    );

    expect(drafts, hasLength(1));
    expect(captured?.contentType, 'image/jpeg');
    expect(captured?.receiveTimeout, const Duration(seconds: 90));
    expect(captured?.data, [0xFF, 0xD8, 0xFF, 0xE0]);
    expect(
      captured?.uri.path,
      '/api/ledgers/ledger-1/ai-bookkeeping/parse-image',
    );
    expect(captured?.uri.queryParameters['minorityLanguages'], 'true');
    expect(captured?.uri.queryParametersAll['expenseCategories'], ['餐饮', '交通']);
    expect(captured?.uri.queryParameters['incomeCategories'], isNull);
  });
}
