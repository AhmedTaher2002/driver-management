import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/session.dart';
import '../../app/widgets.dart';
import '../../domain/enums.dart';
import '../../l10n/app_localizations.dart';
import '../../services/auth/pin_service.dart';
import '../../services/auth/role_lock.dart';
import '../../services/backup/pending_restore.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key, required this.role, this.isMore = false});

  final AppRole role;
  final bool isMore;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final session = AppSessionScope.of(context);
    final base = role == AppRole.admin ? '/admin' : '/driver';
    return ScreenScaffold(
      title: isMore ? l10n.t('settings') : l10n.t('settings'),
      role: role,
      currentPath: isMore ? '$base/more' : '$base/settings',
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (isMore && role == AppRole.admin) ...[
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.account_balance_wallet_outlined),
                    title: Text(l10n.t('financialAccount')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.go('/admin/accounts'),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.receipt_long_outlined),
                    title: Text(l10n.t('expenses')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.go('/admin/expenses'),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.bar_chart_outlined),
                    title: Text(l10n.t('reports')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.go('/admin/reports'),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.gps_fixed),
                    title: Text(l10n.t('tracking')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.go('/admin/tracking'),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.sync),
                    title: Text(l10n.t('syncCenter')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.go('/admin/sync'),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.backup_outlined),
                    title: Text(l10n.t('createBackup')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.go('/admin/backup'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          if (isMore && role == AppRole.driver) ...[
            Card(
              child: ListTile(
                leading: const Icon(Icons.sync),
                title: Text(l10n.t('syncCenter')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.go('/driver/sync'),
              ),
            ),
            const SizedBox(height: 16),
          ],
          SectionTitle(l10n.t('security')),
          const _SecurityCard(),
          const SizedBox(height: 16),
          SectionTitle(l10n.t('backupStatus')),
          const _BackupStatusCard(),
          const SizedBox(height: 16),
          SectionTitle(l10n.t('language')),
          Card(
            child: Column(
              children: [
                RadioListTile<String>(
                  value: 'ar',
                  groupValue: session.localeCode,
                  onChanged: (value) => session.setLocaleCode(value ?? 'ar'),
                  title: const Text('العربية'),
                ),
                RadioListTile<String>(
                  value: 'en',
                  groupValue: session.localeCode,
                  onChanged: (value) => session.setLocaleCode(value ?? 'en'),
                  title: const Text('English'),
                ),
              ],
            ),
          ),
          SectionTitle(l10n.t('theme')),
          Card(
            child: Column(
              children: [
                for (final mode in ThemeMode.values)
                  RadioListTile<ThemeMode>(
                    value: mode,
                    groupValue: session.themeMode,
                    onChanged: (value) =>
                        session.setThemeMode(value ?? ThemeMode.system),
                    title: Text(
                      l10n.t(
                        'theme${mode.name[0].toUpperCase()}${mode.name.substring(1)}',
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SectionTitle(l10n.t('deviceId')),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InfoRow(l10n.t('roleLabel'), role.name),
                  InfoRow(
                    l10n.t('deviceId'),
                    ref.watch(deviceIdProvider) ?? '-',
                  ),
                  InfoRow(l10n.t('version'), '0.1.0'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => _changeDeviceRole(context, ref),
            icon: const Icon(Icons.swap_horiz),
            label: Text(l10n.t('changeRole')),
          ),
        ],
      ),
    );
  }
}

class _SecurityCard extends ConsumerStatefulWidget {
  const _SecurityCard();

  @override
  ConsumerState<_SecurityCard> createState() => _SecurityCardState();
}

class _SecurityCardState extends ConsumerState<_SecurityCard> {
  Future<void> _editPin() async {
    final l10n = AppLocalizations.of(context);
    final session = AppSessionScope.of(context);
    final auth = ref.read(authControllerProvider);
    final current = TextEditingController();
    final next = TextEditingController();
    String? error;
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(auth.configured ? l10n.t('changePin') : l10n.t('setPin')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (auth.configured) ...[
                TextField(
                  controller: current,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: l10n.t('enterPin')),
                ),
                const SizedBox(height: 8),
              ],
              TextField(
                controller: next,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 8,
                decoration: InputDecoration(
                  labelText: l10n.t('setPin'),
                  helperText: l10n.t('pinDigitsHint'),
                  counterText: '',
                  errorText: error,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.t('cancel')),
            ),
            FilledButton(
              onPressed: () async {
                if (auth.configured) {
                  final ok = await auth.unlock(current.text);
                  if (!ok) {
                    setDialogState(() => error = l10n.t('wrongPin'));
                    return;
                  }
                }
                if (!RegExp(r"^\d{4,8}$").hasMatch(next.text)) {
                  setDialogState(() => error = l10n.t('pinDigitsHint'));
                  return;
                }
                if (context.mounted) Navigator.pop(context, true);
              },
              child: Text(l10n.t('save')),
            ),
          ],
        ),
      ),
    );
    if (saved != true) return;
    await auth.setPin(next.text);
    // On an admin device this PIN is also the fleet admin PIN: it is what
    // unlocks a role change on any device of the fleet.
    if (session.role == AppRole.admin) {
      await ref.read(roleLockServiceProvider).recordAdminPin(next.text);
    }
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.t('pinSaved'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final auth = ref.watch(authControllerProvider);
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.pin_outlined),
            title: Text(
              auth.configured ? l10n.t('changePin') : l10n.t('setPin'),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: _editPin,
          ),
          if (auth.configured) ...[
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.lock_outline),
              title: Text(l10n.t('lockNow')),
              onTap: auth.lock,
            ),
          ],
        ],
      ),
    );
  }
}

