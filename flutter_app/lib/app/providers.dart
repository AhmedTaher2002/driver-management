import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/media/receipt_thumbnail.dart';
import '../core/media/receipt_thumbnail.dart';
import '../core/time/clock.dart';
import '../services/auth/pin_service.dart';
import 'auth_controller.dart';
import 'session.dart';
import 'permissions.dart';
import '../data/repositories/attachment_repository.dart';
import '../data/repositories/finance_repository.dart';
import '../data/repositories/master_data_repository.dart';
import '../data/repositories/driver_statement_repository.dart';
import '../data/repositories/statement_settlement_repository.dart';
import '../data/repositories/maintenance_repository.dart';
import '../data/repositories/operations_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/repositories/super_admin_repository.dart';
import '../data/repositories/toll_card_repository.dart';
import '../data/repositories/tracking_repository.dart';
import '../database/app_database.dart';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../services/attachments/attachment_service.dart';
import '../services/auth/role_lock.dart';
import '../services/backup/auto_backup.dart';
import '../services/backup/backup_export_service.dart';
import '../services/backup/pending_restore.dart';
import '../services/backup/backup_restore_service.dart';
import '../services/backup/backup_service.dart';
import '../services/p2p/sync_coordinator.dart';
import '../services/server_sync/server_sync_api.dart';
import '../services/server_sync/server_sync_controller.dart';
import '../services/server_sync/server_sync_service.dart';
import '../services/p2p/sync_engine.dart';
import '../services/p2p/transport/lan_signaling.dart';
import '../services/p2p/transport/sync_session.dart';
import '../services/p2p/transport/sync_transport.dart';
import '../services/tracking/demo_tracking_seeder.dart';
import '../services/tracking/gps_feed.dart';
import '../services/tracking/live_tracking.dart';
import '../services/tracking/trip_ingestion_service.dart';

/// Overridden in main() once the encrypted database is open.
/// Overridden in main with the real keychain-backed service.
final pinServiceProvider = Provider<PinService>(
  (ref) => throw UnimplementedError('pinServiceProvider must be overridden'),
);

final authControllerProvider = Provider<AuthController>(
  (ref) =>
      throw UnimplementedError('authControllerProvider must be overridden'),
);

final databaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError('database not provided'),
);

final clockProvider = Provider<Clock>((ref) => SystemClock());

/// Overridden in main() with the persistent device id.
final deviceIdProvider = Provider<String?>((ref) => null);

/// Who is using this device. Overridden in main() with a guard that reads the
/// live session role, so the service layer blocks a driver device.
final roleGuardProvider = Provider<RoleGuard>(
  (ref) => throw UnimplementedError('roleGuardProvider must be overridden'),
);

final roleLockServiceProvider = Provider<RoleLockService>(
  (ref) => RoleLockService(settings: ref.watch(settingsRepositoryProvider)),
);

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SettingsRepository(
    db: ref.watch(databaseProvider),
    clock: ref.watch(clockProvider),
    deviceId: ref.watch(deviceIdProvider),
  ),
);

/// The live app session (role, owner account, theme). Overridden in main().
final sessionProvider = Provider<AppSession>(
  (ref) => throw UnimplementedError('sessionProvider must be overridden'),
);

/// Which owner account the current role works inside. Null means the super
/// admin, who sees every account, or a driver, whose rows are filtered by id.
final ownerScopeProvider = Provider<String?>(
  (ref) => ref.watch(sessionProvider).ownerId,
);

final superAdminRepositoryProvider = Provider<SuperAdminRepository>(
  (ref) =>
      SuperAdminRepository(settings: ref.watch(settingsRepositoryProvider)),
);

final ownerRepositoryProvider = Provider<OwnerRepository>(
  (ref) => OwnerRepository(
    db: ref.watch(databaseProvider),
    clock: ref.watch(clockProvider),
    deviceId: ref.watch(deviceIdProvider),
  ),
);

