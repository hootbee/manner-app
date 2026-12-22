import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mannerfit/screens/digital_choice_lesson_screen.dart';
import 'package:mannerfit/screens/choice_lesson_state.dart';
import 'package:mannerfit/screens/lesson_explanation_content.dart';
import 'package:mannerfit/screens/manners_hint_bubble.dart';
import 'package:mannerfit/screens/partner_selection_screen.dart';
import 'package:mannerfit/screens/topic_completion.dart';
import 'package:mannerfit/screens/topic_completion_screen.dart';
import 'package:mannerfit/screens/transport_lesson_screen.dart';
import 'package:mannerfit/screens/transport_progress.dart';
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
  const dir = String.fromEnvironment('DIGITAL03_CAPTURE');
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
      jsonDecode(File('assets/digital03/content.json').readAsStringSync())
          as Map<String, dynamic>;
  data['assetMapping'] = jsonDecode(
    File('assets/digital03/asset_mapping.json').readAsStringSync(),
  )['assets'];
  for (final app in [false, true]) {
    final correct = app ? '2' : '3';
    test(
      'digital03 app=$app approved answer, submit, hints and four attempts',
      () {
        final q = ChoiceProblem.fromJson(
          digitalChoiceData(DigitalChoiceLesson.three, data, app).problem,
        );
        expect(q.choices.map((c) => c.id), ['1', '2', '3', '4']);
        for (final id in ['1', '2', '3', '4']) {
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
          expect(s.success, id == correct);
          if (id != correct) {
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
          digitalChoiceEducation(data, app),
        );
        expect(content.sources.first.url.scheme, 'https');
        expect(content.allText, contains(app ? '3천만 원 이하' : '초상권'));
        expect(content.sources.length, app ? 4 : 2);
        final assetData = digitalChoiceData(
          DigitalChoiceLesson.three,
          data,
          app,
        );
        expect(assetData.scene['canvasSize'], [976, 542]);
        expect(assetData.scene['sceneFrame'], isNull);
        expect(assetData.problem['situation'], isNotEmpty);
      },
    );
  }
  test(
    'digital03 topic rewards serialized, replay and failures retain history',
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
          topicId: 'digital_03',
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
              topicId: 'digital_03',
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
      final correct = app ? '2' : '3';
      testWidgets('digital03 ${partner.name} app=$app responsive and flow', (
        t,
      ) async {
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
        final opened = <Uri>[];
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
        TransportProgress.instance.session('digital-3').phase = 'complete';
        await t.pumpWidget(
          TopicCompletionBinding(
            gateway: gateway,
            child: MaterialApp(
              theme: ThemeData(fontFamily: 'Pretendard'),
              builder: (context, child) =>
                  RepaintBoundary(key: const Key('capture'), child: child!),
              home: app
                  ? DigitalChoiceLessonScreen(
                      lesson: DigitalChoiceLesson.three,
                      partner: partner,
                      application: true,
                      basicOutcome: LearningEnd.directCorrect,
                      openSource: (uri) async {
                        opened.add(uri);
                        return true;
                      },
                    )
                  : TransportLessonScreen(
                      categoryId: 'digital',
                      partner: partner,
                      index: 2,
                    ),
            ),
          ),
        );
        await loadFrames(t);
        expect(find.byKey(const Key('digital03-ready')), findsOneWidget);
        expect(
          TransportProgress.instance.session('digital-3').phase,
          'complete',
        );
        final primary = find.byKey(const Key('digital03-primary'));
        expect(t.widget<FilledButton>(primary).onPressed, isNull);
        for (final width in [320.0, 360.0, 390.0]) {
          t.view.physicalSize = Size(width, 844);
          await t.pump();
          expect(t.takeException(), isNull);
          if (width == 320 && partner == MannerPartner.dog) {
            await capture(t, '${app ? 'application' : 'basic'}_320_initial');
          }
        }
        final sceneImage = t.widget<Image>(
          find.byKey(const Key('completed-choice-scene')),
        );
        expect(sceneImage.fit, BoxFit.contain);
        expect(sceneImage.semanticLabel, contains(app ? '재생하지 않은' : '합성 전'));
        final imagePath = (sceneImage.image as AssetImage).assetName;
        final id = switch (partner) {
          MannerPartner.dog => 'dangdang',
          MannerPartner.cat => 'nyangnyang',
          MannerPartner.monkey => 'mongmong',
        };
        expect(
          imagePath,
          endsWith('${app ? 'application' : 'basic'}_03_${id}_scene.webp'),
        );
        final stage = app ? 'application' : 'basic';
        await capture(t, '${partner.name}_${stage}_initial');
        final hint = find.byKey(const Key('digital03-hint'));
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
        for (final id in [
          '1',
          '2',
          '3',
          '4',
        ].where((id) => id != correct).followedBy([correct])) {
          final card = find.byKey(ValueKey('choice-$id'));
          await t.ensureVisible(card);
          await t.pumpAndSettle();
          await t.tap(card);
          await t.pump();
          expect(find.byKey(const Key('common-result-popup')), findsNothing);
          await t.tap(primary);
          await t.pump(const Duration(milliseconds: 1800));
          await t.pump();
          expect(find.byKey(const Key('common-result-popup')), findsOneWidget);
          if (partner == MannerPartner.dog && (id == '1' || id == correct)) {
            await capture(
              t,
              '${stage}_${id == correct ? 'correct' : 'wrong'}_popup',
            );
          }
          await t.tap(find.byKey(const Key('common-result-popup')));
          await t.pumpAndSettle();
          expect(find.byKey(const Key('choice-feedback')), findsOneWidget);
          if (partner == MannerPartner.dog && (id == '1' || id == correct)) {
            await capture(t, '${stage}_${id == correct ? 'correct' : 'wrong'}');
          }
          if (id != correct) {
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
          final sources = find.byKey(
            ValueKey('explanation-source-${app ? 3 : 0}'),
          );
          await t.ensureVisible(sources);
          await t.pumpAndSettle();
          await capture(t, '${stage}_sources');
          if (app) {
            await t.tap(sources);
            await t.pumpAndSettle();
            expect(opened.single.toString(), 'https://d4u.stop.or.kr/');
          }
        }
        expect(t.takeException(), isNull);
        await t.tap(find.text(app ? '학습 완료' : '응용 문제로 이동'));
        await loadFrames(t);
        if (app) {
          expect(find.byType(TopicCompletionScreen), findsOneWidget);
          expect(total, greaterThan(0));
          await capture(t, 'completion_$id');
        } else {
          expect(find.byKey(const Key('digital03-ready')), findsOneWidget);
          expect(t.widget<FilledButton>(primary).onPressed, isNull);
        }
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      });
    }
  }
}
