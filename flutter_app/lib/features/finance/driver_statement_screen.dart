import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets.dart';
import '../../core/money/money.dart';
import '../../data/repositories/driver_statement_repository.dart';
import '../../domain/enums.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/enum_labels.dart';
import '../../services/export/csv_export_service.dart';
import '../../services/export/statement_pdf_service.dart';

/// One driver's statement for a period: every day with its trips, the expenses
/// he paid (with their photos), the ledger movements, the day net, and the
/// period total with the arithmetic written out.
class DriverStatementScreen extends ConsumerStatefulWidget {
  const DriverStatementScreen({super.key});

  @override
  ConsumerState<DriverStatementScreen> createState() =>
      _DriverStatementScreenState();
}

class _DriverStatementScreenState extends ConsumerState<DriverStatementScreen> {
  static const StatementPdfService _pdf = StatementPdfService();

  String? _driverId;
  String? _vehicleId;
  late DateTime _from = DateTime.utc(
    DateTime.now().toUtc().year,
    DateTime.now().toUtc().month,
  );
  late DateTime _to = DateTime.now().toUtc();
  Future<DriverStatement>? _statement;
  String? _message;
  bool _working = false;

  void _load() {
    final driverId = _driverId;
    if (driverId == null) return;
    setState(() {
      _statement = ref
          .read(driverStatementRepositoryProvider)
          .statement(
            driverId: driverId,
            from: _from,
            to: _to,
            vehicleId: _vehicleId,
          );
    });
  }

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
      } else {
        _to = utc
            .add(const Duration(days: 1))
            .subtract(const Duration(seconds: 1));
      }
    });
    _load();
  }

  Future<void> _exportCsv(DriverStatement statement, String driverName) async {
    const exporter = CsvExportService();
    final csv = CsvExportService.buildStatementCsv(
      driverName: driverName,
      statement: statement,
    );
    final file = await exporter.write(
      csv: csv,
      fileName:
          'statement-${statement.driverId}-'
          '${statement.from.toUtc().toIso8601String().substring(0, 10)}.csv',
    );
    await exporter.share(file, subject: driverName);
  }

  Future<void> _exportPdf(
    DriverStatement statement,
    String driverName,
    String? vehicleName,
  ) async {
    final l10n = AppLocalizations.of(context);
    setState(() => _working = true);
    try {
      final repo = ref.read(attachmentRepositoryProvider);
      final photos = <String, List<File>>{};
      for (final expense in statement.expenses) {
        final rows = await repo.listFor(
          AttachmentOwnerType.expense,
          expense.id,
        );
        if (rows.isEmpty) continue;
        photos[expense.id] = [
          for (final row in rows) File(row.localPath),
        ];
      }
      await _pdf.print(
        statement: statement,
        driverName: driverName,
        vehicleName: vehicleName,
        photos: photos,
      );
      if (mounted) setState(() => _message = l10n.t('pdfReady'));
    } catch (error) {
      if (mounted) setState(() => _message = '${l10n.t('pdfFailed')} $error');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _pay(DriverStatement statement) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.t('payDue')),
        content: Text(
          '${Money(statement.dueMinor, 'EGP').format(withSymbol: true)} · '
          '${statement.trips.where((trip) => trip.settledAt == null).length} '
          '${l10n.t('trips')}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.t('continueLabel')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _working = true);
    try {
      await ref
          .read(driverStatementRepositoryProvider)
          .payDue(
            driverId: statement.driverId,
            from: statement.from,
            to: statement.to,
          );
      if (!mounted) return;
      setState(() => _message = l10n.t('paymentRecorded'));
      _load();
    } on NothingToPayException {
      if (mounted) setState(() => _message = l10n.t('nothingToPay'));
    } on AlreadySettledException {
      if (mounted) setState(() => _message = l10n.t('nothingToPay'));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final drivers = ref.watch(driversProvider).asData?.value ?? const [];
    final vehicles = ref.watch(vehiclesProvider).asData?.value ?? const [];
    return ScreenScaffold(
      title: l10n.t('driverStatement'),
      role: AppRole.admin,
      currentPath: '/admin/driver-statement',
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DropdownButtonFormField<String>(
            initialValue: _driverId,
            decoration: InputDecoration(labelText: l10n.t('drivers')),
            items: [
              for (final driver in drivers)
                DropdownMenuItem(
                  value: driver.id,
                  child: Text(driver.fullName),
                ),
            ],
            onChanged: (value) {
              setState(() => _driverId = value);
              _load();
            },
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String?>(
            initialValue: _vehicleId,
            decoration: InputDecoration(labelText: l10n.t('carLabel')),
            items: [
              DropdownMenuItem<String?>(
                value: null,
                child: Text(l10n.t('allCars')),
              ),
              for (final vehicle in vehicles)
                DropdownMenuItem<String?>(
                  value: vehicle.id,
                  child: Text(
                    vehicle.registrationNumber,
                  ),
                ),
            ],
            onChanged: (value) {
              setState(() => _vehicleId = value);
              _load();
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pick(isFrom: true),
                  icon: const Icon(Icons.event),
                  label: Text(
                    '${l10n.t('fromLabel')}: ${StatementPdfService.periodDay(_from)}',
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
                    '${l10n.t('toLabel')}: ${StatementPdfService.periodDay(_to)}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                _message!,
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          if (_statement == null)
            EmptyState(message: l10n.t('noData'), icon: Icons.person_search)
          else
            FutureBuilder<DriverStatement>(
              future: _statement,
              builder: (context, snapshot) {
                final statement = snapshot.data;
                if (statement == null) {
                  return const Center(child: CircularProgressIndicator());
                }
                var driverName = statement.driverId;
                for (final driver in drivers) {
                  if (driver.id == statement.driverId) {
                    driverName = driver.fullName;
                  }
                }
                String? vehicleName;
                for (final vehicle in vehicles) {
                  if (vehicle.id == statement.vehicleId) {
                    vehicleName = vehicle.registrationNumber;
                  }
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SectionTitle(
                      '${l10n.t('fromLabel')} ${StatementPdfService.periodDay(statement.from)} · '
                      '${l10n.t('toLabel')} ${StatementPdfService.periodDay(statement.to)}',
                    ),
                    if (statement.days.isEmpty)
                      EmptyState(
                        message: l10n.t('noData'),
                        icon: Icons.inbox_outlined,
                      )
                    else
                      for (final day in statement.days) _DayCard(day: day),
                    const SizedBox(height: 12),
                    _PeriodTotals(statement: statement),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: _working
                          ? null
                          : () => _exportPdf(statement, driverName, vehicleName),
                      icon: const Icon(Icons.picture_as_pdf),
                      label: Text(l10n.t('exportPdf')),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _working
                          ? null
                          : () => _exportCsv(statement, driverName),
                      icon: const Icon(Icons.ios_share),
                      label: Text(l10n.t('exportCsv')),
                    ),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      onPressed: _working || statement.dueMinor <= 0
                          ? null
                          : () => _pay(statement),
                      icon: const Icon(Icons.payments_outlined),
                      label: Text(
                        '${l10n.t('payDue')} · '
                        '${Money(statement.dueMinor, 'EGP').format(withSymbol: true)}',
                      ),
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

/// One day of the statement: trips, expenses with their photos, ledger
/// movements, and the day's net.
class _DayCard extends StatelessWidget {
  const _DayCard({required this.day});

  final StatementDay day;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  formatDay(day.date),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  '${l10n.t('dayNet')}: '
                  '${Money(day.netMinor, 'EGP').format(withSymbol: true)}',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: day.netMinor >= 0
                        ? theme.colorScheme.primary
                        : theme.colorScheme.error,
                  ),
                ),
              ],
            ),
            if (day.trips.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                '${l10n.t('trips')} (${day.trips.length})',
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              for (final trip in day.trips)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              trip.tripNumber,
                              style: const TextStyle(fontSize: 13),
                            ),
                            Text(
                              '${l10n.t('tripPrice')}: '
                              '${Money(trip.tripPriceMinor, trip.currency).format(withSymbol: true)}',
                              style: const TextStyle(fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        Money(
                          trip.commissionAmountMinor ?? 0,
                          trip.currency,
                        ).display(l10n),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
            ],
            if (day.expenses.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                '${l10n.t('expenses')} (${day.expenses.length})',
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              for (final expense in day.expenses)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      _ExpensePhotos(expenseId: expense.id),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              expense.description?.trim().isNotEmpty == true
                                  ? expense.description!.trim()
                                  : expenseCategoryLabel(l10n, expense.category),
                              style: const TextStyle(fontSize: 13),
                            ),
                            if (expense.approvalStatus ==
                                ApprovalStatus.pending)
                              Text(
                                l10n.t('pendingApproval'),
                                style: TextStyle(
                                  fontSize: 10,
                                  color: theme.colorScheme.error,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Text(
                        Money(
                          expense.amountMinor,
                          expense.currency,
                        ).display(l10n),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
            ],
            if (day.entries.isNotEmpty) ...[
              const SizedBox(height: 8),
              for (final entry in day.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        transactionTypeLabel(l10n, entry.transactionType),
                        style: const TextStyle(fontSize: 12),
                      ),
                      Text(
                        Money(
                          entry.amountMinor.abs(),
                          entry.currency,
                        ).format(withSymbol: true),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The expense's photos, as thumbnails that open full size.
class _ExpensePhotos extends ConsumerWidget {
  const _ExpensePhotos({required this.expenseId});

  final String expenseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return FutureBuilder(
      future: ref
          .read(attachmentRepositoryProvider)
          .listFor(AttachmentOwnerType.expense, expenseId),
      builder: (context, snapshot) {
        final photos = snapshot.data ?? const [];
        if (photos.isEmpty) {
          return SizedBox(
            width: 48,
            child: Text(
              l10n.t('noPhoto'),
              style: const TextStyle(fontSize: 9),
            ),
          );
        }
        final file = File(photos.first.localPath);
        return InkWell(
          onTap: () => showDialog<void>(
            context: context,
            builder: (context) => Dialog(
              backgroundColor: Colors.black,
              insetPadding: const EdgeInsets.all(12),
              child: Stack(
                children: [
                  InteractiveViewer(
                    maxScale: 5,
                    child: Center(child: Image.file(file)),
                  ),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Image.file(
              file,
              width: 48,
              height: 48,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stack) => Container(
                width: 48,
                height: 48,
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: const Icon(Icons.broken_image, size: 18),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The period total and the arithmetic behind the net figure.
class _PeriodTotals extends StatelessWidget {
  const _PeriodTotals({required this.statement});

  final DriverStatement statement;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final currency = statement.trips.isNotEmpty
        ? statement.trips.first.currency
        : 'EGP';
    String money(int minor) => Money(minor, currency).format(withSymbol: true);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.t('periodTotal'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          _Line(
            label: '${l10n.t('trips')} (${statement.trips.length})',
            value: money(statement.tripsTotalMinor),
          ),
          _Line(
            label: l10n.t('totalCommissions'),
            value: money(statement.commissionMinor),
          ),
          _Line(
            label: l10n.t('bonuses'),
            value: money(statement.bonusesMinor),
          ),
          _Line(
            label: l10n.t('expensesTotal'),
            value: money(statement.expensesApprovedMinor),
          ),
          if (statement.expensesPendingMinor > 0)
            _Line(
              label: l10n.t('pendingApproval'),
              value: money(statement.expensesPendingMinor),
            ),
          _Line(label: l10n.t('advances'), value: '− ${money(statement.advancesMinor)}'),
          _Line(
            label: l10n.t('deductions'),
            value: '− ${money(statement.deductionsMinor)}',
          ),
          _Line(label: l10n.t('payments'), value: '− ${money(statement.paymentsMinor)}'),
          const Divider(height: 16),
          _Line(
            label: l10n.t('netLabel'),
            value: money(statement.netMinor),
            bold: true,
          ),
          const SizedBox(height: 4),
          Text(
            statement.netMinor >= 0
                ? l10n.t('owedToDriver')
                : l10n.t('owedToOwner'),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: statement.netMinor >= 0
                  ? theme.colorScheme.primary
                  : theme.colorScheme.error,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${l10n.t('balance')}: ${money(statement.balanceMinor)}',
            style: const TextStyle(fontSize: 11),
          ),
          Text(
            l10n.t('netNote'),
            style: TextStyle(
              fontSize: 10,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.label, required this.value, this.bold = false});

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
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
            ),
          ),
        ],
      ),
    );
  }
}
