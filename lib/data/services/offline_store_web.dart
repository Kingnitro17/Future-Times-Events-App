import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'offline_store.dart';

OfflineStore createPlatformOfflineStore() => WebOfflineStore();

class WebOfflineStore implements OfflineStore {
  Future<SharedPreferences> get _preferences => SharedPreferences.getInstance();
  String _key(String namespace, String key, String? userId) =>
      'offline.' + namespace + '.' + (userId ?? 'public') + '.' + key;
  @override
  Future<void> put(
      {required String namespace,
      required String key,
      String? userId,
      required String payload}) async {
    await (await _preferences).setString(
        _key(namespace, key, userId),
        jsonEncode({
          'payload': payload,
          'updated_at': DateTime.now().toUtc().toIso8601String()
        }));
  }

  @override
  Future<String?> get(
      {required String namespace, required String key, String? userId}) async {
    final raw = (await _preferences).getString(_key(namespace, key, userId));
    if (raw == null) return null;
    try {
      return (jsonDecode(raw) as Map<String, dynamic>)['payload'] as String;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> removeUser(String userId) async {
    final preferences = await _preferences;
    for (final key in preferences
        .getKeys()
        .where((key) =>
            key.startsWith('offline.') && key.contains('.' + userId + '.'))
        .toList()) {
      await preferences.remove(key);
    }
  }

  @override
  Future<void> clear() async {
    final preferences = await _preferences;
    for (final key in preferences
        .getKeys()
        .where((key) => key.startsWith('offline.'))
        .toList()) {
      await preferences.remove(key);
    }
  }
}
