import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';
import 'package:simon_ledger_flutter/core/widgets/app_components.dart';

Widget _host({bool accessibleNavigation = false, bool withAction = true}) {
  return MaterialApp(
    theme: AppTheme.lightTheme,
    home: MediaQuery(
      data: MediaQueryData(accessibleNavigation: accessibleNavigation),
      child: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () => AppNotice.success(
                context,
                '已保存这一笔',
                actionLabel: withAction ? '撤销' : null,
                onAction: withAction ? () {} : null,
              ),
              child: const Text('显示提示'),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('action notice auto closes in three seconds with accessibility', (
    tester,
  ) async {
    await tester.pumpWidget(_host(accessibleNavigation: true));
    await tester.tap(find.text('显示提示'));
    await tester.pump();
    expect(find.text('已保存这一笔'), findsOneWidget);
    expect(find.text('撤销'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 2900));
    expect(find.text('已保存这一笔'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('已保存这一笔'), findsNothing);
  });

  testWidgets('notice closes after the semantic duration for each type', (
    tester,
  ) async {
    await tester.pumpWidget(_host(withAction: false));
    await tester.tap(find.text('显示提示'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1400));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('已保存这一笔'), findsNothing);
  });

  testWidgets('notice can be swiped up and closed by the close action', (
    tester,
  ) async {
    await tester.pumpWidget(_host());
    await tester.tap(find.text('显示提示'));
    await tester.pump();
    await tester.drag(
      find.byKey(const ValueKey('app-notice')),
      const Offset(0, -120),
    );
    await tester.pumpAndSettle();
    expect(find.text('已保存这一笔'), findsNothing);

    await tester.tap(find.text('显示提示'));
    await tester.pump();
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();
    expect(find.text('已保存这一笔'), findsNothing);
  });

  testWidgets('dismiss is idempotent', (tester) async {
    await tester.pumpWidget(_host());
    await tester.tap(find.text('显示提示'));
    await tester.pump();
    AppNotice.dismiss();
    AppNotice.dismiss();
    await tester.pump();
    expect(find.text('已保存这一笔'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
