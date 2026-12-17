import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

/// A cover blurred into a backdrop, worked out once as a picture.
///
/// Not an `ImageFilter`: for a blur this wide the GPU works at a sixteenth of
/// the size, and with a color filter on top draws that back as 16-pixel
/// squares, which the shared image then keeps.
class ShareBlur {
  final ui.Image image;

  /// How bright its brightest part is, 0–1, which says how far to darken it.
  final double peak;

  const ShareBlur._(this.image, this.peak);

  /// Null when the file can't be read.
  static Future<ShareBlur?> load(String path) async {
    try {
      final codec = await ui.instantiateImageCodec(
        await File(path).readAsBytes(),
        // Blurred this far, a thumbnail looks the same.
        targetHeight: 96,
      );
      final frame = await codec.getNextFrame();
      final source = frame.image;
      final width = source.width, height = source.height;
      final data = await source.toByteData();
      source.dispose();
      codec.dispose();
      if (data == null) return null;

      final (pixels, peak) = await compute(_blur, (
        data.buffer.asUint8List(),
        width,
        height,
      ));
      final buffer = await ui.ImmutableBuffer.fromUint8List(pixels);
      final descriptor = ui.ImageDescriptor.raw(
        buffer,
        width: width * _scale,
        height: height * _scale,
        pixelFormat: ui.PixelFormat.rgba8888,
      );
      final blurred = await descriptor.instantiateCodec();
      final image = (await blurred.getNextFrame()).image;
      blurred.dispose();
      descriptor.dispose();
      buffer.dispose();
      return ShareBlur._(image, peak);
    } catch (_) {
      return null;
    }
  }

  void dispose() => image.dispose();

  /// Times larger than what it is made from, so that enlarging it to fill the
  /// frame has only small steps left to smooth over.
  static const int _scale = 4;

  /// How far it is blurred, as a share of the cover's height.
  static const double _sigma = 0.053;

  /// Blurring mixes a cover's colors toward gray; this gives them back.
  static const double _saturation = 1.55;

  static (Uint8List, double) _blur((Uint8List, int, int) source) {
    final (pixels, width, height) = source;
    final sigma = height * _sigma;
    final outWidth = width * _scale, outHeight = height * _scale;

    // Across, then down, enlarging on the way.
    final (count, acrossAt, acrossShare) = _weights(width, outWidth, sigma);
    final rows = Float64List(outWidth * height * 3);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < outWidth; x++) {
        var r = 0.0, g = 0.0, b = 0.0;
        for (var k = x * count; k < (x + 1) * count; k++) {
          final i = (y * width + acrossAt[k]) * 4;
          final weight = acrossShare[k];
          r += pixels[i] * weight;
          g += pixels[i + 1] * weight;
          b += pixels[i + 2] * weight;
        }
        final o = (y * outWidth + x) * 3;
        rows[o] = r;
        rows[o + 1] = g;
        rows[o + 2] = b;
      }
    }

    final (_, downAt, downShare) = _weights(height, outHeight, sigma);
    final out = Uint8List(outWidth * outHeight * 4);
    var peak = 0.0;
    for (var y = 0; y < outHeight; y++) {
      for (var x = 0; x < outWidth; x++) {
        var r = 0.0, g = 0.0, b = 0.0;
        for (var k = y * count; k < (y + 1) * count; k++) {
          final i = (downAt[k] * outWidth + x) * 3;
          final weight = downShare[k];
          r += rows[i] * weight;
          g += rows[i + 1] * weight;
          b += rows[i + 2] * weight;
        }
        final gray = 0.2126 * r + 0.7152 * g + 0.0722 * b;
        double vivid(double c) =>
            (gray + (c - gray) * _saturation).clamp(0.0, 255.0);
        r = vivid(r);
        g = vivid(g);
        b = vivid(b);
        peak = math.max(peak, 0.299 * r + 0.587 * g + 0.114 * b);
        final o = (y * outWidth + x) * 4;
        out[o] = r.round();
        out[o + 1] = g.round();
        out[o + 2] = b.round();
        out[o + 3] = 255;
      }
    }
    return (out, peak / 255);
  }

  /// What each of [to] pixels is made of: as many of [from] as the first
  /// value says, where they are, and how much of each. The edge repeats past
  /// the edge.
  static (int, Int32List, Float64List) _weights(
    int from,
    int to,
    double sigma,
  ) {
    final reach = (sigma * 2.6).ceil();
    final count = reach * 2 + 1;
    final at = Int32List(to * count);
    final share = Float64List(to * count);
    for (var i = 0; i < to; i++) {
      final center = (i + 0.5) * from / to - 0.5;
      var total = 0.0;
      for (var k = 0; k < count; k++) {
        final place = center.round() - reach + k;
        final d = (place - center) / sigma;
        at[i * count + k] = place.clamp(0, from - 1);
        total += share[i * count + k] = math.exp(-d * d / 2);
      }
      for (var k = 0; k < count; k++) {
        share[i * count + k] /= total;
      }
    }
    return (count, at, share);
  }
}
