// ADR 0013 작업 2: 공통 문제 화면과 빈 연출 목록.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mannerfit/backend.dart';
import 'package:mannerfit/fake/fake_backend.dart';
import 'package:mannerfit/fake/samples.dart';
import 'package:mannerfit/screens/partner_selection_screen.dart';
import 'package:mannerfit/screens/session_screen.dart';
import 'package:mannerfit/screens/stages/stages.dart';

Future<void> tapText(WidgetTester t, String text) async {
  final f = find.text(text);
  await t.ensureVisible(f);
  await t.tap(f);
  await t.pumpAndSettle();
}

/// 샘플의 정답을 화면의 기본 위젯으로 고른다.
Future<void> answerRight(WidgetTester t, Question q) async {
  final c = samples.firstWhere((s) => identical(s.q, q)).e.correct;
  switch (q) {
    case PositionQuestion(:final spots):
      await tapText(t, spots.firstWhere((s) => s.id == c.single).label);
    case ChoiceQuestion(:final options):
      await tapText(t, options.firstWhere((o) => o.id == c.single).text);
    case OxQuestion():
      await tapText(t, c.single == 'o' ? 'O' : 'X');
    case OrderQuestion(:final cards):
      for (final id in c) {
        await tapText(t, cards.firstWhere((o) => o.id == id).text);
      }
      await tapText(t, '순서 확정');
  }
}

/// 결과 팝업을 닫고 "다음"을 누른다.
Future<void> closePopupAndNext(WidgetTester t) async {
  await t.tap(find.byKey(const Key('common-result-popup')));
  await t.pumpAndSettle();
  await tapText(t, '다음');
}

Future<Session> open(WidgetTester t) async {
  final s = backend.startDaily();
  await t.pumpWidget(MaterialApp(
    home: Builder(
      builder: (c) => MediaQuery(
        data: MediaQuery.of(c).copyWith(disableAnimations: true),
        child: SessionScreen(session: s, partner: MannerPartner.dog),
      ),
    ),
  ));
  return s;
}

/// quit 호출을 세는 감싸개. 나머지는 진짜 세션에 넘긴다.
class QuitSpy implements Session {
  QuitSpy(this._s);
  final Session _s;
  var quits = 0;
  @override
  ValueListenable<Phase> get phase => _s.phase;
  @override
  void answer(Answer a) => _s.answer(a);
  @override
  void next() => _s.next();
  @override
  void quit() {
    quits++;
    _s.quit();
  }
}

/// 첫 화면에서 '열기'를 누르면 SessionScreen을 push한다.
Future<QuitSpy> push(WidgetTester t) async {
  final s = QuitSpy(backend.startDaily());
  await t.pumpWidget(MaterialApp(
    home: Builder(
      builder: (c) => TextButton(
        onPressed: () => Navigator.push(c, MaterialPageRoute<void>(
          builder: (_) => SessionScreen(session: s, partner: MannerPartner.dog),
        )),
        child: const Text('열기'),
      ),
    ),
  ));
  await tapText(t, '열기');
  return s;
}

void main() {
  setUp(() => backend = FakeBackend.preset('guest'));

  testWidgets('머리말 뒤로 가기는 확인을 묻고, 계속 풀기면 화면과 단계가 그대로다', (t) async {
    final s = await push(t);
    await tapText(t, '시작');
    final before = s.phase.value;
    await t.tap(find.byTooltip('뒤로 가기'));
    await t.pumpAndSettle();
    expect(find.text('그만 풀까요?'), findsOneWidget);

    await tapText(t, '계속 풀기');
    expect(find.text('그만 풀까요?'), findsNothing);
    expect(find.byType(SessionScreen), findsOneWidget);
    expect(s.phase.value, same(before));
    expect(s.quits, 0);
  });

  testWidgets('한 문제 답한 뒤 그만하기면 quit하고 닫히며 얻은 XP는 남는다', (t) async {
    final s = await push(t);
    await tapText(t, '시작');
    await answerRight(t, (s.phase.value as Asking).q);
    await t.tap(find.byKey(const Key('common-result-popup')));
    await t.pumpAndSettle();
    expect(backend.home.value.xp, 10);

    await t.tap(find.byTooltip('뒤로 가기'));
    await t.pumpAndSettle();
    await tapText(t, '그만하기');
    expect(find.byType(SessionScreen), findsNothing);
    expect(s.quits, 1);
    expect(backend.home.value.xp, 10);
  });

  testWidgets('데일리를 끝까지 탭하면 완료 화면에 얻은 XP가 보인다', (t) async {
    final s = await open(t);
    while (s.phase.value is! Finished) {
      switch (s.phase.value) {
        case Intro():
          await tapText(t, '시작');
        case Asking(:final q):
          await answerRight(t, q);
          expect(s.phase.value, isA<Answered>());
          await closePopupAndNext(t);
        default:
          fail('예상하지 못한 단계: ${s.phase.value}');
      }
    }
    expect(find.text('+60 XP'), findsOneWidget);
    expect(find.text('1일 연속 학습'), findsOneWidget);
  });

  testWidgets('첫 문제를 틀리면 마지막에 "다시 풀기" 칩이 붙은 같은 문제가 나온다', (t) async {
    final s = await open(t);
    await tapText(t, '시작');
    final first = (s.phase.value as Asking).q;
    expect(find.text('다시 풀기'), findsNothing);
    await tapText(t, '건물 쪽'); // A-sidewalk의 정답은 차도 쪽(outer)
    expect((s.phase.value as Answered).e.grade, Grade.avoid);
    await closePopupAndNext(t);

    for (var i = 0; i < 5; i++) {
      if (s.phase.value is Intro) await tapText(t, '시작');
      await answerRight(t, (s.phase.value as Asking).q);
      await closePopupAndNext(t);
    }
    if (s.phase.value is Intro) await tapText(t, '시작');

    expect((s.phase.value as Asking).q, same(first));
    expect(find.text('다시 풀기'), findsOneWidget);
    expect(find.text(first.prompt), findsOneWidget);
  });

  testWidgets('목록에 없는 시나리오의 choice 문제는 기본 보기 버튼이 보인다', (t) async {
    final q = samples.map((s) => s.q).whereType<ChoiceQuestion>().first;
    expect(stages.containsKey(q.scenario), isFalse);
    Answer? got;
    await t.pumpWidget(MaterialApp(
      home: Scaffold(body: answerArea(q, null, (a) => got = a)),
    ));
    for (final o in q.options) {
      expect(find.widgetWithText(OutlinedButton, o.text), findsOneWidget);
    }
    await t.tap(find.text(q.options.first.text));
    expect(got, isA<PickOption>().having((a) => a.id, 'id', q.options.first.id));
  });
}
