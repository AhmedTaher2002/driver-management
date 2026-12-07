import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets.dart';
import '../../core/money/money.dart';
import '../../core/validation/expense_photo_policy.dart';
import '../../data/repositories/operations_repository.dart';
import '../../database/app_database.dart';
import '../../domain/enums.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/enum_labels.dart';

/// Everything a driver records while out on the road: fuel, an expense, a toll
/// card and maintenance.
///
/// Every entry is written to the local database first and queued for sync in
/// the same transaction, so it works with no signal. Photos are copied into the
/// app's own folder, hashed and recorded in the audit log like expense receipts.
class DriverEntryScreen extends ConsumerWidget {
  const DriverEntryScreen({super.key, required this.role});

  final AppRole role;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return ScreenScaffold(
      title: l10n.t('driverEntries'),
      role: role,
      currentPath: role == AppRole.admin ? '/admin/entries' : '/driver/entry',
      child: DefaultTabController(
        length: 4,
        child: Column(
          children: [
            TabBar(
              isScrollable: true,
              tabs: [
                Tab(text: l10n.t('fuel')),
                Tab(text: l10n.t('addExpense')),
                Tab(text: l10n.t('tollCard')),
                Tab(text: l10n.t('maintenance')),
              ],
            ),
            const Expanded(
              child: TabBarView(
                children: [
                  _FuelTab(),
                  _ExpenseTab(),
                  _TollTab(),
                  _MaintenanceTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Takes one photo with the device camera and copies it into the app.
///
/// The gallery is deliberately not offered: the fleet owner wants the photo of
/// the pump, the gate or the receipt itself, taken on the spot. The capture
/// time is returned with the file so the entry can check it is the same day.
Future<({File file, DateTime capturedAt})?> _capturePhoto() async {
  final shot = await ImagePicker().pickImage(
    source: ImageSource.camera,
    imageQuality: 85,
  );
  if (shot == null) return null;
  return (file: File(shot.path), capturedAt: DateTime.now());
}

Future<void> _storePhotos({
  required WidgetRef ref,
  required List<File> photos,
  required AttachmentOwnerType ownerType,
  required String ownerId,
  required AttachmentKind kind,
  DateTime? capturedAt,
}) async {
  if (photos.isEmpty) return;
  final service = await ref.read(attachmentServiceProvider.future);
  for (final photo in photos) {
    await service.importFile(
      ownerType: ownerType,
      ownerId: ownerId,
      kind: kind,
      source: photo,
      capturedAt: capturedAt,
    );
  }
}

class _PhotoPicker extends StatelessWidget {
  const _PhotoPicker({required this.count, required this.onPick});

  final int count;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        OutlinedButton.icon(
          onPressed: onPick,
          icon: const Icon(Icons.photo_camera_outlined),
          label: Text(l10n.t('addPhotos')),
        ),
        if (count > 0) ...[
          const SizedBox(width: 8),
          Text('$count', style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ],
    );
  }
}

class _VehicleField extends ConsumerWidget {
  const _VehicleField({required this.value, required this.onChanged});

  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final vehicles =
        ref.watch(vehiclesProvider).asData?.value ?? const <Vehicle>[];
    return DropdownButtonFormField<String>(
      initialValue: value,
      decoration: InputDecoration(labelText: l10n.t('vehicles')),
      items: [
        for (final vehicle in vehicles)
          DropdownMenuItem(
            value: vehicle.id,
            child: Text(
              '${vehicle.vehicleName} · ${vehicle.registrationNumber}',
            ),
          ),
      ],
      onChanged: onChanged,
    );
  }
}

class _FuelTab extends ConsumerStatefulWidget {
  const _FuelTab();

  @override
  ConsumerState<_FuelTab> createState() => _FuelTabState();
}

class _FuelTabState extends ConsumerState<_FuelTab> {
  final _litres = TextEditingController();
  final _price = TextEditingController();
  final _odometer = TextEditingController();
  final _station = TextEditingController();
  String? _vehicleId;
  List<File> _photos = const [];
  DateTime? _photoCapturedAt;
  bool _saving = false;
  String? _message;
  bool _isError = false;

  @override
  void dispose() {
    _litres.dispose();
    _price.dispose();
    _odometer.dispose();
    _station.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final litres = double.tryParse(_litres.text.replaceAll(',', '.'));
    final price = Money.parse(_price.text.isEmpty ? '0' : _price.text);
    if (litres == null || litres <= 0 || price.minorUnits <= 0) {
      setState(() {
        _message = l10n.t('validationAmount');
        _isError = true;
      });
      return;
    }
    final photoError = ExpensePhotoPolicy.validate(
      expenseDate: DateTime.now(),
      photoCapturedAt: _photoCapturedAt,
    );
    if (photoError != null) {
      setState(() {
        _message = photoError;
        _isError = true;
      });
      return;
    }
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      final record = await ref
          .read(fuelRepositoryProvider)
          .create(
            fuelDate: DateTime.now(),
            quantityMilliLitres: (litres * 1000).round(),
            pricePerLitre: price,
            vehicleId: _vehicleId,
            stationName: _station.text.isEmpty ? null : _station.text,
            odometerKm: int.tryParse(_odometer.text.trim()),
          );
      await _storePhotos(
        ref: ref,
        photos: _photos,
        capturedAt: _photoCapturedAt,
        ownerType: AttachmentOwnerType.fuelRecord,
        ownerId: record.id,
        kind: AttachmentKind.fuelMeter,
      );
      if (!mounted) return;
      setState(() {
        _message = l10n.t('savedOnDevice');
        _isError = false;
        _photos = const [];
        _photoCapturedAt = null;
        _litres.clear();
        _price.clear();
        _odometer.clear();
        _station.clear();
      });
    } on OdometerRegressionException {
      if (mounted) {
        setState(() {
          _message = l10n.t('odometerBelowLast');
          _isError = true;
        });
      }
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
    final fuel = ref.watch(fuelProvider).asData?.value ?? const <FuelRecord>[];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _VehicleField(
          value: _vehicleId,
          onChanged: (value) => setState(() => _vehicleId = value),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _litres,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: l10n.t('quantityLiters')),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _price,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: l10n.t('pricePerLiter')),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _odometer,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: l10n.t('odometer')),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _station,
          decoration: InputDecoration(labelText: l10n.t('station')),
        ),
        const SizedBox(height: 12),
        _PhotoPicker(
          count: _photos.length,
          onPick: () async {
            final shot = await _capturePhoto();
            if (shot != null && mounted) {
              setState(() {
                _photos = [shot.file];
                _photoCapturedAt = shot.capturedAt;
              });
            }
          },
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
                  ? Theme.of(context).colorScheme.error
                  : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        SectionTitle(l10n.t('recentEntries')),
        if (fuel.isEmpty)
          EmptyState(
            message: l10n.t('noFuelRecords'),
            icon: Icons.local_gas_station_outlined,
          )
        else
          for (final record in fuel.take(10))
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.local_gas_station_outlined),
                title: Text(
                  '${(record.quantityMilliLitres / 1000).toStringAsFixed(1)} L · '
                  '${Money(record.totalCostMinor, record.currency).display(l10n)}',
                ),
                subtitle: Text(
                  '${formatDay(DateTime.fromMillisecondsSinceEpoch(record.fuelDate, isUtc: true))}'
                  '${record.odometerKm == null ? '' : ' · ${record.odometerKm} km'}'
                  '${record.stationName == null ? '' : ' · ${record.stationName}'}',
                ),
              ),
            ),
      ],
    );
  }
}

