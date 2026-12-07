import 'package:fleet_system/core/time/clock.dart';
import 'package:fleet_system/data/repositories/statement_settlement_repository.dart';
import 'package:fleet_system/database/app_database.dart';
import 'package:fleet_system/domain/enums.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late FixedClock clock;
  late StatementSettlementRepository repo;

  setUp(() async {
    db = await openTestDatabase();
    clock = FixedClock(DateTime.utc(2026, 12, 8, 10));
    repo = StatementSettlementRepository(db: db, clock: clock);
    await seedDriver(db, id: 'drv-1');
    await seedDriver(db, id: 'drv-2', fullName: 'Second Driver');
  });

  tearDown(() async {
    await db.close();
  });

  test('marking a line stores one mark and one history row', () async {
    await repo.mark(
      driverId: 'drv-1',
      lineType: StatementLineType.trip,
      lineId: 'trip-1',
      actor: 'admin',
    );

    final marked = await repo.markedKeys('drv-1');
    expect(marked, {StatementSettlementRepository.keyOf(StatementLineType.trip, 'trip-1')});
    expect(
      await repo.isMarked(
        driverId: 'drv-1',
        lineType: StatementLineType.trip,
        lineId: 'trip-1',
      ),
      isTrue,
    );

    final history = await repo.history(
      driverId: 'drv-1',
      lineType: StatementLineType.trip,
      lineId: 'trip-1',
    );
    expect(history, hasLength(1));
    expect(history.single.action, StatementSettlementAction.settled);
    expect(history.single.actor, 'admin');
  });

  test('marking the same line twice changes nothing', () async {
    await repo.mark(
      driverId: 'drv-1',
      lineType: StatementLineType.expense,
      lineId: 'exp-1',
    );
    clock.advance(const Duration(minutes: 5));
    await repo.mark(
      driverId: 'drv-1',
      lineType: StatementLineType.expense,
      lineId: 'exp-1',
    );

    final rows = await db.select(db.statementSettlements).get();
    expect(rows, hasLength(1));
    final history = await repo.history(
      driverId: 'drv-1',
      lineType: StatementLineType.expense,
      lineId: 'exp-1',
    );
    expect(history, hasLength(1));
  });

  test('un-marking removes the mark and logs the removal', () async {
    await repo.mark(
      driverId: 'drv-1',
      lineType: StatementLineType.entry,
      lineId: 'entry-1',
    );
    clock.advance(const Duration(minutes: 10));
    await repo.unmark(
      driverId: 'drv-1',
      lineType: StatementLineType.entry,
      lineId: 'entry-1',
      actor: 'admin',
    );

    expect(await repo.markedKeys('drv-1'), isEmpty);
    final history = await repo.history(
      driverId: 'drv-1',
      lineType: StatementLineType.entry,
      lineId: 'entry-1',
    );
    expect(history, hasLength(2));
    expect(history.first.action, StatementSettlementAction.unsettled);
    expect(history.last.action, StatementSettlementAction.settled);
  });

  test('un-marking a line that is not marked writes nothing', () async {
    await repo.unmark(
      driverId: 'drv-1',
      lineType: StatementLineType.trip,
      lineId: 'trip-missing',
    );

    expect(await db.select(db.statementSettlements).get(), isEmpty);
    expect(await db.select(db.statementSettlementEvents).get(), isEmpty);
  });

  test('the line history is newest first', () async {
    await repo.mark(
      driverId: 'drv-1',
      lineType: StatementLineType.trip,
      lineId: 'trip-9',
    );
    clock.advance(const Duration(hours: 1));
    await repo.unmark(
      driverId: 'drv-1',
      lineType: StatementLineType.trip,
      lineId: 'trip-9',
    );
    clock.advance(const Duration(hours: 1));
    await repo.mark(
      driverId: 'drv-1',
      lineType: StatementLineType.trip,
      lineId: 'trip-9',
    );

    final history = await repo.history(
      driverId: 'drv-1',
      lineType: StatementLineType.trip,
      lineId: 'trip-9',
    );
    expect(
      history.map((row) => row.action).toList(),
      [
        StatementSettlementAction.settled,
        StatementSettlementAction.unsettled,
        StatementSettlementAction.settled,
      ],
    );
    expect(history.first.occurredAt, greaterThan(history.last.occurredAt));
  });

  test('marks are kept per driver', () async {
    await repo.mark(
      driverId: 'drv-1',
      lineType: StatementLineType.trip,
      lineId: 'trip-1',
    );

    expect(await repo.markedKeys('drv-2'), isEmpty);
    expect(await repo.historyForDriver('drv-2'), isEmpty);
    expect(await repo.historyForDriver('drv-1'), hasLength(1));
  });
}
