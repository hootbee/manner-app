import 'package:flutter/painting.dart';

import 'scene_touch_geometry.dart';

class SchoolWork05Touch {
  SchoolWork05Touch(Map<String, dynamic> json)
    : size = Size(
        (json['source_image_width'] as num).toDouble(),
        (json['source_image_height'] as num).toDouble(),
      ),
      regions = (json['regions'] as List)
          .cast<Map>()
          .map(SeatRegion.new)
          .toList();

  final Size size;
  final List<SeatRegion> regions;
  SeatRegion get answer => regions.singleWhere((region) => region.correct);

  SeatRegion? hit(Offset point) {
    if (!(Offset.zero & size).contains(point)) return null;
    for (final region in regions) {
      if (containsScenePolygon(region.vertices, point)) return region;
    }
    return null;
  }

  SeatRegion? hitDisplay(Offset point, Size viewport) {
    final scenePoint = pointInContainedScene(
      point,
      viewport,
      Offset.zero & size,
    );
    return scenePoint == null ? null : hit(scenePoint);
  }
}

class SeatRegion {
  SeatRegion(Map json)
    : id = json['region_id'],
      label = json['region_label'],
      correct = json['result'] == 'correct',
      vertices = (json['pixel_vertices'] as List)
          .map(
            (p) => Offset((p[0] as num).toDouble(), (p[1] as num).toDouble()),
          )
          .toList();

  final String id, label;
  final bool correct;
  final List<Offset> vertices;
}
