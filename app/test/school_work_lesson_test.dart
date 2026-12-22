import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mannerfit/screens/manners_hint_bubble.dart';
import 'package:mannerfit/screens/partner_selection_screen.dart';
import 'package:mannerfit/screens/school_work_lesson_screen.dart';

import 'package:mannerfit/fake/preview_topic_completion.dart';
import 'package:mannerfit/screens/learning_catalog.dart';
import 'package:mannerfit/screens/learning_screens.dart';
import 'package:mannerfit/screens/topic_completion.dart';
import 'package:mannerfit/screens/topic_completion_screen.dart';
import 'package:mannerfit/screens/transport_progress.dart';

Future<void> capture(WidgetTester tester, String name, String output) async {
  if (output.isEmpty) return;
  // Resolve the current viewport's assets before taking a screenshot.
  final boundaryFinder = find.byKey(const Key('capture'));
  final images = find.descendant(
    of: boundaryFinder,
    matching: find.byType(Image),
  );
  await tester.runAsync(
    () => Future.wait([
      for (final element in images.evaluate())
        precacheImage((element.widget as Image).image, element),
    ]),
  );
  await tester.pump();
  final boundary = tester.renderObject<RenderRepaintBoundary>(boundaryFinder);
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    image.dispose();
    await Directory(output).create(recursive: true);
    await File('$output/$name.png').writeAsBytes(data.buffer.asUint8List());
  });
}