final ownersProvider = StreamProvider(
  (ref) => ref.watch(ownerRepositoryProvider).watchAll(),
);

final driverRepositoryProvider = Provider<DriverRepository>(
  (ref) => DriverRepository(
    db: ref.watch(databaseProvider),
    clock: ref.watch(clockProvider),
    deviceId: ref.watch(deviceIdProvider),
  ),
);

final vehicleRepositoryProvider = Provider<VehicleRepository>(
  (ref) => VehicleRepository(
    db: ref.watch(databaseProvider),
    clock: ref.watch(clockProvider),
    deviceId: ref.watch(deviceIdProvider),
  ),
);

final commissionRuleRepositoryProvider = Provider<CommissionRuleRepository>(
  (ref) => CommissionRuleRepository(
    db: ref.watch(databaseProvider),
    clock: ref.watch(clockProvider),
    deviceId: ref.watch(deviceIdProvider),
    guard: ref.watch(roleGuardProvider),
  ),
);

final tripRepositoryProvider = Provider<TripRepository>(
  (ref) => TripRepository(
    db: ref.watch(databaseProvider),
    clock: ref.watch(clockProvider),
    deviceId: ref.watch(deviceIdProvider),
    guard: ref.watch(roleGuardProvider),
  ),
);

final expenseRepositoryProvider = Provider<ExpenseRepository>(
  (ref) => ExpenseRepository(
    db: ref.watch(databaseProvider),
    clock: ref.watch(clockProvider),
    deviceId: ref.watch(deviceIdProvider),
    guard: ref.watch(roleGuardProvider),
  ),
);

final maintenanceRepositoryProvider = Provider<MaintenanceRepository>(
  (ref) => MaintenanceRepository(
    db: ref.watch(databaseProvider),
    clock: ref.watch(clockProvider),
    deviceId: ref.watch(deviceIdProvider),
    guard: ref.watch(roleGuardProvider),
  ),
);

final fuelRepositoryProvider = Provider<FuelRepository>(
  (ref) => FuelRepository(
    db: ref.watch(databaseProvider),
    clock: ref.watch(clockProvider),
    deviceId: ref.watch(deviceIdProvider),
    guard: ref.watch(roleGuardProvider),
  ),
);

final financeRepositoryProvider = Provider<FinanceRepository>(
  (ref) => FinanceRepository(
    db: ref.watch(databaseProvider),
    clock: ref.watch(clockProvider),
    deviceId: ref.watch(deviceIdProvider),
    guard: ref.watch(roleGuardProvider),
  ),
);

final attachmentRepositoryProvider = Provider<AttachmentRepository>(
  (ref) => AttachmentRepository(
    db: ref.watch(databaseProvider),
    clock: ref.watch(clockProvider),
    deviceId: ref.watch(deviceIdProvider),
  ),
);

final trackingRepositoryProvider = Provider<TrackingRepository>(
  (ref) => TrackingRepository(
    db: ref.watch(databaseProvider),
    clock: ref.watch(clockProvider),
    deviceId: ref.watch(deviceIdProvider),
  ),
);

final attachmentServiceProvider = FutureProvider<AttachmentService>((
  ref,
) async {
  final support = await getApplicationSupportDirectory();
  return AttachmentService(
    repository: ref.watch(attachmentRepositoryProvider),
    root: Directory(p.join(support.path, 'attachments')),
    // The receipt thumbnail is made here, at save time on the phone: the
    // full-size photo stays on the device and only the small JPEG goes to the
    // server with the expense row.
    onReceiptSaved: (expenseId, bytes) async {
      final thumbnail = await ReceiptThumbnail.fromBytes(
        Uint8List.fromList(bytes),
      );
      if (thumbnail == null) return;
      await ref
          .read(expenseRepositoryProvider)
          .setThumbnail(expenseId, thumbnail);
    },
  );
});

