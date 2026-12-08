import 'dart:convert';

import 'package:drift/drift.dart';

import '../../app/permissions.dart';
import '../../core/money/money.dart';
import '../../database/app_database.dart';
import '../../domain/enums.dart';
import '../../services/commission_service.dart';
import '../../services/etrack/models.dart';
import 'base.dart';
import 'master_data_repository.dart';

class TripRepository extends RepositoryBase {
  TripRepository({
    required super.db,
    required super.clock,
    super.deviceId,
    super.guard,
  });

  Stream<List<Trip>> watchAll({int limit = 200}) {
    final query = db.select(db.trips)
      ..orderBy([
        (t) => OrderingTerm(expression: t.startTime, mode: OrderingMode.desc),
      ])
      ..limit(limit);
    return query.watch();
  }

  Stream<List<Trip>> watchForDriver(String driverId, {int limit = 200}) {
    final query = db.select(db.trips)
      ..where((t) => t.driverId.equals(driverId))
      ..orderBy([
        (t) => OrderingTerm(expression: t.startTime, mode: OrderingMode.desc),
      ])
      ..limit(limit);
    return query.watch();
  }

  Future<Trip?> findById(String id) =>
      (db.select(db.trips)..where((t) => t.id.equals(id))).getSingleOrNull();

  Stream<Trip?> watchById(String id) =>
      (db.select(db.trips)..where((t) => t.id.equals(id))).watchSingleOrNull();

  Future<List<Trip>> pendingReview() =>
      (db.select(db.trips)
            ..where((t) => t.status.equalsValue(TripStatus.pendingReview))
            ..orderBy([(t) => OrderingTerm(expression: t.startTime)]))
          .get();

  Future<String> nextTripNumber(DateTime date) async {
    final stamp =
        '${date.year}${date.month.toString().padLeft(2, '0')}${date.day.toString().padLeft(2, '0')}';
    final sequence = await db.transaction(() async {
      final key = 'tripNumberSeq.$stamp';
      final current =
          int.tryParse(
            await (db.select(db.appSettings)..where((t) => t.key.equals(key)))
                    .getSingleOrNull()
                    .then((row) => row?.value) ??
                '0',
          ) ??
          0;
      final next = current + 1;
      await db
          .into(db.appSettings)
          .insertOnConflictUpdate(
            AppSettingsCompanion.insert(
              key: key,
              value: '$next',
              updatedAt: nowMs(),
            ),
          );
      return next;
    });
    return 'TRP-$stamp-${sequence.toString().padLeft(4, '0')}';
  }

  Future<Trip> createManual({
    required String vehicleId,
    String? driverId,
    required DateTime startTime,
    DateTime? endTime,
    String? loadingLocation,
    String? unloadingLocation,
    Money? tripPrice,
    String? notes,
    TripStatus status = TripStatus.pendingReview,
  }) async {
    final currency = tripPrice?.currency ?? 'EGP';
    final price = tripPrice ?? Money.zero(currency);
    final ruleRepo = CommissionRuleRepository(
      db: db,
      clock: clock,
      deviceId: deviceId,
    );
    final rules = await ruleRepo.activeRules();
    final rule = CommissionCalculator.resolveRule(
      rules: rules,
      driverId: driverId ?? '',
      vehicleId: vehicleId,
      tripDate: startTime,
      currency: currency,
    );
    final commission = CommissionCalculator.compute(
      rule: rule,
      tripPrice: price,
      driverId: driverId ?? '',
      vehicleId: vehicleId,
      tripDate: startTime,
    );
    final id = newId();
    final tripNumber = await nextTripNumber(startTime);
    final now = nowMs();
    await db.transaction(() async {
      await db
          .into(db.trips)
          .insert(
            TripsCompanion.insert(
              id: id,
              tripNumber: tripNumber,
              driverId: Value(driverId),
              vehicleId: vehicleId,
              tripSource: TripSource.adminManual,
              loadingLocation: Value(loadingLocation),
              unloadingLocation: Value(unloadingLocation),
              startTime: startTime.toUtc().millisecondsSinceEpoch,
              endTime: Value(endTime?.toUtc().millisecondsSinceEpoch),
              tripDate: DateTime.utc(
                startTime.year,
                startTime.month,
                startTime.day,
              ).millisecondsSinceEpoch,
              tripPriceMinor: Value(price.minorUnits),
              currency: Value(currency),
              commissionRuleId: Value(commission?.ruleId),
              commissionSnapshotJson: Value(commission?.snapshotJson),
              commissionAmountMinor: Value(commission?.amount.minorUnits),
              notes: Value(notes),
              status: status,
              createdByDeviceId: Value(deviceId),
              createdAt: now,
              updatedAt: now,
            ),
          );
      if (commission != null) {
        await db
            .into(db.commissionSnapshots)
            .insert(
              CommissionSnapshotsCompanion.insert(
                id: newId(),
                tripId: id,
                ruleId: Value(commission.ruleId),
                ruleJson: commission.snapshotJson,
                amountMinor: commission.amount.minorUnits,
                currency: currency,
                computedAt: now,
              ),
            );
      }
      final created = await findById(id);
      await audit(
        action: AuditAction.create,
        entityType: 'trip',
        entityId: id,
        afterJson: jsonEncode(created?.toJson()),
      );
      await enqueueSync(
        entityType: 'trip',
        entityId: id,
        operationType: SyncOperationType.create,
        payload: created?.toJson() ?? {'id': id},
      );
    });
    return (await findById(id))!;
  }

