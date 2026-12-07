import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fleet_system/services/backup/backup_restore_service.dart';
import 'package:fleet_system/services/backup/backup_service.dart';

void main() {
  late Directory root;
  late BackupService service;
  late BackupRestoreService restore;
  late List<int> databaseBytes;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('fleet-restore');
    service = BackupService(iterations: 1000);
    restore = BackupRestoreService(
      service: service,
      stagingRoot: Directory('${root.path}/staging'),
    );
    databaseBytes = List<int>.generate(4096, (index) => index % 251);
    File('${root.path}/fleet.db').writeAsBytesSync(databaseBytes);
    final photos = Directory('${root.path}/attachments/trip/trip-1')
      ..createSync(recursive: true);
    File('${photos.path}/meter.jpg').writeAsBytesSync([9, 8, 7, 6, 5]);
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  Future<BackupResult> makeBackup() async {
    final out = Directory('${root.path}/out')..createSync(recursive: true);
    return service.createBackup(
      databaseFile: File('${root.path}/fleet.db'),
      attachmentsDirectory: Directory('${root.path}/attachments'),
      outputDirectory: out,
      passphrase: 'strong-passphrase',
      databaseKey: 'a' * 64,
    );
  }

  test('inspect reports what is inside without writing anything', () async {
    final backup = await makeBackup();

    final manifest = await restore.inspect(
      backupFile: backup.file,
      passphrase: 'strong-passphrase',
    );

    expect(manifest.isCompatible, isTrue);
    expect(manifest.fileCount, backup.fileCount);
    expect(manifest.totalBytes, greaterThan(0));
    expect(manifest.attachmentPaths, contains('trip/trip-1/meter.jpg'));
    expect(manifest.databaseKey, 'a' * 64);
    expect(await Directory('${root.path}/staging').exists(), isFalse);
  });

  test('a wrong passphrase is refused before anything is written', () async {
    final backup = await makeBackup();

    await expectLater(
      restore.inspect(backupFile: backup.file, passphrase: 'wrong-passphrase'),
      throwsA(isA<BackupException>()),
    );
    expect(await Directory('${root.path}/staging').exists(), isFalse);
  });

  test(
    'restore stages a verified copy of the database and the photos',
    () async {
      final backup = await makeBackup();

      final result = await restore.restore(
        backupFile: backup.file,
        passphrase: 'strong-passphrase',
      );

      expect(await result.databaseFile.exists(), isTrue);
      expect(await result.databaseFile.readAsBytes(), databaseBytes);
      final photo = File(
        '${result.directory.path}/attachments/trip/trip-1/meter.jpg',
      );
      expect(await photo.exists(), isTrue);
      expect(await photo.readAsBytes(), [9, 8, 7, 6, 5]);
      // The live database is untouched: the restore only wrote into staging.
      expect(await File('${root.path}/fleet.db').readAsBytes(), databaseBytes);
      expect(
        result.directory.path,
        startsWith('${root.path}/staging/restore-'),
      );
    },
  );
}
