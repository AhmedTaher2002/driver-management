import 'package:flutter/material.dart';

import '../../app/auth_controller.dart';
import '../../l10n/app_localizations.dart';
import '../../services/auth/pin_service.dart';

/// Covers the whole app until the PIN is entered.
class LockScreen extends StatefulWidget {
  const LockScreen({super.key, required this.auth});

  final AuthController auth;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final _pin = TextEditingController();
  String? _error;
  bool _checking = false;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    if (_pin.text.isEmpty) return;
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final ok = await widget.auth.unlock(_pin.text);
      if (!mounted) return;
      if (!ok) {
        setState(() {
          _error = l10n.t('wrongPin');
          _pin.clear();
        });
      }
    } on PinLockedOutException {
      if (mounted) setState(() => _error = l10n.t('pinLockedMessage'));
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.lock_outline, size: 48),
                  const SizedBox(height: 16),
                  Text(
                    l10n.t('appLock'),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _pin,
                    autofocus: true,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    maxLength: 8,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 24, letterSpacing: 8),
                    decoration: InputDecoration(
                      labelText: l10n.t('enterPin'),
                      counterText: '',
                      errorText: _error,
                    ),
                    onSubmitted: (_) => _submit(),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _checking ? null : _submit,
                    child: Text(l10n.t('unlock')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