  Future<void> updateDetails(
    Trip trip, {
    String? loadingLocation,
    String? unloadingLocation,
    Money? tripPrice,
    String? notes,
    DateTime? endTime,
  }) async {
    final updated = trip.copyWith(
      loadingLocation: Value(loadingLocation ?? trip.loadingLocation),
      unloadingLocation: Value(unloadingLocation ?? trip.unloadingLocation),
      tripPriceMinor: tripPrice?.minorUnits ?? trip.tripPriceMinor,
      notes: Value(notes ?? trip.notes),
      endTime: Value(endTime?.toUtc().millisecondsSinceEpoch ?? trip.endTime),
      updatedAt: nowMs(),
      version: trip.version + 1,
    );
    await db.transaction(() async {
      await db.update(db.trips).replace(updated);
      await audit(
        action: AuditAction.update,
        entityType: 'trip',
        entityId: trip.id,
        beforeJson: jsonEncode(trip.toJson()),
        afterJson: jsonEncode(updated.toJson()),
      );
      await enqueueSync(
        entityType: 'trip',
        entityId: trip.id,
        operationType: SyncOperationType.update,
        payload: updated.toJson(),
      );
    });
  }

  /// Approving a trip is the only path that creates a commission ledger entry.
  /// The entry is guarded so repeated approvals cannot double-credit a driver.
  Future<void> approve(Trip trip) async {
    requireCapability(Capability.approveTrips);
    if (trip.status == TripStatus.approved) return;
    await db.transaction(() async {
      final now = nowMs();
      final updated = trip.copyWith(
        status: TripStatus.approved,
        updatedAt: now,
        version: trip.version + 1,
      );
      await db.update(db.trips).replace(updated);
      final driverId = trip.driverId;
      final commissionMinor = trip.commissionAmountMinor ?? 0;
      if (driverId != null && commissionMinor > 0) {
        final existing =
            await (db.select(db.financialTransactions)..where(
                  (t) =>
                      t.relatedTripId.equals(trip.id) &
                      t.transactionType.equalsValue(
                        FinancialTransactionType.commission,
                      ),
                ))
                .getSingleOrNull();
        if (existing == null) {
          final entryId = newId();
          await db
              .into(db.financialTransactions)
              .insert(
                FinancialTransactionsCompanion.insert(
                  id: entryId,
                  driverId: driverId,
                  transactionType: FinancialTransactionType.commission,
                  amountMinor: commissionMinor,
                  currency: Value(trip.currency),
                  relatedTripId: Value(trip.id),
                  description: Value('Commission for trip ${trip.tripNumber}'),
                  transactionDate: now,
                  createdByDeviceId: Value(deviceId),
                  approvalStatus: ApprovalStatus.approved,
                  createdAt: now,
                ),
              );
          await _refreshAccount(driverId, trip.currency);
        }
      }
      await audit(
        action: AuditAction.approve,
        entityType: 'trip',
        entityId: trip.id,
        beforeJson: jsonEncode(trip.toJson()),
        afterJson: jsonEncode(updated.toJson()),
      );
      await enqueueSync(
        entityType: 'trip',
        entityId: trip.id,
        operationType: SyncOperationType.statusChange,
        payload: updated.toJson(),
      );
    });
  }

