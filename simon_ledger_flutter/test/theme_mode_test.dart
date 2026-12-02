import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/preferences/theme_mode_preference.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';
import 'package:simon_ledger_flutter/features/auth/presentation/screens/appearance_settings_page.dart';

void main() {
  test('theme preference restores and persists the three modes', () async {
    SharedPreferences.setMockInitialValues({
      themeModePreferenceKey: 'light',
    });
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(themeModeProvider), ThemeMode.system);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(container.read(themeModeProvider), ThemeMode.light);

    await container.read(themeModeProvider.notifier).setMode(ThemeMode.dark);
    expect(container.read(themeModeProvider), ThemeMode.dark);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(themeModePreferenceKey), 'dark');
  });

  test('dark theme uses the dark palette instead of light surfaces', () {
    final theme = AppTheme.darkTheme;
    expect(theme.brightness, Brightness.dark);
    expect(theme.scaffoldBackgroundColor, AppPalette.darkBackdrop);
    expect(theme.canvasColor, const Color(0xFF0E1117));
    expect(theme.colorScheme.surface, const Color(0xFF161B24));
    expect(theme.colorScheme.onSurface, const Color(0xFFF3F5F9));
  });

  testWidgets('appearance page switches mode with a single tap', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          home: const AppearanceSettingsPage(),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('appearance-mode-dark')));
    await tester.pump();
    expect(container.read(themeModeProvider), ThemeMode.dark);

    await tester.tap(find.byKey(const ValueKey('appearance-mode-light')));
    await tester.pump();
    expect(container.read(themeModeProvider), ThemeMode.light);
  });
}
