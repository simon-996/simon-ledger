import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';
import 'package:simon_ledger_flutter/core/widgets/app_selection.dart';
import 'package:simon_ledger_flutter/features/people_pool/presentation/widgets/person_edit_dialog.dart';

void main() {
  testWidgets('person edit dialog uses preview first tonal avatar choices', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const Scaffold(body: PersonEditDialog()),
      ),
    );

    expect(
      find.byKey(const ValueKey('person-dialog-avatar-preview')),
      findsOneWidget,
    );
    expect(find.text('选择头像'), findsOneWidget);
    expect(find.text('确定'), findsNothing);
    expect(find.widgetWithText(FilledButton, '保存'), findsOneWidget);

    final avatarChips = tester.widgetList<AppSelectionChip>(
      find.byType(AppSelectionChip),
    );
    expect(avatarChips, isNotEmpty);
    expect(avatarChips.where((chip) => chip.selected), hasLength(1));
  });

  testWidgets('person dialog keeps actions on screen above the keyboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    tester.view.viewInsets = const FakeViewPadding(bottom: 960);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const Scaffold(body: PersonEditDialog()),
      ),
    );
    await tester.pumpAndSettle();

    final actions = find.byKey(const ValueKey('person-dialog-actions'));
    expect(actions, findsOneWidget);
    expect(tester.getBottomRight(actions).dy, lessThanOrEqualTo(480));
    expect(find.widgetWithText(FilledButton, '保存'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('person-dialog-avatar-preview')),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
