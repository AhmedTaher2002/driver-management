import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets.dart';
import '../../core/validation/validators.dart';
import '../../database/app_database.dart';
import '../../domain/enums.dart';
import '../../l10n/app_localizations.dart';

class VehiclesScreen extends ConsumerWidget {
  const VehiclesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final vehicles = ref.watch(vehiclesProvider);
    return ScreenScaffold(
      title: l10n.t('vehicles'),
      role: AppRole.admin,
      currentPath: '/admin/vehicles',
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          builder: (context) => Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom,
            ),
            child: const _VehicleForm(),
          ),
        ),
        icon: const Icon(Icons.add),
        label: Text(l10n.t('addVehicle')),
      ),
      child: vehicles.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text(l10n.t('errorGeneric'))),
        data: (rows) => rows.isEmpty
            ? EmptyState(
                message: l10n.t('noData'),
                icon: Icons.local_shipping_outlined,
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                itemCount: rows.length,
                separatorBuilder: (context, index) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final vehicle = rows[index];
                  return Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                        child: Icon(Icons.local_shipping),
                      ),
                      title: Text(
                        '${vehicle.vehicleName} - ${vehicle.registrationNumber}',
                      ),
                      subtitle: _VehicleSubtitle(vehicleId: vehicle.id),
                      trailing: StatusChip(
                        label: vehicle.isActive
                            ? l10n.t('active')
                            : l10n.t('inactive'),
                        tone: vehicle.isActive ? Colors.green : Colors.grey,
                      ),
                      onTap: () => showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        builder: (context) => Padding(
                          padding: EdgeInsets.only(
                            bottom: MediaQuery.of(context).viewInsets.bottom,
                          ),
                          child: _VehicleForm(vehicle: vehicle),
                        ),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class _VehicleSubtitle extends ConsumerWidget {
  const _VehicleSubtitle({required this.vehicleId});

  final String vehicleId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return FutureBuilder<Driver?>(
      future: ref.watch(vehicleRepositoryProvider).currentDriver(vehicleId),
      builder: (context, snapshot) =>
          Text(snapshot.data?.fullName ?? l10n.t('unassigned')),
    );
  }
}

class _VehicleForm extends ConsumerStatefulWidget {
  const _VehicleForm({this.vehicle});

  final Vehicle? vehicle;

  @override
  ConsumerState<_VehicleForm> createState() => _VehicleFormState();
}

class _VehicleFormState extends ConsumerState<_VehicleForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name = TextEditingController(
    text: widget.vehicle?.vehicleName ?? '',
  );
  late final TextEditingController _plate = TextEditingController(
    text: widget.vehicle?.registrationNumber ?? '',
  );
  late final TextEditingController _brand = TextEditingController(
    text: widget.vehicle?.brand ?? '',
  );
  late final TextEditingController _model = TextEditingController(
    text: widget.vehicle?.model ?? '',
  );
  String? _driverId;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _plate.dispose();
    _brand.dispose();
    _model.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final repo = ref.read(vehicleRepositoryProvider);
    try {
      Vehicle saved;
      if (widget.vehicle == null) {
        saved = await repo.create(
          registrationNumber: _plate.text,
          vehicleName: _name.text,
          brand: _brand.text.isEmpty ? null : _brand.text,
          model: _model.text.isEmpty ? null : _model.text,
        );
      } else {
        await repo.update(
          widget.vehicle!,
          registrationNumber: _plate.text,
          vehicleName: _name.text,
          brand: _brand.text.isEmpty ? null : _brand.text,
          model: _model.text.isEmpty ? null : _model.text,
        );
        saved = widget.vehicle!;
      }
      if (_driverId != null) {
        await repo.assignDriver(vehicleId: saved.id, driverId: _driverId!);
      }
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final drivers =
        ref.watch(activeDriversProvider).asData?.value ?? const <Driver>[];
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.vehicle == null
                  ? l10n.t('addVehicle')
                  : l10n.t('editVehicle'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _name,
              decoration: InputDecoration(labelText: l10n.t('vehicleName')),
              validator: (value) => Validators.requiredText(value) == null
                  ? null
                  : l10n.t('validationRequired'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _plate,
              decoration: InputDecoration(labelText: l10n.t('plateNumber')),
              validator: (value) => Validators.requiredText(value) == null
                  ? null
                  : l10n.t('validationRequired'),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _brand,
                    decoration: InputDecoration(labelText: l10n.t('brand')),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _model,
                    decoration: InputDecoration(labelText: l10n.t('model')),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _driverId,
              decoration: InputDecoration(labelText: l10n.t('assignDriver')),
              items: [
                for (final driver in drivers)
                  DropdownMenuItem(
                    value: driver.id,
                    child: Text(driver.fullName),
                  ),
              ],
              onChanged: (value) => setState(() => _driverId = value),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(l10n.t('save')),
            ),
          ],
        ),
      ),
    );
  }
}
