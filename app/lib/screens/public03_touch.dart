import 'package:flutter/painting.dart';
import 'scene_touch_geometry.dart';

class Public03Touch {
  Public03Touch(Map config)
    : size = Size(
        (config['canvas']['width'] as num).toDouble(),
        (config['canvas']['height'] as num).toDouble(),
      ),
      zoom = _crop(config['zoom']['source_crop_scene_xyxy']),
      zoomWidth = (config['zoom']['recommended_panel_width_dp'] as num)
          .toDouble(),
      buttons = (config['buttons'] as List)
          .cast<Map>()
          .map(Public03Button.new)
          .toList();
  final Size size;
  final Rect zoom;
  final double zoomWidth;
  final List<Public03Button> buttons;

  static Rect _crop(List xyxy) => Rect.fromLTRB(
    (xyxy[0] as num).toDouble(),
    (xyxy[1] as num).toDouble(),
    (xyxy[2] as num).toDouble(),
    (xyxy[3] as num).toDouble(),
  );

  Public03Button? hit(Offset point, {bool active = true}) {
    if (!active || !(Offset.zero & size).contains(point)) return null;
    final matches = buttons.where((button) => button.contains(point));
    if (matches.length != 1) return null;
    return matches.single;
  }

  Offset? fromDisplay(Offset point, Size viewport, {bool enlarged = false}) {
    final crop = enlarged ? zoom : Offset.zero & size;
    return pointInContainedScene(point, viewport, crop);
  }
}

class Public03Button {
  Public03Button(Map config)
    : id = config['id'],
      label = config['label'],
      correct = config['result'] == 'correct',
      polygon = (config['touch_polygon_px'] as List).map(_point).toList(),
      center = _point(config['centroid_px']),
      square = (config['centred_square_inside_polygon_px'] as num).toDouble();
  final String id, label;
  final bool correct;
  final List<Offset> polygon;
  final Offset center;
  final double square;

  static Offset _point(dynamic p) =>
      Offset((p[0] as num).toDouble(), (p[1] as num).toDouble());

  bool contains(Offset point) => containsScenePolygon(polygon, point);
}
