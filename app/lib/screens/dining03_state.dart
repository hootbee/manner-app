import 'package:flutter/material.dart';

enum Dining03Drop { correct, wrong, invalid }

class Dining03Action {
  Dining03Action(this.json, this.character) {
    if (json['characters'][character]['hand_reference']['common_geometry'] !=
        true) {
      throw const FormatException('Unmapped hand geometry');
    }
  }
  final Map<String, dynamic> json;
  final String character;
  int attempts = 0;
  bool success = false, revealed = false;
  bool get failed => attempts >= 4 && !success;
  bool get enabled => !success && !failed && !revealed;
  Map object(String id) => json['objects'][id];
  Rect rect(List a) => Rect.fromLTRB(
    (a[0] as num).toDouble(),
    (a[1] as num).toDouble(),
    (a[2] as num).toDouble(),
    (a[3] as num).toDouble(),
  );
  Offset point(List a) =>
      Offset((a[0] as num).toDouble(), (a[1] as num).toDouble());
  String? pickup(Offset p) {
    if (!enabled) return null;
    for (final id in ['shared_tongs', 'personal_chopsticks']) {
      final o = object(id);
      final zones = o['pickup_zones'] ?? [o['pickup_zone']];
      if ((zones as List).any((z) => contains(z, p))) return id;
    }
    return null;
  }

  bool contains(Map z, Offset p) {
    if (z['shape'] == 'rect') return rect(z['px']).contains(p);
    final path = Path()
      ..addPolygon((z['px'] as List).map((v) => point(v)).toList(), true);
    return path.contains(p);
  }

  Offset anchor(String id, Offset origin) =>
      origin +
      point(
        object(id)[id == 'shared_tongs'
            ? 'grip_in_display_px'
            : 'tip_in_display_px'],
      );
  Dining03Drop drop(String id, Offset origin, Offset pointer) {
    if (!enabled ||
        pointer.dx < 0 ||
        pointer.dy < 0 ||
        pointer.dx >= json['coordinate_space']['width'] ||
        pointer.dy >= json['coordinate_space']['height']) {
      return Dining03Drop.invalid;
    }
    final p = anchor(id, origin), o = object(id);
    final zone = o[id == 'shared_tongs' ? 'correct_zone' : 'wrong_zone'] as Map;
    if (!contains(zone, p)) return Dining03Drop.invalid;
    attempts++;
    if (id == 'shared_tongs') {
      success = true;
      return Dining03Drop.correct;
    }
    return Dining03Drop.wrong;
  }
}
