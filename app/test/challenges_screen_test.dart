import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mannerfit/backend.dart';
import 'package:mannerfit/fake/fake_backend.dart';
import 'package:mannerfit/fake/samples.dart';
import 'package:mannerfit/screens/challenges_screen.dart';

/// 목록이 길어 화면 밖 카드는 만들어지지 않는다. 한 화면에 다 들어오는 높이로 연다.
Future<void> open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(360, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(const MaterialApp(home: ChallengesScreen()));
}

/// 제목이 [title]인 카드 안에서만 찾는다.
Finder inCard(String title, String text) => find.descendant(
  of: find
      .ancestor(of: find.text(title), matching: find.byType(Container))
      .first,
  matching: find.text(text),
);

void main() {
  setUp(() => backend = FakeBackend(delay: Duration.zero));

  testWidgets('오늘 데일리를 마쳤으면 일일 탭이 3 / 3 달성이고 보상 받기는 없다', (tester) async {
    backend = FakeBackend(doneToday: true);
    await open(tester);
    expect(find.text('3 / 3 달성'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('보상 받기'), findsNothing);
    expect(find.textContaining('연결'), findsNothing);
    expect(find.textContaining('—'), findsNothing);
  });

  testWidgets('화면을 열어 둔 채 문제를 풀면 진행이 바로 바뀐다', (tester) async {
    await open(tester);
    expect(find.text('0 / 3 달성'), findsOneWidget);
    expect(find.text('오늘 획득 XP  0'), findsOneWidget);

    final s = backend.startDaily()..next(); // Intro를 넘긴다
    final q = (s.phase.value as Asking).q as PositionQuestion;
    final e = samples.firstWhere((x) => identical(x.q, q)).e;
    s.answer(PickSpot(e.correct.single));
    await tester.pump();

    expect(find.text('1 / 3 달성'), findsOneWidget); // 오늘의 첫걸음
    expect(find.text('33%'), findsOneWidget);
    expect(find.text('1 / 1'), findsOneWidget);
    expect(find.text('1 / 3'), findsOneWidget); // 배려를 쌓는 하루
    expect(find.text('오늘 획득 XP  10'), findsOneWidget);
  });

  testWidgets('주간과 업적은 backend의 값과 달성 수를 보인다', (tester) async {
    await open(tester);
    await tester.tap(find.text('주간'));
    await tester.pumpAndSettle();
    expect(find.text('1 / 4 달성'), findsOneWidget);
    expect(find.text('이번 주 획득 XP  120'), findsOneWidget);
    expect(find.text('3 / 5'), findsOneWidget); // 꾸준한 매너 습관
    expect(find.text('10 / 10'), findsOneWidget); // 다양한 매너 배우기

    await tester.tap(find.text('업적'));
    await tester.pumpAndSettle();
    expect(find.text('3 / 14 달성'), findsOneWidget);
    expect(find.text('획득한 배지  3'), findsOneWidget);
    for (final name in ['대중교통', '공공장소', '식사', '대화', '학교·직장', '디지털', '매너스']) {
      expect(find.text('$name 마스터'), findsOneWidget);
    }
    for (final (title, description, value) in [
      ('행동 달인', '위치형 문제에서 최선 50회 달성하기', '18 / 50'),
      ('순서 고수', '순서형 문제에서 최선 20회 달성하기', '20 / 20'),
      ('대중교통 마스터', '대중교통에서 최선 30회 달성하기', '30 / 30'),
      ('학교·직장 마스터', '학교·직장에서 최선 30회 달성하기', '8 / 30'),
      ('매너스 마스터', '카테고리 마스터 6개 달성하기', '1 / 6'),
    ]) {
      expect(inCard(title, description), findsOneWidget);
      expect(inCard(title, value), findsOneWidget);
    }
    expect(find.byIcon(Icons.check_circle), findsNWidgets(3)); // 달성한 카드만
    expect(tester.takeException(), isNull);
  });

  testWidgets('tabs show data without granting rewards', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: ChallengesScreen()));
    expect(find.text('오늘의 첫걸음'), findsOneWidget);
    await tester.tap(find.text('주간'));
    await tester.pumpAndSettle();
    expect(find.text('꾸준한 매너 습관'), findsOneWidget);
    expect(find.text('보상 받기'), findsNothing);
    await tester.tap(find.text('업적'));
    await tester.pumpAndSettle();
    expect(find.text('첫걸음'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