  Future<void> reject(Trip trip, {String? reason}) async {
    requireCapability(Capability.approveTrips);
    final updated = trip.copyWith(
      status: TripStatus.rejected,
      notes: Value(reason ?? trip.notes),
      updatedAt: nowMs(),
      version: trip.version + 1,
    );
    await db.transaction(() async {
      await db.update(db.trips).replace(updated);
      await audit(
        action: AuditAction.reject,
        entityType: 'trip',
        entityId: trip.id,
        afterJson: jsonEncode({'reason': reason}),
      );
      await enqueueSync(
        entityType: 'trip',
        entityId: trip.id,
        operationType: SyncOperationType.statusChange,
        payload: updated.toJson(),
      );
    });
  }

  Future<void> cancel(Trip trip) async {
    requireCapability(Capability.approveTrips);
    final updated = trip.copyWith(
      status: TripStatus.cancelled,
      updatedAt: nowMs(),
      version: trip.version + 1,
    );
    await db.transaction(() async {
      await db.update(db.trips).replace(updated);
      await enqueueSync(
        entityType: 'trip',
        entityId: trip.id,
        operationType: SyncOperationType.statusChange,
        payload: updated.toJson(),
      );
    });
  }

  Future<void> _refreshAccount(String driverId, String currency) async {
    final rows = await (db.select(
      db.financialTransactions,
    )..where((t) => t.driverId.equals(driverId))).get();
    var confirmed = 0;
    var pending = 0;
    for (final row in rows) {
      if (row.approvalStatus == ApprovalStatus.approved) {
        confirmed += row.amountMinor;
      } else if (row.approvalStatus == ApprovalStatus.pending) {
        pending += row.amountMinor;
      }
    }
    await db
        .into(db.driverFinancialAccounts)
        .insertOnConflictUpdate(
          DriverFinancialAccountsCompanion.insert(
            driverId: driverId,
            currency: Value(currency),
            confirmedBalanceMinor: Value(confirmed),
            pendingDeltaMinor: Value(pending),
            updatedAt: nowMs(),
          ),
        );
  }

  /// The automatic trip currently open for a device, if any.
  ///
  /// A trip detected from GPS stays open (no end time, still pending review)
  /// until the detector reports it completed. The ingestion service uses this
  /// as the source of truth so a restart mid-trip cannot open a second trip.
  Future<Trip?> activeAutomaticTrip(String imei) =>
      (db.select(db.trips)
            ..where(
              (t) =>
                  t.trackingDeviceImei.equals(imei) &
                  t.endTime.isNull() &
                  t.status.equalsValue(TripStatus.pendingReview),
            )
            ..orderBy([
              (t) => OrderingTerm(
                expression: t.startTime,
                mode: OrderingMode.desc,
              ),
            ])
            ..limit(1))
          .getSingleOrNull();

  /// Creates a trip detected from GPS evidence.
  ///
  /// Idempotent: the id is derived from the device and the trip start minute,
  /// so re-processing the same playback window returns the existing row instead
  /// of creating a duplicate trip.
  Future<Trip> createAutomatic({
    required String vehicleId,
    required String imei,
    required DateTime startTime,
    required double startLatitude,
    required double startLongitude,
    String? driverId,
    String? detectionMetadataJson,
    bool hasUncertainty = false,
    String? uncertaintyReason,
  }) async {
    final id = deterministicId(
      'auto-trip:$imei:${startTime.toUtc().millisecondsSinceEpoch ~/ 60000}',
    );
    final existing = await findById(id);
    if (existing != null) return existing;
    final tripNumber = await nextTripNumber(startTime);
    final now = nowMs();
    await db.transaction(() async {
      await db
          .into(db.trips)
          .insert(
            TripsCompanion.insert(
              id: id,
              tripNumber: tripNumber,
              driverId: Value(driverId),
              vehicleId: vehicleId,
              trackingDeviceImei: Value(imei),
              tripSource: TripSource.automaticGps,
              startLatitude: Value(startLatitude),
              startLongitude: Value(startLongitude),
              startTime: startTime.toUtc().millisecondsSinceEpoch,
              tripDate: DateTime.utc(
                startTime.year,
                startTime.month,
                startTime.day,
              ).millisecondsSinceEpoch,
              status: TripStatus.pendingReview,
              notes: Value(uncertaintyReason),
              createdByDeviceId: Value(deviceId),
              detectionMetadataJson: Value(detectionMetadataJson),
              hasDetectionUncertainty: Value(hasUncertainty),
              createdAt: now,
              updatedAt: now,
            ),
          );
      await audit(
        action: AuditAction.create,
        entityType: 'trip',
        entityId: id,
        afterJson: jsonEncode({
          'id': id,
          'tripNumber': tripNumber,
          'source': TripSource.automaticGps.name,
          'imei': imei,
        }),
      );
      await enqueueSync(
        entityType: 'trip',
        entityId: id,
        operationType: SyncOperationType.create,
        payload: {
          'id': id,
          'tripNumber': tripNumber,
          'vehicleId': vehicleId,
          'imei': imei,
        },
      );
    });
    return (await findById(id))!;
  }

