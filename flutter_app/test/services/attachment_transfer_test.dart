import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fleet_system/core/time/clock.dart';
import 'package:fleet_system/data/repositories/attachment_repository.dart';
import 'package:fleet_system/database/app_database.dart';
import 'package:fleet_system/domain/enums.dart';
import 'package:fleet_system/services/attachments/attachment_service.dart';
import 'package:fleet_system/services/p2p/sync_engine.dart';
import 'package:fleet_system/services/p2p/transport/attachment_transfer.dart';
import 'package:fleet_system/services/p2p/transport/sync_session.dart';
import 'package:fleet_system/services/p2p/transport/sync_transport.dart';

import '../helpers/test_database.dart';

void main() {
  late AppDatabase dbA;
  late AppDatabase dbB;
  late Directory rootA;
  late Directory rootB;
  late AttachmentService serviceA;
  late AttachmentService serviceB;
  late FixedClock clock;

  setUp(() async {
    clock = FixedClock(DateTime.utc(2026, 12, 5, 12));
    dbA = await openTestDatabase();
    dbB = await openTestDatabase();
    rootA = await Directory.systemTemp.createTemp('fleet-att-a');
    rootB = await Directory.systemTemp.createTemp('fleet-att-b');
    serviceA = AttachmentService(
      repository: AttachmentRepository(
        db: dbA,
        clock: clock,
        deviceId: 'device-a',
      ),
      root: rootA,
    );
    serviceB = AttachmentService(
      repository: AttachmentRepository(
        db: dbB,
        clock: clock,
        deviceId: 'device-b',
      ),
      root: rootB,
    );
  });

  tearDown(() async {
    await dbA.close();
    await dbB.close();
    if (await rootA.exists()) await rootA.delete(recursive: true);
    if (await rootB.exists()) await rootB.delete(recursive: true);
  });

  test(
    'a photo travels to the other device and the outbox flips to transferred',
    () async {
      final source = File('${rootA.path}/meter.jpg');
      final bytes = List<int>.generate(200000, (index) => (index * 7) % 251);
      await source.writeAsBytes(bytes);
      final attachment = await serviceA.importFile(
        ownerType: AttachmentOwnerType.trip,
        ownerId: 'trip-1',
        kind: AttachmentKind.fuelMeter,
        source: source,
      );

      final channel = InMemorySyncChannel.pair();
      final reports = await Future.wait([
        SyncSessionRunner(
          transport: channel.a,
          engine: SyncEngine(db: dbA, clock: clock, deviceId: 'device-a'),
          db: dbA,
          deviceId: 'device-a',
          clock: clock,
          attachments: serviceA,
          idleTimeout: const Duration(seconds: 2),
        ).run(),
        SyncSessionRunner(
          transport: channel.b,
          engine: SyncEngine(db: dbB, clock: clock, deviceId: 'device-b'),
          db: dbB,
          deviceId: 'device-b',
          clock: clock,
          attachments: serviceB,
          idleTimeout: const Duration(seconds: 2),
        ).run(),
      ]);
      await channel.close();

      expect(reports[0].filesSent, 1);
      expect(reports[1].filesReceived, 1);

      final received = await serviceB.repository.listFor(
        AttachmentOwnerType.trip,
        'trip-1',
      );
      expect(received, hasLength(1));
      expect(received.single.sha256, attachment.sha256);
      expect(received.single.byteSize, bytes.length);
      final storedFile = File(received.single.localPath);
      expect(await storedFile.exists(), isTrue);
      expect(await storedFile.readAsBytes(), bytes);

      final outbox = await dbA.select(dbA.syncOutbox).get();
      final attachmentRows = outbox
          .where((row) => row.entityType == 'attachment')
          .toList();
      expect(attachmentRows, hasLength(1));
      final payload =
          jsonDecode(attachmentRows.single.payloadJson) as Map<String, Object?>;
      expect(payload['fileTransferred'], isTrue);
    },
  );

  test('a tampered transfer is rejected before anything is stored', () async {
    final bytes = List<int>.generate(1000, (index) => index % 256);
    final good = await serviceA.importBytes(
      ownerType: AttachmentOwnerType.expense,
      ownerId: 'exp-1',
      kind: AttachmentKind.receipt,
      bytes: bytes,
      extension: '.jpg',
    );

    final receiver = AttachmentReceiver(attachmentService: serviceB);
    await receiver.handle(
      SyncFrame(
        type: SyncFrameType.fileStart,
        sessionId: 's',
        deviceId: 'device-a',
        data: {
          'attachmentId': good.id,
          'ownerType': 'expense',
          'ownerId': 'exp-1',
          'kind': 'receipt',
          'mimeType': 'image/jpeg',
          'byteSize': bytes.length,
          'sha256': 'f' * 64,
          'chunks': 1,
        },
      ),
    );
    await receiver.handle(
      SyncFrame(
        type: SyncFrameType.fileChunk,
        sessionId: 's',
        deviceId: 'device-a',
        data: {
          'attachmentId': good.id,
          'index': 0,
          'bytes': base64Encode(bytes),
        },
      ),
    );

    await expectLater(
      receiver.handle(
        SyncFrame(
          type: SyncFrameType.fileEnd,
          sessionId: 's',
          deviceId: 'device-a',
          data: {'attachmentId': good.id},
        ),
      ),
      throwsA(isA<AttachmentIntegrityException>()),
    );
    expect(
      await serviceB.repository.listFor(AttachmentOwnerType.expense, 'exp-1'),
      isEmpty,
    );
  });
}
