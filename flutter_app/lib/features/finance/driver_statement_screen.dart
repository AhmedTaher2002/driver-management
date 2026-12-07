import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets.dart';
import '../../core/money/money.dart';
import '../../database/app_database.dart';
import '../../data/repositories/driver_statement_repository.dart';
import '../../data/repositories/statement_settlement_repository.dart';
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
  Future<Set<String>> _marks = Future.value(const <String>{});
  SettlementFilter _filter = SettlementFilter.all;
  String? _message;
  bool _working = false;

  void _load() {
    final driverId = _driverId;
    if (driverId == null) return;
    setState(() {
      _marks = ref
          .read(statementSettlementRepositoryProvider)
          .markedKeys(driverId);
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

  /// Marks or un-marks one statement line. Every change is logged.
  Future<void> _toggle(
    String driverId,
    StatementLineType lineType,
    String lineId,
    bool marked,
  ) async {
    final repo = ref.read(statementSettlementRepositoryProvider);
    if (marked) {
      await repo.unmark(driverId: driverId, lineType: lineType, lineId: lineId);
    } else {
      await repo.mark(driverId: driverId, lineType: lineType, lineId: lineId);
    }
    _load();
  }

  Future<void> _showHistory(String driverId) async {
    final repo = ref.read(statementSettlementRepositoryProvider);
    final l10n = AppLocalizations.of(context);
    final rows = await repo.historyForDriver(driverId);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.t('settlementHistory')),
        content: SizedBox(
          width: 420,
          child: rows.isEmpty
              ? Text(l10n.t('noData'))
              : ListView(
                  shrinkWrap: true,
                  children: [
                    for (final row in rows)
                      ListTile(
                        dense: true,
                        title: Text(
                          '${_settlementActionLabel(l10n, row.action)} · '
                          '${_momentOf(row.occurredAt)}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        subtitle: Text(
                          '${row.lineType.name} · ${row.lineId}'
                          '${row.actor == null ? '' : ' · ${row.actor}'}',
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                  ],
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.t('close')),
          ),
        ],
      ),
    );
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
                      FutureBuilder<Set<String>>(
                        future: _marks,
                        builder: (context, markSnapshot) {
                          final marks = markSnapshot.data ?? const <String>{};
                          final visible = [
                            for (final day in statement.days)
                              if (day.hasLines(_filter, marks)) day,
                          ];
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _FilterBar(
                                filter: _filter,
                                onChanged: (value) =>
                                    setState(() => _filter = value),
                                onHistory: () =>
                                    _showHistory(statement.driverId),
                              ),
                              _SettlementTotals(
                                statement: statement,
                                marks: marks,
                              ),
                              if (visible.isEmpty)
                                EmptyState(
                                  message: l10n.t('noData'),
                                  icon: Icons.filter_alt_off,
                                )
                              else
                                for (final day in visible)
                                  _DayCard(
                                    day: day,
                                    driverName: driverName,
                                    vehicleName: vehicleName,
                                    marks: marks,
                                    filter: _filter,
                                    onToggle: (type, id, marked) => _toggle(
                                      statement.driverId,
                                      type,
                                      id,
                                      marked,
                                    ),
                                  ),
                            ],
                          );
                        },
                      ),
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
  const _DayCard({
    required this.day,
    required this.marks,
    required this.filter,
    required this.onToggle,
    this.driverName,
    this.vehicleName,
  });

  final StatementDay day;
  final Set<String> marks;
  final SettlementFilter filter;
  final void Function(StatementLineType type, String lineId, bool marked)
  onToggle;
  final String? driverName;
  final String? vehicleName;

  bool _visible(StatementLineType type, String id) => filter.matches(
    marks.contains(StatementSettlementRepository.keyOf(type, id)),
  );

  Widget _markButton(StatementLineType type, String id) {
    final marked = marks.contains(StatementSettlementRepository.keyOf(type, id));
    return IconButton(
      visualDensity: VisualDensity.compact,
      iconSize: 18,
      tooltip: marked ? 'settledYes' : 'markSettled',
      icon: Icon(
        marked ? Icons.check_circle : Icons.radio_button_unchecked,
        color: marked ? Colors.green : null,
      ),
      onPressed: () => onToggle(type, id, marked),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final trips = [
      for (final trip in day.trips)
        if (_visible(StatementLineType.trip, trip.id)) trip,
    ];
    final expenses = [
      for (final expense in day.expenses)
        if (_visible(StatementLineType.expense, expense.id)) expense,
    ];
    final entries = [
      for (final entry in day.entries)
        if (_visible(StatementLineType.entry, entry.id)) entry,
    ];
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
            if (trips.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                '${l10n.t('trips')} (${trips.length})',
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              for (final trip in trips)
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () => _showTripDetail(
                          context,
                          trip,
                          driverName: driverName,
                          vehicleName: vehicleName,
                        ),
                        child: Padding(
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
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(Icons.chevron_right, size: 16),
                            ],
                          ),
                        ),
                      ),
                    ),
                    _markButton(StatementLineType.trip, trip.id),
                  ],
                ),
            ],
            if (expenses.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                '${l10n.t('expenses')} (${expenses.length})',
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              for (final expense in expenses)
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () => _showExpenseDetail(
                          context,
                          expense,
                          driverName: driverName,
                          vehicleName: vehicleName,
                        ),
                        child: Padding(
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
                                      expense.description?.trim().isNotEmpty ==
                                              true
                                          ? expense.description!.trim()
                                          : expenseCategoryLabel(
                                              l10n,
                                              expense.category,
                                            ),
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
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(Icons.chevron_right, size: 16),
                            ],
                          ),
                        ),
                      ),
                    ),
                    _markButton(StatementLineType.expense, expense.id),
                  ],
                ),
            ],
            if (entries.isNotEmpty) ...[
              const SizedBox(height: 8),
              for (final entry in entries)
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () => _showEntryDetail(context, entry),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                transactionTypeLabel(
                                  l10n,
                                  entry.transactionType,
                                ),
                                style: const TextStyle(fontSize: 12),
                              ),
                              Row(
                                children: [
                                  Text(
                                    Money(
                                      entry.amountMinor.abs(),
                                      entry.currency,
                                    ).format(withSymbol: true),
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(Icons.chevron_right, size: 14),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    _markButton(StatementLineType.entry, entry.id),
                  ],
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

/// A local time as HH:mm.
String _clockOf(int? millis) {
  if (millis == null) return '—';
  final local = DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true)
      .toLocal();
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}

/// A local day and time, so a drill-down shows when the line happened.
String _momentOf(int? millis) {
  if (millis == null) return '—';
  final local = DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true)
      .toLocal();
  return '${formatDay(local)} ${_clockOf(millis)}';
}

