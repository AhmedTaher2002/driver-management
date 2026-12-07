import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import 'app/app.dart';
import 'app/auth_controller.dart';
import 'app/providers.dart';
import 'app/permissions.dart';
import 'app/session.dart';
import 'core/time/clock.dart';
import 'data/repositories/settings_repository.dart';
import 'data/repositories/super_admin_repository.dart';
import 'database/app_database.dart';
import 'domain/enums.dart';
import 'services/auth/pin_service.dart';
import 'services/auth/role_lock.dart';
import 'services/backup/auto_backup.dart';
import 'services/backup/backup_export_service.dart';
import 'services/backup/backup_service.dart';
import 'services/backup/pending_restore.dart';
import 'services/p2p/device_identity_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  const storage = FlutterSecureStorage();
  var databaseKey = await storage.read(key: 'database.key');
  if (databaseKey == null || !RegExp(r'^[0-9a-f]{64}$').hasMatch(databaseKey)) {
    databaseKey = _generateHexKey();
    await storage.write(key: 'database.key', value: databaseKey);
  }

  final supportDirectory = await getApplicationSupportDirectory();
  final databaseFile = File(p.join(supportDirectory.path, 'fleet.db'));
  final attachmentsDirectory = Directory(
    p.join(supportDirectory.path, 'attachments'),
  );

  // A restore the user staged last session is swapped in here, before the
  // database is opened, so nothing has the file locked. The database it
  // replaces is kept next to it.
  final restoreManager = PendingRestoreManager(
    supportDirectory: supportDirectory,
    liveDatabase: databaseFile,
    liveAttachmentsDirectory: attachmentsDirectory,
  );
  AppliedRestore? appliedRestore;
  try {
    appliedRestore = await restoreManager.applyIfPending();
  } catch (_) {
    appliedRestore = null;
  }

  final database = AppDatabase(
    DatabaseOpener.openEncrypted(file: databaseFile, hexKey: databaseKey),
  );

  if (appliedRestore != null) {
    try {
      await recordAppliedRestore(
        db: database,
        applied: appliedRestore,
        databaseId: const Uuid().v4(),
      );
    } catch (_) {
      // The restore itself succeeded; the history row is a convenience.
    }
  }

  final settings = SettingsRepository(db: database, clock: SystemClock());
  final roleLock = RoleLockService(settings: settings);
  final deviceId = await _ensureDeviceId(settings);

  final identityService = DeviceIdentityService(db: database);
  final storedRole = await settings.get(SettingsKeys.role);
  final role = storedRole == null ? null : AppRole.values.byName(storedRole);
  // A device that chose its role before the lock existed is locked now, so an
  // app update cannot leave the role switchable.
  if (role != null) await roleLock.lockExisting(role);
  if (role != null) {
    await identityService.register(
      deviceId: deviceId,
      displayName: role == AppRole.admin ? 'Admin device' : 'Driver device',
      platform: Platform.operatingSystem,
      role: role,
      isPrimaryAdmin: role == AppRole.admin,
    );
  }

  final serverBaseUrl = await settings.get(SettingsKeys.serverSyncBaseUrl);
  final serverToken = await settings.get(SettingsKeys.serverSyncToken);

  final localeCode = await settings.get(SettingsKeys.locale) ?? 'ar';
  final themeName = await settings.get(SettingsKeys.themeMode);
  final themeMode = ThemeMode.values.firstWhere(
    (mode) => mode.name == themeName,
    orElse: () => ThemeMode.system,
  );

  // The super admin account is created once, on the first run. Its existence
  // is what makes the setup screen disappear for good.
  final superAdmin = SuperAdminRepository(settings: settings);
  final superAdminReady = await superAdmin.exists();
  final storedOwnerId = await settings.get(SettingsKeys.ownerId);

  final session = AppSession(
    settings: settings,
    roleLock: roleLock,
    role: role,
    localeCode: localeCode,
    themeMode: themeMode,
    ownerId: (storedOwnerId == null || storedOwnerId.isEmpty)
        ? null
        : storedOwnerId,
    superAdminReady: superAdminReady,
  );

  // An automatic backup runs on its own when the last one is a week old, so a
  // phone that is lost has something to restore from.
  unawaited(
    _runAutoBackup(
      database: database,
      databaseFile: databaseFile,
      attachmentsDirectory: attachmentsDirectory,
      databaseKey: databaseKey,
      settings: settings,
    ),
  );

  final pinService = PinService(store: SecureSecretStore());
  final auth = AuthController(pin: pinService);
  await auth.refresh();

  runApp(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(database),
        deviceIdProvider.overrideWithValue(deviceId),
        pinServiceProvider.overrideWithValue(pinService),
        authControllerProvider.overrideWithValue(auth),
        // Least privilege: a device with no role yet is treated as a driver
        // until the setup screen picks one.
        roleGuardProvider.overrideWithValue(
          RoleGuard(() => session.role ?? AppRole.driver),
        ),
        sessionProvider.overrideWithValue(session),
        serverSyncConfigProvider.overrideWithValue(
          ServerSyncConfig(baseUrl: serverBaseUrl, token: serverToken),
        ),
      ],
      child: FleetApp(session: session, auth: auth),
    ),
  );
}

Future<void> _runAutoBackup({
  required AppDatabase database,
  required File databaseFile,
  required Directory attachmentsDirectory,
  required String databaseKey,
  required SettingsRepository settings,
}) async {
  try {
    final documents = await getApplicationDocumentsDirectory();
    final autoBackup = AutoBackupService(
      export: BackupExportService(
        service: BackupService(),
        db: database,
        clock: SystemClock(),
        databaseFile: databaseFile,
        attachmentsDirectory: attachmentsDirectory,
        databaseKey: databaseKey,
        settings: settings,
      ),
      schedule: BackupSchedule(settings: settings, clock: SystemClock()),
      backupDirectory: Directory(p.join(documents.path, 'fleet-backups')),
      keyStore: SecureBackupKeyStore(),
    );
    await autoBackup.runIfDue();
  } catch (_) {
    // A failed automatic backup must not stop the app from starting.
  }
}

Future<String> _ensureDeviceId(SettingsRepository settings) async {
  final existing = await settings.get(SettingsKeys.deviceId);
  if (existing != null && existing.isNotEmpty) return existing;
  final id = const Uuid().v4();
  await settings.set(SettingsKeys.deviceId, id);
  await settings.set(
    SettingsKeys.schemaInstalledAt,
    DateTime.now().toUtc().toIso8601String(),
  );
  return id;
}

String _generateHexKey() {
  final random = Random.secure();
  return List<int>.generate(
    32,
    (_) => random.nextInt(256),
  ).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
}
