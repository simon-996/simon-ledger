import 'package:flutter/material.dart';
import 'package:simon_ledger_flutter/core/widgets/app_buttons.dart';
import 'package:simon_ledger_flutter/core/theme/app_tokens.dart';

import '../../../../core/widgets/app_components.dart';

const int maxCustomCategoryNameLength = 24;

Future<List<String>?> showTransactionCategoryManagerSheet({
  required BuildContext context,
  required List<String> customCategories,
  required bool isIncome,
  String? ledgerName,
}) {
  return showModalBottomSheet<List<String>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => _CategoryManagerSheet(
      customCategories: customCategories,
      isIncome: isIncome,
      ledgerName: ledgerName,
    ),
  );
}

class _CategoryManagerSheet extends StatefulWidget {
  const _CategoryManagerSheet({
    required this.customCategories,
    required this.isIncome,
    this.ledgerName,
  });

  final List<String> customCategories;
  final bool isIncome;
  final String? ledgerName;

  @override
  State<_CategoryManagerSheet> createState() => _CategoryManagerSheetState();
}

class _CategoryNameDialog extends StatefulWidget {
  const _CategoryNameDialog({required this.title, this.initial});

  final String title;
  final String? initial;

  @override
  State<_CategoryNameDialog> createState() => _CategoryNameDialogState();
}

class _CategoryNameDialogState extends State<_CategoryNameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: const ValueKey('category-manager-name-input'),
        controller: _controller,
        autofocus: true,
        maxLength: maxCustomCategoryNameLength,
        decoration: const InputDecoration(
          labelText: '分类名称',
          hintText: '例如：门票、伴手礼、滑雪',
        ),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const ValueKey('category-manager-name-confirm'),
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('确定'),
        ),
      ],
    );
  }
}

class _CategoryManagerSheetState extends State<_CategoryManagerSheet> {
  late final List<String> _categories = List.of(widget.customCategories);

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final title = widget.isIncome ? '收入自定义分类' : '支出自定义分类';
    final subtitle = widget.ledgerName == null
        ? '拖动排序；删除不会改动历史流水。'
        : '${widget.ledgerName} · 同名账本成员会同步这些分类；删除不会改动历史流水。';

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.78,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.xl - AppSpace.xs,
                0,
                AppSpace.controlInset,
                AppSpace.compactInset,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    key: const ValueKey('category-manager-done'),
                    onPressed: () =>
                        Navigator.of(context).pop(List.of(_categories)),
                    child: const Text('完成'),
                  ),
                ],
              ),
            ),
            Flexible(
              child: _categories.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpace.xl - AppSpace.xs,
                        AppSpace.lg,
                        AppSpace.xl - AppSpace.xs,
                        AppSpace.xl,
                      ),
                      child: Text(
                        '还没有自定义分类。用下面的按钮添加第一个。',
                        key: const ValueKey('category-manager-empty'),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : ReorderableListView.builder(
                      key: const ValueKey('category-manager-list'),
                      shrinkWrap: true,
                      buildDefaultDragHandles: false,
                      padding: const EdgeInsets.fromLTRB(
                        AppSpace.lg,
                        0,
                        AppSpace.lg,
                        AppSpace.sm,
                      ),
                      itemCount: _categories.length,
                      onReorderItem: (oldIndex, newIndex) {
                        setState(() {
                          final item = _categories.removeAt(oldIndex);
                          _categories.insert(newIndex, item);
                        });
                      },
                      itemBuilder: (context, index) {
                        final category = _categories[index];
                        return Padding(
                          key: ValueKey('category-manager-item-$category'),
                          padding: const EdgeInsets.only(bottom: AppSpace.sm),
                          child: Material(
                            color: colorScheme.surfaceContainerLow,
                            borderRadius: AppBorderRadius.control,
                            child: ListTile(
                              shape: RoundedRectangleBorder(
                                borderRadius: AppBorderRadius.control,
                              ),
                              leading: ReorderableDragStartListener(
                                index: index,
                                child: Icon(
                                  Icons.drag_indicator_rounded,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                              title: Text(category),
                              trailing: PopupMenuButton<String>(
                                key: ValueKey(
                                  'category-manager-menu-$category',
                                ),
                                tooltip: '分类操作',
                                onSelected: (action) {
                                  if (action == 'rename') {
                                    _rename(category);
                                  } else if (action == 'delete') {
                                    _delete(category);
                                  }
                                },
                                itemBuilder: (context) => [
                                  PopupMenuItem(
                                    value: 'rename',
                                    child: Text(
                                      '重命名',
                                      key: ValueKey(
                                        'category-manager-rename-$category',
                                      ),
                                    ),
                                  ),
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: Text(
                                      '删除',
                                      key: ValueKey(
                                        'category-manager-delete-$category',
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.xl - AppSpace.xs,
                AppSpace.sm,
                AppSpace.xl - AppSpace.xs,
                AppSpace.xl - AppSpace.xs,
              ),
              child: AppButton.secondary(
                key: const ValueKey('category-manager-add'),
                label: '添加自定义分类',
                icon: Icons.add_rounded,
                expand: true,
                onPressed: _add,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _add() async {
    final value = await _askName(title: '添加分类');
    if (value == null || !mounted) return;
    setState(() => _categories.add(value));
  }

  Future<void> _rename(String category) async {
    final value = await _askName(title: '重命名分类', initial: category);
    if (value == null || !mounted || value == category) return;
    setState(() {
      final index = _categories.indexOf(category);
      if (index >= 0) _categories[index] = value;
    });
  }

  Future<String?> _askName({required String title, String? initial}) async {
    final result = await showDialog<String>(
      context: context,
      builder: (context) => _CategoryNameDialog(title: title, initial: initial),
    );
    final name = result?.trim();
    if (name == null || name.isEmpty) return null;
    if (name.length > maxCustomCategoryNameLength) {
      if (mounted) {
        AppNotice.error(context, '分类名称不能超过 $maxCustomCategoryNameLength 个字符');
      }
      return null;
    }
    if (_categories.contains(name)) {
      if (mounted) AppNotice.error(context, '分类已存在');
      return null;
    }
    return name;
  }

  Future<void> _delete(String category) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除分类？'),
        content: Text('删除「$category」不会改动已经记录的历史流水，只影响以后选择分类。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            key: const ValueKey('category-manager-delete-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _categories.remove(category));
  }
}
