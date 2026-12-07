import 'package:drift/drift.dart';

/// The connection to the server replica.
///
/// The phone's own tables stay the primary store. These two tables only hold
/// what the sync job needs: how far it has pulled, how far the phone's clock is
/// from the server's, and which server row a locally-created row became.
class ServerSyncState extends Table {
  /// One row, id `server`.
  TextColumn get id => text()();
  IntColumn get cursor => integer().withDefault(const Constant(0))();

  /// server clock − phone clock, in milliseconds, measured on the last connect.
  IntColumn get clockOffsetMs => integer().withDefault(const Constant(0))();
  IntColumn get lastSyncAt => integer().nullable()();
  TextColumn get lastError => text().nullable()();
  IntColumn get lastPushed => integer().withDefault(const Constant(0))();
  IntColumn get lastPulled => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

/// local row id → server row id, so an entry made offline keeps its identity
/// when it lands and is never created twice.
class ServerIdMap extends Table {
  TextColumn get entityType => text()();
  TextColumn get localId => text()();
  TextColumn get serverId => text()();
  IntColumn get syncedAt => integer()();

  @override
  Set<Column> get primaryKey => {entityType, localId};

  @override
  List<Set<Column>> get uniqueKeys => [
    {entityType, serverId},
  ];
}