  /// Appends GPS samples to a trip's stored route. Duplicate samples for the
  /// same trip and GPS time are ignored, so a replayed batch is harmless.
  Future<void> appendRoutePoints(
    String tripId,
    Iterable<NormalizedTrackPoint> points,
  ) async {
    final companions = points
        .map(
          (point) => TripRoutePointsCompanion.insert(
            id: deterministicId(
              'route:$tripId:${point.gpsTime.toUtc().millisecondsSinceEpoch}',
            ),
            tripId: tripId,
            latitude: point.latitude,
            longitude: point.longitude,
            speedKph: Value(point.speedKph),
            course: Value(point.course),
            gpsTime: point.gpsTime.toUtc().millisecondsSinceEpoch,
            accStatus: Value(point.accStatus),
            dataSource: switch (point.source) {
              TrackPointSource.live => GpsDataSource.live,
              TrackPointSource.playback => GpsDataSource.playback,
              TrackPointSource.alarm => GpsDataSource.alarm,
            },
          ),
        )
        .toList();
    if (companions.isEmpty) return;
    await db.batch((batch) {
      batch.insertAll(
        db.tripRoutePoints,
        companions,
        mode: InsertMode.insertOrIgnore,
      );
    });
  }

  /// Records a stop inside a trip. Stops never end a trip on their own.
  Future<void> recordStop({
    required String tripId,
    required DateTime startedAt,
    required DateTime endedAt,
    required double latitude,
    required double longitude,
  }) async {
    final id = deterministicId(
      'stop:$tripId:${startedAt.toUtc().millisecondsSinceEpoch}',
    );
    await db
        .into(db.tripStops)
        .insert(
          TripStopsCompanion.insert(
            id: id,
            tripId: tripId,
            startedAt: startedAt.toUtc().millisecondsSinceEpoch,
            endedAt: Value(endedAt.toUtc().millisecondsSinceEpoch),
            latitude: latitude,
            longitude: longitude,
            durationSeconds: Value(endedAt.difference(startedAt).inSeconds),
          ),
          mode: InsertMode.insertOrIgnore,
        );
  }

  /// Closes an automatically detected trip with its final position, distance
  /// and any uncertainty the detector reported.
  Future<Trip> completeAutomatic({
    required Trip trip,
    required DateTime endTime,
    required double endLatitude,
    required double endLongitude,
    required int distanceMeters,
    bool hasUncertainty = false,
    String? uncertaintyReason,
  }) async {
    final updated = trip.copyWith(
      endTime: Value(endTime.toUtc().millisecondsSinceEpoch),
      endLatitude: Value(endLatitude),
      endLongitude: Value(endLongitude),
      distanceMeters: distanceMeters,
      hasDetectionUncertainty: hasUncertainty || trip.hasDetectionUncertainty,
      notes: Value(uncertaintyReason ?? trip.notes),
      status: TripStatus.pendingReview,
      updatedAt: nowMs(),
      version: trip.version + 1,
    );
    await db.transaction(() async {
      await db.update(db.trips).replace(updated);
      await audit(
        action: AuditAction.update,
        entityType: 'trip',
        entityId: trip.id,
        beforeJson: jsonEncode({
          'distanceMeters': trip.distanceMeters,
          'endTime': trip.endTime,
        }),
        afterJson: jsonEncode({
          'distanceMeters': updated.distanceMeters,
          'endTime': updated.endTime,
        }),
      );
      await enqueueSync(
        entityType: 'trip',
        entityId: trip.id,
        operationType: SyncOperationType.update,
        payload: updated.toJson(),
      );
    });
    return updated;
  }

