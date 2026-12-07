import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets.dart';
import '../../core/money/money.dart';
import '../../domain/enums.dart';
import '../../l10n/app_localizations.dart';
import '../../services/export/csv_export_service.dart';
import '../../services/finance/settlement.dart';

/// The settlement for a period: what each vehicle made, what each driver earned
/// and what is left for the owner.
class SettlementScreen extends ConsumerStatefulWidget {
  const SettlementScreen({super.key});

  @override
  ConsumerState<SettlementScreen> createState() => _SettlementScreenState();
}

class _SettlementScreenState extends ConsumerState<SettlementScreen> {
  late DateTime _from = DateTime.utc(
    DateTime.now().toUtc().year,
    DateTime.now().toUtc().month,
  );
  late DateTime _to = DateTime.now().toUtc();

  Future<void> _pick({required bool isFrom}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isFrom ? _from : _to,
      firstDate: DateTime.utc(2020),
      lastDate: DateTime.utc(2100),
    );
    if (picked == null) return;
    setState(() {
      final utc = DateTime.utc(picked.year, picked.month, picked.day);
      if (isFrom) {
        _from = utc;
        if (_to.isBefore(_from)) _to = utc.add(const Duration(days: 1));
      } else {
        // The end date is inclusive, so the last moment of that day counts.
        _to = utc
            .add(const Duration(days: 1))
            .subtract(const Duration(seconds: 1));
        if (_to.isBefore(_from)) _from = utc;
      }
    });
  }

  Future<void> _export(
    SettlementReport report,
    Map<String, String> vehicleNames,
    Map<String, String> driverNames,
  ) async {
    const exporter = CsvExportService();
    final csv = CsvExportService.buildSettlementCsv(
      report: report,
      vehicleNames: vehicleNames,
      driverNames: driverNames,
    );
    final file = await exporter.write(
      csv: csv,
      fileName:
          'settlement-'
          '${report.from.toUtc().toIso8601String().substring(0, 10)}.csv',
    );
    await exporter.share(file, subject: 'Settlement');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final trips = ref.watch(tripsProvider).asData?.value ?? const [];
    final fuel = ref.watch(fuelProvider).asData?.value ?? const [];
    final maintenance =
        ref.watch(maintenanceProvider).asData?.value ?? const [];
    final expenses = ref.watch(expensesProvider).asData?.value ?? const [];
    final vehicles = ref.watch(vehiclesProvider).asData?.value ?? const [];
    final drivers = ref.watch(driversProvider).asData?.value ?? const [];

    final report = buildSettlement(
      from: _from,
      to: _to,
      trips: trips,
      fuel: fuel,
      maintenance: maintenance,
      expenses: expenses,
    );
    String vehicleName(String id) {
      for (final vehicle in vehicles) {
        if (vehicle.id == id) {
          return '${vehicle.vehicleName} · ${vehicle.registrationNumber}';
        }
      }
      return id;
    }

    String driverName(String id) {
      for (final driver in drivers) {
        if (driver.id == id) return driver.fullName;
      }
      return id;
    }

    final vehicleNames = {
      for (final vehicle in vehicles) vehicle.id: vehicleName(vehicle.id),
    };
    final driverNames = {
      for (final driver in drivers) driver.id: driverName(driver.id),
    };

    return ScreenScaffold(
      title: l10n.t('settlement'),
      role: AppRole.admin,
      currentPath: '/admin/settlement',
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pick(isFrom: true),
                  icon: const Icon(Icons.event),
                  label: Text(
                    '${l10n.t('fromLabel')}: ${formatDay(_from)}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pick(isFrom: false),
                  icon: const Icon(Icons.event),
                  label: Text(
                    '${l10n.t('toLabel')}: ${formatDay(_to)}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => _export(report, vehicleNames, driverNames),
            icon: const Icon(Icons.ios_share),
            label: Text(l10n.t('exportCsv')),
          ),
          const SizedBox(height: 16),
          StatTile(
            label: l10n.t('vehicleNet'),
            value: Money(
              report.vehicleNetMinor,
              'EGP',
            ).format(withSymbol: true),
            icon: Icons.local_shipping_outlined,
          ),
          const SizedBox(height: 10),
          StatTile(
            label: l10n.t('driverNet'),
            value: Money(
              report.driversNetMinor,
              'EGP',
            ).format(withSymbol: true),
            icon: Icons.person_outline,
          ),
          const SizedBox(height: 10),
          StatTile(
            label: l10n.t('netOwner'),
            value: Money(report.ownerNetMinor, 'EGP').format(withSymbol: true),
            icon: Icons.account_balance_wallet_outlined,
          ),
          const SizedBox(height: 24),
          SectionTitle(l10n.t('perVehicle')),
          if (report.vehicles.isEmpty)
            EmptyState(message: l10n.t('noData'), icon: Icons.inbox_outlined)
          else
            for (final vehicle in report.vehicles)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        vehicleName(vehicle.vehicleId),
                        style: theme.textTheme.titleSmall,
                      ),
                      const Divider(height: 16),
                      _Row(
                        label: l10n.t('totalRevenue'),
                        amount: vehicle.revenueMinor,
                      ),
                      _Row(label: l10n.t('fuel'), amount: -vehicle.fuelMinor),
                      _Row(
                        label: l10n.t('maintenance'),
                        amount: -vehicle.maintenanceMinor,
                      ),
                      _Row(
                        label: l10n.t('tollCards'),
                        amount: -vehicle.tollCardsMinor,
                      ),
                      _Row(
                        label: l10n.t('otherExpenses'),
                        amount: -vehicle.otherExpensesMinor,
                      ),
                      _Row(
                        label: l10n.t('vehicleNet'),
                        amount: vehicle.vehicleNetMinor,
                        bold: true,
                      ),
                      _Row(
                        label: l10n.t('totalCommissions'),
                        amount: -vehicle.commissionMinor,
                      ),
                      _Row(
                        label: l10n.t('netOwner'),
                        amount: vehicle.ownerNetMinor,
                        bold: true,
                      ),
                    ],
                  ),
                ),
              ),
          const SizedBox(height: 16),
          SectionTitle(l10n.t('perDriver')),
          if (report.drivers.isEmpty)
            EmptyState(message: l10n.t('noData'), icon: Icons.person_off)
          else
            for (final driver in report.drivers)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const Icon(Icons.person_outline),
                  title: Text(driverName(driver.driverId)),
                  subtitle: Text('${driver.tripCount} ${l10n.t('trips')}'),
                  trailing: Text(
                    Money(
                      driver.commissionMinor,
                      'EGP',
                    ).format(withSymbol: true),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.amount, this.bold = false});

  final String label;
  final int amount;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: bold ? FontWeight.w600 : null,
            ),
          ),
          Text(
            Money(amount, 'EGP').format(withSymbol: true),
            style: TextStyle(
              fontSize: 12,
              fontWeight: bold ? FontWeight.w700 : null,
            ),
          ),
        ],
      ),
    );
  }
}
