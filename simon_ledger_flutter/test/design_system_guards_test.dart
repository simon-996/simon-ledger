import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/widgets/app_ai_processing_overlay.dart';

final _features = Directory('lib/features');
final _allLib = Directory('lib');

const _shareExportWhitelist =
    'lib/features/ledgers/presentation/widgets/share_ledger_image_widget.dart';
const _keypadWhitelist =
    'lib/features/transactions/presentation/widgets/transaction_amount_keypad.dart';

List<File> _dartFiles(Directory directory) {
  if (!directory.existsSync()) return const [];
  return directory
      .listSync(recursive: true)
      .whereType<File>()
      .where((file) => file.path.endsWith('.dart'))
      .toList();
}

String _normalized(File file) => file.path.replaceAll('\\', '/');

int _lineAt(String source, int offset) =>
    '\n'.allMatches(source.substring(0, offset)).length + 1;

/// Blanks comments and string literals while preserving newlines and offsets so
/// numeric scans never treat prose, comments or interpolated text as code.
String maskNonCode(String source) {
  final out = StringBuffer();
  var index = 0;
  while (index < source.length) {
    final char = source[index];
    final next = index + 1 < source.length ? source[index + 1] : '';
    if (char == '/' && next == '/') {
      while (index < source.length && source[index] != '\n') {
        out.write(' ');
        index++;
      }
      continue;
    }
    if (char == '/' && next == '*') {
      out.write('  ');
      index += 2;
      while (index < source.length) {
        if (source[index] == '*' &&
            index + 1 < source.length &&
            source[index + 1] == '/') {
          out.write('  ');
          index += 2;
          break;
        }
        out.write(source[index] == '\n' ? '\n' : ' ');
        index++;
      }
      continue;
    }
    if (char == "'" || char == '"') {
      final quote = char;
      final triple =
          index + 2 < source.length &&
          source[index + 1] == quote &&
          source[index + 2] == quote;
      final delimiter = triple ? quote * 3 : quote;
      out.write(' ' * delimiter.length);
      index += delimiter.length;
      while (index < source.length) {
        if (!triple && source[index] == r'\' && index + 1 < source.length) {
          out.write('  ');
          index += 2;
          continue;
        }
        if (source.startsWith(delimiter, index)) {
          out.write(' ' * delimiter.length);
          index += delimiter.length;
          break;
        }
        out.write(source[index] == '\n' ? '\n' : ' ');
        index++;
      }
      continue;
    }
    out.write(char);
    index++;
  }
  return out.toString();
}

class SourceCall {
  const SourceCall({
    required this.start,
    required this.body,
    required this.text,
  });

  final int start;
  final String body;
  final String text;
}

/// Finds `callee(...)` with balanced parentheses in masked source, so nested
/// calls and multiline arguments are read whole.
List<SourceCall> findCalls(String source, String calleePattern) {
  final masked = maskNonCode(source);
  final calls = <SourceCall>[];
  for (final match in RegExp(calleePattern).allMatches(masked)) {
    var open = match.start;
    while (open < masked.length && masked[open] != '(') {
      open++;
    }
    if (open >= masked.length) continue;
    var depth = 0;
    var close = -1;
    for (var index = open; index < masked.length; index++) {
      if (masked[index] == '(') depth++;
      if (masked[index] == ')') {
        depth--;
        if (depth == 0) {
          close = index;
          break;
        }
      }
    }
    if (close < 0) continue;
    calls.add(
      SourceCall(
        start: match.start,
        body: masked.substring(open + 1, close),
        text: source.substring(match.start, close + 1),
      ),
    );
  }
  return calls;
}

List<String> _report(
  RegExp pattern, {
  bool skipShareExport = false,
  bool skipKeypad = false,
}) {
  final hits = <String>[];
  for (final file in _dartFiles(_features)) {
    final path = _normalized(file);
    if (skipShareExport && path == _shareExportWhitelist) continue;
    if (skipKeypad && path == _keypadWhitelist) continue;
    final source = file.readAsStringSync();
    final masked = maskNonCode(source);
    for (final match in pattern.allMatches(masked)) {
      hits.add('$path:${_lineAt(source, match.start)}: ${match.group(0)}');
    }
  }
  return hits;
}