  /// Sets the price of a trip and recomputes the driver commission with the
  /// rules active on the trip date. Used when an automatically detected trip
  /// gets its price from the administrator.
  Future<Trip> updatePrice(Trip trip, Money price) async {
    final tripDate = DateTime.fromMillisecondsSinceEpoch(
      trip.startTime,
      isUtc: true,
    );
    final ruleRepo = CommissionRuleRepository(
      db: db,
      clock: clock,
      deviceId: deviceId,
    );
    final rules = await ruleRepo.activeRules();
    final rule = CommissionCalculator.resolveRule(
      rules: rules,
      driverId: trip.driverId ?? '',
      vehicleId: trip.vehicleId,
      tripDate: tripDate,
      currency: price.currency,
    );
    final commission = CommissionCalculator.compute(
      rule: rule,
      tripPrice: price,
      driverId: trip.driverId ?? '',
      vehicleId: trip.vehicleId,
      tripDate: tripDate,
    );
    final updated = trip.copyWith(
      tripPriceMinor: price.minorUnits,
      currency: price.currency,
      commissionRuleId: Value(commission?.ruleId),
      commissionSnapshotJson: Value(commission?.snapshotJson),
      commissionAmountMinor: Value(commission?.amount.minorUnits),
      updatedAt: nowMs(),
      version: trip.version + 1,
    );
    await db.transaction(() async {
      await db.update(db.trips).replace(updated);
      if (commission != null) {
        await db
            .into(db.commissionSnapshots)
            .insertOnConflictUpdate(
              CommissionSnapshotsCompanion.insert(
                id: deterministicId('commission:${trip.id}'),
                tripId: trip.id,
                ruleId: Value(commission.ruleId),
                ruleJson: commission.snapshotJson,
                amountMinor: commission.amount.minorUnits,
                currency: price.currency,
                computedAt: nowMs(),
              ),
            );
      }
      await audit(
        action: AuditAction.update,
        entityType: 'trip',
        entityId: trip.id,
        beforeJson: jsonEncode({'tripPriceMinor': trip.tripPriceMinor}),
        afterJson: jsonEncode({'tripPriceMinor': updated.tripPriceMinor}),
      );
      await enqueueSync(
        entityType: 'trip',
        entityId: trip.id,
        operationType: SyncOperationType.update,
        payload: updated.toJson(),
      );
    });
    return updated;
  }

  Future<List<TripRoutePoint>> routePoints(String tripId) =>
      (db.select(db.tripRoutePoints)
            ..where((t) => t.tripId.equals(tripId))
            ..orderBy([(t) => OrderingTerm(expression: t.gpsTime)]))
          .get();

  Future<List<TripStop>> stops(String tripId) =>
      (db.select(db.tripStops)
            ..where((t) => t.tripId.equals(tripId))
            ..orderBy([(t) => OrderingTerm(expression: t.startedAt)]))
          .get();
}

class ExpenseRepository extends RepositoryBase {
  ExpenseRepository({
    required super.db,
    required super.clock,
    super.deviceId,
    super.guard,
  });

  Stream<List<Expense>> watchAll({int limit = 200}) =>
      (db.select(db.expenses)
            ..orderBy([
              (t) => OrderingTerm(
                expression: t.expenseDate,
                mode: OrderingMode.desc,
              ),
            ])
            ..limit(limit))
          .watch();

  Stream<List<Expense>> watchForDriver(String driverId) =>
      (db.select(db.expenses)
            ..where((t) => t.driverId.equals(driverId))
            ..orderBy([
              (t) => OrderingTerm(
                expression: t.expenseDate,
                mode: OrderingMode.desc,
              ),
            ]))
          .watch();

