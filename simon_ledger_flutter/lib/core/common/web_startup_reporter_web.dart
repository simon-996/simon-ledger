import 'dart:js_interop';

@JS('ledgerWebStartup.fail')
external void _failLedgerWebStartup(JSString phase);

/// Reports a local storage initialization failure to the HTML startup layer.
///
/// The call is best effort: a missing startup object (for example in a widget
/// test host) is ignored, and browser storage is never touched here.
void reportStartupStorageFailure() {
  try {
    _failLedgerWebStartup('storage'.toJS);
  } catch (_) {
    // The HTML startup layer is only present in the web shell.
  }
}
