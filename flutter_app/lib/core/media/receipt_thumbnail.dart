import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// A receipt photo shrunk on the phone, at the moment it is saved.
///
/// The full-size picture stays on the driver's device. What travels with the
/// expense row is this small JPEG, base64 encoded, so the owner can still see
/// the receipt on a deployment that has no photo bucket at all. Nothing here
/// touches the network: it runs offline, when the photo is added.
class ReceiptThumbnail {
  const ReceiptThumbnail._();

  /// Ceiling for the encoded JPEG. The server refuses anything above 220000
  /// base64 characters (about 165 KB of bytes); this is the phone's own cap,
  /// well under it.
  static const int maxBytes = 150 * 1024;

  /// Longest edge in pixels. Enough to read a receipt on a phone screen.
  static const int maxEdge = 1024;

  /// Smallest edge the loop will step down to before giving up on fitting.
  static const int minEdge = 320;

  /// JPEG qualities tried in order until the result fits [maxBytes].
  static const List<int> qualities = [82, 72, 62, 52, 42, 34];

  /// The bytes behind a stored thumbnail, or null when the value is empty or is
  /// not valid base64. A row that came back damaged shows no picture instead of
  /// throwing inside a list.
  static Uint8List? decode(String? base64Thumbnail) {
    final text = base64Thumbnail?.trim();
    if (text == null || text.isEmpty) return null;
    try {
      final bytes = base64Decode(text);
      return bytes.isEmpty ? null : bytes;
    } on FormatException {
      return null;
    }
  }

  /// Returns the base64 thumbnail, or null when [bytes] is not a decodable
  /// image. A broken pick must never stop the expense from being saved.
  static Future<String?> fromBytes(Uint8List bytes) async {
    if (bytes.isEmpty) return null;
    return compute(shrinkToThumbnail, bytes);
  }
}

/// The isolate entry point: decode, fit inside [ReceiptThumbnail.maxEdge], then
/// encode at the highest quality that still fits under [ReceiptThumbnail.maxBytes].
@visibleForTesting
String? shrinkToThumbnail(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;

  var image = img.bakeOrientation(decoded);
  final longest = image.width >= image.height ? image.width : image.height;
  if (longest > ReceiptThumbnail.maxEdge) {
    image = img.copyResize(
      image,
      width: image.width >= image.height ? ReceiptThumbnail.maxEdge : null,
      height: image.height > image.width ? ReceiptThumbnail.maxEdge : null,
      interpolation: img.Interpolation.average,
    );
  }

  Uint8List? best;
  for (final quality in ReceiptThumbnail.qualities) {
    final encoded = Uint8List.fromList(img.encodeJpg(image, quality: quality));
    if (best == null || encoded.length < best.length) best = encoded;
    if (encoded.length <= ReceiptThumbnail.maxBytes) return base64Encode(encoded);
  }

  // Still too big at the lowest quality: step the longest edge down and retry.
  var edge = image.width >= image.height ? image.width : image.height;
  while (edge > ReceiptThumbnail.minEdge) {
    edge = (edge * 0.8).round();
    image = img.copyResize(
      image,
      width: image.width >= image.height ? edge : null,
      height: image.height > image.width ? edge : null,
      interpolation: img.Interpolation.average,
    );
    final encoded = Uint8List.fromList(
      img.encodeJpg(image, quality: ReceiptThumbnail.qualities.last),
    );
    if (best == null || encoded.length < best.length) best = encoded;
    if (encoded.length <= ReceiptThumbnail.maxBytes) return base64Encode(encoded);
  }

  // Nothing fits: send the smallest we produced rather than nothing at all.
  return best == null ? null : base64Encode(best);
}
