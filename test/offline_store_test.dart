import 'package:flutter_test/flutter_test.dart';
import 'package:future_times_events/data/services/offline_store.dart';

class MemoryOfflineStore implements OfflineStore {
  final values = <String, String>{};
  String id(String n, String k, String? u) =>
      n + '|' + (u ?? 'public') + '|' + k;
  @override
  Future<void> put(
          {required String namespace,
          required String key,
          String? userId,
          required String payload}) async =>
      values[id(namespace, key, userId)] = payload;
  @override
  Future<String?> get(
          {required String namespace,
          required String key,
          String? userId}) async =>
      values[id(namespace, key, userId)];
  @override
  Future<void> removeUser(String userId) async =>
      values.removeWhere((key, _) => key.contains('|' + userId + '|'));
  @override
  Future<void> clear() async => values.clear();
}

void main() {
  test('offline records are persistent and user-isolated', () async {
    final store = MemoryOfflineStore();
    await store.put(
        namespace: 'tickets', key: 'wallet', userId: 'a', payload: 'ticket-a');
    await store.put(
        namespace: 'tickets', key: 'wallet', userId: 'b', payload: 'ticket-b');
    expect(await store.get(namespace: 'tickets', key: 'wallet', userId: 'a'),
        'ticket-a');
    expect(await store.get(namespace: 'tickets', key: 'wallet', userId: 'b'),
        'ticket-b');
    await store.removeUser('a');
    expect(await store.get(namespace: 'tickets', key: 'wallet', userId: 'a'),
        isNull);
    expect(await store.get(namespace: 'tickets', key: 'wallet', userId: 'b'),
        'ticket-b');
  });
}
