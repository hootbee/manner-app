import 'package:flutter/painting.dart';

Rect containedSceneFrame(Size scene, Size viewport) =>
    Alignment.center.inscribe(
      applyBoxFit(BoxFit.contain, scene, viewport).destination,
      Offset.zero & viewport,
    );

Offset? pointInContainedScene(Offset point, Size viewport, Rect crop) {
  final frame = containedSceneFrame(crop.size, viewport);
  if (!frame.contains(point)) return null;
  return crop.topLeft + (point - frame.topLeft) / (frame.width / crop.width);
}

bool containsScenePolygon(List<Offset> polygon, Offset point) {
  // Scene-pixel numerical tolerance only: closed polygon boundaries.
  const epsilon = 0.00001;
  var inside = false;
  var a = polygon.last;
  for (final b in polygon) {
    final edge = b - a;
    final delta = point - a;
    final ratio =
        ((edge.dx * delta.dx + edge.dy * delta.dy) /
                (edge.distanceSquared == 0 ? 1 : edge.distanceSquared))
            .clamp(0.0, 1.0);
    if ((point - (a + edge * ratio)).distance <= epsilon) return true;
    if ((a.dy > point.dy) != (b.dy > point.dy) &&
        point.dx < a.dx + edge.dx * delta.dy / edge.dy) {
      inside = !inside;
    }
    a = b;
  }
  return inside;
}
