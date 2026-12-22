import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mannerfit/backend.dart';
import 'package:mannerfit/fake/fake_backend.dart';
import 'package:mannerfit/screens/home_screen.dart';
import 'package:mannerfit/screens/keep_words.dart';
import 'package:mannerfit/screens/partner_artwork.dart';
import 'package:mannerfit/screens/partner_selection_screen.dart';
import 'package:mannerfit/screens/session_screen.dart';

import 'session_screen_test.dart' show answerRight, closePopupAndNext, tapText;

void main() {
  Future<void> mount(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: const HomeScreen(partner: MannerPartner.dog),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('signed in: name, streak, level and XP come from backend', (
    tester,
  ) async {
    final fake = FakeBackend(
      account: const Account(name: '지수', email: 'jisu@example.com'),
      streak: 3,
    )..setPreviewTopicXp(250); // 레벨 3, 총 250 XP
    backend = fake;
    await mount(tester);
    expect(find.text('안녕하세요, 지수님!'), findsOneWidget);
    expect(find.text('3일 연속 학습'), findsOneWidget);
    expect(find.text('Lv. 3'), findsOneWidget);
    expect(find.text('250 XP'), findsOneWidget);

    fake.setPreviewTopicXp(320);
    await tester.pump();
    expect(find.text('Lv. 4'), findsOneWidget);
    expect(find.text('320 XP'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('guest: plain greeting, then name after sign-in', (tester) async {
    final fake = FakeBackend(delay: Duration.zero);
    backend = fake;
    await mount(tester);
    expect(find.text('안녕하세요!'), findsOneWidget);
    expect(find.textContaining('준님'), findsNothing);
    expect(find.text('0일 연속 학습'), findsOneWidget);
    expect(find.text('Lv. 1'), findsOneWidget);
    expect(find.text('0 XP'), findsOneWidget);

    await tester.runAsync(fake.signIn);
    await tester.pump();
    expect(find.text('안녕하세요, 김매너님!'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  // ADR 0013 작업 3: 홈 데일리 카드는 home.today와 startDaily()만 본다.
  PrismaticButton dailyButton(WidgetTester t) =>
      t.widget<PrismaticButton>(find.byType(PrismaticButton));
  Finder sessions() => find.byType(SessionScreen, skipOffstage: false);

  testWidgets('doneToday: completed card, next title, button does nothing', (
    tester,
  ) async {
    backend = FakeBackend(doneToday: true);
    await mount(tester);
    expect(find.text('오늘의 학습 완료'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(find.textContaining('붐비는 수요일'), findsOneWidget);
    expect(dailyButton(tester).onPressed, isNull);

    await tester.ensureVisible(find.byType(PrismaticButton));
    await tester.tap(find.byType(PrismaticButton));
    await tester.pumpAndSettle();
    expect(sessions(), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('noDay: "준비된 하루가 없어요" and the button does nothing', (
    tester,
  ) async {
    backend = FakeBackend(noDay: true);
    await mount(tester);
    expect(find.text(keepWords('준비된 하루가 없어요')), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);
    expect(dailyButton(tester).onPressed, isNull);

    await tester.ensureVisible(find.byType(PrismaticButton));
    await tester.tap(find.byType(PrismaticButton));
    await tester.pumpAndSettle();
    expect(sessions(), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('guest: day title and scenes, no prototype records', (
    tester,
  ) async {
    backend = FakeBackend();
    await mount(tester);
    expect(find.text(keepWords('평범한 화요일')), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);
    expect(find.text('10문제'), findsNothing);
    expect(find.text('0 / 10'), findsNothing);

    await tapText(tester, '오늘의 장면 펼치기');
    for (final (time, title) in [
      ('08:10', '출근길 인도'),
      ('12:40', '점심 후 계단'),
      ('18:50', '퇴근길 비'),
    ]) {
      expect(find.text(time), findsOneWidget);
      expect(find.text(keepWords(title)), findsOneWidget);
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('two taps before the route covers home push one daily', (
    tester,
  ) async {
    backend = FakeBackend();
    await mount(tester);
    // 탭 이벤트 두 개가 같은 프레임에 들어온 경우. 콜백을 바로 두 번 부른다.
    final open = dailyButton(tester).onPressed!;
    open();
    open();
    await tester.pumpAndSettle();
    expect(sessions(), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('quitting the daily lets the button open it again', (
    tester,
  ) async {
    backend = FakeBackend();
    await mount(tester);
    await tapText(tester, '시작하기');
    await tester.tap(find.byTooltip('뒤로 가기'));
    await tester.pumpAndSettle();
    await tapText(tester, '그만하기');
    expect(sessions(), findsNothing);

    await tapText(tester, '시작하기');
    expect(sessions(), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('guest: button opens first scene, finishing shows streak', (
    tester,
  ) async {
    backend = FakeBackend();
    await mount(tester);
    await tapText(tester, '시작하기');
    expect(find.textContaining(keepWords('출근길 인도')), findsOneWidget);

    final s = tester.widget<SessionScreen>(find.byType(SessionScreen)).session;
    while (s.phase.value is! Finished) {
      switch (s.phase.value) {
        case Intro():
          await tapText(tester, '시작');
        case Asking(:final q):
          await answerRight(tester, q);
          await closePopupAndNext(tester);
        default:
          fail('예상하지 못한 단계: ${s.phase.value}');
      }
    }
    await tapText(tester, '완료');
    expect(sessions(), findsNothing);
    expect(find.text('1일 연속 학습'), findsOneWidget);
    expect(find.text('오늘의 학습 완료'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(dailyButton(tester).onPressed, isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
