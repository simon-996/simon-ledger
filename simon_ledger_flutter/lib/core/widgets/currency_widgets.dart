import 'package:country_flags/country_flags.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'app_components.dart';
import 'app_inputs.dart';

const supportedCurrencyCodes = [
  'CNY',
  'USD',
  'EUR',
  'JPY',
  'GBP',
  'HKD',
  'MOP',
  'KRW',
  'TWD',
  'THB',
  'SGD',
  'MYR',
  'VND',
  'AUD',
  'CAD',
  'CHF',
];

String currencySymbol(String code) => switch (code.trim().toUpperCase()) {
  'CNY' || 'JPY' => '¥',
  'USD' => 'US\$',
  'EUR' => '€',
  'GBP' => '£',
  'HKD' => 'HK\$',
  'TWD' => 'NT\$',
  'MOP' => 'MOP\$',
  'SGD' => 'S\$',
  'THB' => '฿',
  'MYR' => 'RM',
  'KRW' => '₩',
  'AUD' => 'A\$',
  'CAD' => 'CA\$',
  'NZD' => 'NZ\$',
  'CHF' => 'Fr',
  'VND' => '₫',
  _ => '',
};

String currencyDisplayLabel(String code, {bool showName = true}) {
  final normalized = code.trim().toUpperCase();
  final symbol = currencySymbol(normalized);
  final unit = symbol.isEmpty ? normalized : '$symbol $normalized';
  return showName ? '$unit · ${currencyName(normalized)}' : unit;
}

String currencyName(String code) => switch (code.trim().toUpperCase()) {
  'CNY' => '人民币',
  'USD' => '美元',
  'EUR' => '欧元',
  'GBP' => '英镑',
  'JPY' => '日元',
  'HKD' => '港币',
  'TWD' => '新台币',
  'MOP' => '澳门元',
  'SGD' => '新加坡元',
  'THB' => '泰铢',
  'MYR' => '马来西亚林吉特',
  'KRW' => '韩元',
  'AUD' => '澳元',
  'CAD' => '加元',
  'NZD' => '新西兰元',
  'CHF' => '瑞士法郎',
  'VND' => '越南盾',
  _ => code.trim().toUpperCase(),
};

/// Local image assets avoid platform-dependent emoji rendering.
/// Currency mappings include EU for EUR and regional flags for HKD/MOP/TWD.
class CurrencyFlag extends StatelessWidget {
  const CurrencyFlag({super.key, required this.code, this.width = 24});
  final String code;
  final double width;

  @override
  Widget build(BuildContext context) {
    final normalized = code.trim().toUpperCase();
    final flag = CountryFlag.fromCurrencyCode(
      normalized,
      theme: ImageTheme(
        width: width,
        height: width * 2 / 3,
        shape: const RoundedRectangle(2),
      ),
    );
    return ExcludeSemantics(
      child: SizedBox(
        width: width,
        height: width * 2 / 3,
        child: flag.flagCode == null
            ? Icon(
                Icons.currency_exchange_rounded,
                size: width,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              )
            : flag,
      ),
    );
  }
}

class CurrencyLabel extends StatelessWidget {
  const CurrencyLabel({
    super.key,
    required this.code,
    this.showName = true,
    this.style,
  });
  final String code;
  final bool showName;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final normalized = code.trim().toUpperCase();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CurrencyFlag(code: normalized),
        const SizedBox(width: AppSpace.sm),
        Flexible(
          child: Text(
            currencyDisplayLabel(normalized, showName: showName),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
      ],
    );
  }
}

enum AppCurrencyBadgeMode { compact, standard, detailed }

/// Read-only currency identity: flag plus a code, symbol + code, or the full
/// localized name. The flag is never dropped in [AppCurrencyBadgeMode.compact].
class AppCurrencyBadge extends StatelessWidget {
  const AppCurrencyBadge({
    super.key,
    required this.code,
    this.mode = AppCurrencyBadgeMode.standard,
    this.style,
    this.flagWidth = AppIconSize.md,
  });

  final String code;
  final AppCurrencyBadgeMode mode;
  final TextStyle? style;
  final double flagWidth;

