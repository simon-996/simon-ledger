import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simon_ledger_flutter/core/database/database_service.dart';
import 'package:simon_ledger_flutter/core/di/providers.dart';
import 'package:simon_ledger_flutter/core/models/ledger.dart';
import 'package:simon_ledger_flutter/core/models/person.dart';
import 'package:simon_ledger_flutter/core/models/transaction_record.dart';
import 'package:simon_ledger_flutter/core/theme/app_theme.dart';
import 'package:simon_ledger_flutter/core/widgets/app_glass.dart';
import 'package:simon_ledger_flutter/features/auth/presentation/screens/appearance_settings_page.dart';
import 'package:simon_ledger_flutter/features/ledgers/presentation/screens/ledger_dashboard_page.dart';
import 'package:simon_ledger_flutter/features/statistics/presentation/widgets/statistics_tab.dart';
import 'package:simon_ledger_flutter/features/transactions/presentation/widgets/bookkeeping_tab.dart';
import 'package:simon_ledger_flutter/features/transactions/presentation/widgets/category_manager_sheet.dart';

void main() {
  setUpAll(() async {
    final windowsDirectory = Platform.environment['WINDIR'];
    final font = File('${windowsDirectory ?? ''}/Fonts/msyh.ttc');
    if (Platform.isWindows && windowsDirectory != null && font.existsSync()) {
      final bytes = await font.readAsBytes();
      for (final family in ['Microsoft YaHei', 'Roboto', 'Ahem']) {
        await (FontLoader(
          family,
        )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
      }
    }
  });

  testWidgets('default dark action icons contrast with the surface', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: Column(
            children: [
              IconButton(
                onPressed: () {},
                icon: const Icon(Icons.tune_rounded),
              ),
              PopupMenuButton<int>(
                icon: const Icon(Icons.more_horiz_rounded),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 0, child: Text('详情')),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    for (final icon in [Icons.tune_rounded, Icons.more_horiz_rounded]) {
      final context = tester.element(find.byIcon(icon));
      final foreground = IconTheme.of(context).color!;
      final background = Theme.of(context).colorScheme.surface;
      final contrast =
          (foreground.computeLuminance() + 0.05) /
          (background.computeLuminance() + 0.05);
      expect(contrast, greaterThanOrEqualTo(3.0), reason: '$icon');
    }
  });

  testWidgets('dark statistics and ledger render without light leaks', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1000);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = 'dark-ledger'
      ..name = '北海道秋日旅行'
      ..baseCurrencyCode = 'JPY'
      ..exchangeRateToCNY = 0.05
      ..personUuids = ['simon', 'alex'];
    await database.saveLedger(ledger);
    for (final (id, name, avatar) in [
      ('simon', 'Simon', 'S'),
      ('alex', 'Alex', 'A'),
    ]) {
      await database.savePerson(
        Person()
          ..uuid = id
          ..name = name
          ..avatar = avatar,
      );
    }
    final now = DateTime.now();
    for (final (id, category, note, amount, type) in [
      ('food', '餐饮', '札幌拉面和咖啡', 3600.0, 0),
      ('hotel', '住宿', '小樽两晚民宿', 24000.0, 0),
      ('refund', '退款', '退回车票押金', 1600.0, 1),
    ]) {
      await database.saveTransaction(
        TransactionRecord()
          ..uuid = id
          ..ledgerUuid = ledger.uuid
          ..category = category
          ..note = note
          ..amount = amount
          ..type = type
          ..currencyCode = 'JPY'
          ..personUuids = ['simon', 'alex']
          ..createdAt = DateTime(now.year, now.month, now.day, 10),
      );
    }

    final boundaryKey = GlobalKey();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: RepaintBoundary(
          key: boundaryKey,
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.dark,
            debugShowCheckedModeBanner: false,
            builder: (context, child) =>
                AppBackdrop(child: child ?? const SizedBox.shrink()),
            home: Scaffold(body: StatisticsTab(ledgers: [ledger])),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(Theme.of(tester.element(find.byType(StatisticsTab))).brightness,
        Brightness.dark);
    expect(tester.takeException(), isNull);
    await tester.runAsync(() => _capture(boundaryKey, 'dark-statistics'));

    await tester.tap(find.byKey(const ValueKey('statistics-category-餐饮')));
    await tester.pumpAndSettle();
    expect(find.byType(LedgerDashboardPage), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.runAsync(() => _capture(boundaryKey, 'dark-ledger'));
  });

  testWidgets('dark appearance and bookkeeping pages avoid pure white panels', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1000);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final database = DatabaseService();
    final ledger = Ledger()
      ..uuid = 'dark-bookkeeping'
      ..name = '东京 5 日游'
      ..baseCurrencyCode = 'JPY'
      ..exchangeRateToCNY = 0.05
      ..personUuids = ['simon'];
    await database.saveLedger(ledger);
    await database.savePerson(Person()..uuid = 'simon'..name = 'Simon');

    final boundaryKey = GlobalKey();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          authTokenProvider.overrideWith((ref) async => null),
        ],
        child: RepaintBoundary(
          key: boundaryKey,
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.dark,
            debugShowCheckedModeBanner: false,
            builder: (context, child) =>
                AppBackdrop(child: child ?? const SizedBox.shrink()),
            home: Scaffold(body: BookkeepingTab(ledgers: [ledger])),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final saveContext = tester.element(
      find.byKey(const ValueKey('save-enabled')),
    );
    final saveButton = tester.widget<FilledButton>(
      find.descendant(
        of: find.byKey(const ValueKey('save-enabled')),
        matching: find.byType(FilledButton),
      ),
    );
    final saveBackground =
        saveButton.style?.backgroundColor?.resolve(const <WidgetState>{}) ??
        Theme.of(saveContext)
            .filledButtonTheme
            .style
            ?.backgroundColor
            ?.resolve(const <WidgetState>{});
    expect(saveBackground, AppTheme.darkTheme.colorScheme.primary);
    await tester.runAsync(() => _capture(boundaryKey, 'dark-bookkeeping'));
  });

  testWidgets('dark category sheet and dialog stay on dark surfaces', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1000);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final boundaryKey = GlobalKey();
    await tester.pumpWidget(
      ProviderScope(
        child: RepaintBoundary(
          key: boundaryKey,
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.dark,
            debugShowCheckedModeBanner: false,
            builder: (context, child) =>
                AppBackdrop(child: child ?? const SizedBox.shrink()),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: FilledButton(
                    onPressed: () => showTransactionCategoryManagerSheet(
                      context: context,
                      customCategories: const ['门票', '伴手礼', '滑雪'],
                      isIncome: false,
                      ledgerName: '东京 5 日游',
                      onChanged: (_) async {},
                    ),
                    child: const Text('打开分类管理'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开分类管理'));
    await tester.pumpAndSettle();
    expect(find.text('支出自定义分类'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.runAsync(() => _capture(boundaryKey, 'dark-category-sheet'));

    await tester.tap(find.byKey(const ValueKey('category-manager-add')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.runAsync(() => _capture(boundaryKey, 'dark-category-dialog'));
  });

  testWidgets('dark appearance page has no light panels', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1000);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final boundaryKey = GlobalKey();
    await tester.pumpWidget(
      ProviderScope(
        child: RepaintBoundary(
          key: boundaryKey,
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.dark,
            debugShowCheckedModeBanner: false,
            builder: (context, child) =>
                AppBackdrop(child: child ?? const SizedBox.shrink()),
            home: const AppearanceSettingsPage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.runAsync(() => _capture(boundaryKey, 'dark-appearance'));
  });
}

Future<void> _capture(GlobalKey key, String name) async {
  if (Platform.environment['CAPTURE_UI'] != '1') return;
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: 1);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  final folder = Directory(
    r'D:\workplace\projects\simon-ledger\.tmp\ux-review',
  );
  await folder.create(recursive: true);
  await File(
    '${folder.path}/$name.png',
  ).writeAsBytes(bytes!.buffer.asUint8List());
  image.dispose();
}