class _ExpenseTab extends ConsumerStatefulWidget {
  const _ExpenseTab({this.fixedCategory, this.showTollCard = false});

  final ExpenseCategory? fixedCategory;

  /// Toll expenses can name the card they were paid with. Optional: a driver
  /// who paid cash leaves it empty.
  final bool showTollCard;

  @override
  ConsumerState<_ExpenseTab> createState() => _ExpenseTabState();
}

class _ExpenseTabState extends ConsumerState<_ExpenseTab> {
  final _amount = TextEditingController();
  final _description = TextEditingController();
  late ExpenseCategory _category = widget.fixedCategory ?? ExpenseCategory.fuel;
  String? _tollCardId;
  String? _vehicleId;
  List<File> _photos = const [];
  DateTime? _photoCapturedAt;
  bool _saving = false;
  String? _message;
  bool _isError = false;

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final amount = Money.parse(_amount.text.isEmpty ? '0' : _amount.text);
    if (amount.minorUnits <= 0) {
      setState(() {
        _message = l10n.t('validationAmount');
        _isError = true;
      });
      return;
    }
    final photoError = ExpensePhotoPolicy.validate(
      expenseDate: DateTime.now(),
      photoCapturedAt: _photoCapturedAt,
    );
    if (photoError != null) {
      setState(() {
        _message = photoError;
        _isError = true;
      });
      return;
    }
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      final expense = await ref
          .read(expenseRepositoryProvider)
          .create(
            category: _category,
            amount: amount,
            description: _description.text.isEmpty ? null : _description.text,
            tollCardId: widget.showTollCard ? _tollCardId : null,
            vehicleId: _vehicleId,
          );
      await _storePhotos(
        ref: ref,
        photos: _photos,
        capturedAt: _photoCapturedAt,
        ownerType: AttachmentOwnerType.expense,
        ownerId: expense.id,
        kind: AttachmentKind.receipt,
      );
      if (!mounted) return;
      setState(() {
        _message = l10n.t('savedOnDevice');
        _isError = false;
        _photos = const [];
        _photoCapturedAt = null;
        _amount.clear();
        _description.clear();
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
    final expenses =
        ref.watch(expensesProvider).asData?.value ?? const <Expense>[];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (widget.fixedCategory == null) ...[
          DropdownButtonFormField<ExpenseCategory>(
            initialValue: _category,
            decoration: InputDecoration(labelText: l10n.t('category')),
            items: [
              for (final category in ExpenseCategory.values)
                DropdownMenuItem(
                  value: category,
                  child: Text(
                    category == ExpenseCategory.tolls
                        ? l10n.t('tollCard')
                        : expenseCategoryLabel(l10n, category),
                  ),
                ),
            ],
            onChanged: (value) =>
                setState(() => _category = value ?? _category),
          ),
          const SizedBox(height: 12),
        ],
        if (widget.showTollCard) ...[
          Consumer(
            builder: (context, ref, child) {
              final cards =
                  ref.watch(tollCardsProvider).asData?.value ??
                  const <TollCard>[];
              final active = cards.where((card) => card.isActive).toList();
              return DropdownButtonFormField<String?>(
                initialValue: _tollCardId,
                decoration: InputDecoration(labelText: l10n.t('tollCards')),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(l10n.t('noCard')),
                  ),
                  for (final card in active)
                    DropdownMenuItem<String?>(
                      value: card.id,
                      child: Text(
                        card.cardNumber == null
                            ? card.name
                            : '${card.name} · ${card.cardNumber}',
                      ),
                    ),
                ],
                onChanged: (value) => setState(() => _tollCardId = value),
              );
            },
          ),
          const SizedBox(height: 12),
        ],
        _VehicleField(
          value: _vehicleId,
          onChanged: (value) => setState(() => _vehicleId = value),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: l10n.t('amount')),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _description,
          decoration: InputDecoration(labelText: l10n.t('notes')),
        ),
        const SizedBox(height: 12),
        _PhotoPicker(
          count: _photos.length,
          onPick: () async {
            final shot = await _capturePhoto();
            if (shot != null && mounted) {
              setState(() {
                _photos = [shot.file];
                _photoCapturedAt = shot.capturedAt;
              });
            }
          },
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
                  ? Theme.of(context).colorScheme.error
                  : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        SectionTitle(l10n.t('recentEntries')),
        if (expenses.isEmpty)
          EmptyState(
            message: l10n.t('noData'),
            icon: Icons.receipt_long_outlined,
          )
        else
          for (final expense in expenses.take(10))
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.receipt_long_outlined),
                title: Text(
                  '${expenseCategoryLabel(l10n, expense.category)} · '
                  '${Money(expense.amountMinor, expense.currency).display(l10n)}',
                ),
                subtitle: Text(
                  '${formatDay(DateTime.fromMillisecondsSinceEpoch(expense.expenseDate, isUtc: true))}'
                  '${expense.description == null ? '' : ' · ${expense.description}'}',
                ),
                trailing: StatusChip(
                  label: approvalStatusLabel(l10n, expense.approvalStatus),
                ),
              ),
            ),
      ],
    );
  }
}

