import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fleet_system/core/time/clock.dart';
import 'package:fleet_system/data/repositories/settings_repository.dart';
import 'package:fleet_system/database/app_database.dart';
import 'package:fleet_system/services/backup/backup_export_service.dart';
import 'package:fleet_system/services/backup/backup_service.dart';

import '../helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late Directory root;
  late BackupExportService export;

  setUp(() async {
    db = await openTestDatabase();
    root = await Directory.systemTemp.createTemp('fleet-backup');
    final clock = FixedClock(DateTime.utc(2026, 12, 5, 12));
    final databaseFile = File('${root.path}/fleet.db')
      ..writeAsBytesSync(List<int>.generate(512, (i) => i % 251));
    final attachments = Directory('${root.path}/attachments/trip/trip-1')
      ..createSync(recursive: true);
    File('${attachments.path}/photo.jpg').writeAsBytesSync([1, 2, 3, 4, 5]);
    export = BackupExportService(
      service: BackupService(iterations: 1000),
      db: db,
      clock: clock,
      databaseFile: databaseFile,
      attachmentsDirectory: Directory('${root.path}/attachments'),
      databaseKey: 'a' * 64,
      settings: SettingsRepository(
        db: db,
        clock: clock,
        deviceId: 'device-test',
      ),
    );
  });

  tearDown(() async {
    await db.close();
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('export writes an archive and records it in history', () async {
    final output = Directory('${root.path}/out')..createSync(recursive: true);

    final result = await export.export(
      passphrase: 'strong-passphrase',
      outputDirectory: output,
    );

    expect(await result.file.exists(), isTrue);
    expect(result.byteSize, greaterThan(0));
    expect(result.fileCount, greaterThanOrEqualTo(2));
    expect(result.sha256, hasLength(64));

    final history = await export.watchHistory().first;
    expect(history, hasLength(1));
    expect(history.single.filePath, result.file.path);
    expect(history.single.status, 'completed');

    final settings = SettingsRepository(
      db: db,
      clock: FixedClock(DateTime.utc(2026)),
      deviceId: 'device-test',
    );
    expect(await settings.get(SettingsKeys.lastBackupAt), isNotNull);
  });

  test('a short passphrase is refused', () async {
    final output = Directory('${root.path}/out2')..createSync(recursive: true);
    expect(
      () => export.export(passphrase: 'short', outputDirectory: output),
      throwsA(isA<BackupException>()),
    );
  });
}
