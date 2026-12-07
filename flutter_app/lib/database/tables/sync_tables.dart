import 'package:drift/drift.dart';

import '../../domain/enums.dart';

class DeviceIdentities extends Table {
  TextColumn get id => text()();
  TextColumn get displayName => text()();
  TextColumn get platform => text()();
  TextColumn get publicKey => text()();
  TextColumn get role => textEnum<AppRole>()();
  BoolColumn get isPrimaryAdmin =>
      boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
  IntColumn get lastStartedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class TrustedDevices extends Table {
  TextColumn get id => text()();
  TextColumn get deviceIdentityId => text()();
  TextColumn get displayName => text()();
  TextColumn get publicKey => text()();
  TextColumn get role => textEnum<AppRole>()();
  IntColumn get pairedAt => integer()();
  IntColumn get lastSeenAt => integer().nullable()();
  IntColumn get revokedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
    {deviceIdentityId},
  ];
}

class SyncOutbox extends Table {
  TextColumn get operationId => text()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get operationType => textEnum<SyncOperationType>()();
  IntColumn get payloadVersion => integer().withDefault(const Constant(1))();
  TextColumn get payloadJson => text()();
  TextColumn get sourceDeviceId => text()();
  IntColumn get createdAt => integer()();
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  TextColumn get status => textEnum<SyncOperationStatus>()();
  IntColumn get lastAttemptAt => integer().nullable()();
  IntColumn get acknowledgedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {operationId};
}

class SyncInbox extends Table {
  TextColumn get operationId => text()();
  TextColumn get sourceDeviceId => text()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  IntColumn get receivedAt => integer()();
  TextColumn get processingStatus => textEnum<SyncProcessingStatus>()();
  TextColumn get errorMessage => text().nullable()();

  @override
  Set<Column> get primaryKey => {operationId};
}

class SyncHistory extends Table {
  TextColumn get id => text()();
  TextColumn get peerDeviceId => text()();
  TextColumn get direction => textEnum<SyncDirection>()();
  IntColumn get startedAt => integer()();
  IntColumn get finishedAt => integer().nullable()();
  IntColumn get operationsSent => integer().withDefault(const Constant(0))();
  IntColumn get operationsReceived =>
      integer().withDefault(const Constant(0))();
  IntColumn get bytesTransferred => integer().withDefault(const Constant(0))();
  TextColumn get status => textEnum<SyncRunStatus>()();
  TextColumn get errorMessage => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class SyncConflicts extends Table {
  TextColumn get id => text()();
  TextColumn get operationId => text()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get localVersionJson => text()();
  TextColumn get remoteVersionJson => text()();
  IntColumn get detectedAt => integer()();
  TextColumn get resolutionStatus =>
      text().withDefault(const Constant('open'))();
  IntColumn get resolvedAt => integer().nullable()();
  TextColumn get resolution => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}