  Future<Expense> create({
    required ExpenseCategory category,
    required Money amount,
    String? tripId,
    String? driverId,
    String? vehicleId,
    String? description,
    DateTime? expenseDate,
    String? tollCardId,
    String? thumbnail,
  }) async {
    final id = newId();
    final now = nowMs();
    await db.transaction(() async {
      await db
          .into(db.expenses)
          .insert(
            ExpensesCompanion.insert(
              id: id,
              tripId: Value(tripId),
              driverId: Value(driverId),
              vehicleId: Value(vehicleId),
              category: category,
              amountMinor: amount.minorUnits,
              currency: Value(amount.currency),
              description: Value(description),
              expenseDate: (expenseDate ?? clock.nowLocal())
                  .toUtc()
                  .millisecondsSinceEpoch,
              approvalStatus: ApprovalStatus.pending,
              tollCardId: Value(tollCardId),
              thumbnail: Value(thumbnail),
              createdByDeviceId: Value(deviceId),
              createdAt: now,
              updatedAt: now,
            ),
          );
      await audit(
        action: AuditAction.create,
        entityType: 'expense',
        entityId: id,
      );
      await enqueueSync(
        entityType: 'expense',
        entityId: id,
        operationType: SyncOperationType.create,
        payload: (await (db.select(
          db.expenses,
        )..where((t) => t.id.equals(id))).getSingle()).toJson(),
      );
    });
    return (db.select(db.expenses)..where((t) => t.id.equals(id))).getSingle();
  }

  /// Stores the receipt thumbnail made on this phone and queues the row for
  /// sync, so the owner sees the receipt on a deployment with no photo bucket.
  /// Called when a receipt photo is saved, before anything goes to the network.
  Future<void> setThumbnail(String expenseId, String? thumbnailBase64) async {
    final expense = await (db.select(
      db.expenses,
    )..where((t) => t.id.equals(expenseId))).getSingleOrNull();
    if (expense == null) return;
    if (expense.thumbnail == thumbnailBase64) return;
    final updated = expense.copyWith(
      thumbnail: Value(thumbnailBase64),
      updatedAt: nowMs(),
      version: expense.version + 1,
    );
    await db.transaction(() async {
      await db.update(db.expenses).replace(updated);
      await enqueueSync(
        entityType: 'expense',
        entityId: expenseId,
        operationType: SyncOperationType.update,
        payload: updated.toJson(),
      );
    });
  }

  Future<void> review(
    Expense expense, {
    required bool approve,
    String? reason,
  }) async {
    requireCapability(Capability.approveExpenses);
    final updated = expense.copyWith(
      approvalStatus: approve
          ? ApprovalStatus.approved
          : ApprovalStatus.rejected,
      rejectionReason: Value(approve ? null : reason),
      reviewedAt: Value(nowMs()),
      updatedAt: nowMs(),
      version: expense.version + 1,
    );
    await db.transaction(() async {
      await db.update(db.expenses).replace(updated);
      await audit(
        action: approve ? AuditAction.approve : AuditAction.reject,
        entityType: 'expense',
        entityId: expense.id,
        afterJson: jsonEncode({'approved': approve, 'reason': reason}),
      );
      await enqueueSync(
        entityType: 'expense',
        entityId: expense.id,
        operationType: SyncOperationType.statusChange,
        payload: updated.toJson(),
      );
    });
  }
}

/// Thrown when a driver enters an odometer reading that is lower than the last
/// one already recorded for the same vehicle. The record is refused rather than
/// stored, because a lower reading would make every later consumption figure
/// wrong.
class OdometerRegressionException implements Exception {
  OdometerRegressionException(this.lastKm, this.givenKm);

  final int lastKm;
  final int givenKm;

  String get message =>
      'odometer $givenKm km is lower than the last reading $lastKm km';

  @override
  String toString() => 'OdometerRegressionException: $message';
}

class FuelRepository extends RepositoryBase {
  FuelRepository({
    required super.db,
    required super.clock,
    super.deviceId,
    super.guard,
  });

  Stream<List<FuelRecord>> watchAll() =>
      (db.select(db.fuelRecords)..orderBy([
            (t) =>
                OrderingTerm(expression: t.fuelDate, mode: OrderingMode.desc),
          ]))
          .watch();

