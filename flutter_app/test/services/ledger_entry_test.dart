import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fleet_system/core/money/money.dart';
import 'package:fleet_system/core/time/clock.dart';
import 'package:fleet_system/data/repositories/attachment_repository.dart';
import 'package:fleet_system/data/repositories/driver_statement_repository.dart';
import 'package:fleet_system/data/repositories/finance_repository.dart';
import 'package:fleet_system/database/app_database.dart';
import 'package:fleet_system/domain/enums.dart';
import 'package:fleet_system/services/attachments/attachment_service.dart';

import '../helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late FixedClock clock;
  late FinanceRepository ledger;
  late DriverStatementRepository statements;
  late Directory root;

  setUp(() async {
    db = await openTestDatabase();
    clock = FixedClock(DateTime.utc(2026, 12, 5, 9));
    ledger = FinanceRepository(db: db, clock: clock, deviceId: 'device-a');
    statements = DriverStatementRepository(
      db: db,
      clock: clock,
      deviceId: 'device-a',
    );
    root = await Directory.systemTemp.createTemp('fleet-ledger');
    await db
        .into(db.drivers)
        .insert(
          DriversCompanion.insert(
            id: 'driver-1',
            fullName: 'Driver One',
            phoneNumber: '01000000000',
            createdAt: 0,
            updatedAt: 0,
          ),
        );
  });

  tearDown(() async {
    await db.close();
    if (await root.exists()) await root.delete(recursive: true);
  });

  test(
    'an advance and a bonus land in the statement and move the balance',
    () async {
      await ledger.append(
        driverId: 'driver-1',
        type: FinancialTransactionType.advance,
        amount: Money.parse('500'),
        description: 'سلفة',
        transactionDate: DateTime.utc(2026, 12, 3),
      );
      await ledger.append(
        driverId: 'driver-1',
        type: FinancialTransactionType.bonus,
        amount: Money.parse('200'),
        transactionDate: DateTime.utc(2026, 12, 4),
      );
      await ledger.append(
        driverId: 'driver-1',
        type: FinancialTransactionType.deduction,
        amount: Money.parse('100'),
        transactionDate: DateTime.utc(2026, 12, 4),
      );

      final statement = await statements.statement(
        driverId: 'driver-1',
        from: DateTime.utc(2026, 12, 1),
        to: DateTime.utc(2026, 12, 31, 23),
      );
      expect(statement.advancesMinor, 50000);
      expect(statement.bonusesMinor, 20000);
      expect(statement.deductionsMinor, 10000);
      // bonus is a credit, advance and deduction are debits.
      expect(statement.balanceMinor, 20000 - 50000 - 10000);

      final audit = await (db.select(
        db.auditLogs,
      )..where((t) => t.entityType.equals('financialTransaction'))).get();
      expect(audit, hasLength(3));
      final outbox = await (db.select(
        db.syncOutbox,
      )..where((t) => t.entityType.equals('financialTransaction'))).get();
      expect(outbox, hasLength(3));
    },
  );

  test('a receipt attaches to the ledger entry it belongs to', () async {
    final entry = await ledger.append(
      driverId: 'driver-1',
      type: FinancialTransactionType.advance,
      amount: Money.parse('300'),
      transactionDate: DateTime.utc(2026, 12, 3),
    );
    final source = File('${root.path}/receipt.jpg')
      ..writeAsBytesSync(List<int>.generate(3000, (index) => index % 251));
    final service = AttachmentService(
      repository: AttachmentRepository(
        db: db,
        clock: clock,
        deviceId: 'device-a',
      ),
      root: Directory('${root.path}/attachments'),
    );

    final attachment = await service.importFile(
      ownerType: AttachmentOwnerType.financialTransaction,
      ownerId: entry.id,
      kind: AttachmentKind.receipt,
      source: source,
    );

    expect(attachment.sha256, hasLength(64));
    final stored = await service.repository.listFor(
      AttachmentOwnerType.financialTransaction,
      entry.id,
    );
    expect(stored, hasLength(1));
  });
}
