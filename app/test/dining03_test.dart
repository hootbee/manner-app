import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mannerfit/screens/dining03_state.dart';
import 'package:mannerfit/screens/dining03_screen.dart';
import 'package:mannerfit/screens/partner_selection_screen.dart';
import 'package:mannerfit/screens/manners_hint_bubble.dart';
import 'package:mannerfit/screens/lesson_explanation_content.dart';
import 'package:mannerfit/screens/lesson_explanation_screen.dart';
import 'package:mannerfit/screens/topic_completion.dart';
import 'package:mannerfit/screens/topic_completion_screen.dart';
import 'package:mannerfit/fake/preview_topic_completion.dart';

void main() {
  final education =
      jsonDecode(
            File('assets/dining03/education_content.json').readAsStringSync(),
          )
          as Map<String, dynamic>;
  testWidgets('approved source cards open their exact URLs', (t) async {
    Uri? opened;
    final content = LessonExplanationContent.fromJson(
      dining03Explanation(education, true),
    );
    await t.pumpWidget(
      MaterialApp(
        home: LessonExplanationScreen(
          content: content,
          partner: MannerPartner.dog,
          progressHeader: const SizedBox(),
          inlineDetails: true,
          shortDetails: const [],
          openSource: (uri) async {
            opened = uri;
            return true;
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      final card = find.byKey(ValueKey('explanation-source-$i'));
      await t.ensureVisible(card);
      await t.pumpAndSettle();
      await t.tap(card);
      await t.pump();
      expect(opened.toString(), education['sources'][i]['url']);
    }
    expect(t.takeException(), isNull);
  });
  testWidgets('four wrong submissions reveal without granting success XP', (
    t,
  ) async {
    rootBundle.clear();
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    String? ledger;
    var total = 0;
    final gateway = PreviewTopicCompletion(
      userId: 'dining03-failure',
      read: () async => ledger,
      write: (v) async {
        ledger = v;
      },
      applyTotal: (v) => total = v,
      profile: () => CompletionProfile(
        totalXp: total,
        level: 1,
        levelXp: total,
        levelMax: 100,
      ),
    );
    await t.pumpWidget(
      MaterialApp(
        home: TopicCompletionBinding(
          gateway: gateway,
          child: const Dining03Screen(
            partner: MannerPartner.dog,
            application: true,
            basicOutcome: LearningEnd.directCorrect,
          ),
        ),
      ),
    );
    for (var n = 0; n < 25; n++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await t.pump(const Duration(milliseconds: 100));
    }
    final primary = find.byKey(const Key('dining03-primary'));
    expect(t.widget<FilledButton>(primary).onPressed, isNull);
    for (var n = 0; n < 4; n++) {
      final choice = find.byKey(const ValueKey('choice-B'));
      await t.ensureVisible(choice);
      await t.pumpAndSettle();
      await t.tap(choice);
      await t.pump();
      expect(find.byKey(const Key('common-result-popup')), findsNothing);
      await t.tap(primary);
      await t.pump(const Duration(milliseconds: 1800));
      await t.pump();
      await t.tap(find.byKey(const Key('common-result-popup')));
      await t.pumpAndSettle();
      if (n < 3) {
        await t.tap(primary);
        await t.pump();
      }
    }
    expect(find.text('정답 확인'), findsOneWidget);
    await t.tap(primary);
    await t.pumpAndSettle();
    await t.tap(primary);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('explanation-core')), findsOneWidget);
    await t.tap(find.text('학습 완료'));
    for (var n = 0; n < 20; n++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(TopicCompletionScreen), findsOneWidget);
    expect(total, 0);
    expect(ledger, contains('answerRevealed'));
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
  test('approved education, shared sources and choice feedback mapping', () {
    final basic = LessonExplanationContent.fromJson(
      dining03Explanation(education, false),
    );
    final app = LessonExplanationContent.fromJson(
      dining03Explanation(education, true),
    );
    expect(basic.faqs.length, 5);
    expect(basic.extraSections.length, 2);
    expect(app.extraSections.length, 4);
    expect(basic.allText, contains('교차오염'));
    expect(app.practice, '작은 실수도 침착하게 해결하면 돼!');
    expect(education['sources'][1]['publishedYear'], isNull);
    expect(basic.sources[0].date, '2020.08.04');
    expect(app.sources[1].date, '발행 연도 미확인');
    expect((education['feedback'] as Map).keys.toSet(), {'A', 'B', 'C'});
    expect(education['feedback']['B'], contains('단순히 닦는 것만으로'));
    expect(basic.allText, isNot(contains('승인 대기')));
  });
  test('dining03 first completion, failures and replay preserve XP', () async {
    final policy =
        jsonDecode(
              File(
                'assets/application05/content/reward_policy.json',
              ).readAsStringSync(),
            )
            as Map<String, dynamic>;
    final config = TopicRewardConfig.fromJson({
      ...policy,
      'allow_success_after_reveal': true,
    });
    for (final basic in LearningEnd.values) {
      for (final app in LearningEnd.values) {
        String? ledger;
        var total = 0;
        final gateway = PreviewTopicCompletion(
          userId: 'dining03',
          read: () async => ledger,
          write: (v) async {
            ledger = v;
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
          topicId: 'dining_03',
          basic: basic,
          application: app,
        );
        final receipts = await Future.wait([
          gateway.complete(outcome, config),
          gateway.complete(outcome, config),
        ]);
        final expected = outcome.direct ? config.direct : 0;
        expect(receipts.fold<int>(0, (v, r) => v + r.awarded), expected);
        expect((await gateway.complete(outcome, config)).awarded, 0);
        expect(total, expected);
      }
    }
  });
  final zones =
      jsonDecode(
            File(
              'assets/dining03/03_spec/basic_drag_zones.json',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>;
  for (final c in ['dangdang', 'mongmong', 'nyangnyang']) {
    test('$c grip/tip, invalid and four attempts', () {
      final s = Dining03Action(zones, c);
      final contact = s.point(
        zones['characters'][c]['hand_reference']['hand_contact_reference']['px'],
      );
      final grip = s.point(s.object('shared_tongs')['grip_in_display_px']);
      expect(
        s.drop('shared_tongs', contact - grip, contact),
        Dining03Drop.correct,
      );
      expect(s.enabled, false);
      final wrong = Dining03Action(zones, c);
      final tip = wrong.point(
        wrong.object('personal_chopsticks')['tip_in_display_px'],
      );
      expect(
        wrong.drop(
          'personal_chopsticks',
          const Offset(0, 0),
          const Offset(-1, -1),
        ),
        Dining03Drop.invalid,
      );
      expect(wrong.attempts, 0);
      for (var n = 0; n < 4; n++) {
        expect(
          wrong.drop(
            'personal_chopsticks',
            const Offset(500, 440) - tip,
            const Offset(500, 440),
          ),
          Dining03Drop.wrong,
        );
      }
      expect(wrong.failed, true);
    });
    test('$c pickup and sprite sizes', () {
      final s = Dining03Action(zones, c);
      expect(s.pickup(const Offset(500, 530)), 'shared_tongs');
      expect(s.object('personal_chopsticks')['display_size_px'], [112, 139]);
      expect(s.object('shared_tongs')['display_size_px'], [151, 56]);
    });
  }
  for (final p in MannerPartner.values) {
    for (final app in [false, true]) {
      testWidgets('dining03 scene $p app=$app', (t) async {
        rootBundle.clear();
        t.view.physicalSize = const Size(390, 844);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        String? ledger;
        var total = 0;
        final gateway = PreviewTopicCompletion(
          userId: 'dining03-ui',
          read: () async => ledger,
          write: (v) async {
            ledger = v;
          },
          applyTotal: (v) => total = v,
          profile: () => CompletionProfile(
            totalXp: total,
            level: 1,
            levelXp: total,
            levelMax: 100,
          ),
        );
        await t.pumpWidget(
          MaterialApp(
            home: TopicCompletionBinding(
              gateway: gateway,
              child: Dining03Screen(
                partner: p,
                application: app,
                basicOutcome: LearningEnd.directCorrect,
              ),
            ),
          ),
        );
        for (var n = 0; n < 25; n++) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await t.pump(const Duration(milliseconds: 100));
        }
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(t.takeException(), isNull);
        for (final w in [320.0, 360.0, 390.0]) {
          t.view.physicalSize = Size(w, 844);
          await t.pump();
          expect(t.takeException(), isNull);
        }
        if (app) {
          await t.ensureVisible(find.byKey(const Key('dining03-hint')));
          await t.pumpAndSettle();
          await t.tap(find.byKey(const Key('dining03-hint')));
          await t.pumpAndSettle();
          expect(find.byType(MannersHintBubble), findsOneWidget);
          expect(
            t
                .widget<MannersHintBubble>(find.byType(MannersHintBubble))
                .hintMessages,
            education['applicationHints'],
          );
          await t.ensureVisible(find.byKey(const Key('dining03-hint')));
          await t.pumpAndSettle();
          await t.tap(find.byKey(const Key('dining03-hint')));
          await t.pumpAndSettle();
          expect(
            t.widget<MannersHintBubble>(find.byType(MannersHintBubble)).stage,
            2,
          );
          for (final id in ['B', 'C', 'A']) {
            final choice = find.byKey(ValueKey('choice-$id'));
            await t.ensureVisible(choice);
            await t.pump();
            await t.tap(choice);
            await t.pump();
            await t.tap(find.byKey(const Key('dining03-primary')));
            await t.pump(const Duration(milliseconds: 1800));
            await t.pump();
            expect(
              find.byKey(const Key('common-result-popup')),
              findsOneWidget,
            );
            await t.tap(find.byKey(const Key('common-result-popup')));
            await t.pumpAndSettle();
            expect(t.takeException(), isNull);
            if (id != 'A') {
              await t.tap(find.byKey(const Key('dining03-primary')));
              await t.pump();
            }
          }
          await t.tap(find.byKey(const Key('dining03-primary')));
          await t.pumpAndSettle();
          expect(find.byKey(const Key('explanation-core')), findsOneWidget);
          expect(find.text('작은 실수도 침착하게 해결하면 돼!'), findsOneWidget);
          expect(find.byKey(const Key('explanation-toggle')), findsNothing);
          await t.tap(find.text('학습 완료'));
          for (var n = 0; n < 20; n++) {
            await t.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 30)),
            );
            await t.pump(const Duration(milliseconds: 200));
          }
          expect(find.byType(TopicCompletionScreen), findsOneWidget);
          expect(total, greaterThan(0));
        }
        if (!app) {
          await t.tap(find.byKey(const Key('dining03-basic-hint')));
          await t.pumpAndSettle();
          final hint = find.byType(MannersHintBubble);
          expect(t.widget<MannersHintBubble>(hint).stage, 1);
          await t.ensureVisible(find.text('다음 힌트 보기'));
          await t.tap(find.text('다음 힌트 보기'));
          await t.pumpAndSettle();
          expect(
            t.widget<MannersHintBubble>(hint).hintMessages[1],
            contains(p.name),
          );
          expect(t.widget<MannersHintBubble>(hint).stage, 2);
          expect(find.text('남은 시도 4회'), findsOneWidget);
          final image = find.byWidgetPredicate(
            (w) =>
                w is Image &&
                w.image is AssetImage &&
                (w.image as AssetImage).assetName.endsWith('/initial.webp'),
          );
          await t.ensureVisible(image);
          await t.pump();
          final box = t.getRect(image), scale = box.width / 903;
          final gesture = await t.startGesture(
            box.topLeft + const Offset(500, 530) * scale,
          );
          await gesture.moveTo(box.topLeft + const Offset(560, 470) * scale);
          await t.pump();
          final sprite = find.byWidgetPredicate(
            (w) =>
                w is Image &&
                w.image is AssetImage &&
                (w.image as AssetImage).assetName.endsWith('/shared_tongs.webp'),
          );
          expect(sprite, findsOneWidget);
          await gesture.moveTo(box.topLeft + const Offset(323, 353) * scale);
          await gesture.up();
          await t.pump(const Duration(milliseconds: 900));
          await t.pump();
          expect(t.takeException(), isNull);
          expect(
            find.byWidgetPredicate(
              (w) =>
                  w is Image &&
                  w.image is AssetImage &&
                  (w.image as AssetImage).assetName.endsWith(
                    '/success_serving_kimchi.webp',
                  ),
            ),
            findsOneWidget,
          );
          await t.tap(find.byKey(const Key('common-result-popup')));
          await t.pumpAndSettle();
          await t.tap(find.text('다음으로'));
          await t.pumpAndSettle();
          expect(find.byKey(const Key('explanation-core')), findsOneWidget);
          final toggle = find.byKey(const Key('explanation-toggle'));
          await t.ensureVisible(toggle);
          await t.tap(toggle);
          await t.pumpAndSettle();
          expect(find.text('O — 깨끗한 공용 집게 사용'), findsOneWidget);
          await t.tap(find.text('응용 문제로 이동'));
          for (var n = 0; n < 20; n++) {
            await t.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 30)),
            );
            await t.pump(const Duration(milliseconds: 100));
          }
          expect(find.byKey(const Key('dining03-ready')), findsOneWidget);
        }
        await t.pumpWidget(const SizedBox());
      });
    }
  }
}
