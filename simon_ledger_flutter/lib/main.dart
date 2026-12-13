import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';

import 'app.dart';
import 'core/common/web_font_loader.dart';
import 'core/common/web_startup_reporter.dart';
import 'core/database/database_service.dart';
import 'core/database/ledger_store.dart';
import 'core/database/open_ledger_store.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy();
  // The Web build renders with CanvasKit, which cannot use host fonts. The
  // small UI subset is awaited before the first frame; the full CJK face is
  // registered after the first frame under a separate family that the theme
  // uses as a fallback, so open lists refresh themselves when it arrives.
  await loadWebUiFont();
  try {
    await DatabaseService.enableStorage(LedgerStore(await openLedgerStore()));
    await dbService.init();
  } catch (_) {
    reportStartupStorageFailure();
    rethrow;
  }
  runApp(const ProviderScope(child: SimonLedgerApp()));
  if (kIsWeb) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(loadWebFullFont().catchError((Object _) {}));
    });
  }
}
