import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets.dart';
import '../../core/money/money.dart';
import '../../domain/enums.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/enum_labels.dart';

/// Records a manual movement on a driver's ledger: an advance, a deduction or a
/// bonus. Admin only.
///
/// The entry goes straight into the driver's ledger with an audit row and a
/// queued sync operation, so it shows up in the statement and moves the balance.
class LedgerEntryScreen extends ConsumerStatefulWidget {
  const LedgerEntryScreen({super.key});

  @override
  ConsumerState<LedgerEntryScreen> createState() => _LedgerEntryScreenState();
}

class _LedgerEntryScreenState extends ConsumerState<LedgerEntryScreen> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  String? _driverId;
  FinancialTransactionType _type = FinancialTransactionType.advance;
  DateTime _date = DateTime.now();
  File? _receipt;
  bool _saving = false;
  String? _message;
  bool _isError = false;

  static const _types = [
    FinancialTransactionType.advance,
    FinancialTransactionType.deduction,
    FinancialTransactionType.bonus,
  ];

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  String _typeLabel(AppLocalizations l10n, FinancialTransactionType type) =>
      transactionTypeLabel(l10n, type);

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickReceipt() async {
    final picked = await FilePicker.pickFiles(type: FileType.image);
    final path = picked.isEmpty ? null : picked.first.path;
    if (path != null && mounted) setState(() => _receipt = File(path));
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final driverId = _driverId;
    final amount = Money.parse(_amount.text.isEmpty ? '0' : _amount.text);
    if (driverId == null || amount.minorUnits <= 0) {
      setState(() {
        _message = l10n.t('validationAmount');
        _isError = true;
      });
      return;
    }
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      final entry = await ref
          .read(financeRepositoryProvider)
          .append(
            driverId: driverId,
            type: _type,
            amount: amount,
            description: _note.text.isEmpty ? null : _note.text,
            transactionDate: _date,
          );
      final receipt = _receipt;
      if (receipt != null) {
        final service = await ref.read(attachmentServiceProvider.future);
        await service.importFile(
          ownerType: AttachmentOwnerType.financialTransaction,
          ownerId: entry.id,
          kind: AttachmentKind.receipt,
          source: receipt,
        );
      }
      if (!mounted) return;
      setState(() {
        _message = l10n.t('savedOnDevice');
        _isError = false;
        _receipt = null;
        _amount.clear();
        _note.clear();
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _message = l10n.t('errorGeneric');
          _isError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final drivers = ref.watch(driversProvider).asData?.value ?? const [];
    return ScreenScaffold(
      title: l10n.t('ledgerEntry'),
      role: AppRole.admin,
      currentPath: '/admin/ledger-entry',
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
            onChanged: (value) => setState(() => _driverId = value),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<FinancialTransactionType>(
            initialValue: _type,
            decoration: InputDecoration(labelText: l10n.t('category')),
            items: [
              for (final type in _types)
                DropdownMenuItem(
                  value: type,
                  child: Text(_typeLabel(l10n, type)),
                ),
            ],
            onChanged: (value) => setState(() => _type = value ?? _type),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: l10n.t('amount')),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _pickDate,
            icon: const Icon(Icons.event),
            label: Text(formatDay(_date)),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            decoration: InputDecoration(labelText: l10n.t('notes')),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _pickReceipt,
            icon: const Icon(Icons.photo_camera_outlined),
            label: Text(
              _receipt == null ? l10n.t('addPhoto') : l10n.t('photoAdded'),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? l10n.t('loading') : l10n.t('save')),
          ),
          if (_message != null) ...[
            const SizedBox(height: 8),
            Text(
              _message!,
              style: TextStyle(
                fontSize: 12,
                color: _isError
                    ? theme.colorScheme.error
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
