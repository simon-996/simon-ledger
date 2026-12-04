import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_components.dart';
import '../widgets/account_tab.dart';

/// Lightweight sign-in route used by invite links.
///
/// The account tab originally pushed the whole home shell just to log in. That
/// lost the invite page underneath and forced users to navigate back manually.
class AuthGatePage extends StatelessWidget {
  const AuthGatePage({super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        title: const Text('登录后加入账本'),
        backgroundColor: colorScheme.surface,
        surfaceTintColor: AppPalette.transparent,
      ),
      body: SafeArea(
        child: AppContentFrame(
          maxWidth: AppTheme.contentWidthNarrow,
          child: AuthPanel(
            reserveBottomBarSpace: false,
            showHeader: false,
            onSignedIn: () => Navigator.of(context).maybePop(true),
          ),
        ),
      ),
    );
  }
}
