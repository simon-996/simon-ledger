import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/models/ai_draft.dart';
import 'package:simon_ledger_flutter/core/models/person.dart';
import 'package:simon_ledger_flutter/features/transactions/presentation/widgets/ai_person_resolution.dart';

void main() {
  testWidgets('missing person can be created and resolves the draft match', (
    tester,
  ) async {
    String? selected;
    String? createdName;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AiPersonResolution(
            match: const AiPersonMatch(sourceName: '小李', role: 'participant'),
            people: const [],
            busy: false,
            onSelected: (uuid) => selected = uuid,
            onIgnore: () {},
            onCreatePerson: (name) async {
              createdName = name;
              return Person()
                ..uuid = 'p-new'
                ..name = name;
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('新建“小李”'));
    await tester.pumpAndSettle();
    expect(createdName, '小李');
    expect(selected, 'p-new');
  });
}
