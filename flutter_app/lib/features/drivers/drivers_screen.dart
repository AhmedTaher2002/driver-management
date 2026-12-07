import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets.dart';
import '../../core/validation/validators.dart';
import '../../database/app_database.dart';
import '../../domain/enums.dart';
import '../../l10n/app_localizations.dart';

class DriversScreen extends ConsumerWidget {
  const DriversScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final drivers = ref.watch(driversProvider);
    return ScreenScaffold(
      title: l10n.t('drivers'),
      role: AppRole.admin,
      currentPath: '/admin/drivers',
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(context, ref),
        icon: const Icon(Icons.person_add_alt),
        label: Text(l10n.t('addDriver')),
      ),
      child: drivers.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text(l10n.t('errorGeneric'))),
        data: (rows) => rows.isEmpty
            ? EmptyState(message: l10n.t('noData'), icon: Icons.people_outline)
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                itemCount: rows.length,
                separatorBuilder: (context, index) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final driver = rows[index];
                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        child: Text(driver.fullName.characters.first),
                      ),
                      title: Text(driver.fullName),
                      subtitle: Text(driver.phoneNumber),
                      trailing: StatusChip(
                        label: driver.isActive
                            ? l10n.t('active')
                            : l10n.t('inactive'),
                        tone: driver.isActive ? Colors.green : Colors.grey,
                      ),
                      onTap: () => _openForm(context, ref, driver: driver),
                    ),
                  );
                },
              ),
      ),
    );
  }

  Future<void> _openForm(
    BuildContext context,
    WidgetRef ref, {
    Driver? driver,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: _DriverForm(driver: driver),
      ),
    );
  }
}

class _DriverForm extends ConsumerStatefulWidget {
  const _DriverForm({this.driver});

  final Driver? driver;

  @override
  ConsumerState<_DriverForm> createState() => _DriverFormState();
}

class _DriverFormState extends ConsumerState<_DriverForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name = TextEditingController(
    text: widget.driver?.fullName ?? '',
  );
  late final TextEditingController _phone = TextEditingController(
    text: widget.driver?.phoneNumber ?? '',
  );
  late final TextEditingController _license = TextEditingController(
    text: widget.driver?.licenseNumber ?? '',
  );
  late final TextEditingController _address = TextEditingController(
    text: widget.driver?.address ?? '',
  );
  bool _active = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _active = widget.driver?.isActive ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _license.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final repo = ref.read(driverRepositoryProvider);
    try {
      if (widget.driver == null) {
        await repo.create(
          ownerId: ref.read(ownerScopeProvider),
          fullName: _name.text,
          phoneNumber: _phone.text,
          address: _address.text.isEmpty ? null : _address.text,
          licenseNumber: _license.text.isEmpty ? null : _license.text,
          isActive: _active,
        );
      } else {
        await repo.update(
          widget.driver!,
          fullName: _name.text,
          phoneNumber: _phone.text,
          address: _address.text.isEmpty ? null : _address.text,
          licenseNumber: _license.text.isEmpty ? null : _license.text,
          isActive: _active,
        );
      }
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.driver == null
                  ? l10n.t('addDriver')
                  : l10n.t('editDriver'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _name,
              decoration: InputDecoration(labelText: l10n.t('driverName')),
              validator: (value) => Validators.requiredText(value) == null
                  ? null
                  : l10n.t('validationRequired'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: l10n.t('phone')),
              validator: (value) => Validators.phoneNumber(value) == null
                  ? null
                  : l10n.t('validationPhone'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _license,
              decoration: InputDecoration(labelText: l10n.t('licenseNumber')),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _address,
              decoration: InputDecoration(labelText: l10n.t('address')),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _active,
              onChanged: (value) => setState(() => _active = value),
              title: Text(_active ? l10n.t('active') : l10n.t('inactive')),
            ),
            const SizedBox(height: 8),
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
