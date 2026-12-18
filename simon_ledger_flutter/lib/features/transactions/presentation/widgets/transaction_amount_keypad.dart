import 'package:flutter/material.dart';
import 'package:simon_ledger_flutter/core/theme/app_tokens.dart';

import '../../../../core/utils/amount_expression.dart';

/// Compact calculator keys used while entering a transaction amount.
class BookkeepingAmountKeypad extends StatelessWidget {
  const BookkeepingAmountKeypad({
    super.key,
    required this.controller,
    required this.focusNode,
    this.enabled = true,
    this.showPreview = true,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final bool showPreview;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showPreview)
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) {
              final preview = bookkeepingExpressionPreview(value.text);
              if (preview == null) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.sm),
                child: Text(
                  preview,
                  key: const ValueKey('bookkeeping-expression-preview'),
                  textAlign: TextAlign.right,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              );
            },
          ),
        _KeyRow(
          children: [
            _key(context, '清空', () => _clear(), flex: 2, keyId: 'clear'),
            _key(context, '⌫', () => _backspace(), keyId: 'backspace'),
            _key(context, '÷', () => _insert('÷'), keyId: 'divide'),
          ],
        ),
        const SizedBox(height: AppSpace.xsPlus),
        _KeyRow(
          children: [
            _digit(context, '7'),
            _digit(context, '8'),
            _digit(context, '9'),
            _key(context, '×', () => _insert('×'), keyId: 'multiply'),
          ],
        ),
        const SizedBox(height: AppSpace.xsPlus),
        _KeyRow(
          children: [
            _digit(context, '4'),
            _digit(context, '5'),
            _digit(context, '6'),
            _key(context, '−', () => _insert('−'), keyId: 'minus'),
          ],
        ),
        const SizedBox(height: AppSpace.xsPlus),
        _KeyRow(
          children: [
            _digit(context, '1'),
            _digit(context, '2'),
            _digit(context, '3'),
            _key(context, '+', () => _insert('+'), keyId: 'plus'),
          ],
        ),
        const SizedBox(height: AppSpace.xsPlus),
        _KeyRow(
          children: [
            _key(context, '.', () => _insert('.'), keyId: 'dot'),
            _digit(context, '0'),
            _key(context, '=', _equals, keyId: 'equals', filled: true, flex: 2),
          ],
        ),
      ],
    );
  }

  Widget _digit(BuildContext context, String digit) =>
      _key(context, digit, () => _insert(digit), keyId: digit);

  Widget _key(
    BuildContext context,
    String label,
    VoidCallback onPressed, {
    required String keyId,
    int flex = 1,
    bool filled = false,
  }) {
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
      padding: const WidgetStatePropertyAll(EdgeInsets.zero),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
    );
    final child = filled
        ? FilledButton(
            key: ValueKey('bookkeeping-key-$keyId'),
            onPressed: enabled ? onPressed : null,
            style: style,
            child: Text(label),
          )
        : OutlinedButton(
            key: ValueKey('bookkeeping-key-$keyId'),
            onPressed: enabled ? onPressed : null,
            style: style,
            child: Text(label),
          );
    return Expanded(flex: flex, child: child);
  }

  void _insert(String value) {
    if (!enabled) return;
    final selection = controller.selection;
    final text = controller.text;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;
    final next = text.replaceRange(start, end, value);
    controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + value.length),
    );
    focusNode.requestFocus();
  }

  void _backspace() {
    if (!enabled) return;
    final selection = controller.selection;
    final text = controller.text;
    if (!selection.isValid || selection.isCollapsed) {
      final offset = selection.isValid ? selection.start : text.length;
      if (offset <= 0) return;
      controller.value = TextEditingValue(
        text: text.substring(0, offset - 1) + text.substring(offset),
        selection: TextSelection.collapsed(offset: offset - 1),
      );
    } else {
      controller.value = TextEditingValue(
        text: text.replaceRange(selection.start, selection.end, ''),
        selection: TextSelection.collapsed(offset: selection.start),
      );
    }
    focusNode.requestFocus();
  }

  void _clear() {
    if (!enabled) return;
    controller.clear();
    focusNode.requestFocus();
  }

  void _equals() {
    if (!enabled) return;
    final value = tryEvaluateBookkeepingAmount(controller.text);
    if (value == null) return;
    controller.value = TextEditingValue(
      text: value.toStringAsFixed(2),
      selection: TextSelection.collapsed(
        offset: value.toStringAsFixed(2).length,
      ),
    );
    focusNode.requestFocus();
  }
}

class _KeyRow extends StatelessWidget {
  const _KeyRow({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var index = 0; index < children.length; index++) ...[
          if (index > 0) const SizedBox(width: AppSpace.xsPlus),
          children[index],
        ],
      ],
    );
  }
}
