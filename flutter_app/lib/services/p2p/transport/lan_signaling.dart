import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// One signalling message between two devices.
///
/// Kept deliberately small and JSON-only so it can travel over a UDP datagram,
/// a QR code or a copied text block without a second format.
class SignalingMessage {
  const SignalingMessage({
    required this.kind,
    required this.deviceId,
    required this.displayName,
    this.sessionId,
    this.sdp,
    this.candidate,
    this.sdpMid,
    this.sdpMLineIndex,
  });

  final SignalingKind kind;
  final String deviceId;
  final String displayName;
  final String? sessionId;
  final String? sdp;
  final String? candidate;
  final String? sdpMid;
  final int? sdpMLineIndex;

  Map<String, Object?> toJson() => {
    'v': 1,
    'kind': kind.name,
    'deviceId': deviceId,
    'name': displayName,
    if (sessionId != null) 'sessionId': sessionId,
    if (sdp != null) 'sdp': sdp,
    if (candidate != null) 'candidate': candidate,
    if (sdpMid != null) 'sdpMid': sdpMid,
    if (sdpMLineIndex != null) 'sdpMLineIndex': sdpMLineIndex,
  };

  String encode() => jsonEncode(toJson());

  factory SignalingMessage.fromJson(Map<String, Object?> json) =>
      SignalingMessage(
        kind: SignalingKind.values.byName(json['kind']! as String),
        deviceId: json['deviceId']! as String,
        displayName: (json['name'] as String?) ?? '',
        sessionId: json['sessionId'] as String?,
        sdp: json['sdp'] as String?,
        candidate: json['candidate'] as String?,
        sdpMid: json['sdpMid'] as String?,
        sdpMLineIndex: (json['sdpMLineIndex'] as num?)?.toInt(),
      );

  static SignalingMessage decode(String raw) =>
      SignalingMessage.fromJson(jsonDecode(raw) as Map<String, Object?>);
}

enum SignalingKind { announce, offer, answer, candidate, bye }

class SignalingPeer {
  const SignalingPeer({
    required this.deviceId,
    required this.displayName,
    required this.address,
    required this.port,
  });

  final String deviceId;
  final String displayName;
  final InternetAddress address;
  final int port;
}

/// LAN signalling over UDP broadcast.
///
/// Each device announces itself on the local network; a peer that wants to pair
/// sends an offer straight back to the announcer's address, and the answer and
/// ICE candidates follow the same path. Nothing leaves the local network and no
/// server is involved.
///
/// Same caveat as the transport: no device here, so this is compile-checked,
/// not field-tested. Some corporate and guest Wi-Fi networks block broadcast,
/// which is why the manual offer/answer code path exists as a fallback.
class LanSignaling {
  LanSignaling({
    required this.deviceId,
    required this.displayName,
    this.port = 45911,
    this.broadcastAddress = '255.255.255.255',
    this.announceInterval = const Duration(seconds: 5),
  });

  final String deviceId;
  final String displayName;
  final int port;
  final String broadcastAddress;
  final Duration announceInterval;

  final StreamController<SignalingPeer> _peers =
      StreamController<SignalingPeer>.broadcast();
  final StreamController<SignalingMessage> _messages =
      StreamController<SignalingMessage>.broadcast();

  RawDatagramSocket? _socket;
  Timer? _announceTimer;

  Stream<SignalingPeer> get peers => _peers.stream;
  Stream<SignalingMessage> get messages => _messages.stream;

  Future<void> start() async {
    if (_socket != null) return;
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, port);
    socket.broadcastEnabled = true;
    socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      final datagram = socket.receive();
      if (datagram == null) return;
      _handle(datagram);
    });
    _socket = socket;
    _announceTimer = Timer.periodic(announceInterval, (_) => announce());
    await announce();
  }

  Future<void> announce() async {
    await broadcast(
      SignalingMessage(
        kind: SignalingKind.announce,
        deviceId: deviceId,
        displayName: displayName,
      ),
    );
  }

  Future<void> broadcast(SignalingMessage message) async {
    final socket = _socket;
    if (socket == null) throw StateError('signalling is not started');
    final bytes = utf8.encode(message.encode());
    socket.send(bytes, InternetAddress(broadcastAddress), port);
  }

  Future<void> sendTo(InternetAddress address, SignalingMessage message) async {
    final socket = _socket;
    if (socket == null) throw StateError('signalling is not started');
    socket.send(utf8.encode(message.encode()), address, port);
  }

  void _handle(Datagram datagram) {
    SignalingMessage message;
    try {
      message = SignalingMessage.decode(utf8.decode(datagram.data));
    } catch (_) {
      // Ignore anything that is not one of our messages: the port is shared
      // with whatever else the network broadcasts.
      return;
    }
    if (message.deviceId == deviceId) return;
    if (message.kind == SignalingKind.announce) {
      if (!_peers.isClosed) {
        _peers.add(
          SignalingPeer(
            deviceId: message.deviceId,
            displayName: message.displayName,
            address: datagram.address,
            port: datagram.port,
          ),
        );
      }
      return;
    }
    if (!_messages.isClosed) _messages.add(message);
  }

  Future<void> stop() async {
    _announceTimer?.cancel();
    _announceTimer = null;
    _socket?.close();
    _socket = null;
    await _peers.close();
    await _messages.close();
  }
}
