// ADR 0013 §2·§3 카테고리 연습: 주제 목록(topics)과 세트 구성(planPractice).
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mannerfit/content/content.dart';
import 'package:mannerfit/engine/engine.dart';
import 'package:mannerfit/engine/practice.dart';

DateTime d(int month, int day) => DateTime.utc(2026, month, day);

Json scenario(String id, int manner, String category, int n, {bool retiredLast = false}) => {
  'id': id,
  'manner': manner,
  'tags': [category],
  'vary': [
    [
      for (var i = 0; i < n; i++) {'key': '$i', if (retiredLast && i == n - 1) 'retired': true},
    ],
  ],
};

Content content(List<Json> scenarios) => Content(
  1,
  1,
  [],
  [
    for (final m in [3, 20]) {'id': m, 'name': '매너 $m'},
  ],
  scenarios,
  [],
);

Attempt a(String scenarioId, DateTime on, [Grade grade = Grade.best]) =>
    Attempt(id: '', scenarioId: scenarioId, grade: grade, solvedOn: on);

void main() {
  group('planPractice', () {
    test('매너 20의 transport 문제가 3개면 그 3개다', () {
      final c = content([scenario('T', 20, 'transport', 3)]);
      for (var seed = 0; seed < 20; seed++) {
        expect(planPractice(c, 'transport', 20, [], Random(seed)).toSet(), {'T~0', 'T~1', 'T~2'});
      }
    });
    test('7개면 6개이고, 어제 푼 하나가 빠진다', () {
      final c = content([scenario('T', 20, 'transport', 7)]);
      for (var seed = 0; seed < 20; seed++) {
        final plan = planPractice(c, 'transport', 20, [a('T~4', d(12, 13))], Random(seed));
        expect(plan, hasLength(6));
        expect(plan.toSet(), hasLength(6));
        expect(plan, isNot(contains('T~4')));
      }
    });
    test('8개 중 7개를 서로 다른 날 풀었으면 가장 최근에 푼 하나가 빠진다', () {
      final c = content([scenario('T', 20, 'transport', 8)]);
      final attempts = [for (var i = 0; i < 7; i++) a('T~$i', d(12, 1 + i))];
      for (var seed = 0; seed < 20; seed++) {
        final plan = planPractice(c, 'transport', 20, attempts, Random(seed));
        expect(plan.toSet(), {'T~7', 'T~0', 'T~1', 'T~2', 'T~3', 'T~4'});
      }
    });
    test('다른 카테고리 태그의 같은 매너 문제는 안 나온다', () {
      final c = content([scenario('T', 20, 'transport', 2), scenario('D', 20, 'dining', 2)]);
      expect(planPractice(c, 'transport', 20, [], Random(0)).toSet(), {'T~0', 'T~1'});
    });
  });

  group('topics', () {
    test('두 카테고리에 문제가 있는 매너는 두 줄이고 total이 카테고리별이다. 순서는 카테고리 다음 매너 id', () {
      final c = content([
        scenario('D', 20, 'dining', 3),
        scenario('T', 20, 'transport', 2),
        scenario('T3', 3, 'dining', 1),
      ]);
      expect(
        [for (final t in topics(c, [])) (t.category, t.manner, t.title, t.solved, t.total)],
        [('transport', 20, '매너 20', 0, 2), ('dining', 3, '매너 3', 0, 1), ('dining', 20, '매너 20', 0, 3)],
      );
    });
    test('데일리에서 best로 푼 문제는 solved에 들어가고 ok는 안 들어간다', () {
      final c = content([scenario('T', 20, 'transport', 3)]);
      final t = topics(c, [a('T~0', d(12, 1)), a('T~1', d(12, 2), Grade.ok), a('T~0', d(12, 3), Grade.avoid)]);
      expect([(t.single.solved, t.single.total)], [(1, 3)]);
    });
    test('은퇴한 문제는 total에서 빠진다', () {
      final c = content([scenario('T', 20, 'transport', 3, retiredLast: true)]);
      expect(topics(c, [a('T~2', d(12, 1))]).single.total, 2);
      expect(topics(c, [a('T~2', d(12, 1))]).single.solved, 0);
    });
  });
}