/// Opens one attachment photo full size.
void _showPhoto(BuildContext context, File file) {
  showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      backgroundColor: Colors.black,
      insetPadding: const EdgeInsets.all(12),
      child: Stack(
        children: [
          InteractiveViewer(maxScale: 5, child: Center(child: Image.file(file))),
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
  );
}

Future<void> _showDetailSheet(
  BuildContext context,
  String title,
  List<Widget> children,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.95,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    ),
  );
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.label, this.value, {this.bold = false});

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: bold ? FontWeight.w700 : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Everything the trip line stands for: route, times, distance, money, driver.
void _showTripDetail(
  BuildContext context,
  Trip trip, {
  String? driverName,
  String? vehicleName,
}) {
  final l10n = AppLocalizations.of(context);
  final route =
      '${trip.loadingLocation?.trim().isNotEmpty == true ? trip.loadingLocation : '—'}'
      ' → '
      '${trip.unloadingLocation?.trim().isNotEmpty == true ? trip.unloadingLocation : '—'}';
  _showDetailSheet(context, '${l10n.t('tripDetails')} · ${trip.tripNumber}', [
    _DetailRow(l10n.t('route'), route),
    _DetailRow(l10n.t('startLabel'), _momentOf(trip.startTime)),
    _DetailRow(l10n.t('endLabel'), _momentOf(trip.endTime)),
    _DetailRow(
      l10n.t('distanceLabel'),
      '${(trip.distanceMeters / 1000).toStringAsFixed(1)} ${l10n.t('kmLabel')}',
    ),
    _DetailRow(
      l10n.t('tripPrice'),
      Money(trip.tripPriceMinor, trip.currency).format(withSymbol: true),
    ),
    _DetailRow(
      l10n.t('commissionLabel'),
      Money(
        trip.commissionAmountMinor ?? 0,
        trip.currency,
      ).format(withSymbol: true),
    ),
    _DetailRow(l10n.t('driverLabel'), driverName ?? trip.driverId ?? '—'),
    _DetailRow(l10n.t('carLabel'), vehicleName ?? trip.vehicleId),
    _DetailRow(l10n.t('statusLabel'), tripStatusLabel(l10n, trip.status)),
    _DetailRow(
      l10n.t('settledState'),
      trip.settledAt == null
          ? l10n.t('settledNo')
          : '${l10n.t('settledYes')} · ${_momentOf(trip.settledAt)}',
    ),
    if (trip.notes?.trim().isNotEmpty == true)
      _DetailRow(l10n.t('notesLabel'), trip.notes!.trim()),
  ]);
}

