import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart' show RTCIceCandidate;
import 'package:uuid/uuid.dart';

import 'transport/lan_signaling.dart';
import 'transport/sync_session.dart';
import 'transport/sync_transport.dart';
import 'transport/webrtc_transport.dart';

/// Pairs with a nearby device and runs one sync session over it.
///
/// Flow: create a WebRTC offer, send it to the peer's UDP address, wait for the
/// answer, exchange ICE candidates, then hand the open channel to
/// [SyncSessionRunner]. Everything stays on the local network.
///
/// Not verified on a device: there is no Android/iOS hardware here. The parts
/// below the transport (session, applying, acknowledgement) are covered by
/// tests; the pairing itself needs two phones on one network.
class SyncCoordinator {
  SyncCoordinator({
    required this.signaling,
    required this.runnerFactory,
    this.transportFactory = _newTransport,
    this.answerTimeout = const Duration(seconds: 20),
  });

  final LanSignaling signaling;
  final SyncSessionRunner Function(SyncTransport transport) runnerFactory;
  final WebRtcSyncTransport Function() transportFactory;
  final Duration answerTimeout;

  static WebRtcSyncTransport _newTransport() => WebRtcSyncTransport();

  Future<void> start() => signaling.start();

  Future<void> stop() => signaling.stop();

  Stream<SignalingPeer> get peers => signaling.peers;

  Future<SyncSessionReport> syncWith(SignalingPeer peer) async {
    final transport = transportFactory();
    final sessionId = const Uuid().v4();
    final answer = Completer<String>();
    final subscriptions = <StreamSubscription<Object?>>[];

    subscriptions.add(
      signaling.messages.listen((message) {
        if (message.sessionId != sessionId) return;
        if (message.kind == SignalingKind.answer &&
            message.sdp != null &&
            !answer.isCompleted) {
          answer.complete(message.sdp!);
        } else if (message.kind == SignalingKind.candidate &&
            message.candidate != null) {
          transport.addRemoteCandidate(
            RTCIceCandidate(
              message.candidate,
              message.sdpMid ?? '0',
              message.sdpMLineIndex ?? 0,
            ),
          );
        }
      }),
    );
    subscriptions.add(
      transport.localCandidates.listen((candidate) {
        final value = candidate.candidate;
        if (value == null) return;
        signaling.sendTo(
          peer.address,
          SignalingMessage(
            kind: SignalingKind.candidate,
            deviceId: signaling.deviceId,
            displayName: signaling.displayName,
            sessionId: sessionId,
            candidate: value,
            sdpMid: candidate.sdpMid,
            sdpMLineIndex: candidate.sdpMLineIndex,
          ),
        );
      }),
    );

    try {
      final offer = await transport.createOffer();
      await signaling.sendTo(
        peer.address,
        SignalingMessage(
          kind: SignalingKind.offer,
          deviceId: signaling.deviceId,
          displayName: signaling.displayName,
          sessionId: sessionId,
          sdp: offer,
        ),
      );
      final answerSdp = await answer.future.timeout(answerTimeout);
      await transport.acceptAnswer(answerSdp);
      return await runnerFactory(transport).run();
    } finally {
      for (final subscription in subscriptions) {
        await subscription.cancel();
      }
      await transport.close();
    }
  }

  /// Answering side: applies an offer and returns the answer SDP to send back.
  Future<String> answerOffer(WebRtcSyncTransport transport, String offerSdp) =>
      transport.acceptOffer(offerSdp);
}