/// Backup reminder, and the staged restore that is waiting for a restart.
class _BackupStatusCard extends ConsumerStatefulWidget {
  const _BackupStatusCard();

  @override
  ConsumerState<_BackupStatusCard> createState() => _BackupStatusCardState();
}

class _BackupStatusCardState extends ConsumerState<_BackupStatusCard> {
  PendingRestore? _pending;
  Duration? _sinceLastBackup;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final manager = await ref.read(pendingRestoreManagerProvider.future);
      final schedule = await ref.read(backupScheduleProvider.future);
      final pending = await manager.pending();
      final since = await schedule.sinceLastBackup();
      if (!mounted) return;
      setState(() {
        _pending = pending;
        _sinceLastBackup = since;
      });
    } catch (_) {
      // Nothing to show is better than a broken settings screen.
    }
  }

  Future<void> _backupNow() async {
    final l10n = AppLocalizations.of(context);
    setState(() => _working = true);
    try {
      final service = await ref.read(autoBackupServiceProvider.future);
      await service.runNow();
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l10n.t('backupDoneNow'))));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l10n.t('errorGeneric'))));
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _cancelRestore() async {
    final l10n = AppLocalizations.of(context);
    setState(() => _working = true);
    try {
      final manager = await ref.read(pendingRestoreManagerProvider.future);
      await manager.discard();
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l10n.t('restoreCancelled'))));
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  String _lastBackupLine(AppLocalizations l10n) {
    final since = _sinceLastBackup;
    if (since == null) return l10n.t('backupNeverDone');
    final days = since.inDays;
    if (days < 1) return l10n.t('backupToday');
    return l10n.t('backupAgeDays').replaceAll('{days}', '$days');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final pending = _pending;
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.save_outlined),
            title: Text(_lastBackupLine(l10n)),
            subtitle: Text(
              l10n.t('autoBackupNote'),
              style: const TextStyle(fontSize: 11),
            ),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.backup_outlined),
            title: Text(l10n.t('backupNow')),
            trailing: _working
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : null,
            onTap: _working ? null : _backupNow,
          ),
          if (pending != null) ...[
            const Divider(height: 1),
            ListTile(
              leading: Icon(Icons.restore, color: theme.colorScheme.primary),
              title: Text(l10n.t('pendingRestore')),
              subtitle: Text(
                l10n.t('pendingRestoreBody'),
                style: const TextStyle(fontSize: 11),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.close),
              title: Text(l10n.t('cancelRestore')),
              onTap: _working ? null : _cancelRestore,
            ),
          ],
        ],
      ),
    );
  }
}

/// Changing the device role needs the fleet admin's PIN. A driver cannot switch
/// their own device to admin.
Future<void> _changeDeviceRole(BuildContext context, WidgetRef ref) async {
  final l10n = AppLocalizations.of(context);
  final session = AppSessionScope.of(context);
  final lock = ref.read(roleLockServiceProvider);
  final auth = ref.read(authControllerProvider);
  var target = session.role == AppRole.admin ? AppRole.driver : AppRole.admin;
  final pin = TextEditingController();
  String? error;

  final changed = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: Text(l10n.t('changeRole')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.t('changeRoleHelp'),
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 12),
            SegmentedButton<AppRole>(
              segments: [
                ButtonSegment(
                  value: AppRole.admin,
                  label: Text(l10n.t('roleAdmin')),
                ),
                ButtonSegment(
                  value: AppRole.driver,
                  label: Text(l10n.t('roleDriver')),
                ),
              ],
              selected: {target},
              onSelectionChanged: (selection) =>
                  setDialogState(() => target = selection.first),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: pin,
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: 8,
              decoration: InputDecoration(
                labelText: l10n.t('adminPin'),
                counterText: '',
                errorText: error,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.t('cancel')),
          ),
          FilledButton(
            onPressed: () async {
              final entered = pin.text;
              try {
                if (!await lock.hasAdminPin()) {
                  // The admin device turns its own app PIN into the fleet PIN.
                  if (session.role != AppRole.admin ||
                      !await auth.unlock(entered)) {
                    setDialogState(() => error = l10n.t('adminPinMissing'));
                    return;
                  }
                  await lock.recordAdminPin(entered);
                }
                await session.changeRole(target, adminPin: entered);
                if (context.mounted) Navigator.pop(context, true);
              } on WrongAdminPinException {
                setDialogState(() => error = l10n.t('wrongAdminPin'));
              } on PinLockedOutException {
                setDialogState(() => error = l10n.t('pinLockedMessage'));
              } catch (_) {
                setDialogState(() => error = l10n.t('errorGeneric'));
              }
            },
            child: Text(l10n.t('save')),
          ),
        ],
      ),
    ),
  );
  if (changed == true && context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(l10n.t('roleChanged'))));
  }
}