void main() {
  const popupKey = Key('common-result-popup');
  for (final lesson in SchoolWorkLesson.values) {
    final primaryKey = Key('${lesson.keyPrefix}-primary');
    final hintKey = Key('${lesson.keyPrefix}-hint');
    final first = lesson == SchoolWorkLesson.one;
    final third = lesson == SchoolWorkLesson.three;
    final fourth = lesson == SchoolWorkLesson.four;
    final sixth = lesson == SchoolWorkLesson.six;
    final detailedFeedback = fourth || sixth;
    final questions = detailedFeedback
        ? jsonDecode(
                File(
                  '${lesson.root}state_asset_mapping.json',
                ).readAsStringSync(),
              )['questions']
              as Map
        : const {};
    final output = switch (lesson) {
      SchoolWorkLesson.one => const String.fromEnvironment(
        'SCHOOL_WORK01_CAPTURE',
      ),
      SchoolWorkLesson.two => const String.fromEnvironment(
        'SCHOOL_WORK02_CAPTURE',
      ),
      SchoolWorkLesson.three => const String.fromEnvironment(
        'SCHOOL_WORK03_CAPTURE',
      ),
      SchoolWorkLesson.four => const String.fromEnvironment(
        'SCHOOL_WORK04_CAPTURE',
      ),
      SchoolWorkLesson.six => const String.fromEnvironment(
        'SCHOOL_WORK06_CAPTURE',
      ),
    };
    final answerBasic = first || sixth ? 'B' : 'C';
    final answerApplication = fourth || sixth ? 'D' : (first ? 'C' : 'B');
    Future<void> shot(WidgetTester tester, String name) =>
        capture(tester, name, output);
    for (final partner in MannerPartner.values) {
      for (final application in [false, true]) {
        final stage = application ? 'application' : 'basic';
        testWidgets('${lesson.code} $stage ${partner.name} scene, hints and submission', (
          tester,
        ) async {
          rootBundle.clear();
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = const Size(390, 844);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetPhysicalSize);
          await tester.runAsync(() async {
            await (FontLoader('Pretendard')..addFont(
                  rootBundle.load(
                    'assets/fonts/pretendard/Pretendard-Regular.otf',
                  ),
                ))
                .load();
            await (FontLoader('MaterialIcons')
                  ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
                .load();
          });
          String? saved;
          var xp = 0;
          final gateway = PreviewTopicCompletion(
            userId: '${lesson.id}-test',
            read: () async => saved,
            write: (value) async => saved = value,
            applyTotal: (value) => xp = value,
            profile: () => CompletionProfile(
              totalXp: xp,
              level: 1,
              levelXp: xp,
              levelMax: 100,
            ),
          );
          TransportProgress.instance.sessions.remove(lesson.id);
          addTearDown(
            () => TransportProgress.instance.sessions.remove(lesson.id),
          );
          final category = learningCategories.firstWhere(
            (c) => c.id == 'school-work',
          );
          await tester.pumpWidget(
            TopicCompletionBinding(
              gateway: gateway,
              child: MaterialApp(
                theme: ThemeData(fontFamily: 'Pretendard'),
                builder: (_, child) =>
                    RepaintBoundary(key: const Key('capture'), child: child!),
                home: application
                    ? SchoolWorkLessonScreen(
                        lesson: lesson,
                        partner: partner,
                        application: true,
                        basicOutcome: LearningEnd.directCorrect,
                      )
                    : LearningLessonScreen(
                        preview: true,
                        category: category,
                        partner: partner,
                      ),
              ),
            ),
          );
          if (!application) {
            await tester.tap(find.text(lesson.title));
            await tester.pump();
          }
          final ready = find.byKey(Key('${lesson.keyPrefix}-ready'));
          Future<void> waitFor(Finder finder) async {
            for (
              var frame = 0;
              frame < 75 && finder.evaluate().isEmpty;
              frame++
            ) {
              await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 20)),
              );
              await tester.pump(const Duration(milliseconds: 100));
            }
            expect(finder, findsOneWidget);
          }

          await waitFor(ready);
          await tester.pumpAndSettle();
          final primary = find.byKey(primaryKey);
          expect(tester.widget<FilledButton>(primary).onPressed, isNull);
          expect(
            find.text(
              '${application ? '응용' : '기본'} ${lesson.code}/20 · ${application ? 2 : 1}/2',
            ),
            findsOneWidget,
          );
          if (detailedFeedback) {
            expect(
              tester
                  .widget<LinearProgressIndicator>(
                    find.byType(LinearProgressIndicator),
                  )
                  .value,
              lesson.number / 20,
            );
          }
          final scene = find.byKey(const Key('completed-choice-scene'));
          final character = switch (partner) {
            MannerPartner.dog => 'dangdang',
            MannerPartner.cat => 'nyangnyang',
            MannerPartner.monkey => 'mongmong',
          };
          expect(
            (tester.widget<Image>(scene).image as AssetImage).assetName,
            '${lesson.root}${stage}_${character}_scene.webp',
          );
          expect(tester.widget<Image>(scene).fit, BoxFit.contain);
          for (final width in [320.0, 360.0, 390.0]) {
            tester.view.physicalSize = Size(width, 844);
            await tester.pump();
            final size = tester.getSize(scene);
            expect(
              size.aspectRatio,
              closeTo(switch (lesson) {
                SchoolWorkLesson.one => application ? 882 / 494 : 881 / 490,
                SchoolWorkLesson.two => application ? 885 / 471 : 881 / 498,
                SchoolWorkLesson.three ||
                SchoolWorkLesson.four ||
                SchoolWorkLesson.six => 881 / 500,
              }, 0.001),
            );
            expect(tester.takeException(), isNull);
          }
          if (third || fourth || sixth) {
            tester.view.physicalSize = Size(
              390,
              detailedFeedback ? 1170 : 1080,
            );
            await tester.pumpAndSettle();
          }
          await shot(tester, '${stage}_$character');

          if (sixth) {
            final copy = questions[stage] as Map;
            expect(
              find.byWidgetPredicate(
                (w) => w is Text && w.semanticsLabel == copy['question'],
              ),
              findsOneWidget,
            );
            expect(find.text(copy['instruction']), findsOneWidget);
            for (final id in copy['choice_order']) {
              expect(
                find.byWidgetPredicate(
                  (w) => w is Text && w.semanticsLabel == copy['choices'][id],
                ),
                findsOneWidget,
              );
            }
            tester.platformDispatcher.textScaleFactorTestValue = 1.3;
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );
            tester.view.physicalSize = const Size(320, 780);
            await tester.pumpAndSettle();
            final longest = find.byKey(
              ValueKey(application ? 'choice-D' : 'choice-B'),
            );
            await tester.ensureVisible(longest);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            tester.platformDispatcher.clearTextScaleFactorTestValue();
            tester.view.physicalSize = const Size(390, 1170);
            await tester.pumpAndSettle();
          }
          final hint = find.byKey(hintKey);
          for (final step in [1, 2]) {
            await tester.ensureVisible(hint);
            await tester.pumpAndSettle();
            await tester.tap(hint);
            await tester.pumpAndSettle();
            expect(
              tester
                  .widget<MannersHintBubble>(find.byType(MannersHintBubble))
                  .stage,
              step,
            );
            expect(tester.widget<FilledButton>(primary).onPressed, isNull);
            if (partner == MannerPartner.dog) {
              await tester.ensureVisible(find.byType(MannersHintBubble));
              await tester.pumpAndSettle();
              await shot(tester, '${stage}_hint_$step');
            }
          }

          if (sixth) {
            for (final id in ['D', 'A']) {
              final option = find.byKey(ValueKey('choice-$id'));
              await tester.ensureVisible(option);
              await tester.pumpAndSettle();
              await tester.tap(option);
              await tester.pumpAndSettle();
            }
            expect(find.byKey(popupKey), findsNothing);
            expect(tester.widget<FilledButton>(primary).onPressed, isNotNull);
          }

          Future<void> submit(String id) async {
            final option = find.byKey(ValueKey('choice-$id'));
            await tester.ensureVisible(option);
            await tester.pumpAndSettle();
            await tester.tap(option);
            await tester.pumpAndSettle();
            expect(find.byKey(popupKey), findsNothing);
            await tester.tap(primary);
            if (sixth) await tester.tap(primary);
            await tester.pump(const Duration(milliseconds: 1800));
            await tester.pump();
            expect(find.byKey(popupKey), findsOneWidget);
            await tester.tap(find.byKey(popupKey));
            await tester.pumpAndSettle();
          }

          final correct = application ? answerApplication : answerBasic;
          for (final wrong in [
            'A',
            'B',
            'C',
            'D',
          ].where((id) => id != correct)) {
            await submit(wrong);
            if (detailedFeedback) {
              expect(
                find.text(questions[stage]['feedback'][wrong]),
                findsOneWidget,
              );
              if (partner == MannerPartner.dog && wrong == 'A') {
                await shot(tester, '${stage}_wrong');
              }
            }
            expect(find.text('다시 시도하기'), findsOneWidget);
            await tester.tap(primary);
            await tester.pumpAndSettle();
            expect(tester.widget<FilledButton>(primary).onPressed, isNull);
          }
          final exhaust = partner == MannerPartner.monkey;
          await submit(exhaust ? 'A' : correct);
          if (detailedFeedback && !exhaust) {
            expect(
              find.text(questions[stage]['feedback'][correct]),
              findsOneWidget,
            );
            if (partner == MannerPartner.dog) {
              await shot(tester, '${stage}_correct');
            }
          }
          if (exhaust) {
            expect(find.text('정답 확인'), findsOneWidget);
            await tester.tap(primary);
            await tester.pumpAndSettle();
          }
          expect(find.text('해설 보기'), findsOneWidget);
          await tester.tap(primary);
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('explanation-core')), findsOneWidget);
          expect(find.text('교육해설'), findsNothing);
          final toggle = find.byKey(const Key('explanation-toggle'));
          if (application) {
            expect(toggle, findsNothing);
          } else {
            await tester.ensureVisible(toggle);
            await tester.pumpAndSettle();
            await tester.tap(toggle);
            await tester.pumpAndSettle();
          }
          expect(
            find.text(
              sixth
                  ? (application ? '마감 지연을 전달하는 네 단계' : '시간 약속을 지키는 계획 방법')
                  : application && third
                  ? '서로 존중하는 인사'
                  : application && first
                  ? '상황별 호칭 예시'
                  : '실생활에서 활용해 보세요!',
            ),
            findsOneWidget,
          );
          final source = find.byKey(const Key('explanation-source-0'));
          expect(source, findsOneWidget);
          expect(
            find.text(switch ((lesson, application)) {
              (SchoolWorkLesson.six, false) =>
                'https://www.ncl.ac.uk/careers/workplace-etiquette/',
              (SchoolWorkLesson.six, true) =>
                'https://hls.harvard.edu/bernard-koteen-office-of-public-interest-advising/opia-job-search-toolkit/professionalism-guide/',
              (SchoolWorkLesson.one, true) =>
                'https://www.korean.go.kr/front/onlineQna/onlineQnaView.do?mn_id=73&qna_seq=328091',
              (SchoolWorkLesson.one, false) =>
                'https://www.korean.go.kr/front/onlineQna/onlineQnaView.do?mn_id=73&qna_seq=334752',
              (SchoolWorkLesson.two, true) =>
                'https://employees.delta.ncsu.edu/how-do-i/office-etiquette/',
              (SchoolWorkLesson.four, false) =>
                'https://osa.med.ufl.edu/policies-procedures/rules-of-classroom-behavior/',
              (SchoolWorkLesson.four, true) =>
                'https://paautism.org/resource/meeting-etiquette/',
              (SchoolWorkLesson.three, _) =>
                'https://www.nepes.co.kr/en/ethics/ethical_news.php?bgu=view&idx=681',
              (SchoolWorkLesson.two, false) =>
                'https://namj-m.goebc.kr/namj-m/cm/cntnts/cntntsView.do?cntntsId=1749&mi=10638',
            }),
            findsOneWidget,
          );
          if (sixth) {
            expect(
              find.byKey(const Key('explanation-source-1')),
              findsOneWidget,
            );
            for (final copy
                in application
                    ? [
                        '지연 가능성 알리기',
                        '구체적인 이유 전달하기',
                        '예상 완료 시간 제시하기',
                        '대안 제시 및 일정 협의하기',
                      ]
                    : [
                        '13:20 출발',
                        '14:10 도착',
                        '13:05 출발',
                        '13:55 도착',
                        '10분 지각',
                        '5분 일찍 도착',
                        '불가피하게 늦는다면 즉시 알리기',
                      ]) {
              expect(
                find.textContaining(copy, findRichText: true),
                findsWidgets,
              );
            }
          }
          if (fourth && !application) {
            expect(
              find.text(
                'https://www.cmu.edu/teaching/solveproblem/strat-latetoclass/latetoclass-08.html',
              ),
              findsOneWidget,
            );
          }
          if (third && !application) {
            expect(
              find.text(
                'https://jobfinance.icehs.kr/sub/info.do?m=0203&page=0203&s=jobkocuco',
              ),
              findsOneWidget,
            );
          }
          if (partner == MannerPartner.dog) {
            final scrollable = tester.state<ScrollableState>(
              find
                  .descendant(
                    of: find.byKey(const Key('explanation-scroll')),
                    matching: find.byType(Scrollable),
                  )
                  .first,
            );
            scrollable.position.jumpTo(0);
            await tester.pumpAndSettle();
            await shot(tester, '${stage}_explanation');
            if (sixth && application) {
              await tester.ensureVisible(find.text('마감 지연을 전달하는 네 단계'));
              await tester.pumpAndSettle();
              await shot(tester, 'application_explanation_steps');
            }
            if (!application) {
              await tester.ensureVisible(
                find.byKey(const ValueKey('explanation-extra-0')),
              );
              await tester.pumpAndSettle();
              await shot(tester, 'basic_explanation_details');
            }
            await tester.ensureVisible(source);
            await tester.pumpAndSettle();
            await shot(tester, '${stage}_source');
          }
          tester.view.physicalSize = const Size(320, 844);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          tester.view.physicalSize = const Size(390, 844);
          await tester.pumpAndSettle();
          final next = find.byKey(const Key('explanation-next'));
          expect(
            find.text(application ? '학습 완료' : '응용 문제로 이동'),
            findsOneWidget,
          );
          await tester.tap(next);
          await tester.pump();
          if (!application) {
            await waitFor(find.text('응용 ${lesson.code}/20 · 2/2'));
            await tester.pumpAndSettle();
            expect(tester.widget<FilledButton>(primary).onPressed, isNull);
            if (detailedFeedback) {
              expect(
                (tester.widget<Image>(scene).image as AssetImage).assetName,
                '${lesson.root}application_${character}_scene.webp',
              );
              expect(
                tester
                    .widget<LinearProgressIndicator>(
                      find.byType(LinearProgressIndicator),
                    )
                    .value,
                lesson.number / 20,
              );
            }
            expect(xp, 0);
            if (partner == MannerPartner.dog) {
              await submit(answerApplication);
              await tester.tap(primary);
              await tester.pumpAndSettle();
              await tester.tap(next);
              await tester.pump();
            }
          }
          if (application || partner == MannerPartner.dog) {
            await waitFor(find.byType(TopicCompletionScreen));
            for (var frame = 0; frame < 75 && saved == null; frame++) {
              await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 20)),
              );
              await tester.pump(const Duration(milliseconds: 100));
            }
            await tester.pumpAndSettle();
            expect(xp, exhaust ? 0 : 20);
            expect(saved, contains(lesson.topicId));
            expect(
              category.lessons[lesson.number - 1].status,
              LessonStatus.completed,
            );
            expect(category.lessons[lesson.number - 1].hasFailed, exhaust);
            if (third || fourth || sixth) {
              final reward = tester.widget<Text>(
                find.byKey(const Key('completion-xp')),
              );
              expect(reward.data, exhaust ? '+0 XP' : '+20 XP');
              final outcome = TopicSetOutcome(
                topicId: lesson.topicId,
                basic: LearningEnd.directCorrect,
                application: exhaust
                    ? LearningEnd.answerRevealed
                    : LearningEnd.directCorrect,
              );
              final review = await gateway.complete(
                outcome,
                TopicRewardConfig.fromJson(const {
                  'rewards': {
                    'FIRST_DIRECT': 20,
                    'FIRST_ANSWER_REVEAL': 0,
                    'REVIEW': 0,
                  },
                }),
              );
              expect(review.awarded, 0);
              expect(xp, exhaust ? 0 : 20);
            }
            if (application) await shot(tester, 'completion_$character');
          }
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
