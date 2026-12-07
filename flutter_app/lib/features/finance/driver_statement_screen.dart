import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets.dart';
import '../../core/money/money.dart';
import '../../data/repositories/driver_statement_repository.dart';
import '../../domain/enums.dart';
import '../../services/export/csv_export_service.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/enum_labels.dart';

/// One driver's statement for a period, and the button that pays it.
class DriverStatementScreen extends ConsumerStatefulWidget {
  const DriverStatementScreen({super.key});

  @override
  ConsumerState<DriverStatementScreen> createState() =>
      _DriverStatementScreenState();
}

class _DriverStatementScreenState extends ConsumerState<DriverStatementScreen> {
  String? _driverId;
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
          .statement(driverId: driverId, from: _from, to: _to);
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

  Future<void> _export(DriverStatement statement, String driverName) async {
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
          const SizedBox(height: 12),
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
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SectionTitle(l10n.t('trips')),
                    if (statement.trips.isEmpty)
                      EmptyState(
                        message: l10n.t('noData'),
                        icon: Icons.inbox_outlined,
                      )
                    else
                      for (final trip in statement.trips)
                        Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: Icon(
                              trip.settledAt == null
                                  ? Icons.pending_outlined
                                  : Icons.check_circle_outline,
                            ),
                            title: Text(trip.tripNumber),
                            subtitle: Text(
                              '${formatDay(DateTime.fromMillisecondsSinceEpoch(trip.startTime, isUtc: true))}'
                              '${trip.settledAt == null ? '' : ' · ${l10n.t('settledAlready')}'}',
                            ),
                            trailing: Text(
                              Money(
                                trip.commissionAmountMinor ?? 0,
                                trip.currency,
                              ).display(l10n),
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                    const SizedBox(height: 8),
                    _Line(
                      label: l10n.t('totalCommissions'),
                      amount: statement.commissionMinor,
                    ),
                    _Line(
                      label: l10n.t('settledAlready'),
                      amount: statement.settledMinor,
                    ),
                    _Line(
                      label: l10n.t('payments'),
                      amount: statement.paymentsMinor,
                    ),
                    _Line(
                      label: l10n.t('advances'),
                      amount: statement.advancesMinor,
                    ),
                    _Line(
                      label: l10n.t('deductions'),
                      amount: statement.deductionsMinor,
                    ),
                    _Line(
                      label: l10n.t('bonuses'),
                      amount: statement.bonusesMinor,
                    ),
                    _Line(
                      label: l10n.t('balance'),
                      amount: statement.balanceMinor,
                      bold: true,
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: _working
                          ? null
                          : () => _export(statement, driverName),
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

class _Line extends StatelessWidget {
  const _Line({required this.label, required this.amount, this.bold = false});

  final String label;
  final int amount;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: bold ? FontWeight.w600 : null,
            ),
          ),
          Text(
            Money(amount, 'EGP').format(withSymbol: true),
            style: TextStyle(
              fontSize: 13,
              fontWeight: bold ? FontWeight.w700 : null,
            ),
          ),
        ],
      ),
    );
  }
}
