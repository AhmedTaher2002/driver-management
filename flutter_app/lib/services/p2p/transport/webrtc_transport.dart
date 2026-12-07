import 'dart:async';
import 'dart:convert';

import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'sync_transport.dart';

/// WebRTC data-channel transport between two devices.
///
/// Scope and honesty:
/// * Configured for the same local network: no STUN and no TURN, so it will not
///   connect across networks or through symmetric NAT. That is deliberate for
///   an offline-first fleet tool, and adding TURN later is a configuration
///   change, not a redesign.
/// * The signalling channel (offer/answer/candidates) is provided by the
///   caller - see [LanSignaling] for the LAN UDP version and the manual code
///   path.
/// * **Not verified on a device.** There is no Android/iOS hardware in this
///   environment, so this class is compile-checked only. Treat a two-device
///   sync proof as outstanding work.
class WebRtcSyncTransport implements SyncTransport {
  WebRtcSyncTransport({
    this.iceServers = const [],
    this.channelLabel = 'fleet-sync',
  });

  final List<Map<String, dynamic>> iceServers;
  final String channelLabel;

  final StreamController<SyncFrame> _incoming =
      StreamController<SyncFrame>.broadcast();
  final StreamController<RTCIceCandidate> _localCandidates =
      StreamController<RTCIceCandidate>.broadcast();

  RTCPeerConnection? _peer;
  RTCDataChannel? _channel;
  bool _closed = false;

  @override
  Stream<SyncFrame> get incoming => _incoming.stream;

  /// Local ICE candidates the caller has to hand to the peer through signalling.
  Stream<RTCIceCandidate> get localCandidates => _localCandidates.stream;

  bool get isOpen => _channel?.state == RTCDataChannelState.RTCDataChannelOpen;

  Future<void> _ensurePeer() async {
    if (_peer != null) return;
    _peer = await createPeerConnection({
      'iceServers': iceServers,
      'sdpSemantics': 'unified-plan',
    });
    _peer!.onIceCandidate = (candidate) {
      if (candidate.candidate == null) return;
      if (!_localCandidates.isClosed) _localCandidates.add(candidate);
    };
    _peer!.onDataChannel = (channel) {
      _attachChannel(channel);
    };
    _peer!.onConnectionState = (state) {
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        _incoming.addError(StateError('peer connection failed'));
      }
    };
  }

  void _attachChannel(RTCDataChannel channel) {
    _channel = channel;
    channel.onDataChannelState = (state) {
      if (state == RTCDataChannelState.RTCDataChannelClosed &&
          !_incoming.isClosed) {
        _incoming.addError(StateError('data channel closed'));
      }
    };
    channel.onMessage = (message) {
      if (message.isBinary) return;
      try {
        final json = jsonDecode(message.text) as Map<String, Object?>;
        if (!_incoming.isClosed) _incoming.add(SyncFrame.fromJson(json));
      } catch (error) {
        if (!_incoming.isClosed)
          _incoming.addError(StateError('malformed sync frame'));
      }
    };
  }

  /// Initiator side: creates the data channel and returns the offer SDP.
  Future<String> createOffer() async {
    await _ensurePeer();
    _attachChannel(
      await _peer!.createDataChannel(channelLabel, RTCDataChannelInit()),
    );
    final offer = await _peer!.createOffer();
    await _peer!.setLocalDescription(offer);
    return offer.sdp ?? '';
  }

  /// Responder side: applies the offer and returns the answer SDP.
  Future<String> acceptOffer(String sdp) async {
    await _ensurePeer();
    await _peer!.setRemoteDescription(RTCSessionDescription(sdp, 'offer'));
    final answer = await _peer!.createAnswer();
    await _peer!.setLocalDescription(answer);
    return answer.sdp ?? '';
  }

  /// Initiator side: applies the answer.
  Future<void> acceptAnswer(String sdp) async {
    await _ensurePeer();
    await _peer!.setRemoteDescription(RTCSessionDescription(sdp, 'answer'));
  }

  Future<void> addRemoteCandidate(RTCIceCandidate candidate) async {
    await _ensurePeer();
    await _peer!.addCandidate(candidate);
  }

  @override
  Future<void> send(SyncFrame frame) async {
    final channel = _channel;
    if (channel == null ||
        channel.state != RTCDataChannelState.RTCDataChannelOpen) {
      throw StateError('sync channel is not open');
    }
    await channel.send(RTCDataChannelMessage(jsonEncode(frame.toJson())));
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _channel?.close();
    await _peer?.close();
    await _incoming.close();
    await _localCandidates.close();
  }
}
