import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/widgets/app_ai_processing_overlay.dart';

final _features = Directory('lib/features');
final _allLib = Directory('lib');

const _shareExportWhitelist =
    'lib/features/ledgers/presentation/widgets/share_ledger_image_widget.dart';

List<File> _dartFiles(Directory directory) {
  if (!directory.existsSync()) return const [];
  return directory
      .listSync(recursive: true)
      .whereType<File>()
      .where((file) => file.path.endsWith('.dart'))
      .toList();
}

String _normalized(File file) => file.path.replaceAll('\\', '/');

List<String> _report(RegExp pattern, {bool skipShareExport = false}) {
  final hits = <String>[];
  for (final file in _dartFiles(_features)) {
    if (skipShareExport && _normalized(file) == _shareExportWhitelist) {
      continue;
    }
    final source = file.readAsStringSync();
    for (final match in pattern.allMatches(source)) {
      final before = source.substring(0, match.start);
      final line = '\n'.allMatches(before).length + 1;
      hits.add('${_normalized(file)}:$line: ${match.group(0)}');
    }
  }
  return hits;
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
          RegExp(r'BorderRadius\.circular\s*\(\s*[0-9]'),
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
    });

    test('no numeric EdgeInsets literals except zero', () {
      final violations = <String>[];
      for (final file in _dartFiles(_features)) {
        if (_normalized(file) == _shareExportWhitelist) continue;
        final source = file.readAsStringSync();
        for (final match in RegExp(
          r'EdgeInsets\.(all|symmetric|only|fromLTRB)\s*\([^)]*\)',
        ).allMatches(source)) {
          final body = match.group(0)!;
          if (RegExp(r'[1-9]').hasMatch(body)) {
            final line =
                '\n'.allMatches(source.substring(0, match.start)).length + 1;
            violations.add('${_normalized(file)}:$line: $body');
          }
        }
      }
      expect(violations, isEmpty);
    });

    test('offline export remains the only magic-value whitelist', () {
      final export = File(_shareExportWhitelist);
      expect(export.existsSync(), isTrue);
      expect(export.readAsStringSync(), isNot(contains('BackdropFilter')));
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
