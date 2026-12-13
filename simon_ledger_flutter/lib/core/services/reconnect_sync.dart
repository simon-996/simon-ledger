/// Coalesce connectivity notifications while preserving a reconnect that
/// arrives before the preceding (offline) attempt has finished.
class ReconnectSync {
  ReconnectSync(this.sync);

  final Future<void> Function(bool force) sync;
  bool _offline = false;
  bool _running = false;
  bool _retry = false;
  bool _disposed = false;

  Future<void> connectivityChanged(bool online) async {
    final restored = _offline && online;
    _offline = !online;
    if (online) await request(force: restored);
  }

  Future<void> request({bool force = false}) async {
    if (_disposed) return;
    if (_running) {
      _retry |= force;
      return;
    }
    _running = true;
    try {
      do {
        _retry = false;
        await sync(force);
        force = true;
      } while (_retry && !_offline && !_disposed);
    } finally {
      _running = false;
    }
  }

  void dispose() => _disposed = true;
}
