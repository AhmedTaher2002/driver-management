import 'package:drift/drift.dart';

import '../../database/app_database.dart';
import 'base.dart';

class SettingsKeys {
  static const role = 'app.role';
  static const ownerId = 'app.ownerId';
  static const locale = 'app.locale';
  static const themeMode = 'app.themeMode';
  static const deviceId = 'device.id';
  static const deviceName = 'device.name';
  static const devicePublicKey = 'device.publicKey';
  static const lastBackupAt = 'backup.lastAt';
  static const lastEtrackSuccessAt = 'etrack.lastSuccessAt';
  static const etrackPollIntervalSeconds = 'etrack.pollIntervalSeconds';
  static const etrackAccountName = 'etrack.accountName';
  static const schemaInstalledAt = 'db.installedAt';

  /// The server replica. Empty means this device runs on its own.
  static const serverSyncBaseUrl = 'server.baseUrl';
  static const serverSyncToken = 'server.token';

  /// Salted PBKDF2 hash of the fleet admin's PIN. Kept with the fleet data so
  /// the admin can unlock a role change on any device of the fleet.
  static const adminPinHash = 'auth.adminPinHash';
}

class SettingsRepository extends RepositoryBase {
  SettingsRepository({required super.db, required super.clock, super.deviceId});

  Future<String?> get(String key) async {
    final row = await (db.select(
      db.appSettings,
    )..where((t) => t.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> set(
    String key,
    String value, {
    DatabaseConnectionUser? executor,
  }) async {
    await (executor ?? db)
        .into(db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(
            key: key,
            value: value,
            updatedAt: nowMs(),
          ),
        );
  }

  Future<void> remove(String key) async {
    await (db.delete(db.appSettings)..where((t) => t.key.equals(key))).go();
  }

  Stream<String?> watch(String key) =>
      (db.select(db.appSettings)..where((t) => t.key.equals(key)))
          .watchSingleOrNull()
          .map((row) => row?.value);

  Future<int> nextSequence(String scope) async {
    return db.transaction(() async {
      final key = 'seq.$scope';
      final current = int.tryParse(await get(key) ?? '0') ?? 0;
      final next = current + 1;
      await set(key, '$next');
      return next;
    });
  }
}
