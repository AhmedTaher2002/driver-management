import 'package:flutter_test/flutter_test.dart';
import 'package:fleet_system/services/p2p/transport/lan_signaling.dart';

void main() {
  test('offer and answer messages survive a JSON round trip', () {
    const offer = SignalingMessage(
      kind: SignalingKind.offer,
      deviceId: 'device-a',
      displayName: 'Admin device',
      sessionId: 'session-1',
      sdp: 'v=0\r\no=- 1 1 IN IP4 127.0.0.1\r\n',
    );
    final decoded = SignalingMessage.decode(offer.encode());

    expect(decoded.kind, SignalingKind.offer);
    expect(decoded.deviceId, 'device-a');
    expect(decoded.sessionId, 'session-1');
    expect(decoded.sdp, offer.sdp);
  });

  test('an ICE candidate carries its m-line index', () {
    const candidate = SignalingMessage(
      kind: SignalingKind.candidate,
      deviceId: 'device-b',
      displayName: 'Driver device',
      candidate: 'candidate:1 1 udp 2130706431 192.168.1.5 51234 typ host',
      sdpMid: '0',
      sdpMLineIndex: 0,
    );
    final decoded = SignalingMessage.decode(candidate.encode());

    expect(decoded.kind, SignalingKind.candidate);
    expect(decoded.sdpMLineIndex, 0);
    expect(decoded.candidate, contains('192.168.1.5'));
  });

  test('an announce message has no sdp fields', () {
    const announce = SignalingMessage(
      kind: SignalingKind.announce,
      deviceId: 'device-a',
      displayName: 'Admin',
    );
    final json = announce.toJson();

    expect(json.containsKey('sdp'), isFalse);
    expect(
      SignalingMessage.decode(announce.encode()).kind,
      SignalingKind.announce,
    );
  });
}
