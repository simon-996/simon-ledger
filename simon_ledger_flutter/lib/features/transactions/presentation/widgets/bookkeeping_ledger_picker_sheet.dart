part of 'bookkeeping_tab.dart';

class _LedgerPickerSheet extends StatefulWidget {
  const _LedgerPickerSheet({
    required this.ledgers,
    required this.selectedLedgerUuid,
    required this.peopleById,
  });

  final List<Ledger> ledgers;
  final String? selectedLedgerUuid;
  final Map<String, Person> peopleById;

  @override
  State<_LedgerPickerSheet> createState() => _LedgerPickerSheetState();
}

class _LedgerPickerSheetState extends State<_LedgerPickerSheet> {
  final _searchController = TextEditingController();
  String _keyword = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final visibleLedgers = _keyword.isEmpty
        ? widget.ledgers
        : widget.ledgers.where(_matchesKeyword).toList();

    return FractionallySizedBox(
      heightFactor: 0.78,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.modal,
            0,
            AppSpace.modal,
            AppSpace.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '选择所属账本',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: AppTheme.headingWeight,
                      ),
                    ),
                  ),
                  Text(
                    '${visibleLedgers.length}/${widget.ledgers.length}',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.md),
              _LedgerPickerSearchField(
                controller: _searchController,
                onChanged: (value) {
                  setState(() => _keyword = value.trim().toLowerCase());
                },
              ),
              const SizedBox(height: AppSpace.md),
              Expanded(
                child: visibleLedgers.isEmpty
                    ? const AppEmptyState(
                        icon: Icons.search_off_rounded,
                        title: '没有匹配的账本',
                        message: '换个账本名称试试。',
                      )
                    : ListView.separated(
                        clipBehavior: Clip.hardEdge,
                        itemCount: visibleLedgers.length,
                        separatorBuilder: (context, index) =>
                            const SizedBox(height: AppSpace.sm),
                        itemBuilder: (context, index) {
                          final item = visibleLedgers[index];
                          final selected =
                              item.uuid == widget.selectedLedgerUuid;
                          return _LedgerPickerItem(
                            ledger: item,
                            peopleById: widget.peopleById,
                            selected: selected,
                            onTap: () => Navigator.of(context).pop(item.uuid),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool _matchesKeyword(Ledger ledger) {
    final keyword = _keyword;
    if (keyword.isEmpty) return true;
    return ledger.name.trim().toLowerCase().contains(keyword) ||
        ledger.displayCode.toLowerCase().contains(keyword) ||
        ledger.baseCurrencyCode.toLowerCase().contains(keyword);
  }
}

class _LedgerPickerSearchField extends StatelessWidget {
  const _LedgerPickerSearchField({
    required this.controller,
    required this.onChanged,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return AppSearchField(
      controller: controller,
      hint: '搜索账本名称',
      onChanged: onChanged,
    );
  }
}

class _LedgerPickerItem extends StatelessWidget {
  const _LedgerPickerItem({
    required this.ledger,
    required this.peopleById,
    required this.selected,
    required this.onTap,
  });

  final Ledger ledger;
  final Map<String, Person> peopleById;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final metadataStyle = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: colorScheme.onSurfaceVariant.withValues(alpha: 0.72),
      fontWeight: FontWeight.w500,
    );
    final localManualPeople = ledger.personUuids
        .map((uuid) => personOrFallback(peopleById, uuid, name: '人员'))
        .where((person) => person.linkedUserUuid == null && !person.isDeleted)
        .toList();
    final hasPeople = ledger.members.isNotEmpty || localManualPeople.isNotEmpty;
    final backgroundColor = selected
        ? colorScheme.primaryContainer.withValues(alpha: 0.76)
        : colorScheme.surfaceContainerHigh.withValues(alpha: 0.88);
    final borderColor = selected
        ? colorScheme.primary.withValues(alpha: 0.72)
        : colorScheme.outlineVariant.withValues(alpha: 0.92);

    return AnimatedContainer(
      duration: AppMotion.fast,
      curve: AppMotion.standard,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: AppBorderRadius.control,
        border: Border.all(color: borderColor, width: selected ? 1.3 : 1),
      ),
      child: Material(
        color: AppPalette.transparent,
        borderRadius: AppBorderRadius.control,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: AppBorderRadius.control,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.md,
              vertical: AppSpace.compactInset,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        ledger.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: AppTheme.headingWeight),
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    _LedgerMetaChip(
                      icon: Icons.currency_exchange_rounded,
                      label: ledger.baseCurrencyCode,
                    ),
                    if (ledger.isShared) ...[
                      const SizedBox(width: AppSpace.xsPlus),
                      _LedgerMetaChip(
                        icon: Icons.group_outlined,
                        label: '${ledger.memberCount} 人共享',
                      ),
                    ],
                    if (selected) ...[
                      const SizedBox(width: AppSpace.sm),
                      Icon(
                        Icons.check_circle_rounded,
                        color: colorScheme.primary,
                        size: 20,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: AppSpace.xs),
                Text(
                  ledger.displayCode,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: metadataStyle,
                ),
                if (hasPeople) ...[
                  const SizedBox(height: AppSpace.sm),
                  AppLedgerPeopleChips(
                    sharedMembers: ledger.members,
                    localManualPeople: localManualPeople,
                    peopleById: peopleById,
                    singleLine: true,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LedgerMetaChip extends StatelessWidget {
  const _LedgerMetaChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.sm,
        vertical: AppSpace.xs,
      ),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.7),
        borderRadius: AppBorderRadius.pill,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: colorScheme.onSurfaceVariant),
          const SizedBox(width: AppSpace.xs),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
