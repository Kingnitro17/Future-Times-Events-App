import 'offline_store_platform.dart'
    if (dart.library.html) 'offline_store_web.dart'
    if (dart.library.io) 'offline_store_io.dart';

abstract interface class OfflineStore {
  Future<void> put(
      {required String namespace,
      required String key,
      String? userId,
      required String payload});
  Future<String?> get(
      {required String namespace, required String key, String? userId});
  Future<void> removeUser(String userId);
  Future<void> clear();
}

OfflineStore createOfflineStore() => createPlatformOfflineStore();