List<String> _numericEdgeInsets() {
  final violations = <String>[];
  final numeric = RegExp(
    r'(?<![A-Za-z0-9_$.])-?(?:[0-9]+\.[0-9]+|[0-9]+)(?![A-Za-z0-9_])',
  );
  for (final file in _dartFiles(_features)) {
    final path = _normalized(file);
    if (path == _shareExportWhitelist) continue;
    final source = file.readAsStringSync();
    for (final call in findCalls(
      source,
      r'EdgeInsets\.(all|symmetric|only|fromLTRB)',
    )) {
      for (final literal in numeric.allMatches(call.body)) {
        final number = literal.group(0)!;
        final value = double.tryParse(number);
        if (value == 0) continue;
        violations.add('$path:${_lineAt(source, call.start)}: ${call.text}');
        break;
      }
    }
  }
  return violations;
}

List<String> _featureGlassBlur() {
  final violations = <String>[];
  for (final file in _dartFiles(_features)) {
    final path = _normalized(file);
    final source = file.readAsStringSync();
    for (final call in findCalls(source, r'AppGlassSurface\s*\(')) {
      if (RegExp(r'enableBlur\s*:\s*true').hasMatch(call.body)) {
        violations.add('$path:${_lineAt(source, call.start)}: ${call.text}');
      }
    }
  }
  return violations;
}

const _dateControlWhitelist =
    'lib/features/transactions/presentation/widgets/transaction_date_control.dart';
const _accountTabPath =
    'lib/features/auth/presentation/widgets/account_tab.dart';

bool _isNativeButtonWhitelisted(String path, String callText) {
  if (path == _keypadWhitelist || path == _dateControlWhitelist) return true;
  if (path == _accountTabPath && callText.contains('invite-code-paste')) {
    return true;
  }
  return false;
}

List<String> _directNativeButtons() {
  final pattern = RegExp(
    r'(?<![A-Za-z0-9_])(?:FilledButton|OutlinedButton|TextButton|ElevatedButton)(?:\s*\.\s*(?:icon|tonalIcon))?\s*\(',
  );
  final violations = <String>[];
  for (final file in _dartFiles(_features)) {
    final path = _normalized(file);
    final source = file.readAsStringSync();
    for (final call in findCalls(source, pattern.pattern)) {
      if (_isNativeButtonWhitelisted(path, call.text)) continue;
      violations.add('$path:${_lineAt(source, call.start)}: ${call.text}');
    }
  }
  return violations;
}

Iterable<RegExpMatch> _topLevelMatches(String body, RegExp pattern) sync* {
  for (final match in pattern.allMatches(body)) {
    var depth = 0;
    for (var index = 0; index < match.start; index++) {
      final char = body[index];
      if (char == '(' || char == '[' || char == '{') {
        depth++;
      } else if (char == ')' || char == ']' || char == '}') {
        depth--;
      }
    }
    if (depth == 0) yield match;
  }
}

List<String> _smallNumericSizedBoxes() {
  final number = RegExp(
    r'\b(?:width|height|dimension)\s*:\s*([0-9]+(?:\.[0-9]+)?)',
  );
  final violations = <String>[];
  for (final file in _dartFiles(_features)) {
    final path = _normalized(file);
    final source = file.readAsStringSync();
    for (final call in findCalls(
      source,
      r'\bSizedBox\s*(?:\.[A-Za-z_]+)?\s*\(',
    )) {
      for (final match in _topLevelMatches(call.body, number)) {
        final value = double.tryParse(match.group(1)!);
        if (value == null || value == 0 || value >= 40) continue;
        violations.add('$path:${_lineAt(source, call.start)}: ${call.text}');
        break;
      }
    }
  }
  return violations;
}

List<String> _spacingTokenArithmetic() {
  final pattern = RegExp(
    r'(?:AppSpace\.\w+\s*[+\-*/]\s*(?:AppSpace\.|[0-9])|[0-9]\s*[+\-*/]\s*AppSpace\.\w+)',
  );
  return _report(pattern);
}

