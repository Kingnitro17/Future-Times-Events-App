import 'package:sqflite/sqflite.dart';
import 'offline_store.dart';

OfflineStore createPlatformOfflineStore() => SqliteOfflineStore();

class SqliteOfflineStore implements OfflineStore {
  Database? _database;
  Future<Database> get _db async => _database ??= await openDatabase(
        (await getDatabasesPath()) + '/future_times_offline.db',
        version: 1,
        onCreate: (db, _) async {
          await db.execute('''
            CREATE TABLE cache_records(
              namespace TEXT NOT NULL, cache_key TEXT NOT NULL, user_id TEXT,
              payload TEXT NOT NULL, updated_at INTEGER NOT NULL,
              PRIMARY KEY(namespace, cache_key, user_id))
          ''');
          await db
              .execute('CREATE INDEX idx_cache_user ON cache_records(user_id)');
        },
      );
  @override
  Future<void> put(
      {required String namespace,
      required String key,
      String? userId,
      required String payload}) async {
    await (await _db).insert(
        'cache_records',
        {
          'namespace': namespace,
          'cache_key': key,
          'user_id': userId,
          'payload': payload,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        },
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<String?> get(
      {required String namespace, required String key, String? userId}) async {
    final rows = await (await _db).query('cache_records',
        columns: ['payload'],
        where: 'namespace = ? AND cache_key = ? AND user_id IS ?',
        whereArgs: [namespace, key, userId],
        limit: 1);
    return rows.isEmpty ? null : rows.single['payload'] as String;
  }

  @override
  Future<void> removeUser(String userId) async => (await _db)
      .delete('cache_records', where: 'user_id = ?', whereArgs: [userId]);
  @override
  Future<void> clear() async => (await _db).delete('cache_records');
}
