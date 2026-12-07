import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets.dart';
import '../../core/money/money.dart';
import '../../database/app_database.dart';
import '../../domain/enums.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/enum_labels.dart';
import '../../services/export/vehicle_income_pdf_service.dart';
import '../../services/finance/vehicle_income.dart';

/// One car's month: revenue from approved trips, minus expenses, minus the
/// drivers' commissions, with the arithmetic written out and the month's rows
/// listed underneath.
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
    final vehicles = ref.watch(vehiclesProvider).asData?.value ?? const [];
    final trips = ref.watch(tripsProvider).asData?.value ?? const [];
    final expenses = ref.watch(expensesProvider).asData?.value ?? const [];

    var selected = _vehicleId;
    selected ??= vehicles.isEmpty ? null : vehicles.first.id;
    Vehicle? vehicle;
    for (final row in vehicles) {
      if (row.id == selected) vehicle = row;
    }
    String vehicleName = '—';
    if (vehicle != null) {
      vehicleName = '${vehicle.vehicleName} · ${vehicle.registrationNumber}';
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
          _Filters(
            l10n: l10n,
            vehicles: vehicles,
            selected: selected,
            vehicle: vehicle,
            month: _month,
            onVehicle: (value) => setState(() => _vehicleId = value),
            onShift: _shift,
          ),
          const SizedBox(height: 12),
          if (report == null)
            EmptyState(message: l10n.t('noData'), icon: Icons.local_shipping)
          else ...[
            _Summary(report: report, l10n: l10n, vehicleName: vehicleName),
            const SizedBox(height: 10),
            _Counts(report: report, l10n: l10n),
            SectionTitle(
              l10n.t('monthTrips'),
              trailing: Text(
                '${report.tripCount}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            _TripList(report: report, l10n: l10n),
            SectionTitle(
              l10n.t('monthExpenses'),
              trailing: Text(
                '${report.expenses.length}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            _ExpenseList(report: report, l10n: l10n),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _working ? null : () => _export(report, vehicleName),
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
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// العربية + الشهر: حقل بعنوان ظاهر، والشهر بسهمين بأسماء الشهور العربية.
class _Filters extends StatelessWidget {
  const _Filters({
    required this.l10n,
    required this.vehicles,
    required this.selected,
    required this.vehicle,
    required this.month,
    required this.onVehicle,
    required this.onShift,
  });

  final AppLocalizations l10n;
  final List<Vehicle> vehicles;
  final String? selected;
  final Vehicle? vehicle;
  final DateTime month;
  final ValueChanged<String?> onVehicle;
  final ValueChanged<int> onShift;

  /// لوحة العربية ونوعها تحت الاختيار، عشان تبان مختارة إيه بالظبط.
  String _carLine(Vehicle row) {
    final make = [row.brand, row.model]
        .whereType<String>()
        .where((value) => value.trim().isNotEmpty)
        .join(' ');
    return make.isEmpty
        ? row.registrationNumber
        : '${row.registrationNumber} · $make';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.t('carLabel'),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              initialValue: selected,
              isExpanded: true,
              isDense: true,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
              ),
              items: [
                for (final row in vehicles)
                  DropdownMenuItem<String>(
                    value: row.id,
                    child: Text(
                      '${row.vehicleName} — ${row.registrationNumber}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: onVehicle,
            ),
            if (vehicle != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    Icon(
                      Icons.local_shipping_outlined,
                      size: 16,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        _carLine(vehicle!),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            Text(
              l10n.t('monthLabel'),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              decoration: BoxDecoration(
                border: Border.all(color: scheme.outlineVariant),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => onShift(-1),
                    icon: const Icon(Icons.chevron_right),
                    tooltip: l10n.t('previousMonth'),
                  ),
                  Expanded(
                    child: Center(
                      child: Text(
                        monthLabel(month),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => onShift(1),
                    icon: const Icon(Icons.chevron_left),
                    tooltip: l10n.t('nextMonth'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// الأربع خانات: إيراد الرحلات، المصاريف، العمولات، وصافي دخل العربية.
class _Summary extends StatelessWidget {
  const _Summary({
    required this.report,
    required this.l10n,
    required this.vehicleName,
  });

  final VehicleIncomeReport report;
  final AppLocalizations l10n;
  final String vehicleName;

  String _money(int minor) => Money(minor, report.currency).display(l10n);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final negative = report.netMinor < 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    vehicleName,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                StatusChip(label: monthLabel(report.month)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _KpiTile(
                    label: l10n.t('totalRevenue'),
                    value: _money(report.revenueMinor),
                    sub: '${report.tripCount} ${l10n.t('approvedTrips')}',
                    icon: Icons.route,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _KpiTile(
                    label: l10n.t('expenses'),
                    value: _money(report.expensesMinor),
                    sub: '${report.expenseCount} ${l10n.t('approvedExpenses')}',
                    icon: Icons.receipt_long,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _KpiTile(
                    label: l10n.t('totalCommissions'),
                    value: _money(report.commissionMinor),
                    sub: '${report.driverCount} ${l10n.t('driverLabel')}',
                    icon: Icons.handshake_outlined,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _KpiTile(
                    label: l10n.t('netVehicleIncome'),
                    value: _money(report.netMinor),
                    sub: negative
                        ? l10n.t('netLoss')
                        : l10n.t('netToOwner'),
                    icon: Icons.savings_outlined,
                    background: negative
                        ? scheme.errorContainer
                        : scheme.primaryContainer,
                    foreground: negative
                        ? scheme.onErrorContainer
                        : scheme.onPrimaryContainer,
                    border: negative
                        ? scheme.error
                        : scheme.primary.withValues(alpha: 0.45),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '${l10n.t('arithmetic')}: '
              '${_money(report.revenueMinor)} − '
              '${_money(report.expensesMinor)} − '
              '${_money(report.commissionMinor)} = '
              '${_money(report.netMinor)}',
              style: const TextStyle(fontSize: 11),
            ),
            if (report.pendingExpensesMinor > 0)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '${l10n.t('pendingApproval')}: '
                  '${_money(report.pendingExpensesMinor)}',
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.error,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.label,
    required this.value,
    required this.icon,
    this.sub,
    this.background,
    this.foreground,
    this.border,
  });

  final String label;
  final String value;
  final IconData icon;
  final String? sub;
  final Color? background;
  final Color? foreground;
  final Color? border;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = foreground ?? scheme.onSurface;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: background ?? scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        border: Border.all(color: border ?? scheme.outlineVariant),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: fg),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: foreground ?? scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
          if (sub != null)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                sub!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10.5, color: fg.withValues(alpha: 0.75)),
              ),
            ),
        ],
      ),
    );
  }
}

/// العدادات: كام رحلة معتمدة، كام مصروف معتمد، وكام مصروف لسه مش محسوب.
class _Counts extends StatelessWidget {
  const _Counts({required this.report, required this.l10n});

  final VehicleIncomeReport report;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final warn = report.pendingExpenseCount > 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        child: Row(
          children: [
            Expanded(
              child: _CountBox(
                value: '${report.tripCount}',
                label: l10n.t('approvedTrips'),
              ),
            ),
            Expanded(
              child: _CountBox(
                value: '${report.expenseCount}',
                label: l10n.t('approvedExpenses'),
              ),
            ),
            Expanded(
              child: _CountBox(
                value: '${report.pendingExpenseCount}',
                label: l10n.t('unsettledExpenses'),
                color: warn ? scheme.error : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CountBox extends StatelessWidget {
  const _CountBox({required this.value, required this.label, this.color});

  final String value;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: color ?? scheme.onSurface,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 2,
          style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _TripList extends StatelessWidget {
  const _TripList({required this.report, required this.l10n});

  final VehicleIncomeReport report;
  final AppLocalizations l10n;

  String _money(int minor) => Money(minor, report.currency).display(l10n);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (report.trips.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Text(
            l10n.t('noTripsThisMonth'),
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ),
      );
    }
    return Card(
      child: Column(
        children: [
          for (var i = 0; i < report.trips.length; i++) ...[
            if (i > 0) Divider(height: 1, color: scheme.outlineVariant),
            _TripRow(trip: report.trips[i], l10n: l10n, money: _money),
          ],
        ],
      ),
    );
  }
}

class _TripRow extends StatelessWidget {
  const _TripRow({
    required this.trip,
    required this.l10n,
    required this.money,
  });

  final Trip trip;
  final AppLocalizations l10n;
  final String Function(int) money;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final route = [trip.loadingLocation, trip.unloadingLocation]
        .whereType<String>()
        .where((value) => value.trim().isNotEmpty)
        .join(' ← ');
    final day = formatDay(
      DateTime.fromMillisecondsSinceEpoch(trip.startTime, isUtc: true),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  trip.tripNumber,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  route.isEmpty ? day : '$day · $route',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                money(trip.tripPriceMinor),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${l10n.t('commissionLabel')}: '
                '${money(trip.commissionAmountMinor ?? 0)}',
                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ExpenseList extends StatelessWidget {
  const _ExpenseList({required this.report, required this.l10n});

  final VehicleIncomeReport report;
  final AppLocalizations l10n;

  String _money(int minor) => Money(minor, report.currency).display(l10n);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (report.expenses.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Text(
            l10n.t('noExpensesThisMonth'),
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ),
      );
    }
    return Card(
      child: Column(
        children: [
          for (var i = 0; i < report.expenses.length; i++) ...[
            if (i > 0) Divider(height: 1, color: scheme.outlineVariant),
            _ExpenseRow(
              expense: report.expenses[i],
              l10n: l10n,
              money: _money,
            ),
          ],
        ],
      ),
    );
  }
}

class _ExpenseRow extends StatelessWidget {
  const _ExpenseRow({
    required this.expense,
    required this.l10n,
    required this.money,
  });

  final Expense expense;
  final AppLocalizations l10n;
  final String Function(int) money;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final pending = expense.approvalStatus == ApprovalStatus.pending;
    final day = formatDay(
      DateTime.fromMillisecondsSinceEpoch(expense.expenseDate, isUtc: true),
    );
    final note = expense.description?.trim() ?? '';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  expenseCategoryLabel(l10n, expense.category),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  note.isEmpty ? day : '$day · $note',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                money(expense.amountMinor),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              StatusChip(
                label: approvalStatusLabel(l10n, expense.approvalStatus),
                tone: pending ? const Color(0xFF8A5200) : const Color(0xFF17703F),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
