import 'dart:async';

import '../sync_engine.dart';

/// One message on a sync link.
///
/// Frames are transport agnostic: the same JSON shape travels over a WebRTC
/// data channel today and could travel over a file or a relay later.
class SyncFrame {
  const SyncFrame({
    required this.type,
    required this.sessionId,
    required this.deviceId,
    this.operations = const [],
    this.operationIds = const [],
    this.message,
    this.data = const {},
  });

  final SyncFrameType type;
  final String sessionId;
  final String deviceId;
  final List<SyncOperation> operations;
  final List<String> operationIds;
  final String? message;

  /// Attachment transfer payloads (file metadata, chunks, acknowledgements).
  final Map<String, Object?> data;

  Map<String, Object?> toJson() => {
    'type': type.name,
    'sessionId': sessionId,
    'deviceId': deviceId,
    if (operations.isNotEmpty)
      'operations': [for (final operation in operations) operation.toJson()],
    if (operationIds.isNotEmpty) 'operationIds': operationIds,
    if (message != null) 'message': message,
    if (data.isNotEmpty) 'data': data,
  };

  factory SyncFrame.fromJson(Map<String, Object?> json) => SyncFrame(
    type: SyncFrameType.values.byName(json['type']! as String),
    sessionId: json['sessionId']! as String,
    deviceId: json['deviceId']! as String,
    operations: [
      for (final operation in (json['operations'] as List? ?? const []))
        SyncOperation.fromJson((operation as Map).cast<String, Object?>()),
    ],
    operationIds: [
      for (final id in (json['operationIds'] as List? ?? const []))
        id as String,
    ],
    message: json['message'] as String?,
    data: (json['data'] as Map?)?.cast<String, Object?>() ?? const {},
  );
}

enum SyncFrameType {
  hello,
  helloAck,
  operations,
  ack,
  error,
  fileStart,
  fileChunk,
  fileEnd,
  fileAck,
  fileReject,
}

/// A connected or connectable link between two devices.
abstract class SyncTransport {
  Stream<SyncFrame> get incoming;

  Future<void> send(SyncFrame frame);

  Future<void> close();
}

/// A pair of transports wired directly to each other, used by tests and by any
/// future in-process transport. Delivery is asynchronous, like a real link.
class InMemorySyncChannel {
  InMemorySyncChannel._(this.a, this.b);

  factory InMemorySyncChannel.pair() {
    final aToB = StreamController<SyncFrame>.broadcast();
    final bToA = StreamController<SyncFrame>.broadcast();
    final a = _InMemoryTransport(incoming: bToA.stream, outgoing: aToB);
    final b = _InMemoryTransport(incoming: aToB.stream, outgoing: bToA);
    return InMemorySyncChannel._(a, b);
  }

  final SyncTransport a;
  final SyncTransport b;

  Future<void> close() async {
    await a.close();
    await b.close();
  }
}

class _InMemoryTransport implements SyncTransport {
  _InMemoryTransport({
    required this.incoming,
    required StreamController<SyncFrame> outgoing,
  }) : _outgoing = outgoing;

  @override
  final Stream<SyncFrame> incoming;

  final StreamController<SyncFrame> _outgoing;
  bool _closed = false;

  @override
  Future<void> send(SyncFrame frame) async {
    if (_closed) throw StateError('transport is closed');
    // A microtask hop so send() never delivers synchronously: real links do not.
    await Future<void>.delayed(Duration.zero);
    if (!_outgoing.isClosed) _outgoing.add(frame);
  }

  @override
  Future<void> close() async {
    _closed = true;
    if (!_outgoing.isClosed) await _outgoing.close();
  }
}
