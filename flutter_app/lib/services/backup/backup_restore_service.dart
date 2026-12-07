import 'dart:io';

import 'backup_service.dart';

/// Outcome of a restore run.
class RestoreResult {
  const RestoreResult({
    required this.manifest,
    required this.directory,
    required this.databaseFile,
    required this.attachmentsDirectory,
  });

  final BackupManifest manifest;

  /// Where the verified files were written. The running app does not switch to
  /// them by itself: the database it has open cannot be swapped underneath it.
  final Directory directory;
  final File databaseFile;
  final Directory attachmentsDirectory;
}

/// Opens a backup file, shows what is inside it, and stages a verified restore.
///
/// The restore never overwrites the live database. It writes the archive's
/// contents into a fresh staging folder, so a half-finished or tampered backup
/// cannot destroy the data the user already has.
class BackupRestoreService {
  BackupRestoreService({required this.service, required this.stagingRoot});

  final BackupService service;
  final Directory stagingRoot;

  Future<BackupManifest> inspect({
    required File backupFile,
    required String passphrase,
  }) => service.inspectBackup(backupFile: backupFile, passphrase: passphrase);

  Future<RestoreResult> restore({
    required File backupFile,
    required String passphrase,
  }) async {
    final stamp = DateTime.now().toUtc().toIso8601String().replaceAll(
      RegExp(r'[:.]'),
      '-',
    );
    final target = Directory('${stagingRoot.path}/restore-$stamp');
    await target.create(recursive: true);
    final manifest = await service.restoreBackup(
      backupFile: backupFile,
      passphrase: passphrase,
      targetDirectory: target,
    );
    if (!manifest.isCompatible) {
      throw BackupException(
        'backup schema ${manifest.schemaVersion} is not supported by this app '
        '(expects ${manifest.currentSchemaVersion})',
      );
    }
    return RestoreResult(
      manifest: manifest,
      directory: target,
      databaseFile: File('${target.path}/restored-app.db'),
      attachmentsDirectory: Directory('${target.path}/attachments'),
    );
  }
}
