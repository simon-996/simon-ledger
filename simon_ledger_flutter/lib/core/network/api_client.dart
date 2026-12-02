import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../models/conflict_record.dart';
import 'api_config.dart';
import 'api_exception.dart';
import 'api_result.dart';
import 'token_store.dart';

class ApiClient {
  ApiClient({
    required TokenStore tokenStore,
    ApiConfig config = const ApiConfig(baseUrl: ApiConfig.defaultBaseUrl),
    Dio? dio,
    this.onUnauthorized,
  }) : _tokenStore = tokenStore,
       _dio =
           dio ??
           Dio(
             BaseOptions(
               baseUrl: config.baseUrl,
               connectTimeout: const Duration(seconds: 10),
               receiveTimeout: const Duration(seconds: 30),
               sendTimeout: const Duration(seconds: 20),
               contentType: Headers.jsonContentType,
               responseType: ResponseType.json,
             ),
           ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await _tokenStore.read();
          if (token != null && token.isValid) {
            options.headers[token.name] = token.value;
            options.extra['authTokenAttached'] = true;
            if (_attachedTokenValue != token.value) {
              _attachedTokenValue = token.value;
              _unauthorizedNotified = false;
            }
          }
          handler.next(options);
        },
      ),
    );
  }

  final Dio _dio;
  final TokenStore _tokenStore;
  final void Function()? onUnauthorized;
  String? _attachedTokenValue;
  bool _unauthorizedNotified = false;

  Future<T> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    T Function(Object? json)? fromJson,
  }) {
    return _request(
      () => _dio.get<Object?>(path, queryParameters: queryParameters),
      fromJson: fromJson,
    );
  }

  Future<T> post<T>(
    String path, {
    Object? data,
    String? idempotencyKey,
    T Function(Object? json)? fromJson,
  }) {
    return _request(
      () => _dio.post<Object?>(
        path,
        data: data,
        options: _options(idempotencyKey),
      ),
      fromJson: fromJson,
    );
  }

  Future<T> postBytes<T>(
    String path, {
    required Uint8List data,
    String contentType = 'application/octet-stream',
    Map<String, dynamic>? queryParameters,
    Duration? receiveTimeout,
    T Function(Object? json)? fromJson,
  }) {
    return _request(
      () => _dio.post<Object?>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: Options(
          contentType: contentType,
          receiveTimeout: receiveTimeout,
          listFormat: ListFormat.multi,
        ),
      ),
      fromJson: fromJson,
    );
  }

  Future<void> postVoid(String path, {Object? data, String? idempotencyKey}) {
    return _requestVoid(
      () => _dio.post<Object?>(
        path,
        data: data,
        options: _options(idempotencyKey),
      ),
    );
  }

  Future<T> put<T>(
    String path, {
    Object? data,
    String? idempotencyKey,
    T Function(Object? json)? fromJson,
  }) {
    return _request(
      () => _dio.put<Object?>(
        path,
        data: data,
        options: _options(idempotencyKey),
      ),
      fromJson: fromJson,
    );
  }

  Future<T> delete<T>(
    String path, {
    Object? data,
    String? idempotencyKey,
    T Function(Object? json)? fromJson,
  }) {
    return _request(
      () => _dio.delete<Object?>(
        path,
        data: data,
        options: _options(idempotencyKey),
      ),
      fromJson: fromJson,
    );
  }

  Future<void> deleteVoid(String path, {Object? data, String? idempotencyKey}) {
    return _requestVoid(
      () => _dio.delete<Object?>(
        path,
        data: data,
        options: _options(idempotencyKey),
      ),
    );
  }

  Future<T> _request<T>(
    Future<Response<Object?>> Function() request, {
    T Function(Object? json)? fromJson,
  }) async {
    try {
      final response = await request();
      return await _parseResponse(response, fromJson);
    } on DioException catch (e) {
      final response = e.response;
      if (_isUnauthorized(response) && _hasAttachedAuth(e.requestOptions)) {
        await _handleUnauthorized();
      }
      if (response?.data is Map<String, dynamic>) {
        final result = ApiResult<Object?>.fromJson(
          response!.data! as Map<String, dynamic>,
          null,
        );
        throw _apiException(result, response.statusCode);
      }
      throw ApiException(
        code: -1,
        message: e.message ?? '网络请求失败',
        statusCode: response?.statusCode,
      );
    }
  }

  Future<void> _requestVoid(
    Future<Response<Object?>> Function() request,
  ) async {
    try {
      final response = await request();
      _parseVoidResponse(response);
    } on DioException catch (e) {
      final response = e.response;
      if (_isUnauthorized(response) && _hasAttachedAuth(e.requestOptions)) {
        await _handleUnauthorized();
      }
      if (response?.data is Map<String, dynamic>) {
        final result = ApiResult<Object?>.fromJson(
          response!.data! as Map<String, dynamic>,
          null,
        );
        throw _apiException(result, response.statusCode);
      }
      throw ApiException(
        code: -1,
        message: e.message ?? '网络请求失败',
        statusCode: response?.statusCode,
      );
    }
  }

  T _parseResponse<T>(
    Response<Object?> response,
    T Function(Object? json)? fromJson,
  ) {
    final body = response.data;
    if (body is! Map<String, dynamic>) {
      throw ApiException(
        code: -1,
        message: '响应格式不正确',
        statusCode: response.statusCode,
      );
    }

    final result = ApiResult<T>.fromJson(body, fromJson);
    if (!result.isSuccess) {
      throw _apiException(result, response.statusCode);
    }

    return result.data as T;
  }

  void _parseVoidResponse(Response<Object?> response) {
    final body = response.data;
    if (body is! Map<String, dynamic>) {
      throw ApiException(
        code: -1,
        message: '响应格式不正确',
        statusCode: response.statusCode,
      );
    }

    final result = ApiResult<Object?>.fromJson(body, null);
    if (!result.isSuccess) {
      throw _apiException(result, response.statusCode);
    }
  }

  Options? _options(String? idempotencyKey) {
    if (idempotencyKey == null || idempotencyKey.isEmpty) {
      return null;
    }
    return Options(headers: {'Idempotency-Key': idempotencyKey});
  }

  ApiException _apiException<T>(ApiResult<T> result, int? statusCode) {
    ApiConflictPayload? conflict;
    if (result.code == 409001 && statusCode == 409) {
      try {
        conflict = ApiConflictPayload.fromJson(result.rawData);
      } on FormatException {
        conflict = null;
      } on TypeError {
        conflict = null;
      }
    }
    return ApiException(
      code: result.code,
      message: result.message,
      statusCode: statusCode,
      data: result.rawData,
      conflict: conflict,
    );
  }

  bool _isUnauthorized(Response<Object?>? response) {
    if (response?.statusCode == 401) return true;
    final body = response?.data;
    return body is Map && body['code'] == 401001;
  }

  bool _hasAttachedAuth(RequestOptions options) {
    return options.extra['authTokenAttached'] == true;
  }

  Future<void> _handleUnauthorized() async {
    if (_unauthorizedNotified) return;
    _unauthorizedNotified = true;
    await _tokenStore.clear();
    onUnauthorized?.call();
  }
}
