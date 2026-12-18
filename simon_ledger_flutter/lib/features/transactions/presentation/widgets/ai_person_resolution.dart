import 'package:flutter/material.dart';
import 'package:simon_ledger_flutter/core/theme/app_tokens.dart';

import '../../../../core/models/ai_draft.dart';
import '../../../../core/models/person.dart';
import '../../../../core/widgets/app_buttons.dart';

/// Keep original speech and resolution actions out of input labels.
class AiPersonResolution extends StatelessWidget {
  const AiPersonResolution({
    super.key,
    required this.match,
    required this.people,
    required this.busy,
    required this.onSelected,
    required this.onIgnore,
    this.onCreatePerson,
    this.missingIdentity = false,
  });

  final AiPersonMatch match;
  final List<Person> people;
  final bool busy;
  final ValueChanged<String> onSelected;
  final VoidCallback onIgnore;
  final Future<Person?> Function(String name)? onCreatePerson;
  final bool missingIdentity;

  @override
  Widget build(BuildContext context) {
    final suggested = match.candidatePersonUuids.toSet();
    final options = [
      ...people.where((person) => suggested.contains(person.uuid)),
      ...people.where((person) => !suggested.contains(person.uuid)),
    ];
    final role = match.role == 'payer' ? '付款人' : '分摊成员';
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('“${match.sourceName}”的$role尚未确认，请选择账本人员。'),
          if (missingIdentity) const Text('这位人员当前不在账本中，请重新选择'),
          const SizedBox(height: AppSpace.xsPlus),
          DropdownButtonFormField<String>(
            isExpanded: true,
            decoration: InputDecoration(labelText: '选择$role'),
            items: options
                .map(
                  (person) => DropdownMenuItem(
                    value: person.uuid,
                    child: Text(person.name),
                  ),
                )
                .toList(),
            onChanged: busy
                ? null
                : (value) {
                    if (value != null) onSelected(value);
                  },
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 4,
              children: [
                if (onCreatePerson != null &&
                    (match.personUuid == null || missingIdentity))
                  AppButton.text(
                    buttonKey: ValueKey(
                      'ai-person-create-${match.role}-${match.sourceName}',
                    ),
                    label: '新建“${match.sourceName}”',
                    icon: Icons.person_add_alt_1_rounded,
                    onPressed: busy
                        ? null
                        : () async {
                            final person = await onCreatePerson!(
                              match.sourceName.trim(),
                            );
                            if (person != null && context.mounted) {
                              onSelected(person.uuid);
                            }
                          },
                  ),
                AppButton.text(
                  label: '忽略本次识别',
                  onPressed: busy ? null : onIgnore,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
