import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/theme/app_fonts.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';

void main() {
  test('native build does not opt into the Web-only font families', () {
    expect(AppFonts.family, isNull);
    expect(AppFonts.fallback, isNot(contains(AppFonts.uiFamily)));
    expect(AppFonts.fallback, isNot(contains(AppFonts.fullFamily)));
    expect(AppFonts.fallback, contains('SF Pro Text'));
  });

  test('native text theme does not use the Web-only font families', () {
    final textTheme = AppTheme.lightTheme.textTheme;
    expect(textTheme.titleLarge?.fontFamily, isNot(AppFonts.uiFamily));
    expect(textTheme.titleLarge?.fontFamily, isNot(AppFonts.fullFamily));
    expect(textTheme.bodyMedium?.fontFamily, isNot(AppFonts.uiFamily));
    expect(textTheme.titleLarge?.fontFamilyFallback, AppFonts.fallback);
  });
}
