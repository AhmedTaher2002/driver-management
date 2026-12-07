import 'dart:io';

import 'package:fleet_system/core/time/clock.dart';
import 'package:fleet_system/services/backup/pending_restore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory root;
  late Directory support;
  late File liveDb;
  late Directory liveAttachments;
  late PendingRestoreManager manager;
  late File stagedDb;
  late Directory stagedAttachments;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('fleet-pending-restore');
    support = Directory(p.join(root.path, 'support'));
    liveDb = File(p.join(support.path, 'fleet.db'));
    await liveDb.parent.create(recursive: true);
    await liveDb.writeAsBytes([1, 1, 1, 1], flush: true);
    liveAttachments = Directory(p.join(support.path, 'attachments'));
    await liveAttachments.create(recursive: true);
    File(p.join(liveAttachments.path, 'old.jpg')).writeAsBytesSync([9]);

    stagedDb = File(p.join(root.path, 'stage', 'restored-app.db'));
    await stagedDb.parent.create(recursive: true);
    await stagedDb.writeAsBytes([2, 2, 2, 2], flush: true);
    stagedAttachments = Directory(p.join(root.path, 'stage', 'attachments'));
    await stagedAttachments.create(recursive: true);
    File(p.join(stagedAttachments.path, 'new.jpg')).writeAsBytesSync([7]);

    manager = PendingRestoreManager(
      supportDirectory: support,
      liveDatabase: liveDb,
      liveAttachmentsDirectory: liveAttachments,
      clock: FixedClock(DateTime.utc(2026, 12, 5, 12)),
    );
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  Future<PendingRestore> stage() => manager.stage(
    stagedDatabase: stagedDb,
    stagedAttachments: stagedAttachments,
    sourceLabel: 'fleet-backup-test.fsbk',
    fileCount: 3,
    totalBytes: 4096,
  );

  test(
    'staging leaves the data in use alone and keeps a safety copy',
    () async {
      final pending = await stage();

      expect(pending.sourceLabel, 'fleet-backup-test.fsbk');
      expect(pending.fileCount, 3);
      expect(pending.safetyCopyPath, isNotNull);
      expect(await liveDb.readAsBytes(), [1, 1, 1, 1]);
      expect(await File(pending.safetyCopyPath!).readAsBytes(), [
        1,
        1,
        1,
        1,
      ], reason: 'the safety copy must match the data that was live');
      expect(await manager.pending(), isNotNull);
    },
  );

  test('the staged restore replaces the data on the next start', () async {
    await stage();

    final applied = await manager.applyIfPending();

    expect(applied, isNotNull);
    expect(await liveDb.readAsBytes(), [2, 2, 2, 2]);
    expect(await File(p.join(liveAttachments.path, 'new.jpg')).readAsBytes(), [
      7,
    ]);
    expect(
      File(p.join(liveAttachments.path, 'old.jpg')).existsSync(),
      isFalse,
      reason: 'the restored attachments replace the old folder',
    );
    expect(await File(applied!.replacedCopyPath).readAsBytes(), [
      1,
      1,
      1,
      1,
    ], reason: 'the replaced database is kept so the swap can be undone');
    expect(await manager.pending(), isNull);
    expect(await manager.lastAppliedFile.exists(), isTrue);
  });

  test('a stale write-ahead log does not survive the swap', () async {
    final wal = File('${liveDb.path}-wal')..writeAsBytesSync([3, 3]);
    await stage();

    await manager.applyIfPending();

    expect(wal.existsSync(), isFalse);
  });

  test('nothing happens when no restore is staged', () async {
    expect(await manager.applyIfPending(), isNull);
    expect(await liveDb.readAsBytes(), [1, 1, 1, 1]);
  });

  test('discarding a staged restore leaves the data in use', () async {
    await stage();

    await manager.discard();

    expect(await manager.pending(), isNull);
    expect(await liveDb.readAsBytes(), [1, 1, 1, 1]);
    expect(await manager.applyIfPending(), isNull);
  });
}