final tripIngestionServiceProvider = Provider<TripIngestionService>(
  (ref) => TripIngestionService(
    tracking: ref.watch(trackingRepositoryProvider),
    trips: ref.watch(tripRepositoryProvider),
    vehicles: ref.watch(vehicleRepositoryProvider),
    feed: ref.watch(gpsFeedProvider),
    deviceId: ref.watch(deviceIdProvider),
  ),
);

final liveTrackingServiceProvider = Provider<LiveTrackingService>(
  (ref) => LiveTrackingService(
    db: ref.watch(databaseProvider),
    clock: ref.watch(clockProvider),
  ),
);

final demoTrackingSeederProvider = Provider<DemoTrackingSeeder>(
  (ref) => DemoTrackingSeeder(
    tracking: ref.watch(trackingRepositoryProvider),
    ingestion: ref.watch(tripIngestionServiceProvider),
    clock: ref.watch(clockProvider),
  ),
);

/// The feed used to pull GPS samples. Until an eTrack account exists the app
/// runs on the deterministic demo feed, and the tracking screen says so.
final gpsFeedProvider = Provider<GpsFeed>((ref) => DemoGpsFeed());

final backupExportServiceProvider = FutureProvider<BackupExportService>((
  ref,
) async {
  final support = await getApplicationSupportDirectory();
  const storage = FlutterSecureStorage();
  final databaseKey = await storage.read(key: 'database.key') ?? '';
  return BackupExportService(
    service: BackupService(),
    db: ref.watch(databaseProvider),
    clock: ref.watch(clockProvider),
    databaseFile: File(p.join(support.path, 'fleet.db')),
    attachmentsDirectory: Directory(p.join(support.path, 'attachments')),
    databaseKey: databaseKey,
    settings: ref.watch(settingsRepositoryProvider),
  );
});

final backupRestoreServiceProvider = FutureProvider<BackupRestoreService>((
  ref,
) async {
  final support = await getApplicationSupportDirectory();
  return BackupRestoreService(
    service: BackupService(),
    stagingRoot: Directory(p.join(support.path, 'restore')),
  );
});

final pendingRestoreManagerProvider = FutureProvider<PendingRestoreManager>((
  ref,
) async {
  final support = await getApplicationSupportDirectory();
  return PendingRestoreManager(
    supportDirectory: support,
    liveDatabase: File(p.join(support.path, 'fleet.db')),
    liveAttachmentsDirectory: Directory(p.join(support.path, 'attachments')),
    clock: ref.watch(clockProvider),
  );
});

final backupScheduleProvider = FutureProvider<BackupSchedule>((ref) async {
  return BackupSchedule(
    settings: ref.watch(settingsRepositoryProvider),
    clock: ref.watch(clockProvider),
  );
});

final autoBackupServiceProvider = FutureProvider<AutoBackupService>((
  ref,
) async {
  final documents = await getApplicationDocumentsDirectory();
  return AutoBackupService(
    export: await ref.watch(backupExportServiceProvider.future),
    schedule: await ref.watch(backupScheduleProvider.future),
    backupDirectory: Directory(p.join(documents.path, 'fleet-backups')),
    keyStore: SecureBackupKeyStore(),
  );
});

final syncCoordinatorProvider = Provider<SyncCoordinator>((ref) {
  final database = ref.watch(databaseProvider);
  final clock = ref.watch(clockProvider);
  final deviceId = ref.watch(deviceIdProvider) ?? 'local';
  return SyncCoordinator(
    signaling: LanSignaling(deviceId: deviceId, displayName: 'Fleet device'),
    runnerFactory: (SyncTransport transport) => SyncSessionRunner(
      transport: transport,
      engine: SyncEngine(db: database, clock: clock, deviceId: deviceId),
      db: database,
      deviceId: deviceId,
      clock: clock,
    ),
  );
});

