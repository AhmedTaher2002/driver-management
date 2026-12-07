import 'package:drift/drift.dart';

import '../../domain/enums.dart';

class AuditLogs extends Table {
  TextColumn get id => text()();
  TextColumn get actorDeviceId => text().nullable()();
  TextColumn get action => textEnum<AuditAction>()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get beforeJson => text().nullable()();
  TextColumn get afterJson => text().nullable()();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

class BackupHistory extends Table {
  TextColumn get id => text()();
  TextColumn get filePath => text()();
  IntColumn get createdAt => integer()();
  IntColumn get sizeBytes => integer()();
  TextColumn get sha256 => text()();
  IntColumn get schemaVersion => integer()();
  TextColumn get status => text()();
  TextColumn get note => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class AppSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {key};
}
