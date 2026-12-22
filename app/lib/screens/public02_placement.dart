import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import 'action_drag_state.dart';
import 'partner_selection_screen.dart';

const public02Root = 'assets/public02/';
const public02Characters = {
  MannerPartner.dog: 'dang',
  MannerPartner.cat: 'nyang',
  MannerPartner.monkey: 'mong',
};

Offset _point(dynamic pairs) =>
    Offset((pairs[0] as num).toDouble(), (pairs[1] as num).toDouble());

class Public02Sprite {
  Public02Sprite(this.spec, ByteData pixels, int width, int height)
    : size = Size(width.toDouble(), height.toDouble()),
      pixels = pixels.buffer.asUint8List(
        pixels.offsetInBytes,
        pixels.lengthInBytes,
      ),
      initial = _point(spec['initial_foot_px']),
      approved = _point(spec['correct_foot_px']),
      foot = _point(spec['foot_anchor_in_sprite_px']),
      footprint = Rect.fromLTRB(
        forRect(spec, 0),
        forRect(spec, 1),
        forRect(spec, 2),
        forRect(spec, 3),
      );

  static double forRect(Map spec, int i) =>
      (spec['ground_footprint_relative_px'][i] as num).toDouble();

  final Map spec;
  final Size size;
  final Uint8List pixels;
  final Offset initial, approved, foot;
  final Rect footprint;
  String get asset => '$public02Root${spec['asset']}';
  Rect body(Offset anchor) => (anchor - foot) & size;

  late final int opaqueCount = _countOpaque();

  int _countOpaque() {
    var count = 0;
    for (var i = 3; i < pixels.length; i += 4) {
      if (pixels[i] >= 128) count++;
    }
    return count;
  }

  bool opaque(int x, int y) =>
      pixels[(y * size.width.toInt() + x) * 4 + 3] >= 128;

  static Future<Public02Sprite> load(Map spec) async {
    final data = await rootBundle.load('$public02Root${spec['asset']}');
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    try {
      final frame = await codec.getNextFrame();
      try {
        return Public02Sprite(
          spec,
          (await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba))!,
          frame.image.width,
          frame.image.height,
        );
      } finally {
        frame.image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }
}

class _Polygon {
  _Polygon(Map data)
    : id = data['id'] as String,
      vertices = (data['vertices_px'] as List).map(_point).toList();

  final String id;
  final List<Offset> vertices;
  late final Rect bounds = (ui.Path()..addPolygon(vertices, true)).getBounds();

  // Closed polygons. The tolerance only compensates for floating-point error.
  static const _epsilon = 1e-8;

  bool contains(Offset point) {
    var inside = false;
    var a = vertices.last;
    for (final b in vertices) {
      final ab = b - a;
      final ap = point - a;
      if ((ab.dx * ap.dy - ab.dy * ap.dx).abs() <= _epsilon &&
          point.dx >= math.min(a.dx, b.dx) - _epsilon &&
          point.dx <= math.max(a.dx, b.dx) + _epsilon &&
          point.dy >= math.min(a.dy, b.dy) - _epsilon &&
          point.dy <= math.max(a.dy, b.dy) + _epsilon) {
        return true;
      }
      if ((a.dy > point.dy) != (b.dy > point.dy) &&
          point.dx < a.dx + ab.dx * ap.dy / ab.dy) {
        inside = !inside;
      }
      a = b;
    }
    return inside;
  }

  static Iterable<Offset> corners(Rect r) => [
    r.topLeft,
    r.topRight,
    r.bottomRight,
    r.bottomLeft,
  ];

  bool intersects(Rect rect) {
    if (rect.right < bounds.left ||
        rect.left > bounds.right ||
        rect.bottom < bounds.top ||
        rect.top > bounds.bottom) {
      return false;
    }
    if (corners(rect).any(contains)) return true;

    // Clip each edge to the rectangle using its parametric interval.
    var a = vertices.last;
    for (final b in vertices) {
      final delta = b - a;
      var start = 0.0;
      var end = 1.0;
      for (final (origin, direction, low, high) in [
        (a.dx, delta.dx, rect.left, rect.right),
        (a.dy, delta.dy, rect.top, rect.bottom),
      ]) {
        if (direction == 0) {
          if (origin < low || origin > high) end = -1;
          continue;
        }
        final t0 = (low - origin) / direction;
        final t1 = (high - origin) / direction;
        start = math.max(start, math.min(t0, t1));
        end = math.min(end, math.max(t0, t1));
      }
      if (start <= end + _epsilon) return true;
      a = b;
    }
    return false;
  }
}

class Public02Placement {
  Public02Placement(this.config, this.sprites) {
    for (final zone in config['zones'] as List) {
      final polygon = _Polygon(zone);
      switch (zone['classification']) {
        case 'correct':
          _safe = polygon;
        case 'invalid':
          _building = polygon;
        case 'incorrect':
          _hazards.add(polygon);
      }
    }
    _proxies = [for (final p in config['body_collision_proxies']) _Polygon(p)];
  }

