import '../../core/time/clock.dart';
import '../../data/repositories/tracking_repository.dart';
import '../etrack/models.dart';
import 'trip_ingestion_service.dart';

/// Puts a demo device, a demo trip and GPS points in the database, so the
/// tracking screens have something to show before an eTrack account exists.
///
/// Everything it writes goes through the same ingestion pipeline as real data,
/// and the points are marked as playback, so the screens can label them as
/// demo. Running it twice does not duplicate anything.
class DemoTrackingSeeder {
  DemoTrackingSeeder({
    required this.tracking,
    required this.ingestion,
    required this.clock,
  });

  static const String demoImei = 'DEMO-0001';

  final TrackingRepository tracking;
  final TripIngestionService ingestion;
  final Clock clock;

  Future<IngestionResult> seed({
    required String vehicleId,
    Duration window = const Duration(hours: 8),
  }) async {
    final now = clock.nowUtc();
    if (await tracking.findByImei(demoImei) == null) {
      await tracking.upsertProviderDevice(
        const NormalizedDevice(
          imei: demoImei,
          deviceName: 'Demo device',
          deviceType: 'demo',
        ),
      );
    }
    await tracking.linkToVehicle(imei: demoImei, vehicleId: vehicleId);
    return ingestion.ingestDevice(
      imei: demoImei,
      from: now.subtract(window),
      to: now,
    );
  }
}
