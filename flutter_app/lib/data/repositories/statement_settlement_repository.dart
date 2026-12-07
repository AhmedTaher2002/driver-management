import 'package:drift/drift.dart';

import '../../database/app_database.dart';
import '../../domain/enums.dart';
import 'base.dart';

/// Marks statement lines as accounted for ("تم الحساب على هذا البند") and keeps
/// the history of every mark and un-mark.
///
/// The mark is a separate row rather than a column on the trip, expense or
/// ledger row: those tables stay append-only in their own right, and un-marking
/// has to leave a trail.
class StatementSettlementRepository extends RepositoryBase {
  StatementSettlementRepository({
    required super.db,
    required super.clock,
    super.deviceId,
    super.uuid,
    super.guard,
  });

  /// Key of one line in the marked set: `<lineType>:<lineId>`.
  static String keyOf(StatementLineType lineType, String lineId) =>
      '${lineType.name}:$lineId';

  Future<Set<String>> markedKeys(String driverId) async {
    final rows = await (db.select(
      db.statementSettlements,
    )..where((t) => t.driverId.equals(driverId))).get();
    return {
      for (final row in rows) keyOf(row.lineType, row.lineId),
    };
  }

  Future<bool> isMarked({
    required String driverId,
    required StatementLineType lineType,
    required String lineId,
  }) async {
    final row = await _find(driverId: driverId, lineType: lineType, lineId: lineId);
    return row != null;
  }

  Future<StatementSettlement?> _find({
    required String driverId,
    required StatementLineType lineType,
    required String lineId,
  }) {
    return (db.select(db.statementSettlements)..where(
          (t) =>
              t.driverId.equals(driverId) &
              t.lineType.equalsValue(lineType) &
              t.lineId.equals(lineId),
        ))
        .getSingleOrNull();
  }

  /// Marks one line. Marking an already-marked line changes nothing and writes
  /// no history row.
  Future<void> mark({
    required String driverId,
    required StatementLineType lineType,
    required String lineId,
    String? actor,
    String? note,
  }) async {
    final now = nowMs();
    await db.transaction(() async {
      final existing = await _find(
        driverId: driverId,
        lineType: lineType,
        lineId: lineId,
      );
      if (existing != null) return;
      await db
          .into(db.statementSettlements)
          .insert(
            StatementSettlementsCompanion.insert(
              id: newId(),
              driverId: driverId,
              lineType: lineType,
              lineId: lineId,
              settledAt: now,
              settledBy: Value(actor),
              note: Value(note),
              createdAt: now,
            ),
          );
      await _log(
        driverId: driverId,
        lineType: lineType,
        lineId: lineId,
        action: StatementSettlementAction.settled,
        actor: actor,
        note: note,
        at: now,
      );
    });
  }

  /// Removes a line's mark and records that it was removed.
  Future<void> unmark({
    required String driverId,
    required StatementLineType lineType,
    required String lineId,
    String? actor,
    String? note,
  }) async {
    final now = nowMs();
    await db.transaction(() async {
      final existing = await _find(
        driverId: driverId,
        lineType: lineType,
        lineId: lineId,
      );
      if (existing == null) return;
      await (db.delete(db.statementSettlements)..where(
            (t) => t.id.equals(existing.id),
          ))
          .go();
      await _log(
        driverId: driverId,
        lineType: lineType,
        lineId: lineId,
        action: StatementSettlementAction.unsettled,
        actor: actor,
        note: note,
        at: now,
      );
    });
  }

  /// Every mark and un-mark of one line, newest first.
  Future<List<StatementSettlementEvent>> history({
    required String driverId,
    required StatementLineType lineType,
    required String lineId,
  }) {
    return (db.select(db.statementSettlementEvents)
          ..where(
            (t) =>
                t.driverId.equals(driverId) &
                t.lineType.equalsValue(lineType) &
                t.lineId.equals(lineId),
          )
          ..orderBy([(t) => OrderingTerm.desc(t.occurredAt)]))
        .get();
  }

  /// Every mark and un-mark of this driver, newest first.
  Future<List<StatementSettlementEvent>> historyForDriver(String driverId) {
    return (db.select(db.statementSettlementEvents)
          ..where((t) => t.driverId.equals(driverId))
          ..orderBy([(t) => OrderingTerm.desc(t.occurredAt)]))
        .get();
  }

  Future<void> _log({
    required String driverId,
    required StatementLineType lineType,
    required String lineId,
    required StatementSettlementAction action,
    required int at,
    String? actor,
    String? note,
  }) async {
    await db
        .into(db.statementSettlementEvents)
        .insert(
          StatementSettlementEventsCompanion.insert(
            id: newId(),
            driverId: driverId,
            lineType: lineType,
            lineId: lineId,
            action: action,
            occurredAt: at,
            actor: Value(actor),
            note: Value(note),
          ),
        );
  }
}
