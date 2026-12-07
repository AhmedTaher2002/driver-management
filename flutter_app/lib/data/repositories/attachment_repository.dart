import 'dart:convert';

import 'package:drift/drift.dart';

import '../../database/app_database.dart';
import '../../domain/enums.dart';
import 'base.dart';

/// Metadata for files stored on the device (fuel meter photos, receipts,
/// loading and unloading photos, documents).
///
/// The bytes live in the app documents directory; this table keeps the path,
/// size and SHA-256 so a file can be verified and so sync can tell whether two
/// devices already hold the same bytes.
class AttachmentRepository extends RepositoryBase {
  AttachmentRepository({
    required super.db,
    required super.clock,
    super.deviceId,
  });

  Future<Attachment> add({
    required AttachmentOwnerType ownerType,
    required String ownerId,
    required AttachmentKind kind,
    required String localPath,
    required String mimeType,
    required int byteSize,
    required String sha256,
    /// When the photo itself was captured. Defaults to the import time, which
    /// is the same thing for a photo taken in the app camera.
    int? capturedAtMs,
    bool announceToPeers = true,
  }) async {
    final id = newId();
    final now = nowMs();
    await db.transaction(() async {
      await db
          .into(db.attachments)
          .insert(
            AttachmentsCompanion.insert(
              id: id,
              ownerType: ownerType,
              ownerId: ownerId,
              kind: kind,
              localPath: localPath,
              mimeType: mimeType,
              byteSize: byteSize,
              sha256: sha256,
              createdAt: capturedAtMs ?? now,
            ),
          );
      await audit(
        action: AuditAction.create,
        entityType: 'attachment',
        entityId: id,
        afterJson: jsonEncode({
          'ownerType': ownerType.name,
          'ownerId': ownerId,
          'kind': kind.name,
          'byteSize': byteSize,
          'sha256': sha256,
        }),
      );
      // Only the metadata is queued. The bytes travel over the sync channel and
      // the flag flips to true once the peer acknowledges the file. A file that
      // arrived from a peer is not announced back to it.
      if (announceToPeers) {
        await enqueueSync(
          entityType: 'attachment',
          entityId: id,
          operationType: SyncOperationType.create,
          payload: {
            'id': id,
            'ownerType': ownerType.name,
            'ownerId': ownerId,
            'kind': kind.name,
            'mimeType': mimeType,
            'byteSize': byteSize,
            'sha256': sha256,
            'fileTransferred': false,
          },
        );
      }
    });
    return (await (db.select(
      db.attachments,
    )..where((t) => t.id.equals(id))).getSingle());
  }

  Future<List<Attachment>> listFor(
    AttachmentOwnerType ownerType,
    String ownerId,
  ) =>
      (db.select(db.attachments)
            ..where(
              (t) =>
                  t.ownerType.equalsValue(ownerType) &
                  t.ownerId.equals(ownerId),
            )
            ..orderBy([
              (t) => OrderingTerm(
                expression: t.createdAt,
                mode: OrderingMode.desc,
              ),
            ]))
          .get();

  Stream<List<Attachment>> watchFor(
    AttachmentOwnerType ownerType,
    String ownerId,
  ) =>
      (db.select(db.attachments)
            ..where(
              (t) =>
                  t.ownerType.equalsValue(ownerType) &
                  t.ownerId.equals(ownerId),
            )
            ..orderBy([
              (t) => OrderingTerm(
                expression: t.createdAt,
                mode: OrderingMode.desc,
              ),
            ]))
          .watch();

  Future<void> remove(Attachment attachment) async {
    await db.transaction(() async {
      await (db.delete(
        db.attachments,
      )..where((t) => t.id.equals(attachment.id))).go();
      await audit(
        action: AuditAction.deactivate,
        entityType: 'attachment',
        entityId: attachment.id,
        beforeJson: jsonEncode({
          'localPath': attachment.localPath,
          'sha256': attachment.sha256,
        }),
      );
      await enqueueSync(
        entityType: 'attachment',
        entityId: attachment.id,
        operationType: SyncOperationType.delete,
        payload: {'id': attachment.id},
      );
    });
  }
}
