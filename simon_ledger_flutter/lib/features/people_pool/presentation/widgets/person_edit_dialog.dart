import 'package:flutter/material.dart';
import 'package:simon_ledger_flutter/core/theme/app_tokens.dart';

import '../../../../core/config/avatar_config.dart';
import '../../../../core/models/person.dart';

class PersonEditDialog extends StatefulWidget {
  const PersonEditDialog({super.key, this.person, this.initialName});

  final Person? person;
  final String? initialName;

  @override
  State<PersonEditDialog> createState() => _PersonEditDialogState();
}

class _PersonEditDialogState extends State<PersonEditDialog> {
  late final TextEditingController _nameController;
  late String _selectedAvatar;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.person?.name ?? widget.initialName ?? '',
    );
    _selectedAvatar = AvatarConfig.normalizeAvatar(widget.person?.avatar ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canSubmit = _nameController.text.trim().isNotEmpty;
    final colorScheme = Theme.of(context).colorScheme;

    return Dialog(
      // Dialog already lifts itself by MediaQuery.viewInsets; adding the
      // keyboard height again would collapse the scrollable body to zero.
      insetPadding: const EdgeInsets.fromLTRB(
        AppSpace.xl - AppSpace.xs,
        AppSpace.xl,
        AppSpace.xl - AppSpace.xs,
        AppSpace.xl,
      ),
      clipBehavior: Clip.antiAlias,
      backgroundColor: colorScheme.surface,
      shape: RoundedRectangleBorder(borderRadius: AppBorderRadius.card),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440, maxHeight: 560),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.xl,
                AppSpace.xl - AppSpace.xxs,
                AppSpace.lg,
                AppSpace.compactInset,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.person == null ? '新增人员' : '编辑人员',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.xl,
                  0,
                  AppSpace.xl,
                  AppSpace.lg,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        key: const ValueKey('person-dialog-avatar-preview'),
                        width: 76,
                        height: 76,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: colorScheme.primary.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          _selectedAvatar,
                          style: const TextStyle(
                            fontSize: AppAvatarSize.lg,
                            height: 1,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _nameController,
                      autofocus: widget.person == null,
                      decoration: const InputDecoration(
                        labelText: '人员名称',
                        hintText: '例如：小明',
                        prefixIcon: Icon(Icons.badge_outlined),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '选择头像',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: AvatarConfig.avatars.map((avatar) {
                        return ChoiceChip(
                          label: SizedBox(
                            width: 30,
                            height: 30,
                            child: Center(
                              child: Text(
                                avatar,
                                style: const TextStyle(
                                  fontSize: AppAvatarSize.md,
                                  height: 1,
                                ),
                              ),
                            ),
                          ),
                          showCheckmark: false,
                          side: BorderSide.none,
                          selected: avatar == _selectedAvatar,
                          onSelected: (_) =>
                              setState(() => _selectedAvatar = avatar),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ),
            Divider(
              height: 1,
              color: colorScheme.outlineVariant.withValues(alpha: 0.6),
            ),
            Padding(
              key: const ValueKey('person-dialog-actions'),
              padding: const EdgeInsets.fromLTRB(
                AppSpace.xl - AppSpace.xs,
                AppSpace.md,
                AppSpace.xl - AppSpace.xs,
                AppSpace.lg,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('取消'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: canSubmit
                          ? () {
                              final name = _nameController.text.trim();
                              if (name.isNotEmpty) {
                                Navigator.of(context).pop(
                                  (widget.person == null
                                        ? Person()
                                        : Person.copy(widget.person!))
                                    ..uuid =
                                        widget.person?.uuid ??
                                        DateTime.now().microsecondsSinceEpoch
                                            .toString()
                                    ..name = name
                                    ..avatar = _selectedAvatar
                                    ..linkedUserUuid =
                                        widget.person?.linkedUserUuid,
                                );
                              }
                            }
                          : null,
                      child: const Text('保存'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
