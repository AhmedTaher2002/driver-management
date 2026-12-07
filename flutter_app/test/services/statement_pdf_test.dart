import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fleet_system/data/repositories/driver_statement_repository.dart';
import 'package:fleet_system/database/app_database.dart';
import 'package:fleet_system/domain/enums.dart';
import 'package:fleet_system/services/export/statement_pdf_service.dart';

Trip _trip({
  required String id,
  required int priceMinor,
  required int commissionMinor,
  required DateTime start,
}) => Trip(
  id: id,
  tripNumber: id,
  vehicleId: 'vehicle-1',
  driverId: 'driver-1',
  tripSource: TripSource.driverManual,
  startTime: start.toUtc().millisecondsSinceEpoch,
  tripDate: start.toUtc().millisecondsSinceEpoch,
  distanceMeters: 0,
  tripPriceMinor: priceMinor,
  commissionAmountMinor: commissionMinor,
  status: TripStatus.approved,
  hasDetectionUncertainty: false,
  currency: 'EGP',
  createdAt: 0,
  updatedAt: 0,
  version: 1,
);

Expense _expense({
  required String id,
  required int amountMinor,
  required DateTime date,
  ApprovalStatus status = ApprovalStatus.approved,
}) => Expense(
  id: id,
  driverId: 'driver-1',
  vehicleId: 'vehicle-1',
  category: ExpenseCategory.fuel,
  amountMinor: amountMinor,
  currency: 'EGP',
  description: 'بنزين',
  expenseDate: date.toUtc().millisecondsSinceEpoch,
  approvalStatus: status,
  createdAt: 0,
  updatedAt: 0,
  version: 1,
);

FinancialTransaction _entry({
  required String id,
  required FinancialTransactionType type,
  required int amountMinor,
  required DateTime date,
}) => FinancialTransaction(
  id: id,
  driverId: 'driver-1',
  transactionType: type,
  amountMinor: amountMinor,
  currency: 'EGP',
  transactionDate: date.toUtc().millisecondsSinceEpoch,
  approvalStatus: ApprovalStatus.approved,
  createdAt: 0,
  version: 1,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the statement PDF builds with the period arithmetic in it', () async {
    final statement = DriverStatement(
      driverId: 'driver-1',
      vehicleId: 'vehicle-1',
      from: DateTime.utc(2026, 12, 1),
      to: DateTime.utc(2026, 12, 31, 23, 59),
      trips: [
        _trip(
          id: 'TRP-1',
          priceMinor: 150000,
          commissionMinor: 30000,
          start: DateTime.utc(2026, 12, 3, 8, 30),
        ),
        _trip(
          id: 'TRP-2',
          priceMinor: 90000,
          commissionMinor: 18000,
          start: DateTime.utc(2026, 12, 3, 15, 0),
        ),
      ],
      expenses: [
        _expense(id: 'EXP-1', amountMinor: 12000, date: DateTime.utc(2026, 12, 3, 9)),
        _expense(
          id: 'EXP-2',
          amountMinor: 5000,
          date: DateTime.utc(2026, 12, 4, 9),
          status: ApprovalStatus.pending,
        ),
      ],
      transactions: [
        _entry(
          id: 'TX-1',
          type: FinancialTransactionType.advance,
          amountMinor: -20000,
          date: DateTime.utc(2026, 12, 3, 10),
        ),
      ],
      balanceMinor: 28000,
    );

    expect(statement.commissionMinor, 48000);
    expect(statement.expensesApprovedMinor, 12000);
    expect(statement.advancesMinor, 20000);
    expect(statement.netMinor, 40000);
    expect(statement.expensesPendingMinor, 5000);

    final doc = await const StatementPdfService().build(
      statement: statement,
      driverName: 'أحمد طاهر',
      vehicleName: 'ط ن ج 1234',
      photos: {
        'EXP-1': [File('/tmp/photo.png')],
      },
    );
    final bytes = await doc.save();
    expect(bytes.length, greaterThan(1000));

    final out = File('/tmp/statement.pdf');
    await out.writeAsBytes(bytes);
    expect(out.existsSync(), isTrue);
  });
}
