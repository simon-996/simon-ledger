import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/di/providers.dart';
import 'core/navigation/app_route_observer.dart';
import 'core/network/friendly_error.dart';
import 'core/preferences/theme_mode_preference.dart';
import 'core/services/invite_link_service.dart';
import 'core/services/profile_sync_service.dart';
import 'core/services/reconnect_sync.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/app_components.dart';
import 'features/auth/presentation/providers/auth_provider.dart';
import 'features/home/presentation/screens/home_page.dart';
import 'features/ledgers/presentation/providers/ledger_provider.dart';
import 'features/ledgers/presentation/providers/ledger_stats_provider.dart';
import 'features/ledgers/presentation/widgets/ledger_invite_widgets.dart';
import 'features/people_pool/presentation/providers/person_provider.dart';
import 'features/transactions/presentation/providers/transaction_provider.dart';

class SimonLedgerApp extends ConsumerStatefulWidget {
  const SimonLedgerApp({super.key});

  @override
  ConsumerState<SimonLedgerApp> createState() => _SimonLedgerAppState();
}

class _SimonLedgerAppState extends ConsumerState<SimonLedgerApp>
    with WidgetsBindingObserver {
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  StreamSubscription<Uri>? _linkSubscription;
  final _navigatorKey = GlobalKey<NavigatorState>();
  late final _sync = ReconnectSync(_syncPending);
  bool _handlingSessionExpiry = false;
  String? _lastOpenedInviteCode;
  DateTime? _lastSyncErrorNoticeAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen((
      results,
    ) {
      _sync.connectivityChanged(
        results.any((result) => result != ConnectivityResult.none),
      );
    });
    if (!kIsWeb) {
      _linkSubscription = AppLinks().uriLinkStream.listen(
        _handleInviteUri,
        onError: (_) {},
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _sync.request();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _connectivitySubscription?.cancel();
    _sync.dispose();
    _linkSubscription?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _sync.request();
    }
  }

  void _handleInviteUri(Uri uri) {
    final code = InviteLinks.codeFromUri(uri);
    if (code != null) {
      _openInvite(code);
    }
  }

  void _openInvite(String code) {
    final normalizedCode = InviteLinks.tryNormalizeCode(code);
    if (normalizedCode == null || normalizedCode == _lastOpenedInviteCode) {
      return;
    }
    final navigator = _navigatorKey.currentState;
    if (navigator == null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _openInvite(normalizedCode),
      );
      return;
    }
    _lastOpenedInviteCode = normalizedCode;
    navigator.pushNamed('/invite/$normalizedCode').whenComplete(() {
      if (_lastOpenedInviteCode == normalizedCode) {
        _lastOpenedInviteCode = null;
      }
    });
  }

  Future<void> _syncPending(bool force) async {
    try {
      final token = await ref.read(authTokenProvider.future);
      if (token == null || !token.isValid) return;
      final profileSync = await ref
          .read(profileSyncServiceProvider)
          .syncPendingProfile();
      final result = await ref
          .read(syncCoordinatorProvider)
          .syncAllPendingResult(force: force);
      if (!mounted) return;
      final profileChanged =
          profileSync.status == ProfileSyncStatus.synced ||
          profileSync.status == ProfileSyncStatus.conflict;
      if (result.hasError && _shouldShowSyncErrorNotice()) {
        AppNotice.error(
          context,
          FriendlyError.message(
            result.error,
            fallback: '部分数据仍保存在本机，网络恢复后会继续同步。',
          ),
          actionLabel: '重试',
          onAction: () => _sync.request(force: true),
        );
      }
      if (!result.changed && !profileChanged) return;
      ref.invalidate(localProfileProvider);
      ref.invalidate(currentUserProvider);
      ref.invalidate(ledgerProvider);
      ref.invalidate(cachedPeopleProvider);
      ref.invalidate(personProvider);
      ref.invalidate(transactionProvider);
      ref.invalidate(ledgerStatsProvider);
      ref.invalidate(syncOverviewProvider);
    } catch (error) {
      if (mounted && _shouldShowSyncErrorNotice()) {
        AppNotice.error(
          context,
          FriendlyError.message(error, fallback: '部分数据仍保存在本机，网络恢复后会继续同步。'),
          actionLabel: '重试',
          onAction: () => _sync.request(force: true),
        );
      }
    }
  }

  bool _shouldShowSyncErrorNotice() {
    final now = DateTime.now();
    final lastNoticeAt = _lastSyncErrorNoticeAt;
    if (lastNoticeAt != null &&
        now.difference(lastNoticeAt) < const Duration(minutes: 2)) {
      return false;
    }
    _lastSyncErrorNoticeAt = now;
    return true;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(authSessionExpiredProvider, (previous, next) {
      if (previous == next) return;
      unawaited(_handleSessionExpired());
    });

    return MaterialApp(
      navigatorKey: _navigatorKey,
      navigatorObservers: [AppRouteObserver.instance],
      title: 'Simon Ledger',
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ref.watch(themeModeProvider),
      builder: (context, child) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
          child: child ?? const SizedBox.shrink(),
        );
      },
      routes: {
        '/': (context) => const HomePage(),
        '/account': (context) => const HomePage(initialIndex: 3),
      },
      onGenerateRoute: (settings) {
        final code = InviteLinks.codeFromRoute(settings.name);
        if (code == null) return null;
        return MaterialPageRoute<bool>(
          settings: settings,
          builder: (context) => LedgerInviteJoinPage(code: code),
        );
      },
      debugShowCheckedModeBanner: false,
    );
  }

  Future<void> _handleSessionExpired() async {
    if (_handlingSessionExpiry) return;
    _handlingSessionExpiry = true;
    try {
      ref.invalidate(authTokenProvider);
      ref.invalidate(authAccountUuidProvider);
      ref.invalidate(currentUserProvider);
      ref.invalidate(ledgerProvider);
      ref.invalidate(ledgerStatsProvider);
      ref.invalidate(cachedPeopleProvider);
      ref.invalidate(personProvider);
      ref.invalidate(transactionProvider);
      ref.invalidate(syncOverviewProvider);

      final navigator = _navigatorKey.currentState;
      if (navigator == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          unawaited(_handleSessionExpired());
        });
        return;
      }

      navigator.pushNamedAndRemoveUntil('/account', (route) => false);
      final noticeContext = _navigatorKey.currentContext;
      if (noticeContext != null && noticeContext.mounted) {
        AppNotice.error(noticeContext, '登录状态已失效，请重新登录');
      }
    } finally {
      _handlingSessionExpiry = false;
    }
  }
}
