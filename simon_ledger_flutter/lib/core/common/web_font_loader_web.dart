import 'dart:js_interop';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';

const _uiFontUrl = '/assets/fonts/NotoSansSC-UI.otf';
const _fullFontUrl = '/assets/fonts/NotoSansSC-Regular.otf';

@JS('ledgerWebFontsState')
external set _fontState(JSString value);

Future<ByteData> _loadFontBytes(String url) async {
  final response = await Dio().get<List<int>>(
    url,
    options: Options(responseType: ResponseType.bytes),
  );
  final bytes = response.data;
  if (response.statusCode != 200 || bytes == null) {
    throw StateError('font request failed: $url (${response.statusCode})');
  }
  return ByteData.sublistView(Uint8List.fromList(bytes));
}

Future<void> loadWebUiFont() async {
  _fontState = 'loading-ui'.toJS;
  final loader = FontLoader('NotoSansSC')
    ..addFont(_loadFontBytes(_uiFontUrl));
  try {
    await loader.load();
    _fontState = 'ui-ready'.toJS;
  } catch (_) {
    _fontState = 'ui-failed'.toJS;
    rethrow;
  }
}

/// Registers the full CJK face under a distinct family. The theme keeps that
/// family in its fallback list, so existing paragraphs are re-laid out when
/// this face arrives instead of waiting for a page refresh.
Future<void> loadWebFullFont() async {
  _fontState = 'loading-full'.toJS;
  final loader = FontLoader('NotoSansSCFull')
    ..addFont(_loadFontBytes(_fullFontUrl));
  try {
    await loader.load();
    _fontState = 'full-ready'.toJS;
  } catch (_) {
    _fontState = 'full-failed'.toJS;
    rethrow;
  }
}
