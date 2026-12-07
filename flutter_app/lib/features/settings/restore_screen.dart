import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../app/providers.dart';
import '../../app/widgets.dart';
import '../../domain/enums.dart';
import '../../l10n/app_localizations.dart';
import '../../services/backup/backup_service.dart';

/// Restores a backup the user already has on the device.
///
/// Two steps on purpose: the archive is opened and every file hash is checked
/// first, and only then does the user confirm. The restore writes into its own
/// folder, so a wrong file or a wrong passphrase cannot touch the data in use.
class RestoreScreen extends ConsumerStatefulWidget {
  const RestoreScreen({super.key});

  @override
  ConsumerState<RestoreScreen> createState() => _RestoreScreenState();
}

class _RestoreScreenState extends ConsumerState<RestoreScreen> {
  final _passphrase = TextEditingController();
  File? _file;
  BackupManifest? _manifest;
  String? _error;
  String? _result;
  bool _working = false;

  @override
  void dispose() {
    _passphrase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return ScreenScaffold(
      title: l10n.t('restoreBackup'),
      role: AppRole.admin,
      currentPath: '/admin/restore',
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.t('restoreConfirmBody'),
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.t('restoreStagedNote'),
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _working ? null : _pickFile,
            icon: const Icon(Icons.folder_open_outlined),
            label: Text(
              _file == null
                  ? l10n.t('restorePickFile')
                  : p.basename(_file!.path),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _passphrase,
            obscureText: true,
            enabled: !_working,
            decoration: InputDecoration(
              labelText: l10n.t('restorePassphrase'),
              helperText: l10n.t('passphraseHint'),
            ),
            onChanged: (_) {
              if (_manifest != null) setState(() => _manifest = null);
            },
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _working || _file == null ? null : _inspect,
            icon: const Icon(Icons.lock_open_outlined),
            label: Text(_working ? l10n.t('loading') : l10n.t('restoreOpen')),
          ),
          if (_manifest != null) ...[
            const SizedBox(height: 12),
            _ManifestCard(manifest: _manifest!),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _working ? null : _restore,
              icon: const Icon(Icons.restore),
              label: Text(l10n.t('restoreBackup')),
            ),
          ],
          if (_result != null) ...[
            const SizedBox(height: 12),
            Card(
              color: theme.colorScheme.primaryContainer.withValues(alpha: 0.4),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(_result!, style: const TextStyle(fontSize: 12)),
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: TextStyle(fontSize: 12, color: theme.colorScheme.error),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _pickFile() async {
    final l10n = AppLocalizations.of(context);
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['fsbk'],
      );
      final path = picked.isEmpty ? null : picked.first.path;
      if (path == null) return;
      setState(() {
        _file = File(path);
        _manifest = null;
        _result = null;
        _error = null;
      });
    } catch (_) {
      if (mounted) setState(() => _error = l10n.t('errorGeneric'));
    }
  }

  Future<void> _inspect() async {
    final l10n = AppLocalizations.of(context);
    final passphrase = _passphrase.text;
    if (passphrase.length < 8) {
      setState(() => _error = l10n.t('passphraseHint'));
      return;
    }
    setState(() {
      _working = true;
      _error = null;
      _result = null;
    });
    try {
      final service = await ref.read(backupRestoreServiceProvider.future);
      final manifest = await service.inspect(
        backupFile: _file!,
        passphrase: passphrase,
      );
      if (!mounted) return;
      setState(() {
        _manifest = manifest;
        if (!manifest.isCompatible) _error = l10n.t('restoreIncompatible');
      });
    } on BackupException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = l10n.t('errorGeneric'));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _restore() async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.t('restoreConfirmTitle')),
        content: Text(l10n.t('restoreConfirmBody')),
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

    setState(() {
      _working = true;
      _error = null;
      _result = null;
    });
    try {
      final service = await ref.read(backupRestoreServiceProvider.future);
      final result = await service.restore(
        backupFile: _file!,
        passphrase: _passphrase.text,
      );
      // Staged, not swapped: the database in use cannot be replaced while it
      // is open. A copy of the current data is taken first, and the swap runs
      // the next time the app starts.
      final manager = await ref.read(pendingRestoreManagerProvider.future);
      final pending = await manager.stage(
        stagedDatabase: result.databaseFile,
        stagedAttachments: result.attachmentsDirectory,
        sourceLabel: p.basename(_file!.path),
        fileCount: result.manifest.fileCount,
        totalBytes: result.manifest.totalBytes,
      );
      // The pending folder now holds its own copy of the verified files.
      try {
        await result.directory.delete(recursive: true);
      } catch (_) {
        // Leftover staging files are harmless.
      }
      if (!mounted) return;
      setState(() {
        _result =
            '${l10n.t('restoreDone')}\n'
            '${pending.fileCount} ${l10n.t('backupFiles')} · '
            '${(pending.totalBytes / 1024).toStringAsFixed(0)} KB\n\n'
            '${l10n.t('restoreWillApply')}';
      });
    } on BackupException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = l10n.t('errorGeneric'));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }
}

class _ManifestCard extends StatelessWidget {
  const _ManifestCard({required this.manifest});

  final BackupManifest manifest;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final created = manifest.createdAt;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.t('restoreManifest'), style: theme.textTheme.titleSmall),
            const SizedBox(height: 6),
            Text(
              created == null ? '—' : formatDate(created.toLocal()),
              style: const TextStyle(fontSize: 12),
            ),
            Text(
              '${manifest.fileCount} ${l10n.t('backupFiles')} · '
              '${(manifest.totalBytes / 1024).toStringAsFixed(0)} KB',
              style: const TextStyle(fontSize: 12),
            ),
            Text(
              '${manifest.attachmentPaths.length} attachments',
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