class _TollTab extends StatelessWidget {
  const _TollTab();

  @override
  Widget build(BuildContext context) => const _ExpenseTab(
    fixedCategory: ExpenseCategory.tolls,
    showTollCard: true,
  );
}

class _MaintenanceTab extends ConsumerStatefulWidget {
  const _MaintenanceTab();

  @override
  ConsumerState<_MaintenanceTab> createState() => _MaintenanceTabState();
}

class _MaintenanceTabState extends ConsumerState<_MaintenanceTab> {
  final _cost = TextEditingController();
  final _odometer = TextEditingController();
  final _description = TextEditingController();
  MaintenanceType _type = MaintenanceType.oilChange;
  String? _vehicleId;
  List<File> _photos = const [];
  DateTime? _photoCapturedAt;
  bool _saving = false;
  String? _message;
  bool _isError = false;

  static const _labels = {
    MaintenanceType.oilChange: 'mtOilChange',
    MaintenanceType.tires: 'mtTires',
    MaintenanceType.brakes: 'mtBrakes',
    MaintenanceType.electrical: 'mtElectrical',
    MaintenanceType.mechanical: 'mtMechanical',
    MaintenanceType.wash: 'mtWash',
    MaintenanceType.other: 'mtOther',
  };

  @override
  void dispose() {
    _cost.dispose();
    _odometer.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final photoError = ExpensePhotoPolicy.validate(
      expenseDate: DateTime.now(),
      photoCapturedAt: _photoCapturedAt,
    );
    if (photoError != null) {
      setState(() {
        _message = photoError;
        _isError = true;
      });
      return;
    }
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      final record = await ref
          .read(maintenanceRepositoryProvider)
          .create(
            type: _type,
            vehicleId: _vehicleId,
            odometerKm: int.tryParse(_odometer.text.trim()),
            cost: _cost.text.isEmpty ? null : Money.parse(_cost.text),
            description: _description.text.isEmpty ? null : _description.text,
          );
      await _storePhotos(
        ref: ref,
        photos: _photos,
        capturedAt: _photoCapturedAt,
        ownerType: AttachmentOwnerType.maintenance,
        ownerId: record.id,
        kind: AttachmentKind.document,
      );
      if (!mounted) return;
      setState(() {
        _message = l10n.t('savedOnDevice');
        _isError = false;
        _photos = const [];
        _photoCapturedAt = null;
        _cost.clear();
        _odometer.clear();
        _description.clear();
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
    final records =
        ref.watch(maintenanceProvider).asData?.value ??
        const <MaintenanceRecord>[];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        DropdownButtonFormField<MaintenanceType>(
          initialValue: _type,
          decoration: InputDecoration(labelText: l10n.t('maintenanceType')),
          items: [
            for (final type in MaintenanceType.values)
              DropdownMenuItem(
                value: type,
                child: Text(l10n.t(_labels[type] ?? 'mtOther')),
              ),
          ],
          onChanged: (value) => setState(() => _type = value ?? _type),
        ),
        const SizedBox(height: 12),
        _VehicleField(
          value: _vehicleId,
          onChanged: (value) => setState(() => _vehicleId = value),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _cost,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: l10n.t('cost')),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _odometer,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: l10n.t('odometer')),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _description,
          decoration: InputDecoration(labelText: l10n.t('notes')),
        ),
        const SizedBox(height: 12),
        _PhotoPicker(
          count: _photos.length,
          onPick: () async {
            final shot = await _capturePhoto();
            if (shot != null && mounted) {
              setState(() {
                _photos = [shot.file];
                _photoCapturedAt = shot.capturedAt;
              });
            }
          },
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
                  ? Theme.of(context).colorScheme.error
                  : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        SectionTitle(l10n.t('recentEntries')),
        if (records.isEmpty)
          EmptyState(
            message: l10n.t('noMaintenance'),
            icon: Icons.build_outlined,
          )
        else
          for (final record in records.take(10))
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.build_outlined),
                title: Text(
                  '${maintenanceTypeLabel(l10n, record.type)} · '
                  '${Money(record.costMinor, record.currency).display(l10n)}',
                ),
                subtitle: Text(
                  '${formatDay(DateTime.fromMillisecondsSinceEpoch(record.occurredAt, isUtc: true))}'
                  '${record.odometerKm == null ? '' : ' · ${record.odometerKm} km'}'
                  '${record.description == null ? '' : ' · ${record.description}'}',
                ),
              ),
            ),
      ],
    );
  }
}
