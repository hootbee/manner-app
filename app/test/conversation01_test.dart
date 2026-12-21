import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mannerfit/screens/conversation01_screen.dart';
import 'package:mannerfit/screens/choice_lesson_state.dart';
import 'package:mannerfit/screens/lesson_explanation_content.dart';
import 'package:mannerfit/screens/manners_hint_bubble.dart';
import 'package:mannerfit/screens/partner_selection_screen.dart';
import 'package:mannerfit/screens/topic_completion.dart';
import 'package:mannerfit/screens/topic_completion_screen.dart';
import 'package:mannerfit/screens/transport_lesson_screen.dart';
import 'package:mannerfit/screens/transport_progress.dart';
import 'package:mannerfit/screens/learning_screens.dart';
import 'package:mannerfit/screens/learning_catalog.dart';
import 'package:mannerfit/fake/preview_topic_completion.dart';

Future<void> loadFrames(WidgetTester t) async {
  for (var i = 0; i < 22; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> capture(WidgetTester t, String name) async {
  const dir = String.fromEnvironment('CONVERSATION01_CAPTURE');
  if (dir.isEmpty) return;
  if (name.endsWith('_explanation')) {
    final scrollable = t.state<ScrollableState>(find.byType(Scrollable).first);
    scrollable.position.jumpTo(0);
  }
  await t.pump();
  final boundary = t.renderObject<RenderRepaintBoundary>(
    find.byKey(const Key('capture')),
  );
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory(dir).create(recursive: true);
    await File('$dir/$name.png').writeAsBytes(png!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  final data =
      jsonDecode(File('assets/conversation01/content.json').readAsStringSync())
          as Map<String, dynamic>;
  data['sceneMapping'] = jsonDecode(
    File('assets/conversation01/scene_asset_mapping.json').readAsStringSync(),
  );
  testWidgets('conversation category opens the new first topic', (t) async {
    rootBundle.clear();
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final category = learningCategories.firstWhere(
      (c) => c.id == 'conversation',
    );
    await t.pumpWidget(
      MaterialApp(
        home: LearningLessonScreen(
          category: category,
          partner: MannerPartner.dog,
          preview: true,
        ),
      ),
    );
    await t.pump();
    await t.tap(find.text('호칭과 말 놓기'));
    await loadFrames(t);
    expect(find.byKey(const Key('conversation01-ready')), findsOneWidget);
    expect(
      t
          .widget<Text>(find.byKey(const Key('conversation01-title')))
          .semanticsLabel,
      data['basic']['title'],
    );
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
  for (final app in [false, true]) {
    test(
      'conversation01 app=$app approved answer only, submit, hints and four attempts',
      () {
        final q = ChoiceProblem.fromJson(
          conversation01Choice(data, app).problem,
        );
        final correctId = app ? 'D' : 'B';
        expect(q.choices.map((c) => c.id), ['A', 'B', 'C', 'D']);
        for (final id in ['A', 'B', 'C', 'D']) {
          final s = ChoiceLessonState(q);
          expect(s.canSubmit, false);
          s.showHint();
          s.showHint();
          expect(s.validSubmissions, 0);
          s.select(id);
          expect(s.validSubmissions, 0);
          expect(s.success, false);
          expect(s.submit(), true);
          expect(s.submit(), false);
          s.settle();
          expect(s.success, id == correctId);
          if (id != correctId) {
            for (var n = 1; n < 4; n++) {
              s.retry();
              s.select(id);
              s.submit();
              s.settle();
            }
            expect(s.phase, ChoicePhase.finalFailure);
            s.reveal();
            expect(s.solutionRevealed, true);
            expect(s.success, false);
          }
          s.resetAttempt();
          expect(s.selectedId, isNull);
          expect(s.validSubmissions, 0);
          expect(s.hintStep, 0);
          s.dispose();
        }
        final content = LessonExplanationContent.fromJson(
          conversation01Education(data, app),
        );
        expect(q.correctId, correctId);
        expect(content.sources.length, 2);
        expect(content.sources.first.url.host, 'www.korean.go.kr');
        expect(content.sources.first.date, '2024.11.25');
        expect(content.sources.last.date, '2025.02.18');
        expect(content.allText, contains('법적 의무가 아닙니다'));
        expect(
          conversation01Choice(data, app).scene['canvasSize'],
          app ? [972, 501] : [965, 466],
        );
      },
    );
  }
  test(
    'conversation01 topic rewards serialized, replay and failures retain history',
    () async {
      final config = TopicRewardConfig.fromJson({
        ...jsonDecode(
              File(
                'assets/application05/content/reward_policy.json',
              ).readAsStringSync(),
            )
            as Map<String, dynamic>,
      });
      for (final reveal in [false, true]) {
        String? raw;
        var total = 0;
        final gateway = PreviewTopicCompletion(
          userId: 'public-test',
          read: () async => raw,
          write: (v) async {
            raw = v;
          },
          applyTotal: (v) => total = v,
          profile: () => CompletionProfile(
            totalXp: total,
            level: 1,
            levelXp: total,
            levelMax: 100,
          ),
        );
        final outcome = TopicSetOutcome(
          topicId: 'conversation_01',
          basic: LearningEnd.directCorrect,
          application: reveal
              ? LearningEnd.answerRevealed
              : LearningEnd.directCorrect,
        );
        final receipts = await Future.wait([
          gateway.complete(outcome, config),
          gateway.complete(outcome, config),
        ]);
        expect(
          receipts.fold<int>(0, (a, b) => a + b.awarded),
          reveal ? 0 : config.direct,
        );
        final saved = raw;
        expect(
          (await gateway.complete(
            const TopicSetOutcome(
              topicId: 'conversation_01',
              basic: LearningEnd.answerRevealed,
              application: LearningEnd.answerRevealed,
            ),
            config,
          )).awarded,
          0,
        );
        expect(raw, saved);
      }
    },
  );

  for (final partner in MannerPartner.values) {
    for (final app in [false, true]) {
      testWidgets(
        'conversation01 ${partner.name} app=$app responsive and flow',
        (t) async {
          rootBundle.clear();
          t.view.physicalSize = const Size(390, 844);
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.resetPhysicalSize);
          addTearDown(t.view.resetDevicePixelRatio);
          await t.runAsync(() async {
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
          String? raw;
          var total = 0;
          final gateway = PreviewTopicCompletion(
            userId: 'public-ui-${partner.name}-$app',
            read: () async => raw,
            write: (v) async {
              raw = v;
            },
            applyTotal: (v) => total = v,
            profile: () => CompletionProfile(
              totalXp: total,
              level: 1,
              levelXp: total,
              levelMax: 100,
            ),
          );
          TransportProgress.instance.session('conversation-1').phase =
              'complete';
          await t.pumpWidget(
            TopicCompletionBinding(
              gateway: gateway,
              child: MaterialApp(
                theme: ThemeData(fontFamily: 'Pretendard'),
                builder: (context, child) =>
                    RepaintBoundary(key: const Key('capture'), child: child!),
                home: app
                    ? Conversation01Screen(
                        partner: partner,
                        application: true,
                        basicOutcome: LearningEnd.directCorrect,
                      )
                    : TransportLessonScreen(
                        categoryId: 'conversation',
                        partner: partner,
                        index: 0,
                      ),
              ),
            ),
          );
          await loadFrames(t);
          expect(find.byKey(const Key('conversation01-ready')), findsOneWidget);
          expect(
            TransportProgress.instance.session('conversation-1').phase,
            'complete',
          );
          final primary = find.byKey(const Key('conversation01-primary'));
          expect(t.widget<FilledButton>(primary).onPressed, isNull);
          for (final width in [320.0, 360.0, 390.0]) {
            t.view.physicalSize = Size(width, 844);
            await t.pump();
            expect(t.takeException(), isNull);
          }
          final correctId = app ? 'D' : 'B';
          expect(
            t
                .widget<LinearProgressIndicator>(
                  find.byType(LinearProgressIndicator),
                )
                .value,
            closeTo(app ? 0.10 : 0.05, 0.00001),
          );
          final stage = app ? 'application' : 'basic';
          await capture(t, '${partner.name}_${stage}_initial');
          final hint = find.byKey(const Key('conversation01-hint'));
          await t.ensureVisible(hint);
          await t.pumpAndSettle();
          await t.tap(hint);
          await t.pumpAndSettle();
          expect(
            t.widget<MannersHintBubble>(find.byType(MannersHintBubble)).stage,
            1,
          );
          if (partner == MannerPartner.dog) await capture(t, '${stage}_hint1');
          await t.ensureVisible(hint);
          await t.pumpAndSettle();
          await t.tap(hint);
          await t.pumpAndSettle();
          expect(
            t.widget<MannersHintBubble>(find.byType(MannersHintBubble)).stage,
            2,
          );
          if (partner == MannerPartner.dog) await capture(t, '${stage}_hint2');
          for (final id
              in (app ? ['A', 'B', 'C', 'D'] : ['A', 'C', 'D', 'B'])) {
            final card = find.byKey(ValueKey('choice-$id'));
            await t.ensureVisible(card);
            await t.pumpAndSettle();
            await t.tap(card);
            await t.pump();
            expect(find.byKey(const Key('common-result-popup')), findsNothing);
            await t.tap(primary);
            await t.pump(const Duration(milliseconds: 1800));
            await t.pump();
            expect(
              find.byKey(const Key('common-result-popup')),
              findsOneWidget,
            );
            if (partner == MannerPartner.dog &&
                (id == 'A' || id == correctId)) {
              await capture(
                t,
                '${stage}_${id == correctId ? 'correct' : 'wrong'}_popup',
              );
            }
            await t.tap(find.byKey(const Key('common-result-popup')));
            await t.pumpAndSettle();
            expect(find.byKey(const Key('choice-feedback')), findsOneWidget);
            if (partner == MannerPartner.dog &&
                (id == 'A' || id == correctId)) {
              await capture(
                t,
                '${stage}_${id == correctId ? 'correct' : 'wrong'}',
              );
            }
            if (id != correctId) {
              await t.tap(primary);
              await t.pump();
            }
          }
          await t.tap(primary);
          await t.pumpAndSettle();
          expect(find.byKey(const Key('explanation-core')), findsOneWidget);
          if (!app) {
            final toggle = find.byKey(const Key('explanation-toggle'));
            await t.ensureVisible(toggle);
            await t.pumpAndSettle();
            await t.tap(toggle);
            await t.pumpAndSettle();
          }
          if (partner == MannerPartner.dog) {
            await capture(t, '${stage}_explanation');
          }
          expect(t.takeException(), isNull);
          await t.tap(find.text(app ? '학습 완료' : '응용 문제로 이동'));
          await loadFrames(t);
          if (app) {
            expect(find.byType(TopicCompletionScreen), findsOneWidget);
            expect(total, greaterThan(0));
            if (partner == MannerPartner.dog) await capture(t, 'completion');
          } else {
            expect(
              find.byKey(const Key('conversation01-ready')),
              findsOneWidget,
            );
            expect(t.widget<FilledButton>(primary).onPressed, isNull);
          }
          expect(t.takeException(), isNull);
          await t.pumpWidget(const SizedBox());
        },
      );
    }
  }
}
