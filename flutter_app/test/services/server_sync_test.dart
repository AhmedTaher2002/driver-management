import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:fleet_system/core/money/money.dart';
import 'package:fleet_system/core/time/clock.dart';
import 'package:fleet_system/data/repositories/attachment_repository.dart';
import 'package:fleet_system/data/repositories/operations_repository.dart';
import 'package:fleet_system/database/app_database.dart';
import 'package:fleet_system/domain/enums.dart';
import 'package:fleet_system/services/attachments/attachment_service.dart';
import 'package:fleet_system/services/server_sync/server_sync_api.dart';
import 'package:fleet_system/services/server_sync/server_sync_service.dart';

import '../helpers/test_database.dart';

/// A stand-in for the fleet API, holding the same tables the Worker holds, so
/// the phone's sync job can be tested end to end without a network.
class FakeFleetServer {
  FakeFleetServer({this.serverTime});

  DateTime? serverTime;
  bool online = true;

  int _seq = 0;
  final Map<String, Map<String, Object?>> rows = {};
  final List<Map<String, Object?>> changes = [];
  final Map<String, String> clientIds = {};
  final Map<String, List<int>> files = {};
  final List<Map<String, Object?>> receivedEntries = [];

  DateTime get _now => serverTime ?? DateTime.now().toUtc();
  int get _nowMs => _now.millisecondsSinceEpoch;

  http.Client client() => MockClient((request) async {
    if (!online) throw const SocketException('no connection');
    final url = request.url;
    final path = url.path;

    if (path == '/api/vehicles') {
      return _json({
        'vehicles': [
          {'id': 'veh_srv_1', 'plate': 'أ ب ج 1234', 'name': 'نقل 128'},
        ],
      });
    }
    if (path == '/api/drivers') {
      return _json({
        'drivers': [
          {'id': 'drv_srv_1', 'phone': '01000000001', 'name': 'محمود'},
        ],
      });
    }
    if (path == '/api/sync/push' && request.method == 'POST') {
      return _push(request);
    }
    if (path == '/api/sync/changes') {
      return _changes(url.queryParameters['since']);
    }
    if (path == '/api/attachments' && request.method == 'POST') {
      return _upload(request, url);
    }
    return _json({
      'error': {'code': 'not_found', 'message': 'no route $path'},
    }, status: 404);
  });

  http.Response _push(http.Request request) {
    final body = jsonDecode(request.body) as Map<String, Object?>;
    final deviceId = '${body['deviceId']}';
    final results = <Map<String, Object?>>[];
    for (final raw in (body['entries'] as List? ?? const [])) {
      final entry = (raw as Map).cast<String, Object?>();
      receivedEntries.add(entry);
      final key = '$deviceId:${entry['clientId']}';
      if (clientIds.containsKey(key)) {
        final existingId = clientIds[key]!;
        results.add({
          'clientId': entry['clientId'],
          'status': 'duplicate',
          'serverId': existingId,
          'row': rows[_key('${entry['entity']}', existingId)],
        });
        continue;
      }
      final entity = '${entry['entity']}';
      final payload = (entry['payload'] as Map).cast<String, Object?>();
      final id = '${entity}_srv_${_seq + 1}';
      final row = <String, Object?>{
        ...payload,
        'id': id,
        'ownerId': 'own_a',
        'approvalStatus': 'pending',
        'status': entity == 'trip' ? 'pending_review' : null,
        'createdAt': _nowMs,
        'updatedAt': _nowMs,
        'photos': <Map<String, Object?>>[],
      };
      rows[_key(entity, id)] = row;
      clientIds[key] = id;
      _record(entity, id, row);
      results.add({
        'clientId': entry['clientId'],
        'status': 'applied',
        'serverId': id,
        'row': row,
      });
    }
    return _json({
      'results': results,
      'cursor': _seq,
      'serverTime': _nowMs,
    });
  }

  http.Response _changes(String? sinceRaw) {
    final since = int.tryParse(sinceRaw ?? '0') ?? 0;
    if (since == 0) {
      return _json({
        'cursor': _seq,
        'snapshot': true,
        'serverTime': _nowMs,
        'hasMore': false,
        'changes': [
          for (final entry in rows.entries)
            {
              'seq': 0,
              'entity': entry.key.split(':').first,
              'op': 'upsert',
              'rowId': entry.value['id'],
              'row': entry.value,
            },
        ],
      });
    }
    final after = changes
        .where((change) => (change['seq'] as int) > since)
        .toList();
    return _json({
      'cursor': after.isEmpty ? since : after.last['seq'],
      'snapshot': false,
      'serverTime': _nowMs,
      'hasMore': false,
      'changes': after,
    });
  }

