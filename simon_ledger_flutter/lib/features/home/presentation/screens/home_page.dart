import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/di/providers.dart';
import '../../../../core/models/ledger.dart';
import '../../../../core/models/person.dart';
import '../../../../core/network/friendly_error.dart';
import '../../../../core/preferences/last_selected_ledger_preference.dart';
import '../../../../core/preferences/onboarding_preference.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_components.dart';
import '../../../../core/widgets/app_floating_tab_bar.dart';
import '../../../../core/widgets/app_glass.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../auth/presentation/widgets/account_tab.dart';
import '../../../conflicts/presentation/screens/conflict_center_page.dart';
import '../../../conflicts/presentation/widgets/conflict_entry_widgets.dart';
import '../../../transactions/presentation/widgets/bookkeeping_tab.dart';
import '../../../ledgers/presentation/widgets/ledger_list_tab.dart';
import '../../../ledgers/presentation/widgets/create_ledger_sheet.dart';
import '../../../ledgers/presentation/widgets/ledger_invite_widgets.dart';
import '../../../ledgers/presentation/screens/ledger_dashboard_page.dart';
import '../../../ledgers/presentation/providers/ledger_provider.dart';
import '../../../ledgers/presentation/providers/ledger_stats_provider.dart';
import '../../../onboarding/presentation/widgets/onboarding_flow.dart';
import '../../../people_pool/presentation/providers/person_provider.dart';
import '../../../statistics/presentation/widgets/statistics_tab.dart';
import '../../../transactions/presentation/providers/transaction_provider.dart';

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key, this.initialIndex = 0});

  final int initialIndex;

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  late int _currentIndex;
  late final PageController _pageController;
  late final ValueNotifier<double> _pageProgress;
  int _bookkeepingRevision = 0;
  String? _requestedBookkeepingLedgerUuid;
  int _pageMotionToken = 0;
  bool _pageMotionLocked = false;
  bool _checkingOnboarding = false;
  bool _onboardingShown = false;
  final ValueNotifier<bool> _navigationVisible = ValueNotifier<bool>(true);

  static const _destinations = [
    AppTabDestination(icon: CupertinoIcons.square_list, label: '记账'),
    AppTabDestination(icon: CupertinoIcons.book, label: '账本'),
    AppTabDestination(icon: CupertinoIcons.chart_bar, label: '统计'),
    AppTabDestination(icon: CupertinoIcons.person_crop_circle, label: '我的'),
  ];

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: _currentIndex);
    _pageProgress = ValueNotifier<double>(_currentIndex.toDouble());
    _pageController.addListener(_syncPageProgress);
  }

  @override
  void dispose() {
    _pageController
      ..removeListener(_syncPageProgress)
      ..dispose();
    _pageProgress.dispose();
    _navigationVisible.dispose();
    super.dispose();
  }

  void _syncPageProgress() {
    if (!_pageController.hasClients) return;
    final page = _pageController.page;
    if (page == null) return;
    final next = page.clamp(0.0, _destinations.length - 1).toDouble();
    if ((_pageProgress.value - next).abs() < 0.001) return;
    _pageProgress.value = next;
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }

    if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta ?? 0;
      if (delta > 2 && notification.metrics.pixels > 60) {
        _setNavigationVisible(false);
      } else if (delta < -2 || notification.metrics.pixels <= 0) {
        _setNavigationVisible(true);
      }
    } else if (notification is ScrollEndNotification &&
        notification.metrics.pixels <= 0) {
      _setNavigationVisible(true);
    }
    return false;
  }

  void _setNavigationVisible(bool visible) {
    if (!mounted || _navigationVisible.value == visible) return;
    _navigationVisible.value = visible;
  }

  void _selectTab(int index) {
    if (index == _currentIndex) return;
    if (index != 0) {
      FocusManager.instance.primaryFocus?.unfocus();
    }
    _navigationVisible.value = true;
    setState(() {
      _currentIndex = index;
    });
    _moveToPage(index);
  }

  void _handlePageChanged(int index) {
    if (_pageMotionLocked || index == _currentIndex) return;
    HapticFeedback.selectionClick();
    if (index != 0) {
      FocusManager.instance.primaryFocus?.unfocus();
    }
    _navigationVisible.value = true;
    setState(() {
      _currentIndex = index;
    });
  }

  void _moveToPage(int index, {bool animate = true}) {
    if (!_pageController.hasClients) return;

    final wide =
        MediaQuery.sizeOf(context).width >= AppTheme.navigationBreakpoint;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (!animate || wide || reduceMotion) {
      _pageMotionToken++;
      _pageMotionLocked = false;
      _pageProgress.value = index.toDouble();
      _pageController.jumpToPage(index);
      return;
    }

    final token = ++_pageMotionToken;
    _pageMotionLocked = true;
    _pageController
        .animateToPage(
          index,
          duration: AppMotion.normal,
          curve: AppMotion.emphasized,
        )
        .whenComplete(() {
          if (!mounted || token != _pageMotionToken) return;
          _pageMotionLocked = false;
        });
  }

  void _unlockPageMotion() {
    _pageMotionToken++;
    _pageMotionLocked = false;
  }

  @override
  Widget build(BuildContext context) {
    // 监听 Provider
    final ledgersAsyncValue = ref.watch(ledgerProvider);
    final platformGestureSettings =
        MediaQuery.maybeGestureSettingsOf(context) ??
        const DeviceGestureSettings(touchSlop: kTouchSlop);
    final conflictCount = ref.watch(conflictCountProvider);
    final hasLedgers = ledgersAsyncValue.value?.isNotEmpty == true;

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= AppTheme.navigationBreakpoint;

        return AppBackdrop(
          child: Scaffold(
            backgroundColor: AppPalette.transparent,
            resizeToAvoidBottomInset: false,
            extendBody: !wide,
            body: SafeArea(
              top: true,
              bottom: wide,
              child: Row(
                children: [
                  if (wide)
                    AppGlassSidebar(
                      key: const ValueKey('home-navigation-rail'),
                      selectedIndex: _currentIndex,
                      destinations: _destinations,
                      onSelected: _selectTab,
                    ),
                  Expanded(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: AppTheme.contentMaxWidth,
                        ),
                        child: Column(
                          children: [
                            if (conflictCount > 0)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  AppTheme.pagePadding,
                                  AppSpace.compactInset,
                                  AppTheme.pagePadding,
                                  AppSpace.xxs,
                                ),
                                child: ConflictNoticeBanner(
                                  count: conflictCount,
                                  onTap: _openConflictCenter,
                                ),
                              ),
                            Expanded(
                              child: Listener(
                                onPointerDown: (_) => _unlockPageMotion(),
                                child: _PagerGestureScope(
                                  enabled: !wide,
                                  platform: platformGestureSettings,
                                  child: PageView.builder(
                                    key: const ValueKey('home-tab-pager'),
                                    controller: _pageController,
                                    physics: wide
                                        ? const NeverScrollableScrollPhysics()
                                        : const _SnappyPageScrollPhysics(
                                            parent: BouncingScrollPhysics(),
                                          ),
                                    onPageChanged: _handlePageChanged,
                                    itemCount: _destinations.length,
                                    itemBuilder: (context, index) {
                                      return _PagerPageGestureScope(
                                        settings: platformGestureSettings,
                                        child: _TabPageMotion(
                                          controller: _pageController,
                                          index: index,
                                          child:
                                              NotificationListener<
                                                ScrollNotification
                                              >(
                                                onNotification: (notification) {
                                                  if (index != _currentIndex) {
                                                    return false;
                                                  }
                                                  return _handleScrollNotification(
                                                    notification,
                                                  );
                                                },
                                                child: _KeepAliveTabPage(
                                                  key: ValueKey(
                                                    'home-tab-page-$index',
                                                  ),
                                                  child: _buildTabPage(
                                                    index,
                                                    ledgersAsyncValue,
                                                    wide: wide,
                                                  ),
                                                ),
                                              ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            floatingActionButton: Builder(
              builder: (context) {
                final hideForKeyboard =
                    MediaQuery.viewInsetsOf(context).bottom > 0 &&
                    _currentIndex != 0;
                final showLedgerFab =
                    _currentIndex == 1 &&
                    !hideForKeyboard &&
                    hasLedgers &&
                    !wide;
                return AnimatedSwitcher(
                  duration: AppMotion.normal,
                  switchInCurve: AppMotion.emphasized,
                  switchOutCurve: AppMotion.standard,
                  transitionBuilder: (child, animation) {
                    return ScaleTransition(
                      scale: animation,
                      child: FadeTransition(opacity: animation, child: child),
                    );
                  },
                  child: showLedgerFab
                      ? FloatingActionButton.extended(
                          key: const ValueKey('ledger-fab'),
                          onPressed: _openCreateLedger,
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('新建账本'),
                        )
                      : const SizedBox.shrink(key: ValueKey('empty-fab')),
                );
              },
            ),
            bottomNavigationBar: wide
                ? const SizedBox.shrink()
                : Builder(
                    builder: (context) {
                      final hideForKeyboard =
                          MediaQuery.viewInsetsOf(context).bottom > 0 &&
                          _currentIndex != 0;
                      if (hideForKeyboard) {
                        return const SizedBox.shrink();
                      }
                      return ValueListenableBuilder<bool>(
                        valueListenable: _navigationVisible,
                        builder: (context, visible, _) {
                          return AppFloatingTabBar(
                            key: const ValueKey('home-navigation-bar'),
                            selectedIndex: _currentIndex,
                            selectionProgress: _pageProgress,
                            destinations: _destinations,
                            onSelected: _selectTab,
                            visible: visible,
                          );
                        },
                      );
                    },
                  ),
          ),
        );
      },
    );
  }

  Widget _buildTabPage(
    int index,
    AsyncValue<List<Ledger>> ledgersAsyncValue, {
    required bool wide,
  }) {
    if (index == 3) {
      return _frameTabPage(index, const AccountTab());
    }

    return ledgersAsyncValue.when(
      loading: () => _frameTabPage(
        index,
        AppLoadingState(
          title: const ['记账', '账本', '统计'][index],
          icon: const [
            Icons.edit_note_rounded,
            Icons.book_outlined,
            Icons.bar_chart_rounded,
          ][index],
        ),
      ),
      error: (err, stack) => _frameTabPage(
        index,
        AppEmptyState(
          icon: Icons.error_outline_rounded,
          title: '加载账本失败',
          message: FriendlyError.message(err, fallback: '暂时无法加载账本，请检查网络后重试。'),
        ),
      ),
      data: (ledgers) {
        if (index == 0) {
          _maybeShowOnboarding(ledgers);
        }

        final page = switch (index) {
          0 => BookkeepingTab(
            key: ValueKey(_bookkeepingRevision),
            ledgers: ledgers,
            isActive: _currentIndex == 0,
            requestedLedgerUuid: _requestedBookkeepingLedgerUuid,
            onCreateLedger: () => _openCreateLedger(returnToBookkeeping: true),
            onOpenLedger: _openLedger,
            bottomNavigationVisible: wide ? null : _navigationVisible,
            bottomSafeInset: wide ? 0 : MediaQuery.paddingOf(context).bottom,
            bottomNavigationReserve: wide
                ? 0
                : AppFloatingTabBar.occupiedHeight(context),
          ),
          1 => Consumer(
            builder: (context, ledgerRef, child) => LedgerListTab(
              ledgers: ledgers,
              ledgerStats: ledgerRef
                  .watch(ledgerStatsProvider)
                  .maybeWhen(data: (stats) => stats, orElse: () => const {}),
              onTap: _openLedger,
              onEdit: _editLedger,
              onShare: _shareLedger,
              onDelete: _deleteLedger,
              onCreate: _openCreateLedger,
              onSync: _syncLedger,
              autoSyncEnabled: _currentIndex == 1,
              isActive: _currentIndex == 1,
              enableSwipeActions: wide,
            ),
          ),
          _ => StatisticsTab(ledgers: ledgers),
        };

        return _frameTabPage(index, page);
      },
    );
  }

  Widget _frameTabPage(int index, Widget child) {
    final maxWidth = index == 0 || index == 3
        ? AppTheme.contentWidthCompact
        : AppTheme.contentWidthWide;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }

  void _maybeShowOnboarding(List<Ledger> ledgers) {
    if (_currentIndex != 0 ||
        ledgers.isNotEmpty ||
        _checkingOnboarding ||
        _onboardingShown) {
      return;
    }

    _checkingOnboarding = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        if (!mounted) return;
        final completed = await OnboardingPreference.isCompleted();
        if (!mounted || completed) return;

        _onboardingShown = true;
        final action = await showOnboardingFlow(context);
        await OnboardingPreference.markCompleted();
        if (!mounted) return;

        switch (action) {
          case OnboardingAction.createLedger:
            _selectTab(1);
            _openCreateLedger(returnToBookkeeping: true);
          case OnboardingAction.account:
            _selectTab(3);
          case OnboardingAction.done:
          case null:
            break;
        }
      } finally {
        _checkingOnboarding = false;
      }
    });
  }

  void _openCreateLedger({bool returnToBookkeeping = false}) async {
    final result = await showModalBottomSheet<CreateLedgerResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => const CreateLedgerSheet(),
    );

    if (!mounted || result == null) return;

    final newLedger = Ledger()
      ..uuid = DateTime.now().microsecondsSinceEpoch.toString()
      ..name = result.name
      ..baseCurrencyCode = result.baseCurrencyCode
      ..exchangeRateToCNY = result.exchangeRateToCNY
      ..currencyRatesToCny = Map.of(result.currencyRatesToCny)
      ..personUuids = result.personIds;

    try {
      final token = await ref.read(authTokenProvider.future);
      final isCloudMode = token != null && token.isValid;
      if (isCloudMode) {
        await ref
            .read(ledgerProvider.notifier)
            .addLedgerWithPeople(
              newLedger,
              result.people,
              syncToCloud: result.syncToCloud,
            );
        if (result.syncToCloud) {
          unawaited(_syncNewCloudLedger(newLedger.uuid));
        }
      } else {
        final personRepository = ref.read(personRepositoryProvider);
        for (final person in result.people) {
          await personRepository.savePerson(person);
        }
        await ref.read(ledgerProvider.notifier).addLedger(newLedger);
      }
      ref.invalidate(personProvider);
      ref.invalidate(cachedPeopleProvider);
      if (!isCloudMode && result.includeSelf) {
        await _addSelfToLedgerWithRetry(newLedger);
      }
      if (returnToBookkeeping && mounted) {
        await LastSelectedLedgerPreference.setUuid(newLedger.uuid);
        if (mounted) {
          _navigationVisible.value = true;
          setState(() {
            _currentIndex = 0;
            _bookkeepingRevision += 1;
          });
          _moveToPage(0);
        }
      }
    } catch (e) {
      _showWriteError(e);
    }
  }

  Future<void> _syncNewCloudLedger(String ledgerUuid) async {
    try {
      await ref.read(syncCoordinatorProvider).syncLedger(ledgerUuid);
    } catch (_) {
      // Keep the local pending ledger; the sync center retries later.
    } finally {
      if (mounted) {
        ref.invalidate(ledgerProvider);
        ref.invalidate(cachedPeopleProvider);
        ref.invalidate(personProvider);
      }
    }
  }

  void _editLedger(Ledger ledger) async {
    final result = await showModalBottomSheet<CreateLedgerResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => CreateLedgerSheet(existingLedger: ledger),
    );

    if (!mounted || result == null) return;

    final oldName = ledger.name;
    final oldBaseCurrencyCode = ledger.baseCurrencyCode;
    final oldExchangeRateToCNY = ledger.exchangeRateToCNY;
    final oldCurrencyRatesToCny = ledger.effectiveCurrencyRatesToCny;
    final oldPersonUuids = List<String>.from(ledger.personUuids);

    ledger.name = result.name;
    ledger.baseCurrencyCode = result.baseCurrencyCode;
    ledger.exchangeRateToCNY = result.exchangeRateToCNY;
    ledger.currencyRatesToCny = Map.of(result.currencyRatesToCny);
    ledger.personUuids = result.personIds;

    try {
      await ref.read(ledgerProvider.notifier).updateLedger(ledger);
      final personRepository = ref.read(personRepositoryProvider);
      for (final person in result.people) {
        await personRepository.savePerson(person, ledgerUuid: ledger.uuid);
      }
      if (result.people.isNotEmpty) {
        ref.invalidate(personProvider);
        ref.invalidate(cachedPeopleProvider);
      }
      await _syncRemoteLedgerPeopleSelection(
        ledger.uuid,
        oldPersonUuids,
        result.personIds,
      );
      ref.invalidate(ledgerSyncStatusProvider(ledger.uuid));
      ref.invalidate(syncOverviewProvider);
      if (!mounted) return;
      AppNotice.success(
        context,
        ledger.isLocalOnly ? '账本修改已保存' : '账本修改已保存在本机，将自动同步',
      );
    } catch (e) {
      ledger.name = oldName;
      ledger.baseCurrencyCode = oldBaseCurrencyCode;
      ledger.exchangeRateToCNY = oldExchangeRateToCNY;
      ledger.currencyRatesToCny = oldCurrencyRatesToCny;
      ledger.personUuids = oldPersonUuids;
      _showWriteError(e);
    }
  }

  Future<void> _syncRemoteLedgerPeopleSelection(
    String ledgerUuid,
    List<String> oldPersonUuids,
    List<String> newPersonUuids,
  ) async {
    final token = await ref.read(authTokenProvider.future);
    if (token == null || !token.isValid) {
      return;
    }

    final removedPersonUuids = oldPersonUuids
        .where((uuid) => !newPersonUuids.contains(uuid))
        .toList();
    if (removedPersonUuids.isEmpty) {
      return;
    }

    final personRepository = ref.read(personRepositoryProvider);
    for (final personUuid in removedPersonUuids) {
      await personRepository.deletePerson(personUuid, ledgerUuid: ledgerUuid);
    }
    ref.invalidate(personProvider);
    ref.invalidate(cachedPeopleProvider);
    ref.invalidate(ledgerProvider);
  }

  Future<void> _deleteLedger(Ledger ledger) async {
    await ref.read(ledgerProvider.notifier).deleteLedger(ledger.uuid);
    await LastSelectedLedgerPreference.clearIfMatches(ledger.uuid);
    ref.invalidate(ledgerStatsProvider);
    ref.invalidate(syncOverviewProvider);
  }

  void _openLedger(Ledger ledger) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LedgerDashboardPage(
          ledger: ledger,
          onRecord: () => _recordLedger(ledger),
        ),
      ),
    );
  }

  void _recordLedger(Ledger ledger) {
    Navigator.of(context).pop();
    setState(() {
      _currentIndex = 0;
      _requestedBookkeepingLedgerUuid = ledger.uuid;
      _bookkeepingRevision++;
    });
  }

  Future<void> _openConflictCenter() async {
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => const ConflictCenterPage()));
    ref.invalidate(conflictRecordsProvider);
    ref.invalidate(syncOverviewProvider);
  }

  Future<void> _syncLedger(Ledger ledger) async {
    if (ledger.isGuestLocal) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AppAlertDialog(
          title: const Text('同步到当前账号？'),
          content: const Text('同步后，这个账本将归当前账号所有。退出登录或切换账号后，其他账号将无法看到它。'),
          actions: [
            AppButton.text(
              label: '取消',
              onPressed: () => Navigator.of(context).pop(false),
            ),
            AppButton.primary(
              label: '确认同步',
              onPressed: () => Navigator.of(context).pop(true),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
    }
    try {
      final result = await ref
          .read(syncCoordinatorProvider)
          .syncLedger(ledger.uuid, force: true);
      ref.invalidate(ledgerProvider);
      ref.invalidate(personProvider);
      ref.invalidate(cachedPeopleProvider);
      ref.invalidate(ledgerSyncStatusProvider(ledger.uuid));
      ref.invalidate(transactionProvider(ledger.uuid));
      ref.invalidate(ledgerStatsProvider);
      ref.invalidate(syncOverviewProvider);
      if (!mounted) return;

      final error = result.error;
      if (error != null) {
        AppNotice.error(
          context,
          FriendlyError.message(error, fallback: '部分数据同步失败，请稍后重试。'),
        );
        return;
      }

      AppNotice.success(context, '同步完成');
    } catch (error) {
      _showWriteError(error);
    }
  }

  Future<void> _shareLedger(Ledger ledger) async {
    try {
      final invite = await ref
          .read(inviteRepositoryProvider)
          .getCurrentInvite(ledger.remoteSyncUuid);
      if (!mounted) return;
      await showLedgerInviteShareSheet(
        context: context,
        ledgerUuid: ledger.remoteSyncUuid,
        initialInvite: invite,
      );
    } catch (error) {
      _showWriteError(error);
    }
  }

  Future<String> _ensureSelfPerson(String ledgerUuid) async {
    final profile = await ref.read(localProfileProvider.future);
    final token = await ref.read(authTokenProvider.future);
    final isCloudMode = token != null && token.isValid;
    final personRepository = ref.read(personRepositoryProvider);
    final ledgerScope = isCloudMode ? ledgerUuid : null;
    final user = isCloudMode
        ? await ref.read(currentUserProvider.future)
        : null;
    final people = await personRepository.getAllPeople(ledgerUuid: ledgerScope);
    final nickname = profile.normalizedNickname;
    final selfName =
        isCloudMode && user != null && user.nickname.trim().isNotEmpty
        ? user.nickname.trim()
        : nickname;
    final userAvatar = user?.avatar?.trim();
    final selfAvatar =
        isCloudMode && userAvatar != null && userAvatar.isNotEmpty
        ? userAvatar
        : profile.personAvatar;
    final existing = people.where((person) {
      if (person.isDeleted) {
        return false;
      }

      if (isCloudMode && user != null) {
        return person.linkedUserUuid == user.uuid;
      }

      return person.representsLocalSelf;
    }).firstOrNull;

    if (existing != null) {
      if (existing.name != selfName || existing.avatar != selfAvatar) {
        existing
          ..name = selfName
          ..avatar = selfAvatar;
        await personRepository.savePerson(existing, ledgerUuid: ledgerScope);
        ref.invalidate(personProvider);
        ref.invalidate(cachedPeopleProvider);
      }
      return existing.uuid;
    }

    final person = Person()
      ..isLocalSelf = true
      ..uuid = isCloudMode
          ? 'self-${DateTime.now().microsecondsSinceEpoch}'
          : 'self'
      ..name = selfName
      ..avatar = selfAvatar
      ..linkedUserUuid = user?.uuid;
    await personRepository.savePerson(person, ledgerUuid: ledgerScope);
    ref.invalidate(personProvider);
    ref.invalidate(cachedPeopleProvider);
    return person.uuid;
  }

  Future<void> _addSelfToLedgerWithRetry(Ledger ledger) async {
    try {
      await _addSelfToLedger(ledger);
    } catch (error) {
      _showSelfJoinError(ledger, error);
    }
  }

  Future<void> _addSelfToLedger(Ledger ledger) async {
    final selfPersonUuid = await _ensureSelfPerson(ledger.uuid);
    if (ledger.personUuids.contains(selfPersonUuid)) {
      return;
    }

    ledger.personUuids = [...ledger.personUuids, selfPersonUuid];
    await ref.read(ledgerProvider.notifier).updateLedger(ledger);
  }

  void _showSelfJoinError(Ledger ledger, Object error) {
    if (!mounted) return;
    AppNotice.error(
      context,
      FriendlyError.message(error, fallback: '账本已创建，但暂时无法加入本人，请稍后重试。'),
      actionLabel: '重试',
      onAction: () => _addSelfToLedgerWithRetry(ledger),
    );
  }

  void _showWriteError(Object error) {
    if (!mounted) return;
    AppNotice.error(
      context,
      FriendlyError.message(error, fallback: '操作失败，请稍后重试。'),
    );
  }
}

class _KeepAliveTabPage extends StatefulWidget {
  const _KeepAliveTabPage({super.key, required this.child});

  final Widget child;

  @override
  State<_KeepAliveTabPage> createState() => _KeepAliveTabPageState();
}

class _KeepAliveTabPageState extends State<_KeepAliveTabPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

/// Raises the horizontal drag threshold for the whole-page pager only.
///
/// The platform touch slop (about 8dp on Android) is small enough that a
/// slightly diagonal flick aimed at vertical scrolling can reach the
/// horizontal threshold first and steal the gesture, flipping the tab.
/// Requiring 30dp of horizontal travel hands those ambiguous drags back to
/// the vertical lists, while a deliberate tab swipe still starts immediately.
class _PagerGestureScope extends StatelessWidget {
  const _PagerGestureScope({
    required this.enabled,
    required this.platform,
    required this.child,
  });

  static const double minTouchSlop = 30;

  final bool enabled;
  final DeviceGestureSettings platform;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final platformSlop = platform.touchSlop ?? kTouchSlop;
    final slop = !enabled || platformSlop >= minTouchSlop
        ? platformSlop
        : minTouchSlop;
    // 始终包一层 MediaQuery：宽窄切换时保持元素结构稳定，避免 PageView
    // 重新挂载期间出现两个 position 同时挂在同一个 controller 上。
    return MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(gestureSettings: DeviceGestureSettings(touchSlop: slop)),
      child: child,
    );
  }
}

