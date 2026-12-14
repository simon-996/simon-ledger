import 'package:flutter/material.dart';
import 'package:simon_ledger_flutter/core/widgets/app_buttons.dart';
import 'package:simon_ledger_flutter/core/theme/app_tokens.dart';

import '../../../../core/network/friendly_error.dart';
import '../../../../core/widgets/app_components.dart';
import '../../../../core/widgets/app_inputs.dart';

const int maxCustomCategoryNameLength = 24;

/// Opens the custom category manager.
///
/// Every edit (add, rename, reorder, delete) is written back right away through
/// [onChanged]; the sheet no longer returns a list, so callers own persistence.
/// The sheet waits for each write before accepting the next one, and restores
/// the previous list when a write fails.
Future<void> showTransactionCategoryManagerSheet({
  required BuildContext context,
  required List<String> customCategories,
  required bool isIncome,
  required Future<void> Function(List<String>) onChanged,
  String? ledgerName,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => _CategoryManagerSheet(
      customCategories: customCategories,
      isIncome: isIncome,
      ledgerName: ledgerName,
      onChanged: onChanged,
    ),
  );
}

class _CategoryManagerSheet extends StatefulWidget {
  const _CategoryManagerSheet({
    required this.customCategories,
    required this.isIncome,
    required this.onChanged,
    this.ledgerName,
  });

  final List<String> customCategories;
  final bool isIncome;
  final Future<void> Function(List<String>) onChanged;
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
      content: AppTextField(
        key: const ValueKey('category-manager-name-input'),
        controller: _controller,
        label: '分类名称',
        hint: '例如：门票、伴手礼、滑雪',
        autofocus: true,
        maxLength: maxCustomCategoryNameLength,
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        AppButton.text(
          label: '取消',
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppButton.primary(
          key: const ValueKey('category-manager-name-confirm'),
          label: '确定',
          onPressed: () => Navigator.of(context).pop(_controller.text),
        ),
      ],
    );
  }
}

class _CategoryManagerSheetState extends State<_CategoryManagerSheet> {
  late final List<String> _categories = List.of(widget.customCategories);

  /// A write is in flight. Every entry point is disabled until it settles so a
  /// second edit can never race the list the caller is persisting.
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final title = widget.isIncome ? '收入自定义分类' : '支出自定义分类';
    final subtitle = widget.ledgerName == null
        ? '拖动排序，修改会立即保存；删除不会改动历史流水。'
        : '${widget.ledgerName} · 同名账本成员会同步这些分类；修改会立即保存，删除不会改动历史流水。';

    return PopScope(
      canPop: !_saving,
      child: Padding(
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
                    if (_saving)
                      Padding(
                        padding: const EdgeInsets.only(left: AppSpace.sm),
                        child: Semantics(
                          liveRegion: true,
                          label: '保存中',
                          child: SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: colorScheme.primary,
                            ),
                          ),
                        ),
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
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: colorScheme.onSurfaceVariant),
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
                        onReorderItem: _reorder,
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
                                leading: _saving
                                    ? Icon(
                                        Icons.drag_indicator_rounded,
                                        color: colorScheme.onSurfaceVariant
                                            .withValues(alpha: 0.38),
                                      )
                                    : ReorderableDragStartListener(
                                        key: ValueKey(
                                          'category-manager-drag-$category',
                                        ),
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
                                  enabled: !_saving,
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
                  onPressed: _saving ? null : _add,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _add() async {
    if (_saving) return;
    final value = await _askName(title: '添加分类');
    if (value == null || !mounted) return;
    await _commit([..._categories, value]);
  }

  Future<void> _rename(String category) async {
    if (_saving) return;
    final value = await _askName(title: '重命名分类', initial: category);
    if (value == null || !mounted || value == category) return;
    final index = _categories.indexOf(category);
    if (index < 0) return;
    final next = List<String>.of(_categories)..[index] = value;
    await _commit(next);
  }

  void _reorder(int oldIndex, int newIndex) {
    if (_saving) return;
    final next = List<String>.of(_categories);
    final item = next.removeAt(oldIndex);
    next.insert(newIndex, item);
    _commit(next);
  }

  /// Applies [next] optimistically, then waits for the caller to persist it.
  /// A failed write restores the list it replaced and tells the user why.
  Future<void> _commit(List<String> next) async {
    if (_saving) return;
    final previous = List<String>.of(_categories);
    setState(() {
      _saving = true;
      _categories
        ..clear()
        ..addAll(next);
    });
    try {
      await widget.onChanged(List<String>.of(next));
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _categories
          ..clear()
          ..addAll(previous);
      });
      AppNotice.error(
        context,
        FriendlyError.message(error, fallback: '分类没能保存，已恢复之前的设置。'),
      );
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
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
    if (_saving) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除分类？'),
        content: Text('删除「$category」不会改动已经记录的历史流水，只影响以后选择分类。'),
        actions: [
          AppButton.text(
            label: '取消',
            onPressed: () => Navigator.of(context).pop(false),
          ),
          AppButton.destructive(
            key: const ValueKey('category-manager-delete-confirm'),
            label: '删除',
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _commit([..._categories]..remove(category));
  }
}
