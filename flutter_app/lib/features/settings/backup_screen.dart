import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../app/providers.dart';
import '../../app/widgets.dart';
import '../../database/app_database.dart';
import '../../domain/enums.dart';
import '../../l10n/app_localizations.dart';
import '../../services/backup/backup_service.dart';
import 'restore_screen.dart';

class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  bool _working = false;
  String? _result;
  String? _error;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final history = ref.watch(backupExportServiceProvider).asData?.value;
    return ScreenScaffold(
      title: l10n.t('createBackup'),
      role: AppRole.admin,
      currentPath: '/admin/backup',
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
                    l10n.t('noBackupWarning'),
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.t('backupEncryptionNote'),
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _working ? null : _create,
            icon: const Icon(Icons.lock_outline),
            label: Text(_working ? l10n.t('loading') : l10n.t('createBackup')),
          ),
          if (_result != null) ...[
            const SizedBox(height: 12),
            Card(
              color: Theme.of(context).colorScheme.primaryContainer
                  .withValues(alpha: 0.4),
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
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ],
          SectionTitle(l10n.t('backupHistory')),
          if (history == null)
            const LinearProgressIndicator()
          else
            StreamBuilder<List<BackupHistoryData>>(
              stream: history.watchHistory(),
              builder: (context, snapshot) {
                final rows = snapshot.data ?? const <BackupHistoryData>[];
                if (rows.isEmpty) {
                  return EmptyState(
                    message: l10n.t('noBackups'),
                    icon: Icons.inventory_2_outlined,
                  );
                }
                return Column(
                  children: [
                    for (final row in rows)
                      Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: const Icon(Icons.archive_outlined),
                          title: Text(p.basename(row.filePath)),
                          subtitle: Text(
                            '${formatDate(DateTime.fromMillisecondsSinceEpoch(row.createdAt, isUtc: true))} · '
                            '${(row.sizeBytes / 1024).toStringAsFixed(0)} KB · ${row.sha256.substring(0, 12)}…',
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (context) => const RestoreScreen(),
              ),
            ),
            icon: const Icon(Icons.settings_backup_restore),
            label: Text(l10n.t('restoreBackup')),
          ),
        ],
      ),
    );
  }

  Future<void> _create() async {
    final l10n = AppLocalizations.of(context);
    final passphrase = await _askPassphrase(l10n);
    if (passphrase == null) return;

    Directory? destination;
    try {
      final picked = await FilePicker.getDirectoryPath();
      if (picked != null && picked.isNotEmpty) destination = Directory(picked);
    } catch (_) {
      // Directory picking is not available on every platform; fall back to the
      // app's own documents folder, which the user can still copy out.
    }
    destination ??= Directory(
      p.join((await getApplicationDocumentsDirectory()).path, 'backups'),
    );
    if (!await destination.exists()) {
      await destination.create(recursive: true);
    }

    setState(() {
      _working = true;
      _error = null;
      _result = null;
    });
    try {
      final service = await ref.read(backupExportServiceProvider.future);
      final result = await service.export(
        passphrase: passphrase,
        outputDirectory: destination,
      );
      if (!mounted) return;
      setState(() {
        _result =
            '${l10n.t('backupSaved')}\n${result.file.path}\n'
            '${(result.byteSize / 1024).toStringAsFixed(0)} KB · ${result.fileCount} ${l10n.t('backupFiles')} · '
            'SHA-256 ${result.sha256.substring(0, 16)}…';
      });
    } on BackupException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) setState(() => _error = l10n.t('errorGeneric'));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<String?> _askPassphrase(AppLocalizations l10n) async {
    final first = TextEditingController();
    final second = TextEditingController();
    String? mismatch;
    final result = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(l10n.t('createBackup')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: first,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: l10n.t('passphraseLabel'),
                  helperText: l10n.t('passphraseHint'),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: second,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: l10n.t('passphraseConfirm'),
                  errorText: mismatch,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l10n.t('cancel')),
            ),
            FilledButton(
              onPressed: () {
                if (first.text.length < 8) {
                  setDialogState(() => mismatch = l10n.t('passphraseHint'));
                  return;
                }
                if (first.text != second.text) {
                  setDialogState(() => mismatch = l10n.t('passphraseMismatch'));
                  return;
                }
                Navigator.pop(context, first.text);
              },
              child: Text(l10n.t('continueLabel')),
            ),
          ],
        ),
      ),
    );
    return result;
  }
}
