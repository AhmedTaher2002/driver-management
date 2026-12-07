import 'dart:io';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;

import '../../core/time/clock.dart';
import '../../data/repositories/settings_repository.dart';
import 'backup_export_service.dart';
import 'backup_service.dart';

/// Where the passphrase for automatic backups lives. The keystore in the app,
/// an in-memory map in tests.
abstract class BackupKeyStore {
  /// The passphrase used for automatic backups, created on first use.
  Future<String> ensurePassphrase();
}

class SecureBackupKeyStore implements BackupKeyStore {
  SecureBackupKeyStore([this._storage = const FlutterSecureStorage()]);

  static const key = 'backup.autoPassphrase';

  final FlutterSecureStorage _storage;

  @override
  Future<String> ensurePassphrase() async {
    final existing = await _storage.read(key: key);
    if (existing != null && existing.length >= 16) return existing;
    final created = _randomPassphrase();
    await _storage.write(key: key, value: created);
    return created;
  }
}

class InMemoryBackupKeyStore implements BackupKeyStore {
  String? _passphrase;

  @override
  Future<String> ensurePassphrase() async =>
      _passphrase ??= _randomPassphrase();
}

String _randomPassphrase() {
  final random = Random.secure();
  return List<int>.generate(
    24,
    (_) => random.nextInt(256),
  ).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
}

/// Whether a backup is due, and how long it has been since the last one.
class BackupSchedule {
  BackupSchedule({
    required this.settings,
    required this.clock,
    this.intervalDays = 7,
  });

  final SettingsRepository settings;
  final Clock clock;
  final int intervalDays;

  Future<DateTime?> lastBackupAt() async {
    final raw = await settings.get(SettingsKeys.lastBackupAt);
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toUtc();
  }

  /// Null when no backup has ever run on this device.
  Future<Duration?> sinceLastBackup() async {
    final last = await lastBackupAt();
    if (last == null) return null;
    final elapsed = clock.nowUtc().difference(last);
    return elapsed.isNegative ? Duration.zero : elapsed;
  }

  Future<bool> isDue() async {
    final elapsed = await sinceLastBackup();
    if (elapsed == null) return true;
    return elapsed.inHours >= intervalDays * 24;
  }
}

/// Takes a backup on its own, without the user typing a passphrase, and keeps
/// the newest few. The archive is encrypted with a passphrase kept in the
/// device keystore, so it can be restored from inside the app on this device.
class AutoBackupService {
  AutoBackupService({
    required this.export,
    required this.schedule,
    required this.backupDirectory,
    required this.keyStore,
    this.keep = 5,
  });

  final BackupExportService export;
  final BackupSchedule schedule;
  final Directory backupDirectory;
  final BackupKeyStore keyStore;
  final int keep;

  /// Runs a backup only when one is due. Returns null when nothing ran.
  Future<BackupResult?> runIfDue() async {
    if (!await schedule.isDue()) return null;
    return runNow();
  }

  Future<BackupResult> runNow() async {
    final passphrase = await keyStore.ensurePassphrase();
    await backupDirectory.create(recursive: true);
    final result = await export.export(
      passphrase: passphrase,
      outputDirectory: backupDirectory,
    );
    await _prune();
    return result;
  }

  /// Deletes older automatic backups, newest [keep] stay.
  Future<void> _prune() async {
    if (!await backupDirectory.exists()) return;
    final files =
        await backupDirectory
              .list()
              .where((entity) => entity is File)
              .cast<File>()
              .where(
                (file) => p.basename(file.path).startsWith('fleet-backup-'),
              )
              .toList()
          ..sort((a, b) => b.path.compareTo(a.path));
    for (final file in files.skip(keep)) {
      try {
        await file.delete();
      } catch (_) {
        // A backup we cannot delete is not worth failing the backup over.
      }
    }
  }
}