/// Restores the platform gesture settings inside a pager page, so vertical
/// and horizontal lists keep their original start distance.
class _PagerPageGestureScope extends StatelessWidget {
  const _PagerPageGestureScope({required this.settings, required this.child});

  final DeviceGestureSettings settings;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(gestureSettings: settings),
      child: child,
    );
  }
}

/// A page snapping spring tuned to come to rest in about a third of a second.
///
/// Flutter's default page spring (mass 0.5, stiffness 100, ratio 1.1) keeps
/// springing for about 0.65s. While it runs, touching the incoming page holds
/// the pager near its half-way offset and vertical scrolling waits for the
/// settle, which reads as a short dead moment after every tab swipe.
/// A critically damped spring keeps the same paging motion but hands the page
/// back roughly twice as fast.
class _SnappyPageScrollPhysics extends PageScrollPhysics {
  const _SnappyPageScrollPhysics({super.parent});

  static final SpringDescription _spring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 700,
    ratio: 1,
  );

  @override
  SpringDescription get spring => _spring;

  @override
  _SnappyPageScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return _SnappyPageScrollPhysics(parent: buildParent(ancestor));
  }
}

/// Adds the quiet depth cue iOS paging uses: the incoming page settles a
/// little later and a little smaller, while the outgoing page drifts away.
/// It is deliberately subtle so a fast tab swipe still reads as one surface.
class _TabPageMotion extends StatelessWidget {
  const _TabPageMotion({
    required this.controller,
    required this.index,
    required this.child,
  });

  final PageController controller;
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;

    return AnimatedBuilder(
      animation: controller,
      child: child,
      builder: (context, child) {
        final current = controller.hasClients
            ? controller.page ?? controller.initialPage.toDouble()
            : controller.initialPage.toDouble();
        final delta = (current - index).clamp(-1.0, 1.0);
        final distance = delta.abs();
        final scale = distance < 0.001 ? 1.0 : 1 - distance * 0.012;
        final offset = distance < 0.001 ? Offset.zero : Offset(delta * 20, 0);

        return Transform.translate(
          offset: offset,
          child: Transform.scale(scale: scale, child: child),
        );
      },
    );
  }
}

