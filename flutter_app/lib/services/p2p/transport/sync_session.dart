import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/time/clock.dart';
import '../../../database/app_database.dart';
import '../../../domain/enums.dart';
import '../../attachments/attachment_service.dart';
import '../sync_engine.dart';
import 'attachment_transfer.dart';
import 'sync_transport.dart';

class SyncSessionReport {
  int sent = 0;
  int filesSent = 0;
  int filesReceived = 0;
  int received = 0;
  int applied = 0;
  int duplicates = 0;
  int conflicts = 0;
  int failed = 0;
  int acknowledged = 0;

  bool get isEmpty => sent == 0 && received == 0;

  @override
  String toString() =>
      'sent=$sent received=$received applied=$applied duplicates=$duplicates '
      'conflicts=$conflicts failed=$failed acknowledged=$acknowledged '
      'filesSent=$filesSent filesReceived=$filesReceived';
}

/// Runs one sync session over a [SyncTransport].
///
/// Both sides push their pending outbox when the session opens, apply whatever
/// the other side sends through [SyncEngine], and acknowledge what they applied.
/// Applying is idempotent (the inbox table is keyed by operation id), so a
/// dropped ack only costs a resend, never a duplicate row.
class SyncSessionRunner {
  SyncSessionRunner({
    required this.transport,
    required this.engine,
    required this.db,
    required this.deviceId,
    required this.clock,
    this.batchSize = 100,
    this.idleTimeout = const Duration(seconds: 3),
    this.attachments,
  });

  final SyncTransport transport;
  final SyncEngine engine;
  final AppDatabase db;
  final String deviceId;
  final Clock clock;
  final int batchSize;

  /// How long to wait for the peer to answer before closing the session.
  final Duration idleTimeout;

  /// When set, attachment bytes are transferred in the same session: files
  /// queued in the outbox are pushed, and incoming files are verified and
  /// stored. Without it the session only exchanges metadata.
  final AttachmentService? attachments;

