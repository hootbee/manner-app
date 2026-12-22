// ADR 0002 작업 1, ADR 0004 작업 10: 가짜 구현의 세트 진행과 다시 풀기.
import 'package:flutter_test/flutter_test.dart';
import 'package:mannerfit/backend.dart';
import 'package:mannerfit/fake/fake_backend.dart';
import 'package:mannerfit/fake/samples.dart';

/// Intro는 넘기고 다음 Asking까지 간다.
Asking askNext(Session s) {
  do {
    s.next();
  } while (s.phase.value is Intro);
  return s.phase.value as Asking;
}

/// 샘플의 정답으로 답한다.
Answer right(Question q) {
  final c = samples.firstWhere((s) => identical(s.q, q)).e.correct;
  return switch (q) {
    PositionQuestion() => PickSpot(c.single),
    ChoiceQuestion() => PickOption(c.single),
    OxQuestion() => PickOx(c.single == 'o'),
    OrderQuestion() => PlaceOrder(c),
  };
}

void main() {
  setUp(() => backend = FakeBackend(delay: Duration.zero));

  test('틀린 문제는 맞힐 때까지 세트 맨 뒤에 retry로 다시 오고, 마지막 next 뒤 하루가 끝난다', () {
    final s = backend.startDaily();
    expect(s.phase.value, isA<Intro>());

    final first = askNext(s);
    expect(first.retry, isFalse);
    s.answer(PickSpot('inner')); // A-sidewalk의 정답은 outer
    expect((s.phase.value as Answered).e.grade, Grade.avoid);

    for (var i = 0; i < 5; i++) {
      final a = askNext(s);
      expect(a.retry, isFalse);
      s.answer(right(a.q));
    }

    var again = askNext(s);
    expect(again.q, same(first.q));
    expect(again.retry, isTrue);
    s.answer(PickSpot('inner')); // 또 틀린다

    again = askNext(s);
    expect(again.q, same(first.q));
    expect(again.retry, isTrue);
    s.answer(right(again.q));
    expect((s.phase.value as Answered).last, isTrue); // 맞히면 더 오지 않는다

    expect(backend.home.value.streak, 0);
    s.next();
    final f = s.phase.value as Finished;
    expect((f.xpGained, f.firstTry, f.total, f.bestCombo, f.streak), (60, 5, 6, 5, 1));
    expect(f.retryTomorrow, ['동행자를 인도 안쪽으로']);
    expect(backend.home.value.streak, 1);
    expect(backend.home.value.today!.doneToday, isTrue);
    expect(backend.home.value.xp, 60);
  });

  test('같은 요청 두 번: 두 번째 answer와 Finished 뒤 next는 무시된다', () {
    final s = backend.startDaily();
    s.answer(PickSpot('outer')); // Intro에서는 받지 않는다
    expect(s.phase.value, isA<Intro>());

    final a = askNext(s);
    s.answer(right(a.q));
    s.answer(right(a.q));
    expect(backend.home.value.xp, 10);

    while (s.phase.value is! Finished) {
      if (s.phase.value is Asking) s.answer(right((s.phase.value as Asking).q));
      s.next();
    }
    s.next();
    expect(backend.home.value.streak, 1);
  });

  test('프리셋마다 경계 상태가 재현된다', () async {
    FakeBackend p(String name) => FakeBackend.preset(name);

    expect(p('guest').account.value, isNull);
    expect(p('signedIn').account.value, isNotNull);
    expect(p('doneToday').home.value.today!.doneToday, isTrue);
    expect(p('noDay').home.value.today, isNull);
    expect(p('offline').online.value, isFalse);
    expect(await p('offline').signIn(), SignInResult.offline);
    expect(await p('signInFails').signIn(), SignInResult.failed);
    expect(((await p('wouldLose').signOut()) as WouldLose).count, 3);
    expect(await p('deleteFails').deleteAccount(), DeleteResult.failed);
    expect(await p('offline').deleteAccount(), DeleteResult.offline);
    expect(() => p('nope'), throwsArgumentError);
  });

  test('ok 보기도 best가 아니므로 xp 5를 받고 같은 문제가 맨 뒤에 retry로 온다', () {
    final s = backend.startDaily();
    for (var i = 0; i < 4; i++) {
      s.answer(right(askNext(s).q));
    }
    final umbrella = askNext(s);
    expect(umbrella.q, isA<ChoiceQuestion>());
    s.answer(const PickOption('hold-center')); // 가운데에 똑바로: ok (보기 id는 key, ADR 0011 §3)
    final e = (s.phase.value as Answered).e;
    expect((e.grade, e.xp), (Grade.ok, 5));
    expect(backend.home.value.xp, 45);

    s.answer(right(askNext(s).q)); // 횡단보도
    final again = askNext(s);
    expect(again.q, same(umbrella.q));
    expect(again.retry, isTrue);
  });

  test('setOnline이 online 값을 바꾼다', () {
    final fake = FakeBackend(delay: Duration.zero);
    fake.setOnline(false);
    expect(fake.online.value, isFalse);
    fake.setOnline(true);
    expect(fake.online.value, isTrue);
  });

  group('로그아웃과 탈퇴에 성공하면 로컬 기록이 지워진 것처럼 home이 처음으로 돌아간다', () {
    const me = Account(name: '김매너', email: 'manner@example.com');
    late FakeBackend fake;

    setUp(() {
      fake = FakeBackend(account: me, unsynced: 3, delay: Duration.zero);
      final s = fake.startDaily();
      while (s.phase.value is! Finished) {
        if (s.phase.value is Asking) s.answer(right((s.phase.value as Asking).q));
        s.next();
      }
      expect((fake.home.value.xp, fake.home.value.streak, fake.home.value.today!.doneToday), (60, 1, true));
    });

    test('signOut(discardUnsynced: true)', () async {
      expect(await fake.signOut(discardUnsynced: true), isA<SignedOut>());
      expect(fake.account.value, isNull);
      expect((fake.home.value.xp, fake.home.value.streak, fake.home.value.today!.doneToday), (0, 0, false));
      final c = fake.challenges.value;
      expect(c.daily.map((m) => m.value), [0, 0, 0]);
      expect((c.todayXp, c.weekXp), (0, weekXp));
    });

    test('deleteAccount', () async {
      expect(await fake.deleteAccount(), DeleteResult.ok);
      expect(fake.account.value, isNull);
      expect((fake.home.value.xp, fake.home.value.streak, fake.home.value.today!.doneToday), (0, 0, false));
      final c = fake.challenges.value;
      expect(c.daily.map((m) => m.value), [0, 0, 0]);
      expect((c.todayXp, c.weekXp), (0, weekXp));
    });
  });

  group('도전과제 (ADR 0010 §8)', () {
    test('첫 문제에 답하면 daily[0].value가 1이고, 세트를 끝까지 풀면 일일 셋이 모두 달성이다', () {
      final fake = FakeBackend(delay: Duration.zero);
      expect(fake.challenges.value.daily.map((m) => m.value), [0, 0, 0]);
      final s = fake.startDaily();
      s.answer(right(askNext(s).q));
      expect(fake.challenges.value.daily[0].value, 1);
      expect(fake.challenges.value.todayXp, 10);
      Answered a;
      do {
        s.answer(right(askNext(s).q));
        a = s.phase.value as Answered;
      } while (!a.last);
      expect(fake.challenges.value.daily[2].value, 0); // 마지막 next 전
      s.next();
      expect(fake.challenges.value.daily.every((m) => m.value == m.goal), isTrue);
      expect(fake.challenges.value.todayXp, 60);
    });
    test('doneToday 프리셋은 일일 셋이 모두 달성인 값으로 시작하고, 오늘 XP가 누적 XP와 같다', () {
      final fake = FakeBackend.preset('doneToday');
      final c = fake.challenges.value;
      expect(c.daily.every((m) => m.value == m.goal), isTrue);
      expect(fake.home.value.xp, c.todayXp);
    });
    test('목록은 ADR 0010 §5 순서이고 주간과 업적은 고정 목록이다', () {
      final c = FakeBackend().challenges.value;
      expect([...c.daily, ...c.weekly].map((m) => m.id), MissionId.values.take(7));
      final ids = [for (final m in c.achievements) m.id];
      expect({...ids}.toList(), MissionId.values.skip(7)); // 카테고리 마스터 6개를 하나로 접은 순서
      expect(c.achievements, hasLength(14));
      expect(c.achievements.where((m) => m.id == MissionId.categoryMaster).map((m) => m.category),
          ['transport', 'public', 'dining', 'conversation', 'school-work', 'digital']);
      expect([...c.weekly, ...c.achievements].every((m) => m.value <= m.goal), isTrue);
    });
  });

  group('카테고리 연습 (ADR 0013 작업 5)', () {
    test('주제는 두세 개이고 처음에는 모두 solved 0이다', () {
      final t = FakeBackend().topics.value;
      expect(t.length, inInclusiveRange(2, 3));
      expect(t.every((x) => x.solved == 0 && x.total > 0), isTrue);
    });
    test('첫 phase는 Asking이고, 끝까지 best로 풀면 streak null, 연속 학습일·doneToday는 그대로, XP와 solved가 는다', () {
      final fake = FakeBackend(delay: Duration.zero);
      final topic = fake.topics.value.first;
      final before = fake.home.value;
      final s = fake.startPractice(topic);
      expect(s.phase.value, isA<Asking>());

      while (s.phase.value is Asking) {
        s.answer(right((s.phase.value as Asking).q));
        expect((s.phase.value as Answered).nextScene, isNull);
        s.next(); // Intro 없이 Asking 또는 Finished
      }
      final f = s.phase.value as Finished;
      expect((f.streak, f.total, f.firstTry), (null, topic.total, topic.total));
      expect(fake.home.value.streak, before.streak);
      expect(fake.home.value.today!.doneToday, before.today!.doneToday);
      expect(fake.home.value.xp, before.xp + 10 * topic.total);
      expect(fake.topics.value.first.solved, topic.total);
    });
    test('데일리의 best는 solved에 들어가고 avoid는 안 들어간다. 로그아웃하면 모두 0, doneToday는 모두 푼 상태다', () async {
      final fake = FakeBackend(delay: Duration.zero);
      List<int> solved() => [for (final t in fake.topics.value) t.solved];
      final s = fake.startDaily();
      askNext(s);
      s.answer(const PickSpot('inner')); // public/1의 A-sidewalk를 틀린다
      expect(solved(), [0, 0, 0]);
      while (true) {
        s.answer(right(askNext(s).q));
        if ((s.phase.value as Answered).last) break;
      }
      s.next();
      expect(solved(), [for (final t in fake.topics.value) t.total]); // 다시 풀기에서 best로 맞혀 모두 센다

      await fake.signOut();
      expect(solved(), [0, 0, 0]);

      expect(FakeBackend(doneToday: true).topics.value.every((t) => t.solved == t.total), isTrue);
    });
  });

  group('고른 파트너 (ADR 0014 작업 2)', () {
    test('처음에는 null이고 생성자 값으로 시작하며 프리셋은 null이다', () {
      expect(FakeBackend().partner.value, isNull);
      expect(FakeBackend(partner: 'cat').partner.value, 'cat');
      expect(FakeBackend.preset('guest').partner.value, isNull);
      expect(FakeBackend.preset('signedIn').partner.value, isNull);
    });
    test('choosePartner는 덮어쓴다. 같은 요청 두 번도 같다', () {
      final fake = FakeBackend(partner: 'cat');
      fake.choosePartner('dog');
      expect(fake.partner.value, 'dog');
      fake.choosePartner('dog');
      expect(fake.partner.value, 'dog');
    });
    test('signOut이 SignedOut이면 null, WouldLose면 그대로다', () async {
      final fake = FakeBackend(partner: 'cat', unsynced: 1, delay: Duration.zero);
      expect(await fake.signOut(), isA<WouldLose>());
      expect(fake.partner.value, 'cat');
      expect(await fake.signOut(discardUnsynced: true), isA<SignedOut>());
      expect(fake.partner.value, isNull);
    });
    test('deleteAccount가 ok면 null, failed면 그대로다', () async {
      final ok = FakeBackend(account: const Account(name: 'a', email: 'b'), partner: 'cat', delay: Duration.zero);
      expect(await ok.deleteAccount(), DeleteResult.ok);
      expect(ok.partner.value, isNull);

      final failed = FakeBackend(
          account: const Account(name: 'a', email: 'b'),
          partner: 'cat',
          delete: DeleteResult.failed,
          delay: Duration.zero);
      expect(await failed.deleteAccount(), DeleteResult.failed);
      expect(failed.partner.value, 'cat');
    });
  });
}
