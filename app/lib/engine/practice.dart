// 카테고리 연습: 주제(카테고리 안의 매너) 목록과 세트 구성 (ADR 0013 §2·§3).
import 'dart:math';

import '../content/content.dart';
import 'daily.dart';
import 'engine.dart';

List<String> _ids(Content c, String cat, int manner) => [
  for (final q in c.selectable)
    if (q['manner'] == manner && category(q) == cat) q['id'] as String,
];

/// (카테고리, 매너)마다 출제 가능한 펼친 문제 수와 그중 best 기록이 있는 수. 문제가 0개인 쌍은 없다.
/// 순서는 categories 다음 매너 id.
List<({String category, int manner, String title, int solved, int total})> topics(
  Content c,
  Iterable<Attempt> attempts,
) {
  final best = {
    for (final a in attempts)
      if (a.grade == Grade.best) a.scenarioId,
  };
  return [
    for (final cat in categories)
      for (final m in {
        for (final q in c.selectable)
          if (category(q) == cat) q['manner'] as int,
      }.toList()..sort())
        if (_ids(c, cat, m) case final ids)
          (
            category: cat,
            manner: m,
            title: c.lookup(ids.first)!.manner['name'] as String,
            solved: ids.where(best.contains).length,
            total: ids.length,
          ),
  ];
}

/// 그 주제의 출제 가능한 문제를 마지막으로 푼 날이 오래된 순으로 최대 6개(같으면 rng). planDay의 고르기와 같은 규칙이다.
List<String> planPractice(Content c, String category, int manner, Iterable<Attempt> attempts, Random rng) {
  final ids = _ids(c, category, manner);
  final last = lastSolved(attempts);
  final picked = <String>[];
  while (picked.length < 6 && ids.isNotEmpty) {
    final id = pickOldest(ids, last, rng);
    ids.remove(id);
    picked.add(id);
  }
  return picked;
}