  @override
  Widget build(BuildContext context) {
    final normalized = code.trim().toUpperCase();
    final label = switch (mode) {
      AppCurrencyBadgeMode.compact => normalized,
      AppCurrencyBadgeMode.standard => currencyDisplayLabel(
        normalized,
        showName: false,
      ),
      AppCurrencyBadgeMode.detailed => currencyDisplayLabel(normalized),
    };
    final effectiveStyle =
        style ?? context.text.caption.copyWith(fontWeight: FontWeight.w600);
    return Semantics(
      label: currencyDisplayLabel(normalized),
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CurrencyFlag(code: normalized, width: flagWidth),
            const SizedBox(width: AppSpace.xs),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: effectiveStyle,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Adaptive multi-currency switcher.
///
/// One currency renders nothing (the surrounding [AppCurrencyBadge] owns the
/// read-only identity). Two or three currencies stay inline and fall back to
/// flag + code on tight widths. More than three collapse into a searchable
/// trigger so amounts are never squeezed.
class AppCurrencySwitcher extends StatelessWidget {
  const AppCurrencySwitcher({
    super.key,
    required this.currencies,
    required this.selected,
    required this.onChanged,
  });

  final List<String> currencies;
  final String selected;
  final ValueChanged<String> onChanged;

  List<String> get _normalized {
    final seen = <String>{};
    return [
      for (final raw in currencies)
        if (seen.add(raw.trim().toUpperCase())) raw.trim().toUpperCase(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final options = _normalized;
    if (options.length <= 1) return const SizedBox.shrink();
    final effectiveSelected = options.contains(selected.trim().toUpperCase())
        ? selected.trim().toUpperCase()
        : options.first;

    if (options.length > 3) {
      return _CurrencyTrigger(
        currencies: options,
        selected: effectiveSelected,
        onChanged: onChanged,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (!constraints.hasBoundedWidth) {
          return _CurrencyTrigger(
            currencies: options,
            selected: effectiveSelected,
            onChanged: onChanged,
          );
        }
        final textScale = (MediaQuery.textScalerOf(context).scale(14) / 14)
            .clamp(1.0, 2.0);
        final compact = constraints.maxWidth < options.length * 78 * textScale;
        return ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppLayout.minTapTarget),
          child: Row(
            children: [
              for (var index = 0; index < options.length; index++) ...[
                if (index > 0) const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: _CurrencyOption(
                    code: options[index],
                    selected: options[index] == effectiveSelected,
                    compact: compact,
                    onTap: () {
                      if (options[index] != effectiveSelected) {
                        onChanged(options[index]);
                      }
                    },
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _CurrencyOption extends StatelessWidget {
  const _CurrencyOption({
    required this.code,
    required this.selected,
    required this.compact,
    required this.onTap,
  });

  final String code;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final accent = colorScheme.primary;
    final background = AppSelectionStyles.background(
      context,
      selected: selected,
      accent: accent,
    );
    final borderColor = AppSelectionStyles.border(
      context,
      selected: selected,
      accent: accent,
    );
    return Semantics(
      button: true,
      selected: selected,
      label: '${currencyName(code)} ${currencyDisplayLabel(code)}',
      child: ExcludeSemantics(
        child: AnimatedContainer(
          key: ValueKey('currency-option-$code'),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : AppMotion.fast,
          curve: AppMotion.standard,
          decoration: BoxDecoration(
            color: background,
            borderRadius: AppBorderRadius.sm,
            border: Border.all(
              color: borderColor,
              width: AppSelectionStyles.borderWidth(selected: selected),
            ),
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: AppBorderRadius.sm,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: AppLayout.minTapTarget,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
                  child: Center(
                    child: AppCurrencyBadge(
                      code: code,
                      mode: compact
                          ? AppCurrencyBadgeMode.compact
                          : AppCurrencyBadgeMode.standard,
                      flagWidth: AppIconSize.sm,
                      style: context.text.actionSecondary.copyWith(
                        color: selected
                            ? colorScheme.primary
                            : colorScheme.onSurfaceVariant,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CurrencyTrigger extends StatelessWidget {
  const _CurrencyTrigger({
    required this.currencies,
    required this.selected,
    required this.onChanged,
  });

  final List<String> currencies;
  final String selected;
  final ValueChanged<String> onChanged;

  Future<void> _open(BuildContext context) async {
    final choice = await showAppCurrencyPicker(
      context: context,
      currencies: currencies,
      selected: selected,
    );
    if (choice != null && choice != selected) onChanged(choice);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final accent = colorScheme.primary;
    final background = AppSelectionStyles.background(
      context,
      selected: true,
      accent: accent,
    );
    final borderColor = AppSelectionStyles.border(
      context,
      selected: true,
      accent: accent,
    );
    return Semantics(
      button: true,
      label: '选择币种，当前 ${currencyDisplayLabel(selected)}',
      child: ExcludeSemantics(
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : AppMotion.fast,
          curve: AppMotion.standard,
          decoration: BoxDecoration(
            color: background,
            borderRadius: AppBorderRadius.pill,
            border: Border.all(
              color: borderColor,
              width: AppSelectionStyles.borderWidth(selected: true),
            ),
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: AppBorderRadius.pill,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: const ValueKey('currency-picker'),
              borderRadius: AppBorderRadius.pill,
              onTap: () => _open(context),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: AppLayout.minTapTarget,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.page,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppCurrencyBadge(
                        code: selected,
                        mode: AppCurrencyBadgeMode.standard,
                        flagWidth: AppIconSize.sm,
                      ),
                      const SizedBox(width: AppSpace.xs),
                      Icon(
                        Icons.expand_more_rounded,
                        size: AppIconSize.sm,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<String?> showAppCurrencyPicker({
  required BuildContext context,
  required List<String> currencies,
  required String selected,
}) {
  final picker = _AppCurrencyPickerSheet(
    currencies: currencies,
    selected: selected.trim().toUpperCase(),
  );
  if (MediaQuery.sizeOf(context).width >= AppLayout.wideWidth - 120) {
    return showDialog<String>(
      context: context,
      builder: (context) => Dialog(
        child: SizedBox(
          width: 420,
          child: Padding(
            padding: const EdgeInsets.only(top: AppSpace.xl - AppSpace.xs),
            child: picker,
          ),
        ),
      ),
    );
  }
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => picker,
  );
}

class _AppCurrencyPickerSheet extends StatefulWidget {
  const _AppCurrencyPickerSheet({
    required this.currencies,
    required this.selected,
  });

  final List<String> currencies;
  final String selected;

  @override
  State<_AppCurrencyPickerSheet> createState() =>
      _AppCurrencyPickerSheetState();
}

class _AppCurrencyPickerSheetState extends State<_AppCurrencyPickerSheet> {
  late final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final choices = widget.currencies
        .where(
          (code) =>
              currencyDisplayLabel(code).toLowerCase().contains(query) ||
              currencySymbol(code).toLowerCase().contains(query) ||
              currencyName(code).toLowerCase().contains(query),
        )
        .toList();
    final accent = Theme.of(context).colorScheme.primary;
    return LayoutBuilder(
      builder: (context, constraints) {
        final keyboard = MediaQuery.viewInsetsOf(context).bottom;
        final height = (constraints.maxHeight - keyboard - AppSpace.xl).clamp(
          0.0,
          MediaQuery.sizeOf(context).height * .7,
        );
        return Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpace.xl - AppSpace.xs,
            0,
            AppSpace.xl - AppSpace.xs,
            keyboard + AppSpace.xl - AppSpace.xs,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: height),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('选择币种', style: context.text.cardTitle),
                  const SizedBox(height: AppSpace.md),
                  AppSearchField(
                    controller: _searchController,
                    hint: '搜索币种',
                    onChanged: (value) => setState(() => _query = value),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  if (choices.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(AppSpace.xl),
                      child: Center(
                        child: Text('没有匹配的币种', style: context.text.caption),
                      ),
                    ),
                  for (final code in choices)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpace.xs),
                      child: Semantics(
                        selected: code == widget.selected,
                        button: true,
                        child: AnimatedContainer(
                          key: ValueKey('currency-result-$code'),
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : AppMotion.fast,
                          curve: AppMotion.standard,
                          decoration: BoxDecoration(
                            color: AppSelectionStyles.background(
                              context,
                              selected: code == widget.selected,
                              accent: accent,
                            ),
                            borderRadius: AppBorderRadius.sm,
                            border: Border.all(
                              color: AppSelectionStyles.border(
                                context,
                                selected: code == widget.selected,
                                accent: accent,
                              ),
                              width: AppSelectionStyles.borderWidth(
                                selected: code == widget.selected,
                              ),
                            ),
                          ),
                          child: Material(
                            color: Colors.transparent,
                            borderRadius: AppBorderRadius.sm,
                            clipBehavior: Clip.antiAlias,
                            child: ListTile(
                              leading: CurrencyFlag(code: code),
                              title: Text(currencyDisplayLabel(code)),
                              trailing: code == widget.selected
                                  ? const Icon(Icons.check_rounded)
                                  : null,
                              onTap: () => Navigator.pop(context, code),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