/// The expense line with its photo and where its approval stands.
void _showExpenseDetail(
  BuildContext context,
  Expense expense, {
  String? driverName,
  String? vehicleName,
}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (context, controller) => _ExpenseDetail(
        expense: expense,
        driverName: driverName,
        vehicleName: vehicleName,
        controller: controller,
      ),
    ),
  );
}

class _ExpenseDetail extends ConsumerWidget {
  const _ExpenseDetail({
    required this.expense,
    required this.controller,
    this.driverName,
    this.vehicleName,
  });

  final Expense expense;
  final ScrollController controller;
  final String? driverName;
  final String? vehicleName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return FutureBuilder(
      future: ref
          .read(attachmentRepositoryProvider)
          .listFor(AttachmentOwnerType.expense, expense.id),
      builder: (context, snapshot) {
        final photos = snapshot.data ?? const [];
        return ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            Text(
              l10n.t('expenseDetails'),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            _DetailRow(
              l10n.t('typeLabel'),
              expenseCategoryLabel(l10n, expense.category),
            ),
            _DetailRow(
              l10n.t('amountLabel'),
              Money(
                expense.amountMinor,
                expense.currency,
              ).format(withSymbol: true),
              bold: true,
            ),
            _DetailRow(l10n.t('dateLabel'), _momentOf(expense.expenseDate)),
            _DetailRow(
              l10n.t('approvalState'),
              approvalStatusLabel(l10n, expense.approvalStatus),
            ),
            if (expense.rejectionReason?.trim().isNotEmpty == true)
              _DetailRow(
                l10n.t('rejectionReason'),
                expense.rejectionReason!.trim(),
              ),
            if (expense.reviewedAt != null)
              _DetailRow(
                l10n.t('reviewedAtLabel'),
                _momentOf(expense.reviewedAt),
              ),
            _DetailRow(l10n.t('driverLabel'), driverName ?? expense.driverId ?? '—'),
            _DetailRow(l10n.t('carLabel'), vehicleName ?? expense.vehicleId ?? '—'),
            if (expense.tripId != null)
              _DetailRow(l10n.t('linkedTrip'), expense.tripId!),
            if (expense.description?.trim().isNotEmpty == true)
              _DetailRow(l10n.t('notesLabel'), expense.description!.trim()),
            const SizedBox(height: 12),
            Text(
              '${l10n.t('photoLabel')} (${photos.length})',
              style: TextStyle(
                fontSize: 12,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            if (photos.isEmpty)
              Text(
                l10n.t('noPhoto'),
                style: const TextStyle(fontSize: 12),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final row in photos)
                    InkWell(
                      onTap: () => _showPhoto(context, File(row.localPath)),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.file(
                          File(row.localPath),
                          width: 120,
                          height: 120,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stack) => Container(
                            width: 120,
                            height: 120,
                            color: theme.colorScheme.surfaceContainerHighest,
                            child: const Icon(Icons.broken_image, size: 24),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
          ],
        );
      },
    );
  }
}

/// One ledger movement: its type, signed amount, date and note.
void _showEntryDetail(BuildContext context, FinancialTransaction entry) {
  final l10n = AppLocalizations.of(context);
  final sign = entry.amountMinor >= 0 ? '+' : '−';
  _showDetailSheet(context, l10n.t('entryDetails'), [
    _DetailRow(
      l10n.t('typeLabel'),
      transactionTypeLabel(l10n, entry.transactionType),
    ),
    _DetailRow(
      l10n.t('amountLabel'),
      '$sign ${Money(entry.amountMinor.abs(), entry.currency).format(withSymbol: true)}',
      bold: true,
    ),
    _DetailRow(l10n.t('dateLabel'), _momentOf(entry.transactionDate)),
    _DetailRow(
      l10n.t('approvalState'),
      approvalStatusLabel(l10n, entry.approvalStatus),
    ),
    if (entry.relatedTripId != null)
      _DetailRow(l10n.t('linkedTrip'), entry.relatedTripId!),
    if (entry.description?.trim().isNotEmpty == true)
      _DetailRow(l10n.t('notesLabel'), entry.description!.trim()),
  ]);
}

/// Which statement lines the screen shows: everything, only the lines already
/// marked as accounted for, or only the ones still open.
enum SettlementFilter { all, settled, unsettled }

extension SettlementFilterMatch on SettlementFilter {
  bool matches(bool marked) => switch (this) {
    SettlementFilter.all => true,
    SettlementFilter.settled => marked,
    SettlementFilter.unsettled => !marked,
  };

  String label(AppLocalizations l10n) => switch (this) {
    SettlementFilter.all => l10n.t('filterAll'),
    SettlementFilter.settled => l10n.t('filterSettled'),
    SettlementFilter.unsettled => l10n.t('filterUnsettled'),
  };
}

String _settlementActionLabel(
  AppLocalizations l10n,
  StatementSettlementAction action,
) => switch (action) {
  StatementSettlementAction.settled => l10n.t('markSettled'),
  StatementSettlementAction.unsettled => l10n.t('unmarkSettled'),
};

/// Whether a day still has a line the current filter keeps.
extension StatementDayFilter on StatementDay {
  bool hasLines(SettlementFilter filter, Set<String> marks) {
    bool keep(StatementLineType type, String id) => filter.matches(
      marks.contains(StatementSettlementRepository.keyOf(type, id)),
    );
    return trips.any((trip) => keep(StatementLineType.trip, trip.id)) ||
        expenses.any((e) => keep(StatementLineType.expense, e.id)) ||
        entries.any((e) => keep(StatementLineType.entry, e.id));
  }
}

/// The filter chips and the settlement history button.
class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.filter,
    required this.onChanged,
    required this.onHistory,
  });

  final SettlementFilter filter;
  final ValueChanged<SettlementFilter> onChanged;
  final VoidCallback onHistory;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final value in SettlementFilter.values)
          ChoiceChip(
            label: Text(
              value.label(l10n),
              style: const TextStyle(fontSize: 12),
            ),
            selected: filter == value,
            onSelected: (_) => onChanged(value),
          ),
        TextButton.icon(
          onPressed: onHistory,
          icon: const Icon(Icons.history, size: 16),
          label: Text(
            l10n.t('settlementHistory'),
            style: const TextStyle(fontSize: 12),
          ),
        ),
      ],
    );
  }
}

