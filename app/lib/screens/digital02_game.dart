import 'digital02_placement.dart';

class Digital02Game {
  Digital02Game(Iterable<String> zones, Iterable<String> stickers)
    : zones = List.unmodifiable(zones),
      stickers = List.unmodifiable(stickers);

  static const maxWrong = 4;
  final List<String> zones, stickers;
  Map<String, String> covered = const {};
  int wrong = 0;
  int get remaining => maxWrong - wrong;
  bool get failed => remaining == 0;
  bool get success => covered.length == zones.length && !failed;

  Digital02Drop drop(String sticker, Digital02Decision decision) {
    if (failed ||
        success ||
        !stickers.contains(sticker) ||
        covered.containsValue(sticker)) {
      return Digital02Drop.invalid;
    }
    switch (decision.result) {
      case Digital02Drop.invalid:
        return Digital02Drop.invalid;
      case Digital02Drop.wrong:
        wrong++;
        if (failed) {
          final unused = stickers
              .where((id) => !covered.containsValue(id))
              .iterator;
          covered = {
            ...covered,
            for (final zone in zones)
              if (!covered.containsKey(zone) && unused.moveNext())
                zone: unused.current,
          };
        }
        return Digital02Drop.wrong;
      case Digital02Drop.correct:
        final zone = decision.zone;
        if (zone == null ||
            !zones.contains(zone) ||
            covered.containsKey(zone)) {
          return Digital02Drop.invalid;
        }
        covered = {...covered, zone: sticker};
        return Digital02Drop.correct;
    }
  }
}
