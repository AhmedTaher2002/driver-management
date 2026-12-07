import 'package:drift/drift.dart';

import '../../database/app_database.dart';
import '../../domain/enums.dart';
import 'base.dart';

/// Spending on one toll card.
class TollCardSpend {
  const TollCardSpend({
    required this.cardId,
    required this.totalMinor,
    required this.count,
  });

  final String cardId;
  final int totalMinor;
  final int count;
}

/// Toll cards are a small identity table: a name, an optional number and
/// whether the card is in use. Spending is read from the expenses that point at
/// the card, so there is no balance to keep in step.
class TollCardRepository extends RepositoryBase {
  TollCardRepository({required super.db, required super.clock, super.deviceId});

  Stream<List<TollCard>> watchAll({bool activeOnly = false}) {
    final query = db.select(db.tollCards);
    if (activeOnly) {
      query.where((t) => t.isActive.equals(true));
    }
    query.orderBy([(t) => OrderingTerm(expression: t.createdAt)]);
    return query.watch();
  }

  Future<List<TollCard>> list({bool activeOnly = false}) {
    final query = db.select(db.tollCards);
    if (activeOnly) {
      query.where((t) => t.isActive.equals(true));
    }
    query.orderBy([(t) => OrderingTerm(expression: t.createdAt)]);
    return query.get();
  }

  Future<TollCard> create({
    required String name,
    String? cardNumber,
    String? notes,
  }) async {
    if (name.trim().isEmpty) {
      throw ArgumentError('card name is required');
    }
    final id = newId();
    final now = nowMs();
    await db.transaction(() async {
      await db
          .into(db.tollCards)
          .insert(
            TollCardsCompanion.insert(
              id: id,
              name: name.trim(),
              cardNumber: Value(cardNumber),
              notes: Value(notes),
              createdAt: now,
              updatedAt: now,
            ),
          );
      await audit(
        action: AuditAction.create,
        entityType: 'tollCard',
        entityId: id,
        afterJson: '{"name":"${name.trim()}"}',
      );
      final row = await (db.select(
        db.tollCards,
      )..where((t) => t.id.equals(id))).getSingle();
      await enqueueSync(
        entityType: 'tollCard',
        entityId: id,
        operationType: SyncOperationType.create,
        payload: row.toJson(),
      );
    });
    return (db.select(db.tollCards)..where((t) => t.id.equals(id))).getSingle();
  }

  Future<void> setActive(TollCard card, {required bool active}) async {
    if (card.isActive == active) return;
    final updated = card.copyWith(
      isActive: active,
      updatedAt: nowMs(),
      version: card.version + 1,
    );
    await db.transaction(() async {
      await db.update(db.tollCards).replace(updated);
      await audit(
        action: AuditAction.update,
        entityType: 'tollCard',
        entityId: card.id,
        beforeJson: '{"isActive":${card.isActive}}',
        afterJson: '{"isActive":$active}',
      );
      await enqueueSync(
        entityType: 'tollCard',
        entityId: card.id,
        operationType: SyncOperationType.update,
        payload: updated.toJson(),
      );
    });
  }

  /// Total toll spending per card. Expenses without a card are not counted
  /// here; they still appear in the ordinary expense reports.
  Future<List<TollCardSpend>> spendByCard() async {
    final total = db.expenses.amountMinor.sum();
    final count = db.expenses.id.count();
    final query = db.selectOnly(db.expenses)
      ..addColumns([db.expenses.tollCardId, total, count])
      ..where(db.expenses.tollCardId.isNotNull())
      ..groupBy([db.expenses.tollCardId]);
    final rows = await query.get();
    return [
      for (final row in rows)
        TollCardSpend(
          cardId: row.read(db.expenses.tollCardId)!,
          totalMinor: row.read(total) ?? 0,
          count: row.read(count) ?? 0,
        ),
    ];
  }
}
