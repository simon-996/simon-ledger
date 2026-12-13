import 'dart:async';
import 'dart:convert';

import 'package:sembast/sembast.dart';

import '../network/cache_session.dart';

/// One database transaction per outer DatabaseService.exclusive operation.
/// Original preference keys are namespaces, never shared between accounts.
class LedgerStore {
  LedgerStore(this.database);
  final Database database;
  final _zoneKey = Object();
  final _metadata = StoreRef<String, String>('v3.order');

  static bool supports(String key) =>
      key.startsWith('local_store.') &&
      const ['.ledgers.v2', '.people.v2', '.transactions.v2'].any(key.endsWith);

  Future<T> atomic<T>(Future<T> Function() action) async {
    if (Zone.current[_zoneKey] != null) return action();
    return database.transaction((tx) async {
      final result = await runZoned(action, zoneValues: {_zoneKey: tx});
      await CacheSession.ensureCurrent();
      return result;
    });
  }

  Transaction get _tx => Zone.current[_zoneKey] as Transaction;

  Future<List<Map<String, dynamic>>> read(
    String key,
    Future<List<Map<String, dynamic>>> Function() legacy,
  ) => atomic(() async {
    final order = await _metadata.record(key).get(_tx);
    if (order == null) {
      final initial = await legacy();
      await replace(key, initial);
      return initial;
    }
    final ids = (jsonDecode(order) as List).cast<String>();
    final rows = await StoreRef<String, String>(key).records(ids).get(_tx);
    if (rows.any((row) => row == null)) {
      throw const FormatException('本地数据不完整，请检查备份');
    }
    return [for (final row in rows) jsonDecode(row!) as Map<String, dynamic>];
  });

  Future<void> replace(String key, List<Map<String, dynamic>> rows) =>
      atomic(() async {
        final store = StoreRef<String, String>(key);
        final existing = {
          for (final item in await store.find(_tx)) item.key: item.value,
        };
        final ids = <String>{};
        for (final row in rows) {
          final id = row['uuid'];
          if (id is! String || id.isEmpty || !ids.add(id)) {
            throw const FormatException('本地记录缺少唯一标识或标识重复');
          }
          final encoded = jsonEncode(row);
          if (existing.remove(id) != encoded) {
            await store.record(id).put(_tx, encoded);
          }
        }
        for (final id in existing.keys) {
          await store.record(id).delete(_tx);
        }
        final order = _metadata.record(key);
        final next = jsonEncode(ids.toList());
        if (await order.get(_tx) != next) await order.put(_tx, next);
      });
}