  final Map config;
  final Map<MannerPartner, Public02Sprite> sprites;
  final _hazards = <_Polygon>[];
  late final _Polygon _safe, _building;
  late final List<_Polygon> _proxies;
  late final Size size = Size(
    _point(config['canvas_px']).dx,
    _point(config['canvas_px']).dy,
  );
  Rect get _scene => Offset.zero & size;

  bool _clipped(Public02Sprite sprite, Offset at) {
    final body = sprite.body(at);
    return body.left < 0 ||
        body.top < 0 ||
        body.right > size.width ||
        body.bottom > size.height;
  }

  int _overlap(Public02Sprite sprite, Offset at, int limit) {
    final body = sprite.body(at);
    final proxies = _proxies
        .where((p) => p.bounds.inflate(_Polygon._epsilon).overlaps(body))
        .toList();
    if (proxies.isEmpty) return 0;
    var count = 0;
    final left = proxies.map((p) => p.bounds.left).reduce(math.min);
    final right = proxies.map((p) => p.bounds.right).reduce(math.max);
    final top = proxies.map((p) => p.bounds.top).reduce(math.min);
    final bottom = proxies.map((p) => p.bounds.bottom).reduce(math.max);
    for (
      var y = math.max(0, (top - body.top).ceil() - 1);
      y < math.min(sprite.size.height, (bottom - body.top).floor() + 1);
      y++
    ) {
      for (
        var x = math.max(0, (left - body.left).ceil() - 1);
        x < math.min(sprite.size.width, (right - body.left).floor() + 1);
        x++
      ) {
        if (!sprite.opaque(x, y)) continue;
        final pixel =
            (body.topLeft + Offset(x.toDouble(), y.toDouble())) &
            const Size(1, 1);
        if (proxies.any((p) => p.intersects(pixel)) && ++count > limit) {
          return count;
        }
      }
    }
    return count;
  }

  ActionDrop judge(
    MannerPartner partner,
    Offset pointer,
    Offset at, {
    bool? assist,
  }) {
    if (!_scene.contains(pointer) || !_scene.contains(at)) {
      return (phase: ActionPhase.initial, reason: 'outside', anchor: at);
    }
    final result = _direct(sprites[partner]!, at);
    if (result.phase != ActionPhase.wrongJustJudged ||
        !(assist ?? config['placement_assist']['enabled_by_default'] as bool)) {
      return result;
    }
    final corrected = _correctPlacement(partner, at);
    return corrected == null
        ? result
        : (
            phase: ActionPhase.correctJustJudged,
            reason: 'correct',
            anchor: corrected,
          );
  }

  ActionDrop _direct(Public02Sprite sprite, Offset at) {
    ActionDrop wrong(String id) =>
        (phase: ActionPhase.wrongJustJudged, reason: id, anchor: at);
    for (final hazard in _hazards) {
      if (hazard.id != 'pedestrian_route' && hazard.contains(at)) {
        return wrong(hazard.id);
      }
    }
    final feet = sprite.footprint.shift(at);
    if (_clipped(sprite, at) || _building.intersects(feet)) {
      return (
        phase: ActionPhase.initial,
        reason: 'building_or_clipped',
        anchor: at,
      );
    }
    for (final hazard in _hazards) {
      if (hazard.id != 'pedestrian_route' && hazard.intersects(feet)) {
        return wrong(hazard.id);
      }
    }
    if (_overlap(sprite, at, 0) != 0) return wrong('collision');
    if (!_hazards.any((p) => p.intersects(feet)) &&
        _Polygon.corners(feet).every(_safe.contains)) {
      return (
        phase: ActionPhase.correctJustJudged,
        reason: 'correct',
        anchor: at,
      );
    }
    return wrong('pedestrian_route');
  }

  Offset? _correctPlacement(MannerPartner partner, Offset raw) {
    if (!_safe.contains(raw)) return null;
    final rules = config['placement_assist'];
    final overlapFraction = rules['raw_body_proxy_overlap_max_fraction'] as num;
    for (final sprite in sprites.values) {
      final feet = sprite.footprint.shift(raw);
      if (_clipped(sprite, raw) ||
          _building.intersects(feet) ||
          _hazards.any((p) => p.intersects(feet)) ||
          _overlap(
                sprite,
                raw,
                (sprite.opaqueCount * overlapFraction).floor(),
              ) >
              sprite.opaqueCount * overlapFraction) {
        return null;
      }
    }

    final limit = (rules['max_correction_scene_px'] as num).toDouble();
    var bestDistance = limit * limit;
    Offset? best;
    // Certified candidates are ordered by y, then x. Test each selected
    // endpoint against the runtime geometry before accepting it.
    for (final row
        in rules['certified_direct_target_rows_y_xmin_xmax'][public02Characters[partner]]) {
      for (var x = row[1] as int; x <= (row[2] as int); x++) {
        final candidate = Offset(x.toDouble(), (row[0] as num).toDouble());
        final distance = (candidate - raw).distanceSquared;
        if (distance > bestDistance ||
            (best != null && distance == bestDistance)) {
          continue;
        }
        if (_direct(sprites[partner]!, candidate).phase ==
            ActionPhase.correctJustJudged) {
          bestDistance = distance;
          best = candidate;
        }
      }
    }
    return best;
  }
}