/// How much of the period is already accounted for and how much is still open.
class _SettlementTotals extends StatelessWidget {
  const _SettlementTotals({required this.statement, required this.marks});

  final DriverStatement statement;
  final Set<String> marks;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    var settledCount = 0;
    var settledMinor = 0;
    var openCount = 0;
    var openMinor = 0;
    var currency = 'EGP';

    void add(
      StatementLineType type,
      String id,
      int amount,
      String lineCurrency,
    ) {
      currency = lineCurrency;
      if (marks.contains(StatementSettlementRepository.keyOf(type, id))) {
        settledCount++;
        settledMinor += amount;
      } else {
        openCount++;
        openMinor += amount;
      }
    }

    for (final trip in statement.trips) {
      add(
        StatementLineType.trip,
        trip.id,
        trip.commissionAmountMinor ?? 0,
        trip.currency,
      );
    }
    for (final expense in statement.expenses) {
      add(
        StatementLineType.expense,
        expense.id,
        expense.amountMinor,
        expense.currency,
      );
    }
    for (final entry in statement.transactions) {
      if (entry.transactionType == FinancialTransactionType.commission) {
        continue;
      }
      add(StatementLineType.entry, entry.id, entry.amountMinor, entry.currency);
    }

    String money(int minor) => Money(minor, currency).format(withSymbol: true);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${l10n.t('filterSettled')} ($settledCount)',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                money(settledMinor),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${l10n.t('filterUnsettled')} ($openCount)',
                style: const TextStyle(fontSize: 12),
              ),
              Text(money(openMinor), style: const TextStyle(fontSize: 12)),
            ],
          ),
        ],
      ),
    );
  }
}
