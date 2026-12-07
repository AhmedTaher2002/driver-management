import 'dart:convert';
import 'dart:typed_data';

import '../../../database/app_database.dart';
import '../../../domain/enums.dart';
import '../../attachments/attachment_service.dart';
import 'sync_transport.dart';

/// Splits a file into data-channel sized pieces.
///
/// 48 KB of bytes becomes about 64 KB of base64 text, comfortably under the
/// 256 KB message limit most WebRTC stacks negotiate, with room for the JSON
/// envelope.
class AttachmentChunker {
  const AttachmentChunker({this.chunkSize = 48 * 1024});

  final int chunkSize;

  List<Uint8List> split(Uint8List bytes) {
    final chunks = <Uint8List>[];
    for (var offset = 0; offset < bytes.length; offset += chunkSize) {
      final end = (offset + chunkSize < bytes.length)
          ? offset + chunkSize
          : bytes.length;
      chunks.add(Uint8List.sublistView(bytes, offset, end));
    }
    return chunks;
  }
}

/// Sends one attachment over a sync transport as start / chunks / end frames.
///
/// The receiver verifies the SHA-256 before it stores anything, so a truncated
/// or tampered file is rejected instead of being recorded as a valid photo.
class AttachmentSender {
  AttachmentSender({
    required this.transport,
    required this.sessionId,
    required this.deviceId,
    this.chunker = const AttachmentChunker(),
  });

  final SyncTransport transport;
  final String sessionId;
  final String deviceId;
  final AttachmentChunker chunker;

  Future<void> send(Attachment attachment, List<int> bytes) async {
    final chunks = chunker.split(Uint8List.fromList(bytes));
    await transport.send(
      SyncFrame(
        type: SyncFrameType.fileStart,
        sessionId: sessionId,
        deviceId: deviceId,
        data: {
          'attachmentId': attachment.id,
          'ownerType': attachment.ownerType.name,
          'ownerId': attachment.ownerId,
          'kind': attachment.kind.name,
          'mimeType': attachment.mimeType,
          'byteSize': attachment.byteSize,
          'sha256': attachment.sha256,
          'chunks': chunks.length,
        },
      ),
    );
    for (var index = 0; index < chunks.length; index++) {
      await transport.send(
        SyncFrame(
          type: SyncFrameType.fileChunk,
          sessionId: sessionId,
          deviceId: deviceId,
          data: {
            'attachmentId': attachment.id,
            'index': index,
            'bytes': base64Encode(chunks[index]),
          },
        ),
      );
    }
    await transport.send(
      SyncFrame(
        type: SyncFrameType.fileEnd,
        sessionId: sessionId,
        deviceId: deviceId,
        data: {'attachmentId': attachment.id},
      ),
    );
  }
}

class _IncomingFile {
  _IncomingFile({required this.meta});

  final Map<String, Object?> meta;
  final List<Uint8List?> chunks = [];
  int received = 0;
}

/// Rebuilds files received over a sync transport and stores them locally.
class AttachmentReceiver {
  AttachmentReceiver({
    required this.attachmentService,
    this.maxBytes = 64 * 1024 * 1024,
  });

  final AttachmentService attachmentService;
  final int maxBytes;

  final Map<String, _IncomingFile> _open = {};

  /// Files that started arriving and have not finished yet. A session must not
  /// close while this is above zero.
  int get openTransfers => _open.length;

  /// Handles one frame. Returns the stored attachment when a file completes.
  Future<Attachment?> handle(SyncFrame frame) async {
    switch (frame.type) {
      case SyncFrameType.fileStart:
        final id = frame.data['attachmentId'] as String?;
        final byteSize = (frame.data['byteSize'] as num?)?.toInt() ?? 0;
        if (id == null) return null;
        if (byteSize > maxBytes) {
          _open.remove(id);
          return null;
        }
        final chunks = (frame.data['chunks'] as num?)?.toInt() ?? 0;
        final incoming = _IncomingFile(meta: frame.data)
          ..chunks.addAll(List<Uint8List?>.filled(chunks, null));
        _open[id] = incoming;
      case SyncFrameType.fileChunk:
        final id = frame.data['attachmentId'] as String?;
        final index = (frame.data['index'] as num?)?.toInt();
        final encoded = frame.data['bytes'] as String?;
        if (id == null || index == null || encoded == null) return null;
        final incoming = _open[id];
        if (incoming == null || index < 0 || index >= incoming.chunks.length)
          return null;
        final bytes = base64Decode(encoded);
        incoming.chunks[index] = bytes;
        incoming.received += bytes.length;
      case SyncFrameType.fileEnd:
        final id = frame.data['attachmentId'] as String?;
        if (id == null) return null;
        final incoming = _open.remove(id);
        if (incoming == null) return null;
        if (incoming.chunks.any((chunk) => chunk == null)) return null;
        final builder = BytesBuilder(copy: false);
        for (final chunk in incoming.chunks) {
          builder.add(chunk!);
        }
        final bytes = builder.takeBytes();
        final expectedSize =
            (incoming.meta['byteSize'] as num?)?.toInt() ?? bytes.length;
        if (bytes.length != expectedSize) return null;
        return attachmentService.importBytes(
          ownerType: AttachmentOwnerType.values.byName(
            incoming.meta['ownerType']! as String,
          ),
          ownerId: incoming.meta['ownerId']! as String,
          kind: AttachmentKind.values.byName(incoming.meta['kind']! as String),
          bytes: bytes,
          extension: _extensionOf(incoming.meta['mimeType'] as String? ?? ''),
          expectedSha256: incoming.meta['sha256'] as String?,
        );
      case SyncFrameType.fileReject:
        final id = frame.data['attachmentId'] as String?;
        if (id != null) _open.remove(id);
      case SyncFrameType.hello:
      case SyncFrameType.helloAck:
      case SyncFrameType.operations:
      case SyncFrameType.ack:
      case SyncFrameType.error:
      case SyncFrameType.fileAck:
        return null;
    }
    return null;
  }

  static String _extensionOf(String mimeType) {
    switch (mimeType) {
      case 'image/jpeg':
        return '.jpg';
      case 'image/png':
        return '.png';
      case 'image/heic':
        return '.heic';
      case 'image/webp':
        return '.webp';
      case 'application/pdf':
        return '.pdf';
      default:
        return '.bin';
    }
  }
}
