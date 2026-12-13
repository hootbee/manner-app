import 'dart:ui';

enum DiningDrop { correct, wrong, invalid, ignored }

/// Per-problem rounds, independent of presentation and rewards.
class DiningRound {
  DiningRound(this.spec);
  final Map<String, dynamic> spec;
  final Set<String> placed = {}, attempted = {};
  final Map<String, int> attempts = {};
  int get round => attempts.values.fold<int>(0, (a, b) => a > b ? a : b) + 1;
  bool revealed = false;
  List<Map<String, dynamic>> get items =>
      (spec['items'] as List).cast<Map<String, dynamic>>();
  bool get success => placed.length == items.length && !revealed;
  bool get roundDone => items.every(
    (i) => placed.contains(i['asset_id']) || attempted.contains(i['asset_id']),
  );
  bool get failed =>
      !success &&
      attempts.entries.any((e) => e.value >= 4 && !placed.contains(e.key));
  bool enabled(String id) => !revealed && !failed && !placed.contains(id);
  bool _inside(Offset p) {
    final polygon = (spec['table_polygon_px'] as List)
        .map((v) => Offset((v[0] as num).toDouble(), (v[1] as num).toDouble()))
        .toList();
    var inside = false;
    for (var i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
      final a = polygon[j], b = polygon[i], d = b - a, q = p - a;
      if ((d.dx * q.dy - d.dy * q.dx).abs() < .0001 &&
          q.dx * d.dx + q.dy * d.dy >= 0 &&
          q.dx * d.dx + q.dy * d.dy <= d.distanceSquared) {
        return true;
      }
      if ((a.dy > p.dy) != (b.dy > p.dy) &&
          p.dx < (b.dx - a.dx) * (p.dy - a.dy) / (b.dy - a.dy) + a.dx) {
        inside = !inside;
      }
    }
    return inside;
  }

  DiningDrop drop(String id, Offset center, {bool cancelled = false}) {
    if (!enabled(id)) return DiningDrop.ignored;
    final size = spec['coordinate_system']['scene_size_px'];
    if (cancelled ||
        center.dx < 0 ||
        center.dy < 0 ||
        center.dx > size[0] ||
        center.dy > size[1] ||
        !_inside(center)) {
      return DiningDrop.invalid;
    }
    final item = items.singleWhere((i) => i['asset_id'] == id);
    final rect = item['correct_region']['px'] as List;
    attempted.add(id);
    attempts[id] = (attempts[id] ?? 0) + 1;
    if (center.dx >= rect[0] &&
        center.dx <= rect[2] &&
        center.dy >= rect[1] &&
        center.dy <= rect[3]) {
      placed.add(id);
      return DiningDrop.correct;
    }
    return DiningDrop.wrong;
  }

  void reveal() {
    if (failed) revealed = true;
  }
}
