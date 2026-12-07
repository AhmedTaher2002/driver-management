import 'package:flutter_test/flutter_test.dart';
import 'package:fleet_system/core/money/money.dart';
import 'package:fleet_system/core/time/clock.dart';
import 'package:fleet_system/data/repositories/operations_repository.dart';
import 'package:fleet_system/database/app_database.dart';
import 'package:fleet_system/domain/enums.dart';
import 'package:fleet_system/services/p2p/sync_engine.dart';
import 'package:fleet_system/services/p2p/transport/sync_session.dart';
import 'package:fleet_system/services/p2p/transport/sync_transport.dart';

import '../helpers/test_database.dart';

Future<void> _seedMasterData(AppDatabase db, FixedClock clock) async {
  final now = clock.nowEpochMillis();
  await db
      .into(db.drivers)
      .insert(
        DriversCompanion.insert(
          id: 'drv-1',
          fullName: 'Driver',
          phoneNumber: '0100',
          createdAt: now,
          updatedAt: now,
        ),
      );
  await db
      .into(db.vehicles)
      .insert(
        VehiclesCompanion.insert(
          id: 'veh-1',
          registrationNumber: 'ABC-1',
          vehicleName: 'Truck',
          createdAt: now,
          updatedAt: now,
        ),
      );
}

void main() {
  late AppDatabase dbA;
  late AppDatabase dbB;
  late FixedClock clock;

  setUp(() async {
    clock = FixedClock(DateTime.utc(2026, 12, 5, 12));
    dbA = await openTestDatabase();
    dbB = await openTestDatabase();
    await _seedMasterData(dbA, clock);
    await _seedMasterData(dbB, clock);
  });

  tearDown(() async {
    await dbA.close();
    await dbB.close();
  });

  SyncSessionRunner runnerFor(
    AppDatabase db,
    SyncTransport transport,
    String deviceId,
  ) => SyncSessionRunner(
    transport: transport,
    engine: SyncEngine(db: db, clock: clock, deviceId: deviceId),
    db: db,
    deviceId: deviceId,
    clock: clock,
    idleTimeout: const Duration(milliseconds: 300),
  );

  test(
    'a trip created on one device arrives on the other and is acknowledged',
    () async {
      final tripsA = TripRepository(
        db: dbA,
        clock: clock,
        deviceId: 'device-a',
      );
      final trip = await tripsA.createManual(
        vehicleId: 'veh-1',
        driverId: 'drv-1',
        startTime: DateTime.utc(2026, 12, 5, 8),
        tripPrice: Money.parse('1500'),
      );

      final channel = InMemorySyncChannel.pair();
      final reports = await Future.wait([
        runnerFor(dbA, channel.a, 'device-a').run(),
        runnerFor(dbB, channel.b, 'device-b').run(),
      ]);
      await channel.close();

      expect(reports[0].sent, greaterThanOrEqualTo(1));
      expect(reports[1].applied, greaterThanOrEqualTo(1));

      final onB = await (dbB.select(
        dbB.trips,
      )..where((t) => t.id.equals(trip.id))).getSingleOrNull();
      expect(onB, isNotNull);
      expect(onB!.tripPriceMinor, 150000);
      expect(onB.tripNumber, trip.tripNumber);

      final outbox = await dbA.select(dbA.syncOutbox).get();
      expect(outbox, isNotEmpty);
      expect(
        outbox.every((row) => row.status == SyncOperationStatus.acknowledged),
        isTrue,
      );
    },
  );

  test('a second session sends nothing new and creates no duplicate', () async {
    final tripsA = TripRepository(db: dbA, clock: clock, deviceId: 'device-a');
    await tripsA.createManual(
      vehicleId: 'veh-1',
      driverId: 'drv-1',
      startTime: DateTime.utc(2026, 12, 5, 8),
      tripPrice: Money.parse('900'),
    );

    final first = InMemorySyncChannel.pair();
    await Future.wait([
      runnerFor(dbA, first.a, 'device-a').run(),
      runnerFor(dbB, first.b, 'device-b').run(),
    ]);
    await first.close();

    final second = InMemorySyncChannel.pair();
    final secondReports = await Future.wait([
      runnerFor(dbA, second.a, 'device-a').run(),
      runnerFor(dbB, second.b, 'device-b').run(),
    ]);
    await second.close();

    expect(secondReports[0].sent, 0);
    expect(await dbB.select(dbB.trips).get(), hasLength(1));
  });

  test('frames round-trip through JSON', () {
    final frame = SyncFrame(
      type: SyncFrameType.operations,
      sessionId: 'session-1',
      deviceId: 'device-a',
      operations: [
        SyncOperation(
          operationId: 'op-1',
          entityType: 'trip',
          entityId: 'trip-1',
          operationType: SyncOperationType.create,
          payloadVersion: 1,
          payload: const {'id': 'trip-1', 'tripPriceMinor': 100},
          sourceDeviceId: 'device-a',
          createdAt: DateTime.utc(2026, 12, 5),
        ),
      ],
    );
    final decoded = SyncFrame.fromJson(frame.toJson());
    expect(decoded.type, SyncFrameType.operations);
    expect(decoded.operations.single.operationId, 'op-1');
    expect(decoded.operations.single.payload['tripPriceMinor'], 100);
  });
}
