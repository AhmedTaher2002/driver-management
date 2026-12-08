import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fleet_system/core/media/receipt_thumbnail.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// A busy picture: noise compresses badly, like a real photo of a receipt.
Uint8List noisyJpeg({int width = 1600, int height = 1200}) {
  final image = img.Image(width: width, height: height);
  for (var y = 0; y < height; y += 2) {
    for (var x = 0; x < width; x += 2) {
      final value = (x * 7 + y * 13) % 255;
      image.setPixelRgb(x, y, value, (value * 3) % 255, (value * 5) % 255);
    }
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 95));
}

void main() {
  test('a big photo comes back as a small JPEG inside the limits', () {
    final source = noisyJpeg();
    expect(source.length, greaterThan(ReceiptThumbnail.maxBytes));

    final encoded = shrinkToThumbnail(source);
    expect(encoded, isNotNull);

    final bytes = base64Decode(encoded!);
    expect(bytes.length, lessThanOrEqualTo(ReceiptThumbnail.maxBytes));
    expect(bytes[0], 0xFF);
    expect(bytes[1], 0xD8); // JPEG start of image

    final decoded = img.decodeJpg(bytes);
    expect(decoded, isNotNull);
    expect(
      math.max(decoded!.width, decoded.height),
      lessThanOrEqualTo(ReceiptThumbnail.maxEdge),
    );
  });

  test('a photo already inside the limits is kept at its own size', () {
    final small = Uint8List.fromList(
      img.encodeJpg(img.Image(width: 640, height: 480), quality: 90),
    );
    final encoded = shrinkToThumbnail(small);
    expect(encoded, isNotNull);
    final decoded = img.decodeJpg(base64Decode(encoded!))!;
    expect(decoded.width, 640);
    expect(decoded.height, 480);
  });

  test('bytes that are not an image come back null instead of throwing', () {
    expect(shrinkToThumbnail(Uint8List.fromList([1, 2, 3, 4, 5])), isNull);
    expect(shrinkToThumbnail(Uint8List(0)), isNull);
  });

  test('decode returns the bytes behind a stored thumbnail', () {
    final encoded = base64Encode(Uint8List.fromList([9, 8, 7, 6]));
    expect(ReceiptThumbnail.decode(encoded), [9, 8, 7, 6]);
  });

  test('decode gives null for a missing, empty or damaged value', () {
    expect(ReceiptThumbnail.decode(null), isNull);
    expect(ReceiptThumbnail.decode(''), isNull);
    expect(ReceiptThumbnail.decode('   '), isNull);
    expect(ReceiptThumbnail.decode('not base64 at all'), isNull);
  });
}
