import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/widgets.dart';
import '../../core/money/money.dart';
import '../../database/app_database.dart';
import '../../domain/enums.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/enum_labels.dart';
import '../../services/export/csv_export_service.dart';
import '../../services/reports/vehicle_reports.dart';

class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final trips = ref.watch(tripsProvider).asData?.value ?? const <Trip>[];
    final expenses =
        ref.watch(expensesProvider).asData?.value ?? const <Expense>[];
    final fuel = ref.watch(fuelProvider).asData?.value ?? const <FuelRecord>[];
    final maintenance =
        ref.watch(maintenanceProvider).asData?.value ??
        const <MaintenanceRecord>[];
    final approved = trips
        .where((trip) => trip.status == TripStatus.approved)
        .toList();
    final revenue = approved.fold<int>(
      0,
      (sum, trip) => sum + trip.tripPriceMinor,
    );
    final commissions = approved.fold<int>(
      0,
      (sum, trip) => sum + (trip.commissionAmountMinor ?? 0),
    );
    final expenseTotal = expenses
        .where((e) => e.approvalStatus == ApprovalStatus.approved)
        .fold<int>(0, (sum, e) => sum + e.amountMinor);
    final distance = approved.fold<int>(
      0,
      (sum, trip) => sum + trip.distanceMeters,
    );
    final vehicles =
        ref.watch(vehiclesProvider).asData?.value ?? const <Vehicle>[];
    // The vehicle account is the sum of that vehicle's trips.
    final perVehicle = <String, int>{};
    for (final trip in approved) {
      perVehicle[trip.vehicleId] =
          (perVehicle[trip.vehicleId] ?? 0) + trip.tripPriceMinor;
    }
    final labels = {
      for (final vehicle in vehicles) vehicle.id: vehicle.registrationNumber,
    };
    final now = DateTime.now().toUtc();
    final periodStart = now.subtract(const Duration(days: 30));
    final previousStart = now.subtract(const Duration(days: 60));
    VehiclePerformanceReport performanceFor(DateTime from, DateTime to) =>
        VehiclePerformanceReport.build(
          from: from,
          to: to,
          trips: trips,
          fuel: fuel,
          maintenance: maintenance,
          expenses: expenses,
          vehicleLabels: labels,
        );
    final performance = performanceFor(periodStart, now);
    final comparison = PeriodComparison.compare(
      current: performance,
      previous: performanceFor(previousStart, periodStart),
    );
    final fuelUsage = FuelUsageReport.build(
      from: periodStart,
      to: now,
      trips: trips,
      fuel: fuel,
      vehicleLabels: labels,
    );
    return ScreenScaffold(
      title: l10n.t('reports'),
      role: AppRole.admin,
      currentPath: '/admin/reports',
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: StatTile(
                  label: l10n.t('monthlyTrips'),
                  value: '${approved.length}',
                  icon: Icons.route,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: StatTile(
                  label: l10n.t('totalDistance'),
                  value: '${(distance / 1000).toStringAsFixed(1)} km',
                  icon: Icons.straighten,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          StatTile(
            label: l10n.t('totalRevenue'),
            value: Money(revenue, 'EGP').format(withSymbol: true),
            icon: Icons.payments_outlined,
          ),
          const SizedBox(height: 10),
          StatTile(
            label: l10n.t('totalCommissions'),
            value: Money(commissions, 'EGP').format(withSymbol: true),
            icon: Icons.percent,
          ),
          const SizedBox(height: 10),
          StatTile(
            label: l10n.t('totalExpenses'),
            value: Money(expenseTotal, 'EGP').format(withSymbol: true),
            icon: Icons.receipt_long_outlined,
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => context.go('/admin/ledger-entry'),
            icon: const Icon(Icons.edit_note),
            label: Text(l10n.t('ledgerEntry')),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => context.go('/admin/driver-statement'),
            icon: const Icon(Icons.receipt_long_outlined),
            label: Text(l10n.t('driverStatement')),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => context.go('/admin/approvals'),
            icon: const Icon(Icons.fact_check_outlined),
            label: Text(l10n.t('approvals')),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => context.go('/admin/settlement'),
            icon: const Icon(Icons.calculate_outlined),
            label: Text(l10n.t('settlement')),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => context.go('/admin/vehicle-account'),
            icon: const Icon(Icons.account_balance_wallet_outlined),
            label: Text(l10n.t('vehicleAccount')),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => context.go('/admin/commission'),
            icon: const Icon(Icons.percent),
            label: Text(l10n.t('commissionRules')),
          ),
          const SizedBox(height: 24),
          Text(
            l10n.t('vehicleAccount'),
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          for (final vehicle in vehicles)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.local_shipping_outlined),
                title: Text(vehicle.vehicleName),
                subtitle: Text(vehicle.registrationNumber),
                trailing: Text(
                  Money(
                    perVehicle[vehicle.id] ?? 0,
                    'EGP',
                  ).format(withSymbol: true),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
          const SizedBox(height: 24),
          SectionTitle(l10n.t('vehiclePerformance')),
          Text(
            l10n.t('last30Days'),
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          if (performance.isEmpty)
            Text(l10n.t('noReportData'))
          else
            Card(
              child: Column(
                children: [
                  for (final vehicle in performance.vehicles)
                    ListTile(
                      dense: true,
                      title: Text(vehicle.label),
                      subtitle: Text(
                        '${(vehicle.distanceMeters / 1000).toStringAsFixed(1)} ${l10n.t('kmShort')} · '
                        '${vehicle.trips} ${l10n.t('trips')} · '
                        '${Money(vehicle.revenueMinor, vehicle.currency).display(l10n)} - '
                        '${Money(vehicle.expensesMinor, vehicle.currency).display(l10n)} · '
                        '${l10n.t('avgTripPrice')} '
                        '${Money(vehicle.averageTripPriceMinor, vehicle.currency).display(l10n)}',
                        style: const TextStyle(fontSize: 11),
                      ),
                      trailing: Text(
                        Money(vehicle.netMinor, vehicle.currency).display(l10n),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: performance.isEmpty
                ? null
                : () => _exportCsv(
                    context,
                    l10n,
                    CsvExportService.buildVehiclePerformanceCsv(performance),
                    'vehicle-performance.csv',
                    l10n.t('vehiclePerformance'),
                  ),
            icon: const Icon(Icons.download_outlined),
            label: Text(l10n.t('exportPerformance')),
          ),
          const SizedBox(height: 16),
          SectionTitle(l10n.t('fuelUsage')),
          if (fuelUsage.isEmpty)
            Text(l10n.t('noReportData'))
          else
            Card(
              child: Column(
                children: [
                  for (final vehicle in fuelUsage.vehicles)
                    ListTile(
                      dense: true,
                      title: Text(vehicle.label),
                      subtitle: Text(
                        '${vehicle.litres.toStringAsFixed(1)} ${l10n.t('litres')} · '
                        '${Money(vehicle.costMinor, vehicle.currency).display(l10n)} · '
                        '${vehicle.kmPerLitre == null ? '-' : vehicle.kmPerLitre!.toStringAsFixed(2)} ${l10n.t('kmPerLitre')} · '
                        '${vehicle.costPerKmMinor == null ? '-' : Money(vehicle.costPerKmMinor!, vehicle.currency).display(l10n)} '
                        '${l10n.t('costPerKm')}',
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: fuelUsage.isEmpty
                ? null
                : () => _exportCsv(
                    context,
                    l10n,
                    CsvExportService.buildFuelUsageCsv(fuelUsage),
                    'fuel-usage.csv',
                    l10n.t('fuelUsage'),
                  ),
            icon: const Icon(Icons.download_outlined),
            label: Text(l10n.t('exportFuel')),
          ),
          const SizedBox(height: 16),
          SectionTitle(l10n.t('periodComparison')),
          Text(
            '${l10n.t('last30Days')} · ${l10n.t('previous30Days')}',
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          if (comparison.changes.isEmpty)
            Text(l10n.t('noReportData'))
          else
            Card(
              child: Column(
                children: [
                  for (final change in comparison.changes)
                    ListTile(
                      dense: true,
                      title: Text(change.label),
                      subtitle: Text(
                        '${(change.current.distanceMeters / 1000).toStringAsFixed(1)} / '
                        '${(change.previous.distanceMeters / 1000).toStringAsFixed(1)} ${l10n.t('kmShort')} · '
                        '${Money(change.current.revenueMinor, 'EGP').display(l10n)} / '
                        '${Money(change.previous.revenueMinor, 'EGP').display(l10n)} · '
                        '${l10n.t('netIncome')} '
                        '${change.netPercent == null ? '-' : '${change.netPercent}%'}',
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: comparison.changes.isEmpty
                ? null
                : () => _exportCsv(
                    context,
                    l10n,
                    CsvExportService.buildPeriodComparisonCsv(comparison),
                    'period-comparison.csv',
                    l10n.t('periodComparison'),
                  ),
            icon: const Icon(Icons.download_outlined),
            label: Text(l10n.t('exportComparison')),
          ),
        ],
      ),
    );
  }
}

/// Writes one report to a file and hands it to the share sheet.
Future<void> _exportCsv(
  BuildContext context,
  AppLocalizations l10n,
  String csv,
  String fileName,
  String subject,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    const exporter = CsvExportService();
    final file = await exporter.write(csv: csv, fileName: fileName);
    await exporter.share(file, subject: subject);
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.t('errorGeneric'))));
  }
}
