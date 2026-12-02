import 'package:flutter/foundation.dart';

/// Typography decisions that differ between the Web build and native apps.
///
/// The Web build ships its own CJK fonts because CanvasKit cannot use the
/// operating system's Chinese fonts. Native builds keep their platform
/// typography and never link these Web font families.
abstract final class AppFonts {
  static const String uiFamily = 'NotoSansSC';
  static const String fullFamily = 'NotoSansSCFull';

  static const List<String> _nativeFallback = <String>[
    'SF Pro Text',
    'SF Pro Display',
    'PingFang SC',
    'Segoe UI Variable',
    'Segoe UI',
    'Roboto',
  ];

  static const List<String> _webFallback = <String>[
    fullFamily,
    uiFamily,
    'SF Pro Text',
    'SF Pro Display',
    'PingFang SC',
    'Segoe UI Variable',
    'Segoe UI',
    'Roboto',
  ];

  /// Null on native platforms so their existing font selection is untouched.
  static const String? family = kIsWeb ? uiFamily : null;

  static const List<String> fallback = kIsWeb
      ? _webFallback
      : _nativeFallback;
}
