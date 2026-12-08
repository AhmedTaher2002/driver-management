import 'package:drift/drift.dart' show Value;
import 'package:fleet_system/core/time/clock.dart';
import 'package:fleet_system/data/repositories/operations_repository.dart';
import 'package:fleet_system/database/app_database.dart';
import 'package:fleet_system/domain/enums.dart';
import 'package:fleet_system/core/money/money.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_database.dart';

/// The receipt thumbnail rides inside the expense row, so it is stored on the
/// device and queued for the server at the same moment the expense is saved.
void main() {
  late AppDatabase db;
  late FixedClock clock;
  late ExpenseRepository repo;

  setUp(() async {
    db = await openTestDatabase();
    clock = FixedClock(DateTime.utc(2026, 12, 8, 10));
    repo = ExpenseRepository(db: db, clock: clock, deviceId: 'dev-1');
  });

  tearDown(() async {
    await db.close();
  });

  test('the thumbnail lands on the row and in the sync payload', () async {
    final expense = await repo.create(
      category: ExpenseCategory.fuel,
      amount: Money(310000, 'EGP'),
      description: 'فاتورة تموين',
    );
    expect(expense.thumbnail, isNull);

    await repo.setThumbnail(expense.id, 'ZmFrZS1qcGVn');

    final stored = await (db.select(
      db.expenses,
    )..where((t) => t.id.equals(expense.id))).getSingle();
    expect(stored.thumbnail, 'ZmFrZS1qcGVn');
    expect(stored.version, expense.version + 1);

    final queued = await db.select(db.syncOutbox).get();
    final latest = queued.lastWhere((row) => row.entityId == expense.id);
    expect(latest.payloadJson, contains('ZmFrZS1qcGVn'));
    expect(latest.operationType, SyncOperationType.update);
  });

  test('an expense can be created with its thumbnail in one step', () async {
    final expense = await repo.create(
      category: ExpenseCategory.tolls,
      amount: Money(5000, 'EGP'),
      thumbnail: 'dGh1bWI=',
    );
    expect(expense.thumbnail, 'dGh1bWI=');
  });

  test('setting the same thumbnail twice does not queue a second write', () async {
    final expense = await repo.create(
      category: ExpenseCategory.food,
      amount: Money(12000, 'EGP'),
    );
    await repo.setThumbnail(expense.id, 'c2FtZQ==');
    final afterFirst = (await db.select(db.syncOutbox).get()).length;
    await repo.setThumbnail(expense.id, 'c2FtZQ==');
    expect((await db.select(db.syncOutbox).get()).length, afterFirst);
  });
}
