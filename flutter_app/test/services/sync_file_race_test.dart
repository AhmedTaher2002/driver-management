import 'dart:convert';
import 'dart:io';

import 'package:fleet_system/core/time/clock.dart';
import 'package:fleet_system/data/repositories/attachment_repository.dart';
import 'package:fleet_system/database/app_database.dart';
import 'package:fleet_system/domain/enums.dart';
import 'package:fleet_system/services/attachments/attachment_service.dart';
import 'package:fleet_system/services/p2p/sync_engine.dart';
import 'package:fleet_system/services/p2p/transport/sync_session.dart';
import 'package:fleet_system/services/p2p/transport/sync_transport.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_database.dart';

/// A link that delivers every frame late, in order, like a slow connection.
/// Frames arriving slowly used to let the session close mid-transfer.
class _SlowTransport implements SyncTransport {
  _SlowTransport(this._inner, this._perFrame);

  final SyncTransport _inner;
  final Duration _perFrame;

  @override
  Stream<SyncFrame> get incoming => _inner.incoming.asyncExpand(
    (frame) => Stream<SyncFrame>.fromFuture(
      Future<SyncFrame>.delayed(_perFrame, () => frame),
    ),
  );

  @override
  Future<void> send(SyncFrame frame) => _inner.send(frame);

  @override
  Future<void> close() => _inner.close();
}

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
    rootA = await Directory.systemTemp.createTemp('fleet-race-a');
    rootB = await Directory.systemTemp.createTemp('fleet-race-b');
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

  test('a slow link does not cut a file transfer short', () async {
    final source = File('${rootA.path}/meter.jpg');
    // Big enough to need many chunks: about 1 MB in 48 KB pieces.
    final bytes = List<int>.generate(
      1024 * 1024,
      (index) => (index * 13) % 251,
    );
    await source.writeAsBytes(bytes);
    final attachment = await serviceA.importFile(
      ownerType: AttachmentOwnerType.trip,
      ownerId: 'trip-slow',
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
        // The receiving side is the slow one: every frame it gets is late.
        transport: _SlowTransport(channel.b, const Duration(milliseconds: 15)),
        engine: SyncEngine(db: dbB, clock: clock, deviceId: 'device-b'),
        db: dbB,
        deviceId: 'device-b',
        clock: clock,
        attachments: serviceB,
        idleTimeout: const Duration(seconds: 2),
      ).run(),
    ]);
    await channel.close();

    expect(reports[1].filesReceived, 1);
    final received = await serviceB.repository.listFor(
      AttachmentOwnerType.trip,
      'trip-slow',
    );
    expect(received, hasLength(1));
    expect(received.single.sha256, attachment.sha256);
    expect(await File(received.single.localPath).readAsBytes(), bytes);

    final outbox = await dbA.select(dbA.syncOutbox).get();
    final row = outbox.firstWhere((r) => r.entityType == 'attachment');
    final payload = jsonDecode(row.payloadJson) as Map<String, Object?>;
    expect(payload['fileTransferred'], isTrue);
  });
}
