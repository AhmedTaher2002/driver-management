import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:fleet_system/core/time/clock.dart';
import 'package:fleet_system/data/repositories/attachment_repository.dart';
import 'package:fleet_system/database/app_database.dart';
import 'package:fleet_system/domain/enums.dart';
import 'package:fleet_system/services/attachments/attachment_service.dart';

import '../helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late Directory root;
  late AttachmentService service;

  setUp(() async {
    db = await openTestDatabase();
    root = await Directory.systemTemp.createTemp('fleet-attachments');
    service = AttachmentService(
      repository: AttachmentRepository(
        db: db,
        clock: FixedClock(DateTime.utc(2026, 12, 5)),
        deviceId: 'device-test',
      ),
      root: root,
    );
  });

  tearDown(() async {
    await db.close();
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('copies the file into app storage and records its hash', () async {
    final source = File('${root.path}/receipt.jpg');
    final bytes = List<int>.generate(64, (index) => index);
    await source.writeAsBytes(bytes);

    final attachment = await service.importFile(
      ownerType: AttachmentOwnerType.expense,
      ownerId: 'exp-1',
      kind: AttachmentKind.receipt,
      source: source,
    );

    expect(attachment.localPath, isNot(source.path));
    expect(attachment.mimeType, 'image/jpeg');
    expect(attachment.byteSize, bytes.length);
    expect(attachment.sha256, crypto.sha256.convert(bytes).toString());
    final stored = File(attachment.localPath);
    expect(await stored.exists(), isTrue);
    expect(await stored.readAsBytes(), bytes);

    final listed = await service.repository.listFor(
      AttachmentOwnerType.expense,
      'exp-1',
    );
    expect(listed, hasLength(1));
    expect(listed.single.id, attachment.id);
  });

  test('deleting removes both the row and the stored bytes', () async {
    final source = File('${root.path}/meter.png');
    await source.writeAsBytes([9, 8, 7]);
    final attachment = await service.importFile(
      ownerType: AttachmentOwnerType.trip,
      ownerId: 'trip-1',
      kind: AttachmentKind.fuelMeter,
      source: source,
    );
    final stored = File(attachment.localPath);
    expect(await stored.exists(), isTrue);

    await service.delete(attachment);

    expect(await stored.exists(), isFalse);
    expect(
      await service.repository.listFor(AttachmentOwnerType.trip, 'trip-1'),
      isEmpty,
    );
  });

  test('refuses an empty file', () async {
    final source = File('${root.path}/empty.jpg');
    await source.writeAsBytes([]);
    expect(
      () => service.importFile(
        ownerType: AttachmentOwnerType.expense,
        ownerId: 'exp-1',
        kind: AttachmentKind.receipt,
        source: source,
      ),
      throwsArgumentError,
    );
  });
}
