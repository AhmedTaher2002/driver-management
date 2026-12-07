import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets.dart';
import '../../core/money/money.dart';
import '../../domain/enums.dart';
import '../../l10n/app_localizations.dart';
import '../../services/export/vehicle_income_pdf_service.dart';
import '../../services/finance/vehicle_income.dart';

/// One car's month: revenue from approved trips, minus expenses, minus the
/// drivers' commissions, with the arithmetic written out.
class VehicleIncomeScreen extends ConsumerStatefulWidget {
  const VehicleIncomeScreen({super.key});

  @override
  ConsumerState<VehicleIncomeScreen> createState() =>
      _VehicleIncomeScreenState();
}

class _VehicleIncomeScreenState extends ConsumerState<VehicleIncomeScreen> {
  static const VehicleIncomePdfService _pdf = VehicleIncomePdfService();

  String? _vehicleId;
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  bool _working = false;
  String? _message;

  void _shift(int months) {
    setState(() {
      _month = DateTime(_month.year, _month.month + months);
    });
  }

  Future<void> _export(VehicleIncomeReport report, String vehicleName) async {
    final l10n = AppLocalizations.of(context);
    setState(() => _working = true);
    try {
      await _pdf.print(report: report, vehicleName: vehicleName);
      if (mounted) setState(() => _message = l10n.t('pdfReady'));
    } catch (error) {
      if (mounted) setState(() => _message = '${l10n.t('pdfFailed')} $error');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final vehicles = ref.watch(vehiclesProvider).asData?.value ?? const [];
    final trips = ref.watch(tripsProvider).asData?.value ?? const [];
    final expenses = ref.watch(expensesProvider).asData?.value ?? const [];

    var selected = _vehicleId;
    selected ??= vehicles.isEmpty ? null : vehicles.first.id;
    String vehicleName = '—';
    for (final vehicle in vehicles) {
      if (vehicle.id == selected) {
        vehicleName = '${vehicle.vehicleName} · ${vehicle.registrationNumber}';
      }
    }
    final report = selected == null
        ? null
        : VehicleIncomeReport.build(
            vehicleId: selected,
            month: _month,
            trips: trips,
            expenses: expenses,
          );

    return ScreenScaffold(
      title: l10n.t('vehicleIncome'),
      role: AppRole.admin,
      currentPath: '/admin/vehicle-income',
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DropdownButtonFormField<String>(
            initialValue: selected,
            decoration: InputDecoration(labelText: l10n.t('carLabel')),
            items: [
              for (final vehicle in vehicles)
                DropdownMenuItem<String>(
                  value: vehicle.id,
                  child: Text(
                    '${vehicle.vehicleName} · ${vehicle.registrationNumber}',
                  ),
                ),
            ],
            onChanged: (value) => setState(() => _vehicleId = value),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              IconButton(
                onPressed: () => _shift(-1),
                icon: const Icon(Icons.chevron_left),
                tooltip: l10n.t('previousMonth'),
              ),
              Expanded(
                child: Center(
                  child: Text(
                    monthLabel(_month),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              IconButton(
                onPressed: () => _shift(1),
                icon: const Icon(Icons.chevron_right),
                tooltip: l10n.t('nextMonth'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (report == null)
            EmptyState(message: l10n.t('noData'), icon: Icons.local_shipping)
          else ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    vehicleName,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const Divider(height: 18),
                  _Line(
                    label:
                        '${l10n.t('totalRevenue')} (${report.tripCount})',
                    value: Money(
                      report.revenueMinor,
                      report.currency,
                    ).format(withSymbol: true),
                  ),
                  _Line(
                    label: '${l10n.t('expensesTotal')} (${report.expenseCount})',
                    value:
                        '- ${Money(report.expensesMinor, report.currency).format(withSymbol: true)}',
                  ),
                  _Line(
                    label: l10n.t('totalCommissions'),
                    value:
                        '- ${Money(report.commissionMinor, report.currency).format(withSymbol: true)}',
                  ),
                  const Divider(height: 18),
                  _Line(
                    label: l10n.t('netVehicleIncome'),
                    value: Money(
                      report.netMinor,
                      report.currency,
                    ).format(withSymbol: true),
                    bold: true,
                    color: report.netMinor < 0 ? theme.colorScheme.error : null,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${l10n.t('arithmetic')}: '
                    '${Money(report.revenueMinor, report.currency).format(withSymbol: true)} − '
                    '${Money(report.expensesMinor, report.currency).format(withSymbol: true)} − '
                    '${Money(report.commissionMinor, report.currency).format(withSymbol: true)} = '
                    '${Money(report.netMinor, report.currency).format(withSymbol: true)}',
                    style: const TextStyle(fontSize: 11),
                  ),
                  if (report.pendingExpensesMinor > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        '${l10n.t('pendingApproval')}: '
                        '${Money(report.pendingExpensesMinor, report.currency).format(withSymbol: true)}',
                        style: TextStyle(
                          fontSize: 11,
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _working
                  ? null
                  : () => _export(report, vehicleName),
              icon: const Icon(Icons.picture_as_pdf),
              label: Text(l10n.t('exportPdf')),
            ),
            if (_message != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _message!,
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({
    required this.label,
    required this.value,
    this.bold = false,
    this.color,
  });

  final String label;
  final String value;
  final bool bold;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: bold ? FontWeight.w700 : null,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: bold ? FontWeight.w700 : null,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
