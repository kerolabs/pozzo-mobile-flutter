import 'package:pozzo/core/app_database.dart';
import 'package:sqflite/sqflite.dart';

/// The moment of the newest notice the member saw, to mark the new ones, and the id of this phone as a
/// device of the member (table `cache`).
class NoticePreferences {
  const NoticePreferences({required this.appDatabase});

  final AppDatabase appDatabase;

  static const _key = 'notices/last_seen_at';
  static const _deviceKey = 'notices/device_id';

  Future<String?> deviceId() async {
    final Database database = await appDatabase.database;
    final rows = await database.query('cache', where: 'key = ?', whereArgs: [_deviceKey]);
    return rows.isEmpty ? null : rows.first['payload'] as String;
  }

  Future<void> saveDeviceId(String deviceId) async {
    final Database database = await appDatabase.database;
    await database.insert(
      'cache',
      {'key': _deviceKey, 'payload': deviceId},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> clearDeviceId() async {
    final Database database = await appDatabase.database;
    await database.delete('cache', where: 'key = ?', whereArgs: [_deviceKey]);
  }

  Future<DateTime?> lastSeenAt() async {
    final Database database = await appDatabase.database;
    final rows = await database.query('cache', where: 'key = ?', whereArgs: [_key]);
    return rows.isEmpty ? null : DateTime.parse(rows.first['payload'] as String);
  }

  Future<void> saveLastSeenAt(DateTime at) async {
    final Database database = await appDatabase.database;
    await database.insert(
      'cache',
      {'key': _key, 'payload': at.toUtc().toIso8601String()},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
