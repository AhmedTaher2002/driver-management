import 'package:fleet_system/services/export/vehicle_income_pdf_service.dart';
import 'package:fleet_system/services/finance/vehicle_income.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the monthly car income PDF builds with the arithmetic in it', () async {
    final report = VehicleIncomeReport(
      vehicleId: 'veh-1',
      month: DateTime(2026, 12),
      tripCount: 12,
      revenueMinor: 4850000,
      commissionMinor: 970000,
      expenseCount: 4,
      expensesMinor: 1250000,
      pendingExpensesMinor: 15000,
      currency: 'EGP',
    );

    // 48,500 − 12,500 − 9,700 = 26,300
    expect(report.netMinor, 2630000);

    const service = VehicleIncomePdfService();
    final file = await service.write(
      report: report,
      vehicleName: 'نقل ثقيل 1 · ط ن ج 4521',
      path: '/tmp/vehicle-income.pdf',
    );
    expect(await file.length(), greaterThan(1000));
  });
}
