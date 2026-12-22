import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import 'digital02_data.dart';

enum Digital02Drop { correct, wrong, invalid }

typedef Digital02Decision = ({Digital02Drop result, String? zone});

class Digital02Placement {
  Digital02Placement(Map<String, dynamic> zones, Map<String, dynamic> mapping) {
    for (final zone in zones['zones'] as List) {
      targets[zone['zone_id']] = digital02Rect(
        zone['drop_hit_region']['px_xywh'],
      );
    }
    wrong.addAll([
      for (final zone in zones['wrong_regions']) digital02Rect(zone['px_xywh']),
    ]);
    for (final combination in mapping['combinations'] as List) {
      if (combination['runtime_ready'] != true) {
        throw const FormatException('Unapproved digital 02 placement');
      }
      final key = (
        combination['sticker_id'] as String,
        combination['zone_id'] as String,
      );
      placements[key] = combination;
    }
    if (targets.length != 5 ||
        placements.length != 25 ||
        !placements.keys.every((entry) => targets.containsKey(entry.$2)) ||
        placements.keys.map((entry) => entry.$1).toSet().length != 5) {
      throw const FormatException('Incomplete digital 02 placement mapping');
    }
  }

  static const size = Size(976, 761);
  final targets = <String, Rect>{};
  final wrong = <Rect>[];
  final placements = <(String, String), Map>{};

  static Rect imageRect(Size viewport) {
    final fitted = applyBoxFit(BoxFit.contain, size, viewport);
    return Alignment.center.inscribe(
      fitted.destination,
      Offset.zero & viewport,
    );
  }

  static Offset? scenePoint(Size viewport, Offset local) {
    final image = imageRect(viewport);
    if (!image.contains(local)) return null;
    return Offset(
      (local.dx - image.left) * size.width / image.width,
      (local.dy - image.top) * size.height / image.height,
    );
  }

  Digital02Decision judge(Offset? point, Set<String> covered) {
    if (point == null || !(Offset.zero & size).contains(point)) {
      return (result: Digital02Drop.invalid, zone: null);
    }
    for (final target in targets.entries) {
      if (target.value.contains(point)) {
        return (
          result: covered.contains(target.key)
              ? Digital02Drop.invalid
              : Digital02Drop.correct,
          zone: target.key,
        );
      }
    }
    return (
      result: wrong.any((rect) => rect.contains(point))
          ? Digital02Drop.wrong
          : Digital02Drop.invalid,
      zone: null,
    );
  }
}

/// Decoded, premultiplied pixels. Approved placements use separable bicubic
/// sampling at the source scene resolution, then Flutter scales the scene.
class Digital02Raster {
  const Digital02Raster(this.width, this.height, this.rgba);
  final int width, height;
  final Uint8List rgba;

  static Future<Digital02Raster> load(String asset) async {
    final bytes = await rootBundle.load('$digital02Root$asset');
    final codec = await ui.instantiateImageCodec(
      bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
    );
    try {
      final frame = await codec.getNextFrame();
      try {
        final raw = (await frame.image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        return Digital02Raster(
          frame.image.width,
          frame.image.height,
          raw.buffer.asUint8List(raw.offsetInBytes, raw.lengthInBytes),
        );
      } finally {
        frame.image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }

  Digital02Raster place(Map spec) {
    final destination = digital02Rect(spec['placement_xywh']);
    final rotation = spec['rotation_deg_counterclockwise'];
    final source = switch (rotation) {
      0 => this,
      90 => _rotateAndTrim(),
      _ => throw FormatException('Unsupported digital 02 rotation: $rotation'),
    };
    return source._resize(
      destination.width.toInt(),
      destination.height.toInt(),
    );
  }

  Digital02Raster _rotateAndTrim() {
    var left = height, top = width, right = 0, bottom = 0;
    final rotated = Uint8List(rgba.length);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final ry = width - 1 - x;
        final ri = 4 * (ry * height + y);
        final i = 4 * (y * width + x);
        rotated.setRange(ri, ri + 4, rgba, i);
        if (rgba[i + 3] == 0) continue;
        left = math.min(left, y);
        top = math.min(top, ry);
        right = math.max(right, y + 1);
        bottom = math.max(bottom, ry + 1);
      }
    }
    final w = right - left, h = bottom - top;
    final result = Uint8List(w * h * 4);
    for (var row = 0; row < h; row++) {
      result.setRange(
        row * w * 4,
        (row + 1) * w * 4,
        rotated,
        ((row + top) * height + left) * 4,
      );
    }
    return Digital02Raster(w, h, result);
  }

  static double _cubic(double value) {
    final x = value.abs();
    if (x < 1) return ((1.5 * x - 2.5) * x * x) + 1;
    if (x < 2) return ((-.5 * x + 2.5) * x - 4) * x + 2;
    return 0;
  }

  static List<List<(int, double)>> _weights(int input, int output) {
    final scale = input / output;
    final support = math.max(1.0, scale);
    return List.generate(output, (i) {
      final center = (i + .5) * scale;
      final first = math.max(0, (center - 2 * support + .5).floor());
      final end = math.min(input, (center + 2 * support + .5).floor());
      final weights = [
        for (var j = first; j < end; j++)
          (j, _cubic((j + .5 - center) / support)),
      ];
      final total = weights.fold(0.0, (sum, value) => sum + value.$2);
      return [for (final (index, weight) in weights) (index, weight / total)];
    });
  }

  Digital02Raster _resize(int w, int h) {
    final wx = _weights(width, w);
    final wy = _weights(height, h);
    final horizontal = Uint8List(w * height * 4);
    final output = Uint8List(w * h * 4);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < w; x++) {
        for (var c = 0; c < 4; c++) {
          var value = 0.0;
          for (final (source, weight) in wx[x]) {
            value += rgba[(y * width + source) * 4 + c] * weight;
          }
          horizontal[(y * w + x) * 4 + c] = value.round().clamp(0, 255);
        }
      }
    }
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final offset = (y * w + x) * 4;
        for (var c = 0; c < 4; c++) {
          var value = 0.0;
          for (final (source, weight) in wy[y]) {
            value += horizontal[(source * w + x) * 4 + c] * weight;
          }
          output[offset + c] = value.round().clamp(0, 255);
        }
        for (var c = 0; c < 3; c++) {
          output[offset + c] = math.min(output[offset + c], output[offset + 3]);
        }
      }
    }
    return Digital02Raster(w, h, output);
  }

  Future<ui.Image> toImage() async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(rgba);
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: width,
      height: height,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    try {
      final codec = await descriptor.instantiateCodec();
      try {
        return (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
    } finally {
      descriptor.dispose();
      buffer.dispose();
    }
  }
}
