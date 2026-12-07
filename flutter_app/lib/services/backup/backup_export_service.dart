import 'dart:io';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../core/time/clock.dart';
import '../../data/repositories/settings_repository.dart';
import '../../database/app_database.dart';
import 'backup_service.dart';

/// Runs a backup and records it, so the user can see when the last one ran and
/// where it went. The archive itself is produced by [BackupService].
class BackupExportService {
  BackupExportService({
    required this.service,
    required this.db,
    required this.clock,
    required this.databaseFile,
    required this.attachmentsDirectory,
    required this.databaseKey,
    required this.settings,
  });

  final BackupService service;
  final AppDatabase db;
  final Clock clock;
  final File databaseFile;
  final Directory attachmentsDirectory;
  final String databaseKey;
  final SettingsRepository settings;

  Future<BackupResult> export({
    required String passphrase,
    required Directory outputDirectory,
  }) async {
    // The database runs in WAL mode, so recent commits sit in the -wal file.
    // Fold them into the main file before it is copied, or the backup quietly
    // misses the newest data.
    try {
      await db.customStatement('PRAGMA wal_checkpoint(TRUNCATE)');
    } catch (_) {
      // An in-memory test database has nothing to checkpoint.
    }
    final result = await service.createBackup(
      databaseFile: databaseFile,
      attachmentsDirectory: attachmentsDirectory,
      outputDirectory: outputDirectory,
      passphrase: passphrase,
      databaseKey: databaseKey,
    );
    final now = clock.nowEpochMillis();
    await db
        .into(db.backupHistory)
        .insert(
          BackupHistoryCompanion.insert(
            id: const Uuid().v4(),
            filePath: result.file.path,
            createdAt: now,
            sizeBytes: result.byteSize,
            sha256: result.sha256,
            schemaVersion: 1,
            status: 'completed',
            note: Value('${result.fileCount} files'),
          ),
        );
    await settings.set(
      SettingsKeys.lastBackupAt,
      DateTime.fromMillisecondsSinceEpoch(now, isUtc: true).toIso8601String(),
    );
    return result;
  }

  Stream<List<BackupHistoryData>> watchHistory() =>
      (db.select(db.backupHistory)
            ..orderBy([
              (t) => OrderingTerm(
                expression: t.createdAt,
                mode: OrderingMode.desc,
              ),
            ])
            ..limit(20))
          .watch();
}
