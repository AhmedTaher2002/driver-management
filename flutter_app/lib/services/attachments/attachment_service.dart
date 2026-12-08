import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:path/path.dart' as p;

import '../../data/repositories/attachment_repository.dart';
import '../../database/app_database.dart';
import '../../domain/enums.dart';

/// Stores attachment bytes on the device and records them in the database.
///
/// Files are copied into `<root>/<ownerType>/<ownerId>/<attachmentId><ext>` and
/// never referenced from their original location, because the gallery or camera
/// cache can be cleared by the OS at any time. The SHA-256 is computed from the
/// copied bytes so verification and de-duplication both work on what is
/// actually stored.
class AttachmentService {
  AttachmentService({
    required this.repository,
    required this.root,
    this.onReceiptSaved,
  });

  final AttachmentRepository repository;
  final Directory root;

  /// Called right after a receipt photo for an expense is stored, with the
  /// expense id and the stored bytes. The app uses it to make the small
  /// thumbnail that rides with the expense row. Runs on the device, offline.
  final Future<void> Function(String expenseId, List<int> bytes)? onReceiptSaved;

  Future<void> _afterReceiptStored({
    required AttachmentOwnerType ownerType,
    required String ownerId,
    required AttachmentKind kind,
    required List<int> bytes,
  }) async {
    if (ownerType != AttachmentOwnerType.expense) return;
    if (kind != AttachmentKind.receipt) return;
    await onReceiptSaved?.call(ownerId, bytes);
  }

  /// Stores bytes that arrived over the network. The SHA-256 is verified
  /// against [expectedSha256] before anything is written, so a truncated or
  /// tampered transfer is rejected instead of being recorded as a valid photo.
  Future<Attachment> importBytes({
    required AttachmentOwnerType ownerType,
    required String ownerId,
    required AttachmentKind kind,
    required List<int> bytes,
    required String extension,
    String? expectedSha256,
    String? mimeType,
  }) async {
    if (bytes.isEmpty) {
      throw ArgumentError('attachment bytes are empty');
    }
    final digest = crypto.sha256.convert(bytes).toString();
    if (expectedSha256 != null && expectedSha256 != digest) {
      throw AttachmentIntegrityException(expectedSha256, digest);
    }
    final directory = Directory(p.join(root.path, ownerType.name, ownerId));
    await directory.create(recursive: true);
    final id =
        'att-${digest.substring(0, 16)}-${DateTime.now().microsecondsSinceEpoch}';
    final target = File(p.join(directory.path, '$id$extension'));
    await target.writeAsBytes(bytes, flush: true);
    final attachment = await repository.add(
      ownerType: ownerType,
      ownerId: ownerId,
      kind: kind,
      localPath: target.path,
      mimeType: mimeType ?? _mimeFor(extension),
      byteSize: bytes.length,
      sha256: digest,
      announceToPeers: false,
    );
    await _afterReceiptStored(
      ownerType: ownerType,
      ownerId: ownerId,
      kind: kind,
      bytes: bytes,
    );
    return attachment;
  }

  Future<Attachment> importFile({
    required AttachmentOwnerType ownerType,
    required String ownerId,
    required AttachmentKind kind,
    required File source,
    String? mimeType,
    /// When the photo was captured on the device camera. Stored with the
    /// attachment so the same-day rule can be checked later.
    DateTime? capturedAt,
  }) async {
    if (!await source.exists()) {
      throw ArgumentError('attachment source does not exist: ${source.path}');
    }
    final bytes = await source.readAsBytes();
    if (bytes.isEmpty) {
      throw ArgumentError('attachment source is empty: ${source.path}');
    }
    final extension = p.extension(source.path).toLowerCase();
    final digest = crypto.sha256.convert(bytes).toString();
    final directory = Directory(p.join(root.path, ownerType.name, ownerId));
    await directory.create(recursive: true);
    final id =
        'att-${digest.substring(0, 16)}-${DateTime.now().microsecondsSinceEpoch}';
    final target = File(p.join(directory.path, '$id$extension'));
    await target.writeAsBytes(bytes, flush: true);
    final attachment = await repository.add(
      ownerType: ownerType,
      ownerId: ownerId,
      kind: kind,
      localPath: target.path,
      mimeType: mimeType ?? _mimeFor(extension),
      byteSize: bytes.length,
      sha256: digest,
      capturedAtMs: capturedAt?.millisecondsSinceEpoch,
    );
    await _afterReceiptStored(
      ownerType: ownerType,
      ownerId: ownerId,
      kind: kind,
      bytes: bytes,
    );
    return attachment;
  }

  Future<File?> fileOf(Attachment attachment) async {
    final file = File(attachment.localPath);
    return await file.exists() ? file : null;
  }

  /// Removes the row and the stored bytes. A missing file is not an error: the
  /// row still has to go so the UI stops offering a broken attachment.
  Future<void> delete(Attachment attachment) async {
    await repository.remove(attachment);
    final file = File(attachment.localPath);
    if (await file.exists()) {
      await file.delete();
    }
  }

  static String _mimeFor(String extension) {
    switch (extension) {
      case '.jpg':
      case '.jpeg':
        return 'image/jpeg';
      case '.png':
        return 'image/png';
      case '.heic':
        return 'image/heic';
      case '.webp':
        return 'image/webp';
      case '.pdf':
        return 'application/pdf';
      default:
        return 'application/octet-stream';
    }
  }
}

class AttachmentIntegrityException implements Exception {
  AttachmentIntegrityException(this.expected, this.actual);

  final String expected;
  final String actual;

  @override
  String toString() =>
      'AttachmentIntegrityException(expected: $expected, actual: $actual)';
}