  /// The highest odometer already recorded for a vehicle, or null when there is
  /// no reading yet.
  Future<int?> latestOdometerKm(String vehicleId) async {
    final maxKm = db.fuelRecords.odometerKm.max();
    final query = db.selectOnly(db.fuelRecords)
      ..addColumns([maxKm])
      ..where(
        db.fuelRecords.vehicleId.equals(vehicleId) &
            db.fuelRecords.odometerKm.isNotNull(),
      );
    final row = await query.getSingle();
    return row.read(maxKm);
  }

  /// Total cost is derived from quantity and unit price with integer math; a
  /// caller-supplied total that disagrees is rejected rather than stored.
  ///
  /// A reading below the vehicle's last known odometer is refused with
  /// [OdometerRegressionException]. The check and the insert share one
  /// transaction, so two fill-ups cannot both pass it.
  Future<FuelRecord> create({
    required DateTime fuelDate,
    required int quantityMilliLitres,
    required Money pricePerLitre,
    String? tripId,
    String? driverId,
    String? vehicleId,
    String? stationName,
    String? fuelType,
    int? odometerKm,
    String? notes,
  }) async {
    if (quantityMilliLitres <= 0) {
      throw ArgumentError('quantity must be positive');
    }
    final computedMinor =
        (pricePerLitre.minorUnits * quantityMilliLitres + 500) ~/ 1000;
    final id = newId();
    final now = nowMs();
    await db.transaction(() async {
      if (vehicleId != null && odometerKm != null) {
        final last = await latestOdometerKm(vehicleId);
        if (last != null && odometerKm < last) {
          throw OdometerRegressionException(last, odometerKm);
        }
      }
      await db
          .into(db.fuelRecords)
          .insert(
            FuelRecordsCompanion.insert(
              id: id,
              tripId: Value(tripId),
              driverId: Value(driverId),
              vehicleId: Value(vehicleId),
              fuelDate: fuelDate.toUtc().millisecondsSinceEpoch,
              stationName: Value(stationName),
              fuelType: Value(fuelType),
              quantityMilliLitres: quantityMilliLitres,
              pricePerLitreMinor: pricePerLitre.minorUnits,
              totalCostMinor: computedMinor,
              currency: Value(pricePerLitre.currency),
              odometerKm: Value(odometerKm),
              notes: Value(notes),
              approvalStatus: const Value(ApprovalStatus.pending),
              createdByDeviceId: Value(deviceId),
              createdAt: now,
              updatedAt: now,
            ),
          );
      await audit(
        action: AuditAction.create,
        entityType: 'fuelRecord',
        entityId: id,
        afterJson:
            '{"quantityMilliLitres":$quantityMilliLitres,"totalCostMinor":$computedMinor,'
            '"odometerKm":${odometerKm ?? 'null'}}',
      );
      final row = await (db.select(
        db.fuelRecords,
      )..where((t) => t.id.equals(id))).getSingle();
      await enqueueSync(
        entityType: 'fuelRecord',
        entityId: id,
        operationType: SyncOperationType.create,
        payload: row.toJson(),
      );
    });
    return (db.select(
      db.fuelRecords,
    )..where((t) => t.id.equals(id))).getSingle();
  }

  Future<List<FuelRecord>> pending() => (db.select(
    db.fuelRecords,
  )..where((t) => t.approvalStatus.equalsValue(ApprovalStatus.pending))).get();

  /// An admin approves or rejects a driver's fill-up. Until then it is not a
  /// cost anywhere: the vehicle account and the settlement ignore it.
  Future<void> review(
    FuelRecord record, {
    required bool approve,
    String? reason,
  }) async {
    requireCapability(Capability.approveExpenses);
    final updated = record.copyWith(
      approvalStatus: approve
          ? ApprovalStatus.approved
          : ApprovalStatus.rejected,
      rejectionReason: Value(approve ? null : reason),
      reviewedAt: Value(nowMs()),
      updatedAt: nowMs(),
    );
    await db.transaction(() async {
      await db.update(db.fuelRecords).replace(updated);
      await audit(
        action: approve ? AuditAction.approve : AuditAction.reject,
        entityType: 'fuelRecord',
        entityId: record.id,
        afterJson: '{"approved":$approve}',
      );
      await enqueueSync(
        entityType: 'fuelRecord',
        entityId: record.id,
        operationType: SyncOperationType.statusChange,
        payload: updated.toJson(),
      );
    });
  }
}