List<String> _coreRawRadii() {
  final pattern = RegExp(
    r'(?:(?:BorderRadius|Radius)\s*\.\s*circular\s*\(\s*-?[0-9]|borderRadius\s*:\s*-?[0-9])',
  );
  final violations = <String>[];
  for (final file in _dartFiles(Directory('lib/core'))) {
    final path = _normalized(file);
    final source = file.readAsStringSync();
    final masked = maskNonCode(source);
    for (final match in pattern.allMatches(masked)) {
      violations.add(
        '$path:${_lineAt(source, match.start)}: ${match.group(0)}',
      );
    }
  }
  return violations;
}

void main() {
  group('business layer magic values', () {
    test('no raw font sizes or heavy weights in features', () {
      expect(
        _report(RegExp(r'fontSize\s*:\s*[0-9]+'), skipShareExport: true),
        isEmpty,
      );
      expect(
        _report(RegExp(r'FontWeight\.w(?:800|900)'), skipShareExport: true),
        isEmpty,
      );
    });

    test('no numeric circular radii or local button styleFrom', () {
      expect(
        _report(
          RegExp(
            r'(?<![A-Za-z0-9_])(?:BorderRadius|Radius)\s*\.\s*circular\s*\(\s*-?[0-9]',
          ),
          skipShareExport: true,
        ),
        isEmpty,
      );
      expect(
        _report(
          RegExp(r'(?<![A-Za-z0-9_])borderRadius\s*:\s*-?[0-9]'),
          skipShareExport: true,
        ),
        isEmpty,
      );
      expect(
        _report(
          RegExp(
            r'(?<![A-Za-z])(Filled|Outlined|Text|Elevated)Button\s*\.\s*styleFrom',
          ),
          skipShareExport: true,
        ),
        isEmpty,
      );
      expect(
        _report(
          RegExp(r'(?<![A-Za-z])SegmentedButton\s*\.\s*styleFrom'),
          skipShareExport: true,
        ),
        isEmpty,
      );
    });

    test('no literal colors outside the offline export', () {
      expect(
        _report(
          RegExp(r'(?<![A-Za-z0-9_])Color\s*\(\s*0x'),
          skipShareExport: true,
        ),
        isEmpty,
      );
      expect(
        _report(
          RegExp(r'(?<![A-Za-z0-9_])Colors\.[A-Za-z_]'),
          skipShareExport: true,
        ),
        isEmpty,
      );
    });

    test('no numeric EdgeInsets literals except zero', () {
      expect(_numericEdgeInsets(), isEmpty);
    });

    test('no shrink-wrapped tap targets outside the calculator keypad', () {
      expect(
        _report(
          RegExp(r'MaterialTapTargetSize\s*\.\s*shrinkWrap'),
          skipKeypad: true,
        ),
        isEmpty,
      );
    });

    test('features never opt into glass blur', () {
      expect(_featureGlassBlur(), isEmpty);
    });

    test('offline export remains the only magic-value whitelist', () {
      final export = File(_shareExportWhitelist);
      expect(export.existsSync(), isTrue);
      expect(export.readAsStringSync(), isNot(contains('BackdropFilter')));
    });
  });

  group('v3 design language guards', () {
    test('no direct native buttons outside the documented whitelist', () {
      expect(_directNativeButtons(), isEmpty);
    });

    test('no numeric SizedBox spacing below 40 outside tokens', () {
      expect(_smallNumericSizedBoxes(), isEmpty);
    });

    test('no spacing token arithmetic', () {
      expect(_spacingTokenArithmetic(), isEmpty);
    });

    test('no raw numeric radii in core', () {
      expect(_coreRawRadii(), isEmpty);
    });

    test('all single-select surfaces use the unified selection component', () {
      expect(
        _report(
          RegExp(
            r'(?<![A-Za-z0-9_])(?:SegmentedButton|ChoiceChip|FilterChip)\s*\(',
          ),
        ),
        isEmpty,
      );
      expect(_report(RegExp(r'AppSelectionStyles\.')), isEmpty);
    });

    test('sheets enter through the unified sheet helper', () {
      expect(
        _report(
          RegExp(r'(?<![A-Za-z0-9_.])showModalBottomSheet\s*(?:<[^>]*>)?\s*\('),
        ),
        isEmpty,
      );
    });

    test('inputs enter through AppTextField', () {
      expect(
        _report(RegExp(r'(?<![A-Za-z0-9_])(?:TextField|TextFormField)\s*\(')),
        isEmpty,
      );
    });

    test(
      'features use theme typography instead of local fontWeight/TextStyle',
      () {
        expect(
          _report(RegExp(r'fontWeight\s*:'), skipShareExport: true),
          isEmpty,
        );
        expect(
          _report(
            RegExp(r'(?<![A-Za-z0-9_])TextStyle\s*\('),
            skipShareExport: true,
          ),
          isEmpty,
        );
      },
    );

    test('surface tints go through semantic surface tokens', () {
      expect(
        _report(
          RegExp(r'\.withValues\s*\(\s*alpha\s*:'),
          skipShareExport: true,
        ),
        isEmpty,
      );
      expect(
        _report(RegExp(r'\bColor\.alphaBlend\s*\('), skipShareExport: true),
        isEmpty,
      );
    });
  });

  group('scanner fixtures', () {
    test('balanced calls read nested and multiline arguments', () {
      final calls = findCalls(
        'EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom + 12)',
        r'EdgeInsets\.(all|symmetric|only|fromLTRB)',
      );
      expect(calls, hasLength(1));
      expect(calls.single.body, contains('viewInsetsOf(context).bottom + 12'));

      final nested = findCalls('foo(bar() + 2)', r'foo');
      expect(nested.single.body.trim(), 'bar() + 2');
    });

    test('numeric EdgeInsets flag arithmetic values but allow tokens and zero', () {
      List<String> scan(String snippet) {
        final numeric = RegExp(
          r'(?<![A-Za-z0-9_$.])-?(?:[0-9]+\.[0-9]+|[0-9]+)(?![A-Za-z0-9_])',
        );
        final hits = <String>[];
        for (final call in findCalls(
          snippet,
          r'EdgeInsets\.(all|symmetric|only|fromLTRB)',
        )) {
          for (final literal in numeric.allMatches(call.body)) {
            if (double.tryParse(literal.group(0)!) == 0) continue;
            hits.add(literal.group(0)!);
            break;
          }
        }
        return hits;
      }

      expect(
        scan(
          'EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom + 12)',
        ),
        ['12'],
      );
      expect(
        scan(
          'EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom + AppSpace.md)',
        ),
        isEmpty,
      );
      expect(scan('EdgeInsets.fromLTRB(0, 0.0, AppSpace.md, 0)'), isEmpty);
      expect(scan('EdgeInsets.all(-12.5)'), ['-12.5']);
      expect(
        scan('// EdgeInsets.all(12)\nconst text = "EdgeInsets.only(top: 8)";'),
        isEmpty,
      );
    });

    test('native button scanner skips AppButton and catches direct buttons', () {
      final pattern = RegExp(
        r'(?<![A-Za-z0-9_])(?:FilledButton|OutlinedButton|TextButton|ElevatedButton)(?:\s*\.\s*(?:icon|tonalIcon))?\s*\(',
      );
      final masked = maskNonCode(
        'AppButton.primary(label: "x", onPressed: f);\n'
        'TextButton.icon(onPressed: f, icon: i, label: l);\n'
        'OutlinedButton(onPressed: f, child: c);',
      );
      expect(pattern.allMatches(masked), hasLength(2));
    });

    test(
      'small SizedBox scanner allows zero, tokens and large illustration sizes',
      () {
        String? scan(String snippet) {
          final number = RegExp(
            r'\b(?:width|height|dimension)\s*:\s*([0-9]+(?:\.[0-9]+)?)',
          );
          for (final call in findCalls(
            snippet,
            r'\bSizedBox\s*(?:\.[A-Za-z_]+)?\s*\(',
          )) {
            for (final match in _topLevelMatches(call.body, number)) {
              final value = double.tryParse(match.group(1)!);
              if (value == null || value == 0 || value >= 40) continue;
              return match.group(1);
            }
          }
          return null;
        }

        expect(scan('SizedBox(width: 12, height: AppSpace.md)'), '12');
        expect(scan('SizedBox(height: AppSpace.md)'), isNull);
        expect(scan('SizedBox(width: 0)'), isNull);
        expect(scan('SizedBox(height: 48)'), isNull);
        expect(scan('const SizedBox.shrink()'), isNull);
      },
    );

    test('shrink-wrapped tap targets report across spaces and lines', () {
      final pattern = RegExp(r'MaterialTapTargetSize\s*\.\s*shrinkWrap');
      expect(pattern.hasMatch('MaterialTapTargetSize . shrinkWrap'), isTrue);
      expect(
        pattern.hasMatch('MaterialTapTargetSize\n  .\n  shrinkWrap'),
        isTrue,
      );
      expect(
        maskNonCode('// MaterialTapTargetSize.shrinkWrap'),
        isNot(contains('shrinkWrap')),
      );
    });

    test('glass blur only reports an explicit true flag', () {
      final blur = RegExp(r'enableBlur\s*:\s*true');
      final enabled = findCalls(
        'AppGlassSurface(enableBlur: true, child: Padding(padding: EdgeInsets.all(AppSpace.md), child: child))',
        r'AppGlassSurface\s*\(',
      );
      expect(blur.hasMatch(enabled.single.body), isTrue);

      final disabled = findCalls(
        'AppGlassSurface(enableBlur: false, child: child)',
        r'AppGlassSurface\s*\(',
      );
      expect(blur.hasMatch(disabled.single.body), isFalse);
    });
  });

  group('performance red lines', () {
    test('live blur stays on the three approved surfaces', () {
      const allowed = {
        'lib/core/widgets/app_glass.dart',
        'lib/core/widgets/app_ai_processing_overlay.dart',
        'lib/core/widgets/app_floating_tab_bar.dart',
      };
      final offenders = <String>[];
      for (final file in _dartFiles(_allLib)) {
        final path = _normalized(file);
        if (allowed.contains(path)) continue;
        if (file.readAsStringSync().contains('BackdropFilter')) {
          offenders.add(path);
        }
      }
      expect(offenders, isEmpty);
    });

    test('no viewInsets animated padding or specular rims in features', () {
      final animatedPads = <String>[];
      for (final file in _dartFiles(_allLib)) {
        final source = file.readAsStringSync();
        if (source.contains('AnimatedPadding') &&
            source.contains('viewInsetsOf')) {
          animatedPads.add(_normalized(file));
        }
      }
      expect(animatedPads, isEmpty);
      expect(_report(RegExp(r'AppSpecularRimPainter')), isEmpty);
    });

    test('AI overlay keeps a static sigma and only mounts when visible', () {
      expect(AppAiProcessingOverlay.blurSigma, 10);
      final source = File(
        'lib/core/widgets/app_ai_processing_overlay.dart',
      ).readAsStringSync();
      expect(
        source,
        contains('if (!widget.visible) return const SizedBox.shrink();'),
      );
      expect(source, contains('sigmaX: AppAiProcessingOverlay.blurSigma'));
      expect(source, contains('sigmaY: AppAiProcessingOverlay.blurSigma'));
      expect(source, isNot(contains('AnimatedPadding')));
    });
  });

  group('preserved specialist controls', () {
    test('recording level and draft review progress stay in place', () {
      final flow = File(
        'lib/features/transactions/presentation/widgets/ai_bookkeeping_flow.dart',
      ).readAsStringSync();
      expect(flow, contains("'ai-recording-level'"));
      final summary = File(
        'lib/features/transactions/presentation/widgets/ai_draft_summary.dart',
      ).readAsStringSync();
      expect(
        summary,
        contains('第 \${widget.item.position}/\${widget.item.total} 笔'),
      );
    });
  });
}