final driversProvider = StreamProvider(
  (ref) => ref
      .watch(driverRepositoryProvider)
      .watchAll(ownerId: ref.watch(ownerScopeProvider)),
);
final activeDriversProvider = StreamProvider(
  (ref) => ref
      .watch(driverRepositoryProvider)
      .watchAll(
        includeInactive: false,
        ownerId: ref.watch(ownerScopeProvider),
      ),
);
final vehiclesProvider = StreamProvider(
  (ref) => ref
      .watch(vehicleRepositoryProvider)
      .watchAll(ownerId: ref.watch(ownerScopeProvider)),
);
final tripsProvider = StreamProvider(
  (ref) => ref.watch(tripRepositoryProvider).watchAll(),
);
final expensesProvider = StreamProvider(
  (ref) => ref.watch(expenseRepositoryProvider).watchAll(),
);
final statementSettlementRepositoryProvider =
    Provider<StatementSettlementRepository>(
      (ref) => StatementSettlementRepository(
        db: ref.watch(databaseProvider),
        clock: ref.watch(clockProvider),
        deviceId: ref.watch(deviceIdProvider),
        guard: ref.watch(roleGuardProvider),
      ),
    );

final driverStatementRepositoryProvider = Provider<DriverStatementRepository>(
  (ref) => DriverStatementRepository(
    db: ref.watch(databaseProvider),
    clock: ref.watch(clockProvider),
    deviceId: ref.watch(deviceIdProvider),
    guard: ref.watch(roleGuardProvider),
  ),
);

final tollCardRepositoryProvider = Provider<TollCardRepository>(
  (ref) => TollCardRepository(
    db: ref.watch(databaseProvider),
    clock: ref.watch(clockProvider),
    deviceId: ref.watch(deviceIdProvider),
  ),
);

final tollCardsProvider = StreamProvider(
  (ref) => ref.watch(tollCardRepositoryProvider).watchAll(),
);

final maintenanceProvider = StreamProvider(
  (ref) => ref.watch(maintenanceRepositoryProvider).watchAll(),
);

final fuelProvider = StreamProvider(
  (ref) => ref.watch(fuelRepositoryProvider).watchAll(),
);
final trackingDevicesProvider = StreamProvider(
  (ref) => ref.watch(trackingRepositoryProvider).watchDevices(),
);
final commissionRulesProvider = StreamProvider(
  (ref) => ref.watch(commissionRuleRepositoryProvider).watchAll(),
);

/// Where the server replica lives, and the token this device signs in with.
///
/// Empty is a supported state: the phone then works entirely on its own, which
/// is what it does before an owner sets a server up.
class ServerSyncConfig {
  const ServerSyncConfig({this.baseUrl, this.token});

  final String? baseUrl;
  final String? token;

  bool get enabled =>
      (baseUrl ?? '').trim().isNotEmpty && (token ?? '').trim().isNotEmpty;
}

final serverSyncConfigProvider = Provider<ServerSyncConfig>(
  (ref) => const ServerSyncConfig(),
);

final serverSyncApiProvider = Provider<ServerSyncApi?>((ref) {
  final config = ref.watch(serverSyncConfigProvider);
  if (!config.enabled) return null;
  return ServerSyncApi(
    baseUrl: config.baseUrl!.trim(),
    token: config.token!.trim(),
  );
});

final serverSyncServiceProvider = Provider<ServerSyncService?>((ref) {
  final api = ref.watch(serverSyncApiProvider);
  if (api == null) return null;
  return ServerSyncService(
    db: ref.watch(databaseProvider),
    api: api,
    clock: ref.watch(clockProvider),
    deviceId: ref.watch(deviceIdProvider) ?? 'local',
  );
});

/// The background replica job. Null when no server is configured.
final serverSyncControllerProvider = Provider<ServerSyncController?>((ref) {
  final service = ref.watch(serverSyncServiceProvider);
  if (service == null) return null;
  final controller = ServerSyncController(service: service);
  controller.start();
  ref.onDispose(controller.dispose);
  return controller;
});