  http.Response _upload(http.Request request, Uri url) {
    final entityType = url.queryParameters['entityType']!;
    final entityId = url.queryParameters['entityId']!;
    final id = 'att_srv_${files.length + 1}';
    files[id] = request.bodyBytes;
    final photo = <String, Object?>{
      'id': id,
      'filename': url.queryParameters['filename'],
      'mimeType': url.queryParameters['mimeType'],
      'byteSize': request.bodyBytes.length,
      'url': '/api/attachments/$id/content',
      'createdAt': _nowMs,
    };
    final row = rows[_key(entityType, entityId)];
    if (row != null) {
      final photos = ((row['photos'] as List?) ?? const []).toList();
      photos.add(photo);
      row['photos'] = photos;
      _record(entityType, entityId, row);
    }
    return _json({'attachment': photo}, status: 201);
  }

  void _record(String entity, String id, Map<String, Object?> row) {
    _seq += 1;
    changes.add({
      'seq': _seq,
      'entity': entity,
      'op': 'upsert',
      'rowId': id,
      'row': row,
    });
  }

  static String _key(String entity, String id) => '$entity:$id';

  static http.Response _json(Map<String, Object?> body, {int status = 200}) =>
      http.Response.bytes(
        utf8.encode(jsonEncode(body)),
        status,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
}

const _photoBytes = <int>[0xff, 0xd8, 0xff, 0xe0, 0x01, 0x02, 0x03];

Future<AppDatabase> _driverDatabase() async {
  final db = await openTestDatabase();
  await db
      .into(db.vehicles)
      .insert(
        VehiclesCompanion.insert(
          id: 'veh-local',
          registrationNumber: 'أ ب ج 1234',
          vehicleName: 'نقل 128',
          createdAt: 0,
          updatedAt: 0,
        ),
      );
  await db
      .into(db.drivers)
      .insert(
        DriversCompanion.insert(
          id: 'drv-local',
          fullName: 'محمود',
          phoneNumber: '01000000001',
          createdAt: 0,
          updatedAt: 0,
        ),
      );
  return db;
}

void main() {
  late Directory attachmentsRoot;

  setUp(() async {
    attachmentsRoot = await Directory.systemTemp.createTemp('fleet-sync-test');
  });

  tearDown(() async {
    if (await attachmentsRoot.exists()) {
      await attachmentsRoot.delete(recursive: true);
    }
  });

  test('an expense with its photo, recorded offline, reaches the owner side', () async {
    final server = FakeFleetServer();
    final driverDb = await _driverDatabase();
    final ownerDb = await openTestDatabase();
    final clock = FixedClock(DateTime.utc(2026, 12, 8, 6));

    final expenses = ExpenseRepository(
      db: driverDb,
      clock: clock,
      deviceId: 'dev-driver',
    );
    final expense = await expenses.create(
      category: ExpenseCategory.fuel,
      amount: const Money(310000, 'EGP'),
      driverId: 'drv-local',
      vehicleId: 'veh-local',
      description: 'فاتورة تموين',
    );
    final attachments = AttachmentService(
      repository: AttachmentRepository(
        db: driverDb,
        clock: clock,
        deviceId: 'dev-driver',
      ),
      root: attachmentsRoot,
    );
    await attachments.importBytes(
      ownerType: AttachmentOwnerType.expense,
      ownerId: expense.id,
      kind: AttachmentKind.receipt,
      bytes: _photoBytes,
      extension: '.jpg',
      mimeType: 'image/jpeg',
    );

    final driverSync = ServerSyncService(
      db: driverDb,
      api: ServerSyncApi(
        baseUrl: 'https://api.test',
        token: 'driver-token',
        client: server.client(),
      ),
      clock: clock,
      deviceId: 'dev-driver',
    );
    final ownerSync = ServerSyncService(
      db: ownerDb,
      api: ServerSyncApi(
        baseUrl: 'https://api.test',
        token: 'owner-token',
        client: server.client(),
      ),
      clock: FixedClock(DateTime.utc(2026, 12, 8, 6)),
      deviceId: 'dev-owner',
    );

    // Offline: the run fails, nothing leaves the phone, nothing is lost.
    server.online = false;
    final offline = await driverSync.syncNow();
    expect(offline.ok, isFalse);
    expect(offline.pending, 1, reason: 'the expense is still queued');
    expect(server.files, isEmpty);

    // The connection comes back.
    server.online = true;
    final run = await driverSync.syncNow();
    expect(run.error, isNull);
    expect(run.pushed, 1);
    expect(run.uploadedPhotos, 1, reason: 'the photo went up too');
    expect(run.pending, 0);
    expect(server.files, hasLength(1));

    // The owner side pulls and sees the expense with a URL for the photo.
    final ownerRun = await ownerSync.syncNow();
    expect(ownerRun.error, isNull);
    expect(ownerRun.pulled, greaterThan(0));

    final ownerExpenses = await ownerDb.select(ownerDb.expenses).get();
    expect(ownerExpenses, hasLength(1));
    expect(ownerExpenses.single.amountMinor, 310000);
    expect(ownerExpenses.single.description, 'فاتورة تموين');
    expect(ownerExpenses.single.approvalStatus, ApprovalStatus.pending);

    final ownerPhotos = await ownerDb.select(ownerDb.attachments).get();
    expect(ownerPhotos, hasLength(1));
    expect(ownerPhotos.single.remoteUrl, startsWith('/api/attachments/'));
    expect(ownerPhotos.single.ownerId, ownerExpenses.single.id);
    expect(ownerPhotos.single.byteSize, _photoBytes.length);

    // And the driver's own row knows the server id it landed on.
    final map = await (driverDb.select(
      driverDb.serverIdMap,
    )..where((t) => t.entityType.equals('expense'))).get();
    expect(map, hasLength(1));
    expect(map.single.localId, expense.id);
    expect(map.single.serverId, startsWith('expense_srv_'));
  });

  test('a phone whose clock is wrong does not lose its own entry', () async {
    final server = FakeFleetServer(serverTime: DateTime.utc(2026, 12, 8, 6));
    final driverDb = await _driverDatabase();
    // Three hours fast, the kind of skew a phone picks up in another country.
    final phoneClock = FixedClock(DateTime.utc(2026, 12, 8, 9));

    final expenses = ExpenseRepository(
      db: driverDb,
      clock: phoneClock,
      deviceId: 'dev-driver',
    );
    await expenses.create(
      category: ExpenseCategory.tolls,
      amount: const Money(3500, 'EGP'),
      driverId: 'drv-local',
      vehicleId: 'veh-local',
    );

    final sync = ServerSyncService(
      db: driverDb,
      api: ServerSyncApi(
        baseUrl: 'https://api.test',
        token: 'driver-token',
        client: server.client(),
      ),
      clock: phoneClock,
      deviceId: 'dev-driver',
    );

    final run = await sync.syncNow();
    expect(run.error, isNull);
    expect(run.pushed, 1);

    // The entry was stamped with the server's clock, not the phone's.
    final sent = server.receivedEntries.single['clientUpdatedAt'] as int;
    expect(sent, DateTime.utc(2026, 12, 8, 6).millisecondsSinceEpoch);
  });

  test('the same entry is never created twice', () async {
    final server = FakeFleetServer();
    final driverDb = await _driverDatabase();
    final clock = FixedClock(DateTime.utc(2026, 12, 8, 6));
    final expenses = ExpenseRepository(
      db: driverDb,
      clock: clock,
      deviceId: 'dev-driver',
    );
    await expenses.create(
      category: ExpenseCategory.food,
      amount: const Money(8000, 'EGP'),
      driverId: 'drv-local',
      vehicleId: 'veh-local',
    );
    final sync = ServerSyncService(
      db: driverDb,
      api: ServerSyncApi(
        baseUrl: 'https://api.test',
        token: 'driver-token',
        client: server.client(),
      ),
      clock: clock,
      deviceId: 'dev-driver',
    );

    final first = await sync.syncNow();
    expect(first.pushed, 1);
    final second = await sync.syncNow();
    expect(second.pushed, 0);
    expect(server.rows, hasLength(1));
  });
}
