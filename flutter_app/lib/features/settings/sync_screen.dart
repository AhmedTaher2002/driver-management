import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets.dart';
import '../../data/repositories/settings_repository.dart';
import '../../database/app_database.dart';
import '../../domain/enums.dart';
import '../../l10n/app_localizations.dart';
import '../../services/p2p/transport/lan_signaling.dart';
import '../../services/p2p/transport/sync_session.dart';
import '../../services/server_sync/server_sync_api.dart';
import 'server_sync_status_line.dart';

class SyncScreen extends ConsumerStatefulWidget {
  const SyncScreen({super.key});

  @override
  ConsumerState<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends ConsumerState<SyncScreen> {
  final Map<String, SignalingPeer> _peers = {};
  StreamSubscription<SignalingPeer>? _subscription;
  String? _status;
  String? _error;
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _startDiscovery());
  }

  Future<void> _startDiscovery() async {
    final l10n = AppLocalizations.of(context);
    final coordinator = ref.read(syncCoordinatorProvider);
    _subscription = coordinator.peers.listen((peer) {
      if (!mounted) return;
      setState(() => _peers[peer.deviceId] = peer);
    });
    try {
      await coordinator.start();
      if (mounted) setState(() => _error = null);
    } catch (error) {
      if (mounted) setState(() => _error = l10n.t('errorGeneric'));
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    ref.read(syncCoordinatorProvider).stop();
    super.dispose();
  }

  Future<void> _sync(SignalingPeer peer) async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _syncing = true;
      _status = null;
      _error = null;
    });
    try {
      final report = await ref.read(syncCoordinatorProvider).syncWith(peer);
      if (mounted) {
        setState(() => _status = _describe(report, l10n));
      }
    } catch (error) {
      if (mounted) setState(() => _error = l10n.t('errorGeneric'));
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  String _describe(SyncSessionReport report, AppLocalizations l10n) =>
      '${l10n.t('syncSent')}: ${report.sent} · ${l10n.t('syncReceived')}: ${report.received} · '
      '${l10n.t('syncApplied')}: ${report.applied} · ${l10n.t('syncAcknowledged')}: ${report.acknowledged}';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final db = ref.watch(databaseProvider);
    return ScreenScaffold(
      title: l10n.t('syncCenter'),
      role: AppRole.admin,
      currentPath: '/admin/sync',
      child: StreamBuilder<List<SyncOutboxData>>(
        stream: db.select(db.syncOutbox).watch(),
        builder: (context, outboxSnapshot) {
          final pending = (outboxSnapshot.data ?? const <SyncOutboxData>[])
              .where((row) => row.status == SyncOperationStatus.pending)
              .length;
          return StreamBuilder<List<TrustedDevice>>(
            stream: db.select(db.trustedDevices).watch(),
            builder: (context, deviceSnapshot) {
              final devices = deviceSnapshot.data ?? const <TrustedDevice>[];
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const _ServerSyncCard(),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: StatTile(
                          label: l10n.t('pendingOperations'),
                          value: '$pending',
                          icon: Icons.cloud_upload_outlined,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: StatTile(
                          label: l10n.t('pairedDevices'),
                          value: '${devices.length}',
                          icon: Icons.devices_other,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Card(
                    color: Theme.of(context).colorScheme.errorContainer
                        .withValues(alpha: 0.35),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(
                        l10n.t('syncUnverifiedNote'),
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                  SectionTitle(l10n.t('nearbyDevices')),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  if (_peers.isEmpty)
                    EmptyState(
                      message: l10n.t('noNearbyDevices'),
                      icon: Icons.wifi_tethering_off,
                    )
                  else
                    for (final peer in _peers.values)
                      Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: const Icon(Icons.phone_android),
                          title: Text(
                            peer.displayName.isEmpty
                                ? peer.deviceId
                                : peer.displayName,
                          ),
                          subtitle: Text('${peer.address.address}'),
                          trailing: FilledButton(
                            onPressed: _syncing ? null : () => _sync(peer),
                            child: Text(_syncing ? '…' : l10n.t('syncNow')),
                          ),
                        ),
                      ),
                  if (_status != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        _status!,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  SectionTitle(l10n.t('pairedDevices')),
                  if (devices.isEmpty)
                    EmptyState(
                      message: l10n.t('noPairedDevices'),
                      icon: Icons.phonelink_lock,
                    )
                  else
                    for (final device in devices)
                      Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          title: Text(device.displayName),
                          subtitle: Text(
                            '${device.role.name} - ${formatDate(DateTime.fromMillisecondsSinceEpoch(device.pairedAt, isUtc: true))}',
                          ),
                        ),
                      ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}


/// Points this device at the server replica, and shows where the last run got
/// to. Saving a new address or token restarts the background job.
class _ServerSyncCard extends ConsumerStatefulWidget {
  const _ServerSyncCard();

  @override
  ConsumerState<_ServerSyncCard> createState() => _ServerSyncCardState();
}

class _ServerSyncCardState extends ConsumerState<_ServerSyncCard> {
  final _address = TextEditingController();
  final _token = TextEditingController();
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  bool _loaded = false;
  bool _saving = false;
  bool _loggingIn = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final settings = ref.read(settingsRepositoryProvider);
    final address = await settings.get(SettingsKeys.serverSyncBaseUrl) ?? '';
    final token = await settings.get(SettingsKeys.serverSyncToken) ?? '';
    if (!mounted) return;
    setState(() {
      _address.text = address;
      _token.text = token;
      _loaded = true;
    });
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    setState(() => _saving = true);
    final settings = ref.read(settingsRepositoryProvider);
    await settings.set(SettingsKeys.serverSyncBaseUrl, _address.text.trim());
    await settings.set(SettingsKeys.serverSyncToken, _token.text.trim());
    if (!mounted) return;
    ref.invalidate(serverSyncConfigProvider);
    setState(() => _saving = false);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(l10n.t('serverSave'))));
  }

  /// Signs this device in against the server and keeps only the token.
  Future<void> _login() async {
    final l10n = AppLocalizations.of(context);
    final baseUrl = _address.text.trim();
    if (baseUrl.isEmpty) return;
    setState(() => _loggingIn = true);
    try {
      final body = await ServerSyncApi.login(
        baseUrl: baseUrl,
        identifier: _identifier.text.trim(),
        password: _password.text,
      );
      final token = (body['token'] as String?)?.trim() ?? '';
      if (token.isEmpty) {
        throw ServerSyncException('the server sent no token');
      }
      final settings = ref.read(settingsRepositoryProvider);
      await settings.set(SettingsKeys.serverSyncBaseUrl, baseUrl);
      await settings.set(SettingsKeys.serverSyncToken, token);
      if (!mounted) return;
      _token.text = token;
      _password.clear();
      ref.invalidate(serverSyncConfigProvider);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.t('serverLoginOk'))));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${l10n.t('serverLoginFailed')}: $error')),
      );
    } finally {
      if (mounted) setState(() => _loggingIn = false);
    }
  }

  @override
  void dispose() {
    _address.dispose();
    _token.dispose();
    _identifier.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final controller = ref.watch(serverSyncControllerProvider);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionTitle(l10n.t('serverSection')),
            ServerSyncStatusLine(controller: controller),
            const SizedBox(height: 12),
            if (_loaded) ...[
              TextField(
                controller: _address,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  labelText: l10n.t('serverAddress'),
                  hintText: 'https://fleet-api.example.workers.dev',
                ),
              ),
              const SizedBox(height: 14),
              Text(
                l10n.t('serverLoginTitle'),
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _identifier,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: l10n.t('serverIdentifier'),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _password,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: l10n.t('serverPassword'),
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutlinedButton(
                  onPressed: _loggingIn ? null : _login,
                  child: Text(l10n.t('serverLogin')),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _token,
                obscureText: true,
                decoration: InputDecoration(labelText: l10n.t('serverToken')),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: Text(l10n.t('serverSave')),
                  ),
                  const SizedBox(width: 10),
                  if (controller != null)
                    TextButton(
                      onPressed: controller.syncing
                          ? null
                          : () => controller.runNow(),
                      child: Text(l10n.t('syncNow')),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