  Future<SyncSessionReport> run() async {
    final report = SyncSessionReport();
    final sessionId = const Uuid().v4();
    final awaitingAck = <String>{};

    /// SHA-256 of the files this side is still pushing. A file ack removes one.
    final pendingFiles = <String>{};
    final settled = Completer<void>();
    final receiver = attachments == null
        ? null
        : AttachmentReceiver(attachmentService: attachments!);
    late final StreamSubscription<SyncFrame> subscription;
    Timer? idleTimer;

    /// Restarts the idle countdown. Every frame the peer sends is proof it is
    /// still there, so a big file does not get cut off by the timeout.
    ///
    /// The session ends only after this much silence. Closing as soon as the
    /// last ack arrived used to race with a transfer the peer had already
    /// started: the ack drained, the session closed, and the file frames
    /// arrived into a dead session.
    void touch() {
      idleTimer?.cancel();
      idleTimer = Timer(idleTimeout, () {
        if (!settled.isCompleted) settled.complete();
      });
    }

    /// Frames are handled one at a time, in arrival order. The listener used to
    /// start an async handler per frame, which let a file ack overtake the
    /// chunks it referred to and let the session close mid-transfer.
    Future<void> handleFrame(SyncFrame frame) async {
      // The transport is a dedicated point-to-point link, so every frame on it
      // belongs to this session. The session id is carried for logging only:
      // both sides mint their own, and filtering on it would drop the peer's
      // frames.
      switch (frame.type) {
        case SyncFrameType.fileStart:
        case SyncFrameType.fileChunk:
        case SyncFrameType.fileEnd:
          final stored = await receiver?.handle(frame);
          if (stored != null) {
            report.filesReceived++;
            await transport.send(
              SyncFrame(
                type: SyncFrameType.fileAck,
                sessionId: sessionId,
                deviceId: deviceId,
                data: {'attachmentId': stored.id, 'sha256': stored.sha256},
              ),
            );
          }
        case SyncFrameType.fileAck:
          final sha = frame.data['sha256'] as String?;
          if (sha == null) break;
          final rows = await (db.select(
            db.syncOutbox,
          )..where((t) => t.entityType.equals('attachment'))).get();
          for (final row in rows) {
            final payload = jsonDecode(row.payloadJson) as Map<String, Object?>;
            if (payload['sha256'] != sha) continue;
            payload['fileTransferred'] = true;
            await (db.update(
              db.syncOutbox,
            )..where((t) => t.operationId.equals(row.operationId))).write(
              SyncOutboxCompanion(
                payloadJson: Value(jsonEncode(payload)),
                status: const Value(SyncOperationStatus.acknowledged),
                acknowledgedAt: Value(clock.nowEpochMillis()),
              ),
            );
            awaitingAck.remove(row.operationId);
          }
          pendingFiles.remove(sha);
        case SyncFrameType.fileReject:
          break;
        case SyncFrameType.hello:
          await transport.send(
            SyncFrame(
              type: SyncFrameType.helloAck,
              sessionId: sessionId,
              deviceId: deviceId,
            ),
          );
        case SyncFrameType.helloAck:
          break;
        case SyncFrameType.operations:
          report.received += frame.operations.length;
          final applied = <String>[];
          for (final operation in frame.operations) {
            final outcome = await engine.applyIncoming(operation);
            switch (outcome) {
              case SyncApplyOutcome.applied:
                report.applied++;
                applied.add(operation.operationId);
              case SyncApplyOutcome.duplicate:
                report.duplicates++;
                applied.add(operation.operationId);
              case SyncApplyOutcome.conflict:
                report.conflicts++;
              case SyncApplyOutcome.failed:
                report.failed++;
            }
          }
          await transport.send(
            SyncFrame(
              type: SyncFrameType.ack,
              sessionId: sessionId,
              deviceId: deviceId,
              operationIds: applied,
            ),
          );
        case SyncFrameType.ack:
          for (final operationId in frame.operationIds) {
            awaitingAck.remove(operationId);
            await (db.update(
              db.syncOutbox,
            )..where((t) => t.operationId.equals(operationId))).write(
              SyncOutboxCompanion(
                status: const Value(SyncOperationStatus.acknowledged),
                acknowledgedAt: Value(clock.nowEpochMillis()),
                lastAttemptAt: Value(clock.nowEpochMillis()),
              ),
            );
            report.acknowledged++;
          }
        case SyncFrameType.error:
          report.failed++;
      }
      touch();
    }

    var chain = Future<void>.value();
    subscription = transport.incoming.listen(
      (frame) {
        chain = chain.then((_) => handleFrame(frame)).catchError((
          Object error,
        ) {
          // A frame that cannot be handled is one failed operation, not the end
          // of the session.
          report.failed++;
        });
      },
      onDone: () {
        // The peer hung up: nothing more can arrive, so stop waiting on it.
        if (!settled.isCompleted) settled.complete();
      },
    );

    await transport.send(
      SyncFrame(
        type: SyncFrameType.hello,
        sessionId: sessionId,
        deviceId: deviceId,
      ),
    );

    final pending =
        await (db.select(db.syncOutbox)
              ..where((t) => t.status.equalsValue(SyncOperationStatus.pending))
              ..orderBy([(t) => OrderingTerm(expression: t.createdAt)])
              ..limit(batchSize))
            .get();
    if (pending.isNotEmpty) {
      final operations = [
        for (final row in pending) SyncOperation.fromOutbox(row),
      ];
      awaitingAck.addAll(operations.map((operation) => operation.operationId));
      await (db.update(
        db.syncOutbox,
      )..where((t) => t.operationId.isIn(awaitingAck.toList()))).write(
        SyncOutboxCompanion(
          status: const Value(SyncOperationStatus.inFlight),
          lastAttemptAt: Value(clock.nowEpochMillis()),
        ),
      );
      await transport.send(
        SyncFrame(
          type: SyncFrameType.operations,
          sessionId: sessionId,
          deviceId: deviceId,
          operations: operations,
        ),
      );
      report.sent = operations.length;
    }

    final attachmentService = attachments;
    if (attachmentService != null) {
      final queued =
          await (db.select(db.syncOutbox)..where(
                (t) =>
                    t.entityType.equals('attachment') &
                    t.status.isInValues(const [
                      SyncOperationStatus.pending,
                      SyncOperationStatus.inFlight,
                    ]),
              ))
              .get();
      final sender = AttachmentSender(
        transport: transport,
        sessionId: sessionId,
        deviceId: deviceId,
      );
      for (final row in queued) {
        final payload = jsonDecode(row.payloadJson) as Map<String, Object?>;
        if (payload['fileTransferred'] == true) continue;
        final attachment = await (db.select(
          db.attachments,
        )..where((t) => t.id.equals(row.entityId))).getSingleOrNull();
        if (attachment == null) continue;
        final file = File(attachment.localPath);
        if (!await file.exists()) continue;
        pendingFiles.add(attachment.sha256);
        await sender.send(attachment, await file.readAsBytes());
        report.filesSent++;
      }
    }

    touch();
    await settled.future;
    idleTimer?.cancel();
    await subscription.cancel();
    // Let a frame that is already being handled finish before the caller closes
    // the transport or the database.
    await chain.timeout(const Duration(seconds: 2), onTimeout: () {});
    return report;
  }

  /// Convenience for logs and tests: the payload of an operation as JSON.
  static String describe(SyncOperation operation) =>
      jsonEncode(operation.toJson());
}
