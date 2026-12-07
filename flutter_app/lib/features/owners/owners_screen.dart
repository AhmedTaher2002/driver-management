import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets.dart';
import '../../domain/enums.dart';
import '../../l10n/app_localizations.dart';

/// The super admin's page: creates the car owners. Each owner becomes the admin
/// of his own account and never sees another owner's rows.
class OwnersScreen extends ConsumerWidget {
  const OwnersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final owners = ref.watch(ownersProvider);
    return ScreenScaffold(
      title: l10n.t('owners'),
      role: AppRole.superAdmin,
      currentPath: '/owners',
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(context),
        icon: const Icon(Icons.business_outlined),
        label: Text(l10n.t('addOwner')),
      ),
      child: owners.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text(l10n.t('errorGeneric'))),
        data: (rows) => rows.isEmpty
            ? EmptyState(message: l10n.t('noData'), icon: Icons.business_outlined)
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                itemCount: rows.length,
                separatorBuilder: (context, index) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final owner = rows[index];
                  return Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                        child: Icon(Icons.business_outlined),
                      ),
                      title: Text(owner.companyName),
                      subtitle: Text(
                        '${owner.ownerName} · ${owner.phoneNumber}',
                      ),
                      trailing: StatusChip(
                        label: owner.isActive
                            ? l10n.t('active')
                            : l10n.t('inactive'),
                        tone: owner.isActive ? Colors.green : Colors.grey,
                      ),
                      onTap: () => ref
                          .read(ownerRepositoryProvider)
                          .setActive(owner, !owner.isActive),
                    ),
                  );
                },
              ),
      ),
    );
  }

  Future<void> _openForm(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: const _OwnerForm(),
      ),
    );
  }
}

class _OwnerForm extends ConsumerStatefulWidget {
  const _OwnerForm();

  @override
  ConsumerState<_OwnerForm> createState() => _OwnerFormState();
}

class _OwnerFormState extends ConsumerState<_OwnerForm> {
  final _formKey = GlobalKey<FormState>();
  final _company = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _city = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _company.dispose();
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _city.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(ownerRepositoryProvider)
          .create(
            companyName: _company.text,
            ownerName: _name.text,
            phoneNumber: _phone.text,
            email: _email.text.isEmpty ? null : _email.text,
            city: _city.text.isEmpty ? null : _city.text,
          );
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
              l10n.t('addOwner'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _company,
              decoration: InputDecoration(labelText: l10n.t('ownerCompany')),
              validator: (value) => (value == null || value.trim().isEmpty)
                  ? l10n.t('validationRequired')
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _name,
              decoration: InputDecoration(labelText: l10n.t('ownerName')),
              validator: (value) => (value == null || value.trim().isEmpty)
                  ? l10n.t('validationRequired')
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: l10n.t('ownerPhone')),
              validator: (value) => (value == null || value.trim().isEmpty)
                  ? l10n.t('validationRequired')
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(labelText: l10n.t('ownerEmail')),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _city,
              decoration: InputDecoration(labelText: l10n.t('ownerCity')),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(l10n.t('save')),
            ),
          ],
        ),
      ),
    );
  }
}
