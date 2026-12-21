// ADR 0013 작업 7: 실제 앱 학습 목록은 backend.topics, 주제를 누르면 SessionScreen. 체험은 지금 목록.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mannerfit/backend.dart';
import 'package:mannerfit/fake/fake_backend.dart';
import 'package:mannerfit/fake/samples.dart';
import 'package:mannerfit/screens/home_screen.dart';
import 'package:mannerfit/screens/learning_catalog.dart';
import 'package:mannerfit/screens/learning_screens.dart';
import 'package:mannerfit/screens/partner_selection_screen.dart';
import 'package:mannerfit/screens/session_screen.dart';
import 'package:mannerfit/screens/transport_lesson_screen.dart';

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

/// 주제 하나만 있는 Backend. 학습 목록은 topics만 읽는다.
class _OneTopic implements Backend {
  _OneTopic(Topic topic) : topics = ValueNotifier([topic]);
  @override
  final ValueListenable<List<Topic>> topics;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// 화면에 보이는 제목 Text. 어절 줄바꿈용 문자를 넣은 Text도 semanticsLabel로 원래 제목을 읽는다.
Finder titleText(String title) => find.byWidgetPredicate(
  (w) => w is Text && (w.semanticsLabel ?? w.data) == title,
);

void main() {
  setUp(() => backend = FakeBackend(delay: Duration.zero));
  const output = String.fromEnvironment('CAPTURE_DIR');
  final capture = GlobalKey();

  Future<void> mount(
    WidgetTester t,
    Widget screen, {
    String? fontFamily,
  }) async {
    t.view.physicalSize = const Size(360, 780);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData(fontFamily: fontFamily),
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: RepaintBoundary(key: capture, child: screen),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets(
    '실제 앱: 카테고리 카드는 topics의 그 카테고리 줄 수로 "0 / N 완료"를 보이고, 주제가 없는 카테고리는 숨긴다',
    (t) async {
      await mount(t, const LearningCategoryScreen(preview: false));
      final counts = <String, int>{};
      for (final topic in backend.topics.value) {
        counts[topic.category] = (counts[topic.category] ?? 0) + 1;
      }
      expect(counts.keys.toSet(), {'public', 'school-work'});
      expect(find.text('0 / ${counts['public']} 완료'), findsOneWidget);
      expect(find.text('0 / ${counts['school-work']} 완료'), findsOneWidget);
      expect(find.text('공공장소 매너'), findsOneWidget);
      expect(
        find.text('대중교통 매너'),
        findsNothing,
      ); // FakeBackend에 transport 주제가 없다
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('실제 앱: 검색은 주제 제목으로 카테고리와 주제를 거른다', (t) async {
    await mount(t, const LearningCategoryScreen(preview: false));
    await t.enterText(find.byType(TextField), '우산');
    await t.pumpAndSettle();
    expect(find.text('학교 · 직장 매너'), findsOneWidget);
    expect(find.text('공공장소 매너'), findsNothing);
    await t.tap(find.text('학교 · 직장 매너'));
    await t.pumpAndSettle();
    expect(titleText('우산은 상대 쪽으로'), findsOneWidget);
    expect(titleText('계단에서는 상대보다 아래 칸'), findsNothing);
  });

  testWidgets(
    '실제 앱: 주제를 누르면 SessionScreen이 열리고, 하나만 맞히고 그만두면 학습 중, 모두 best로 풀고 돌아오면 완료로 보인다',
    (t) async {
      await mount(t, const LearningCategoryScreen(preview: false));
      await t.tap(find.text('학교 · 직장 매너'));
      await t.pumpAndSettle();
      final row = titleText('계단에서는 상대보다 아래 칸'); // 문제 2개인 주제
      final topicRow = find.byKey(const ValueKey('topic-school-work-2'));
      expect(row, findsOneWidget);
      await t.tap(row);
      await t.pumpAndSettle();
      expect(find.byType(SessionScreen, skipOffstage: false), findsOneWidget);
      expect(
        find.byType(TransportLessonScreen, skipOffstage: false),
        findsNothing,
      );

      var s = t.widget<SessionScreen>(find.byType(SessionScreen)).session;
      s.answer(right((s.phase.value as Asking).q));
      await t.pumpAndSettle();
      t.state<NavigatorState>(find.byType(Navigator)).maybePop();
      await t.pumpAndSettle();
      await t.tap(find.text('그만하기'));
      await t.pumpAndSettle();
      expect(find.byType(SessionScreen), findsNothing);
      expect(
        find.descendant(of: topicRow, matching: find.text('학습 중')),
        findsOneWidget,
      );
      expect(find.text('0 / 2 완료'), findsOneWidget);

      await t.tap(row);
      await t.pumpAndSettle();
      s = t.widget<SessionScreen>(find.byType(SessionScreen)).session;
      while (s.phase.value is Asking) {
        s.answer(right((s.phase.value as Asking).q));
        s.next();
      }
      expect(s.phase.value, isA<Finished>());
      await t.pumpAndSettle();
      await t.tap(
        find.descendant(
          of: find.byType(SessionScreen),
          matching: find.text('완료'),
        ),
      );
      await t.pumpAndSettle();

      expect(find.byType(SessionScreen), findsNothing);
      expect(
        find.descendant(of: topicRow, matching: find.text('완료')),
        findsOneWidget,
      );
      expect(find.text('1 / 2 완료'), findsOneWidget); // 상세 머리의 카테고리 진행
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('홈(실제 앱)의 학습하기는 topics 목록을 연다', (t) async {
    await mount(t, const HomeScreen(partner: MannerPartner.dog));
    await t.tap(find.text('학습하기'));
    await t.pumpAndSettle();
    expect(find.text('대중교통 매너'), findsNothing);
    expect(find.text('0 / 2 완료'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('홈(체험)의 학습하기는 지금 목록을 연다', (t) async {
    await mount(t, const HomeScreen(partner: MannerPartner.dog, preview: true));
    await t.tap(find.text('학습하기'));
    await t.pumpAndSettle();
    expect(find.text('대중교통 매너'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('실제 앱: 33자 매너 이름은 줄이지 않고 두 줄까지 접어 그린다(360×780)', (t) async {
    const title = '어른이 따라주는 술잔은 두 손으로 받고, 고개를 돌려 마시기';
    backend = _OneTopic(
      const Topic(
        category: 'dining',
        manner: 1,
        title: title,
        solved: 0,
        total: 2,
      ),
    );
    await t.runAsync(
      () =>
          (FontLoader('Pretendard')..addFont(
                File(
                  'assets/fonts/pretendard/Pretendard-SemiBold.otf',
                ).readAsBytes().then(ByteData.sublistView),
              ))
              .load(),
    );
    await mount(
      t,
      LearningLessonScreen(
        category: learningCategories.firstWhere((c) => c.id == 'dining'),
      ),
      fontFamily: 'Pretendard',
    );
    final text = titleText(title);
    expect(
      find.ancestor(of: text, matching: find.byType(FittedBox)),
      findsNothing,
    );
    expect(t.widget<Text>(text).style!.fontSize, 13);
    final paragraph = t.renderObject<RenderParagraph>(
      find.descendant(of: text, matching: find.byType(RichText)),
    );
    expect(paragraph.textScaler.scale(13), 13);
    expect(paragraph.didExceedMaxLines, isFalse); // 두 줄 안에 다 들어간다
    expect(t.getSize(text).height, greaterThan(17)); // 한 줄 높이(17)보다 크다: 접혔다
    expect(t.takeException(), isNull);

    // 한글이 글자 단위로 끊기지 않는다(예: '받/고'). 첫 줄은 공백에서 끝난다.
    final data = t.widget<Text>(text).data!;
    final end = paragraph
        .getPositionForOffset(Offset(paragraph.size.width, 1))
        .offset;
    expect(end, lessThan(data.length));
    expect(
      [data[end - 1], data[end]],
      contains(' '),
      reason: '첫 줄: "${data.substring(0, end)}"',
    );

    if (output.isEmpty) return;
    await t.runAsync(() async {
      await Future<void>.delayed(
        const Duration(milliseconds: 300),
      ); // 카테고리 그림 디코드
    });
    await t.pumpAndSettle();
    await t.runAsync(() async {
      final boundary =
          capture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(
        '$output/learning_topics_360.png',
      ).writeAsBytes(data!.buffer.asUint8List());
      image.dispose();
    });
  });
}
