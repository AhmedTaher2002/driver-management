import 'dart:io';

import 'package:fleet_system/core/time/clock.dart';
import 'package:fleet_system/data/repositories/settings_repository.dart';
import 'package:fleet_system/database/app_database.dart';
import 'package:fleet_system/services/backup/auto_backup.dart';
import 'package:fleet_system/services/backup/backup_export_service.dart';
import 'package:fleet_system/services/backup/backup_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late Directory root;
  late SettingsRepository settings;
  late FixedClock clock;
  late BackupSchedule schedule;
  late AutoBackupService auto;
  late Directory backupDirectory;

  setUp(() async {
    db = await openTestDatabase();
    root = await Directory.systemTemp.createTemp('fleet-auto-backup');
    clock = FixedClock(DateTime.utc(2026, 12, 5, 12));
    settings = SettingsRepository(
      db: db,
      clock: clock,
      deviceId: 'device-test',
    );
    final databaseFile = File('${root.path}/fleet.db')
      ..writeAsBytesSync(List<int>.generate(512, (i) => i % 251));
    final attachments = Directory('${root.path}/attachments')
      ..createSync(recursive: true);
    backupDirectory = Directory('${root.path}/auto');
    schedule = BackupSchedule(settings: settings, clock: clock);
    auto = AutoBackupService(
      export: BackupExportService(
        service: BackupService(iterations: 1000),
        db: db,
        clock: clock,
        databaseFile: databaseFile,
        attachmentsDirectory: attachments,
        databaseKey: 'a' * 64,
        settings: settings,
      ),
      schedule: schedule,
      backupDirectory: backupDirectory,
      keyStore: InMemoryBackupKeyStore(),
      keep: 3,
    );
  });

  tearDown(() async {
    await db.close();
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('a backup is due when none has ever run', () async {
    expect(await schedule.sinceLastBackup(), isNull);
    expect(await schedule.isDue(), isTrue);
  });

  test('a backup is due again only after the interval', () async {
    await settings.set(
      SettingsKeys.lastBackupAt,
      clock.nowUtc().subtract(const Duration(days: 2)).toIso8601String(),
    );
    expect(await schedule.isDue(), isFalse);

    clock.advance(const Duration(days: 6));
    expect(await schedule.isDue(), isTrue);
  });

  test('runIfDue writes one archive and then stays quiet', () async {
    final first = await auto.runIfDue();
    expect(first, isNotNull);
    expect(await first!.file.exists(), isTrue);
    expect(await settings.get(SettingsKeys.lastBackupAt), isNotNull);

    final second = await auto.runIfDue();
    expect(second, isNull, reason: 'a fresh backup is not due again');
  });

  test('older automatic backups are pruned, the newest stay', () async {
    await backupDirectory.create(recursive: true);
    for (var i = 0; i < 6; i++) {
      File(p.join(backupDirectory.path, 'fleet-backup-2026-01-0${i + 1}.fsbk'))
          .writeAsBytesSync([i]);
    }

    await auto.runNow();

    final files = await backupDirectory
        .list()
        .where((entity) => entity is File)
        .cast<File>()
        .toList();
    expect(files, hasLength(3));
    expect(
      files.any((file) => p.basename(file.path).contains('2026-01-01')),
      isFalse,
    );
  });

  test('the automatic passphrase is created once and reused', () async {
    final store = InMemoryBackupKeyStore();
    final first = await store.ensurePassphrase();
    final second = await store.ensurePassphrase();
    expect(first, hasLength(48));
    expect(second, first);
  });
}
