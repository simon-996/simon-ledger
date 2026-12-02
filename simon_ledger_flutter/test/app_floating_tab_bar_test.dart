import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';
import 'package:simon_ledger_flutter/core/widgets/app_floating_tab_bar.dart';

const _destinations = [
  AppTabDestination(icon: CupertinoIcons.square_list, label: '记账'),
  AppTabDestination(icon: CupertinoIcons.book, label: '账本'),
  AppTabDestination(icon: CupertinoIcons.chart_bar, label: '统计'),
  AppTabDestination(icon: CupertinoIcons.person_crop_circle, label: '我的'),
];

Finder _item(String label) => find.byKey(ValueKey('floating-tab-$label'));

void _expectCenteredItem(WidgetTester tester, String label) {
  final icon = find.descendant(of: _item(label), matching: find.byType(Icon));
  final text = find.descendant(of: _item(label), matching: find.byType(Text));
  expect(icon, findsOneWidget);
  expect(text, findsOneWidget);
  final iconCenter = tester.getCenter(icon).dx;
  final textCenter = tester.getCenter(text).dx;
  expect(
    (iconCenter - textCenter).abs(),
    lessThan(0.5),
    reason: '$label 的图标和文字没有共享同一水平中心',
  );
}

class _BarHarness extends StatefulWidget {
  const _BarHarness({required this.initialIndex, this.onChanged});

  final int initialIndex;
  final ValueChanged<int>? onChanged;

  @override
  State<_BarHarness> createState() => _BarHarnessState();
}

class _BarHarnessState extends State<_BarHarness> {
  late int _selectedIndex = widget.initialIndex;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: const SizedBox.expand(),
      bottomNavigationBar: AppFloatingTabBar(
        selectedIndex: _selectedIndex,
        destinations: _destinations,
        onSelected: (index) {
          setState(() => _selectedIndex = index);
          widget.onChanged?.call(index);
        },
      ),
    );
  }
}

Future<void> _pumpBar(
  WidgetTester tester, {
  required Size size,
  required int initialIndex,
  ValueChanged<int>? onChanged,
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme,
      home: _BarHarness(initialIndex: initialIndex, onChanged: onChanged),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('tab labels stay centered under their icons at any width', (
    tester,
  ) async {
    await _pumpBar(tester, size: const Size(280, 500), initialIndex: 0);

    for (final destination in _destinations) {
      _expectCenteredItem(tester, destination.label);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('280px tab bar switches without layout exceptions', (
    tester,
  ) async {
    var selectedIndex = 0;
    await _pumpBar(
      tester,
      size: const Size(280, 500),
      initialIndex: selectedIndex,
      onChanged: (index) => selectedIndex = index,
    );

    for (var index = 1; index < _destinations.length; index++) {
      await tester.tap(_item(_destinations[index].label));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(selectedIndex, index);
      for (final destination in _destinations) {
        _expectCenteredItem(tester, destination.label);
      }
    }

    await tester.tap(_item(_destinations.first.label));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(selectedIndex, 0);
  });
}
