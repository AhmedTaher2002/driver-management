import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/session.dart';
import '../../data/repositories/super_admin_repository.dart';
import '../../domain/enums.dart';
import '../../l10n/app_localizations.dart';

/// First run only: creates the super admin account.
///
/// The router never shows this screen once the account exists, and typing
/// /setup afterwards lands on the normal sign-in instead.
class SuperAdminSetupScreen extends ConsumerStatefulWidget {
  const SuperAdminSetupScreen({super.key, required this.session});

  final AppSession session;

  @override
  ConsumerState<SuperAdminSetupScreen> createState() =>
      _SuperAdminSetupScreenState();
}

class _SuperAdminSetupScreenState extends ConsumerState<SuperAdminSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _identifier.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(superAdminRepositoryProvider);
    try {
      await repo.create(
        name: _name.text,
        identifier: _identifier.text,
        password: _password.text,
      );
      widget.session.markSuperAdminReady();
      await widget.session.setRole(AppRole.superAdmin);
      if (mounted) context.go('/owners');
    } on SuperAdminAlreadyExistsException {
      widget.session.markSuperAdminReady();
      if (mounted) context.go('/role');
    } catch (_) {
      setState(() => _error = AppLocalizations.of(context).t('errorGeneric'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(
                      Icons.admin_panel_settings_outlined,
                      size: 44,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      l10n.t('setupTitle'),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      l10n.t('setupSubtitle'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 22),
                    TextFormField(
                      controller: _name,
                      decoration: InputDecoration(
                        labelText: l10n.t('superAdminName'),
                      ),
                      validator: (value) =>
                          (value == null || value.trim().isEmpty)
                          ? l10n.t('validationRequired')
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _identifier,
                      keyboardType: TextInputType.emailAddress,
                      decoration: InputDecoration(
                        labelText: l10n.t('superAdminIdentifier'),
                      ),
                      validator: (value) =>
                          (value == null || value.trim().isEmpty)
                          ? l10n.t('validationRequired')
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _password,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: l10n.t('superAdminPassword'),
                      ),
                      validator: (value) => (value == null || value.length < 6)
                          ? l10n.t('passwordTooShort')
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _confirm,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: l10n.t('superAdminPasswordConfirm'),
                      ),
                      validator: (value) =>
                          value != _password.text ? l10n.t('passwordMismatch') : null,
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ],
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _saving ? null : _create,
                      child: _saving
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(l10n.t('createSuperAdmin')),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      l10n.t('setupOnceNote'),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
