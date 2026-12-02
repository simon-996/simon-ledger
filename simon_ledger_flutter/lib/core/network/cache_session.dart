import 'dart:async';

import 'token_store.dart';

/// Binds a cache-writing async operation to the session that started it.
/// Child futures inherit this guard, including background sync and DB queues.
class CacheSession {
  CacheSession._(this._store, this._revision, this.accountUuid, this._token);

  static final _zoneKey = Object();
  final TokenStore _store;
  final int _revision;
  final String? accountUuid;
  final AuthToken? _token;

  static Future<T> run<T>(
    Future<T> Function() action, {
    TokenStore? tokenStore,
  }) async {
    if (Zone.current[_zoneKey] != null) return action();
    final store = tokenStore ?? TokenStore();
    final revision = TokenStore.sessionRevision;
    final account = await store.readAccountUuid();
    final token = await store.read();
    final session = CacheSession._(store, revision, account, token);
    return runZoned(action, zoneValues: {_zoneKey: session});
  }

  static Future<bool> isCurrent() async {
    final session = Zone.current[_zoneKey] as CacheSession?;
    if (session == null) return true;
    if (TokenStore.sessionRevision != session._revision) return false;
    final account = await session._store.readAccountUuid();
    final token = await session._store.read();
    return TokenStore.sessionRevision == session._revision &&
        account == session.accountUuid &&
        token?.name == session._token?.name &&
        token?.value == session._token?.value;
  }

  static Future<void> ensureCurrent() async {
    if (!await isCurrent()) throw StateError('登录会话已改变，请重试');
  }
}
