import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mannerfit/screens/dining04_screen.dart';
import 'package:mannerfit/screens/choice_lesson_state.dart';
import 'package:mannerfit/screens/choice_lesson_screen.dart';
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
  const dir = String.fromEnvironment('DINING04_CAPTURE');
  if (dir.isEmpty) return;
  if (name.endsWith('_correct') ||
      name.endsWith('_correct_01') ||
      name.endsWith('_correct_02')) {
    await t.ensureVisible(find.byKey(const Key('completed-choice-scene')));
  }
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
      jsonDecode(File('assets/dining04/content.json').readAsStringSync())
          as Map<String, dynamic>;
  data['stateMapping'] = jsonDecode(
    File('assets/dining04/state_mapping.json').readAsStringSync(),
  );
  testWidgets(
    'sequence replay, duplicate submit and disposal keep one judgment sound',
    (t) async {
      rootBundle.clear();
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      var sounds = 0;
      await t.pumpWidget(
        MaterialApp(
          home: ChoiceLessonScreen(
            partner: MannerPartner.dog,
            assetRoot: dining04Root,
            keyPrefix: 'sequence-check',
            application: true,
            enhancedFeedback: true,
            dataLoader: () async =>
                dining04Choice(data, true, MannerPartner.dog),
            playSound: (_) async {
              sounds++;
            },
          ),
        ),
      );
      await loadFrames(t);
      final card = find.byKey(const ValueKey('choice-B'));
      await t.ensureVisible(card);
      await t.pumpAndSettle();
      await t.tap(card);
      await t.pump();
      final primary = find.byKey(const Key('sequence-check-primary'));
      final submit = t.widget<FilledButton>(primary).onPressed!;
      submit();
      submit();
      await t.pump();
      expect(sounds, 1);
      await t.pump(const Duration(milliseconds: 1200));
      await t.pump(const Duration(milliseconds: 1200));
      await t.pump();
      expect(sounds, 1);
      await t.tap(find.byKey(const Key('common-result-popup')));
      await t.pumpAndSettle();
      await t.tap(primary);
      await t.pumpAndSettle();
      await t.tap(find.text('문제 다시 풀기'));
      await t.pumpAndSettle();
      final asset =
          (t
                      .widget<Image>(
                        find.byKey(const Key('completed-choice-scene')),
                      )
                      .image
                  as AssetImage)
              .assetName;
      expect(asset, endsWith('_initial.webp'));
      await t.ensureVisible(card);
      await t.pumpAndSettle();
      await t.tap(card);
      await t.pump();
      await t.tap(primary);
      await t.pump(const Duration(milliseconds: 600));
      expect(sounds, 2);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 5));
      expect(t.takeException(), isNull);
      expect(sounds, 2);
    },
  );
  for (final app in [false, true]) {
    test('dining04 app=$app B only, submit, hints and four attempts', () {
      final q = ChoiceProblem.fromJson(
        dining04Choice(data, app, MannerPartner.dog).problem,
      );
      expect(
        q.choices.map((c) => c.id),
        (app ? ['A', 'B', 'C', 'D'] : ['A', 'B', 'C']),
      );
      for (final id in (app ? ['A', 'B', 'C', 'D'] : ['A', 'B', 'C'])) {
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
        expect(s.success, id == 'B');
        if (id != 'B') {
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
        dining04Education(data, app),
      );
      expect(content.sources.first.url.host, 'emilypost.com');
      expect(content.sources.length, app ? 2 : 1);
      expect(content.allText, contains('권고'));
      final d = dining04Choice(data, app, MannerPartner.cat);
      expect(d.problem['situation'], contains('냥냥이'));
      expect(d.problem['situation'], isNot(contains('{characterName}')));
      expect(d.scene['correctSequence'].length, app ? 3 : 1);
    });
  }
  test(
    'dining04 topic rewards serialized, replay and failures retain history',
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
          topicId: 'dining_04',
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
              topicId: 'dining_04',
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
      testWidgets('dining04 ${partner.name} app=$app responsive and flow', (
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
        TransportProgress.instance.session('dining-4').phase = 'complete';
        await t.pumpWidget(
          TopicCompletionBinding(
            gateway: gateway,
            child: MaterialApp(
              theme: ThemeData(fontFamily: 'Pretendard'),
              builder: (context, child) =>
                  RepaintBoundary(key: const Key('capture'), child: child!),
              home: app
                  ? Dining04Screen(
                      partner: partner,
                      application: true,
                      basicOutcome: LearningEnd.directCorrect,
                    )
                  : TransportLessonScreen(
                      categoryId: 'dining',
                      partner: partner,
                      index: 3,
                    ),
            ),
          ),
        );
        await loadFrames(t);
        expect(find.byKey(const Key('dining04-ready')), findsOneWidget);
        expect(
          TransportProgress.instance.session('dining-4').phase,
          'complete',
        );
        final primary = find.byKey(const Key('dining04-primary'));
        expect(t.widget<FilledButton>(primary).onPressed, isNull);
        for (final width in [320.0, 360.0, 390.0]) {
          t.view.physicalSize = Size(width, 844);
          await t.pump();
          expect(t.takeException(), isNull);
        }
        final stage = app ? 'application' : 'basic';
        await capture(t, '${partner.name}_${stage}_initial');
        final hint = find.byKey(const Key('dining04-hint'));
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
        for (final id in (app ? ['A', 'C', 'D', 'B'] : ['A', 'C', 'B'])) {
          final card = find.byKey(ValueKey('choice-$id'));
          await t.ensureVisible(card);
          await t.pumpAndSettle();
          await t.tap(card);
          await t.pump();
          expect(find.byKey(const Key('common-result-popup')), findsNothing);
          await t.tap(primary);
          await t.pump();
          final scene = find.byKey(const Key('completed-choice-scene'));
          String activeAsset() =>
              (t.widget<Image>(scene).image as AssetImage).assetName;
          final bounds = t.getSize(scene);
          if (id == 'B') {
            expect(t.widget<FilledButton>(primary).onPressed, isNull);
            expect(
              activeAsset(),
              endsWith(app ? '_correct_01.webp' : '_correct.webp'),
            );
            if (app) {
              await capture(t, '${partner.name}_correct_01');
              await t.pump(const Duration(milliseconds: 1199));
              expect(activeAsset(), endsWith('_correct_01.webp'));
              expect(t.widget<FilledButton>(primary).onPressed, isNull);
              await t.pump(const Duration(milliseconds: 1));
              await t.pump();
              expect(activeAsset(), endsWith('_correct_02.webp'));
              expect(t.getSize(scene), bounds);
              expect(t.widget<FilledButton>(primary).onPressed, isNull);
              await capture(t, '${partner.name}_correct_02');
              await t.pump(const Duration(milliseconds: 1199));
              expect(activeAsset(), endsWith('_correct_02.webp'));
              expect(t.widget<FilledButton>(primary).onPressed, isNull);
              await t.pump(const Duration(milliseconds: 1));
              await t.pump();
              expect(activeAsset(), endsWith('_correct_03.webp'));
              expect(t.getSize(scene), bounds);
            } else {
              await t.pump(const Duration(milliseconds: 1800));
              await t.pump();
            }
          } else {
            expect(activeAsset(), endsWith('_initial.webp'));
            await t.pump(const Duration(milliseconds: 1800));
            await t.pump();
          }
          expect(find.byKey(const Key('common-result-popup')), findsOneWidget);
          if (partner == MannerPartner.dog && (id == 'A' || id == 'B')) {
            await capture(
              t,
              '${stage}_${id == 'B' ? 'correct' : 'wrong'}_popup',
            );
          }
          await t.tap(find.byKey(const Key('common-result-popup')));
          await t.pumpAndSettle();
          expect(find.byKey(const Key('choice-feedback')), findsOneWidget);
          if (id == 'B') {
            expect(t.widget<FilledButton>(primary).onPressed, isNotNull);
            await capture(t, '${partner.name}_${stage}_correct');
          }
          if (partner == MannerPartner.dog && (id == 'A' || id == 'B')) {
            await capture(t, '${stage}_${id == 'B' ? 'correct' : 'wrong'}');
          }
          if (id != 'B') {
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
          expect(find.byKey(const Key('dining04-ready')), findsOneWidget);
          expect(t.widget<FilledButton>(primary).onPressed, isNull);
        }
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      });
    }
  }
}
