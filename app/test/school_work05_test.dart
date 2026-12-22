import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mannerfit/fake/preview_topic_completion.dart';
import 'package:mannerfit/screens/partner_selection_screen.dart';
import 'package:mannerfit/screens/scene_touch_geometry.dart';
import 'package:mannerfit/screens/school_work05_screen.dart';
import 'package:mannerfit/screens/school_work05_touch.dart';
import 'package:mannerfit/screens/topic_completion.dart';
import 'package:mannerfit/screens/topic_completion_screen.dart';
import 'package:mannerfit/screens/transport_lesson_screen.dart';
import 'package:mannerfit/screens/transport_progress.dart';

import 'school_work_lesson_test.dart' show capture;

Map<String, dynamic> read(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

Offset point(List coordinates) => Offset(
  (coordinates[0] as num).toDouble(),
  (coordinates[1] as num).toDouble(),
);

Future<void> waitFor(WidgetTester t, Finder finder) async {
  for (var i = 0; i < 75 && finder.evaluate().isEmpty; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await t.pump(const Duration(milliseconds: 100));
  }
  expect(finder, findsOneWidget);
  await t.pumpAndSettle();
}

void main() {
  const output = String.fromEnvironment('SCHOOL_WORK05_CAPTURE');
  final fixture =
      (read('test/fixtures/school_work_05_touch_cases.json')['results'] as List)
          .cast<Map>();
  final models = {
    for (final stage in ['basic', 'application'])
      stage: SchoolWork05Touch(
        read('assets/school_work_05/interaction/${stage}_touch_regions.json'),
      ),
  };
  for (final stage in models.keys) {
    final model = models[stage]!;
    final cases = fixture.where((row) => row['stage'] == stage).toList();
    test('$stage uses approved inclusive polygons at 34/41 QA points', () {
      expect(cases, hasLength(stage == 'basic' ? 34 : 41));
      for (final row in cases) {
        final reference = point(row['pixel_xy']);
        void check(SeatRegion? hit) {
          expect(hit?.id, row['expected_region_id'], reason: '${row['test']}');
          expect(
            hit == null
                ? 'invalid'
                : hit.correct
                ? 'correct'
                : 'incorrect',
            row['expected_result'],
            reason: '${row['test']}',
          );
        }

        check(model.hit(reference));
        for (final viewport in [
          const Size(288, 400),
          const Size(398, 360),
          const Size(358, 440),
        ]) {
          final frame = containedSceneFrame(model.size, viewport);
          check(
            model.hitDisplay(
              frame.topLeft + reference * (frame.width / model.size.width),
              viewport,
            ),
          );
        }
      }
      expect(
        model.hitDisplay(const Offset(5, 5), const Size(400, 200)),
        isNull,
      );
      for (final region in model.regions) {
        for (final vertex in region.vertices) {
          expect(model.hit(vertex)?.id, region.id);
        }
      }
    });
  }

  for (final partner in MannerPartner.values) {
    testWidgets(
      '${partner.name} touch, hints, illustrations and full learning flow',
      (t) async {
        rootBundle.clear();
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(390, 1000);
        addTearDown(t.view.resetDevicePixelRatio);
        addTearDown(t.view.resetPhysicalSize);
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
        String? saved;
        var xp = 0;
        final gateway = PreviewTopicCompletion(
          userId: 'school05-${partner.name}',
          read: () async => saved,
          write: (record) async => saved = record,
          applyTotal: (total) => xp = total,
          profile: () => CompletionProfile(
            totalXp: xp,
            level: 1,
            levelXp: xp,
            levelMax: 100,
          ),
        );
        final progress = TransportProgress.instance;
        progress.sessions.remove(schoolWork05Id);
        addTearDown(() => progress.sessions.remove(schoolWork05Id));
        await t.pumpWidget(
          TopicCompletionBinding(
            gateway: gateway,
            child: MaterialApp(
              theme: ThemeData(fontFamily: 'Pretendard'),
              builder: (context, child) =>
                  RepaintBoundary(key: const Key('capture'), child: child!),
              home: TransportLessonScreen(
                index: 4,
                categoryId: 'school-work',
                partner: partner,
              ),
            ),
          ),
        );
        final scene = find.byKey(const Key('school05-scene'));
        final popup = find.byKey(const Key('common-result-popup'));
        final character = switch (partner) {
          MannerPartner.dog => 'dangdang',
          MannerPartner.cat => 'nyangnyang',
          MannerPartner.monkey => 'mongmong',
        };

        Future<void> click(Finder f, {bool settle = true}) async {
          await t.ensureVisible(f);
          await t.pumpAndSettle();
          await t.tap(f);
          if (settle) {
            await t.pumpAndSettle();
          } else {
            await t.pump();
          }
        }

        for (final stage in models.keys) {
          final application = stage == 'application';
          final model = models[stage]!;
          final cases = fixture.where((row) => row['stage'] == stage);
          await waitFor(t, find.byKey(ValueKey('school05-$stage-ready')));
          expect(
            find.text(application ? '응용 05/20 · 2/2' : '기본 05/20 · 1/2'),
            findsOneWidget,
          );
          expect(
            t
                .widget<LinearProgressIndicator>(
                  find.byType(LinearProgressIndicator),
                )
                .value,
            0.25,
          );
          expect(
            t
                .widget<Image>(
                  find
                      .descendant(of: scene, matching: find.byType(Image))
                      .first,
                )
                .fit,
            BoxFit.contain,
          );
          expect(
            (t
                        .widget<Image>(
                          find
                              .descendant(
                                of: scene,
                                matching: find.byType(Image),
                              )
                              .first,
                        )
                        .image
                    as AssetImage)
                .assetName,
            endsWith('${stage}_${character}_scene.webp'),
          );
          expect(find.text('제출하기'), findsNothing);
          for (final (width, dpr) in [
            (320.0, 2.0),
            (360.0, 1.0),
            (430.0, 2.0),
          ]) {
            t.view.devicePixelRatio = dpr;
            t.view.physicalSize = Size(width * dpr, 900 * dpr);
            await t.pumpAndSettle();
            expect(t.getSize(scene).aspectRatio, closeTo(881 / 1035, 0.001));
            expect(t.takeException(), isNull);
          }
          t.view.devicePixelRatio = 1;
          t.view.physicalSize = const Size(390, 1000);
          await t.pumpAndSettle();
          await capture(t, '${stage}_$character', output);

          Future<void> tapSeat(Map row, {bool doubleTap = false}) async {
            await t.ensureVisible(scene);
            await t.pumpAndSettle();
            final size = t.getSize(scene);
            final bounds = containedSceneFrame(model.size, size);
            final target =
                t.getTopLeft(scene) +
                bounds.topLeft +
                point(row['pixel_xy']) * (bounds.width / model.size.width);
            await t.tapAt(target);
            if (doubleTap) await t.tapAt(target);
            await t.pumpAndSettle();
          }

          final invalid = cases.firstWhere((row) {
            final p = point(row['pixel_xy']);
            return row['expected_result'] == 'invalid' &&
                (Offset.zero & model.size).contains(p);
          });
          await tapSeat(invalid);
          expect(popup, findsNothing);
          expect(find.text('남은 기회 4회'), findsOneWidget);
          for (final (step, button) in [(1, '힌트 보기'), (2, '다음 힌트 보기')]) {
            await click(find.text(button));
            expect(find.text('남은 기회 4회'), findsOneWidget);
            if (partner == MannerPartner.dog) {
              await t.ensureVisible(find.text('남은 기회 4회'));
              await t.pumpAndSettle();
              await capture(t, '${stage}_hint_$step', output);
            }
          }
          final wrong = cases.firstWhere(
            (row) => row['expected_result'] == 'incorrect',
          );
          final correct = cases.firstWhere(
            (row) => row['expected_result'] == 'correct',
          );
          final reveal = partner == MannerPartner.monkey && application;
          for (var i = 0; i < (reveal ? 4 : 1); i++) {
            await tapSeat(wrong, doubleTap: true);
            expect(popup, findsOneWidget);
            await click(popup);
            expect(find.text('남은 기회 ${3 - i}회'), findsOneWidget);
            if (partner == MannerPartner.dog) {
              await capture(t, '${stage}_wrong', output);
            }
            if (reveal && i == 3) {
              await click(find.text('정답 확인'));
            } else {
              await click(find.text('다시 시도하기'));
            }
          }
          if (!reveal) {
            await tapSeat(correct, doubleTap: true);
            expect(popup, findsOneWidget);
            await click(popup);
            expect(find.text('남은 기회 2회'), findsOneWidget);
            if (partner == MannerPartner.dog) {
              await capture(t, '${stage}_correct', output);
            }
          }
          await click(find.text('해설 보기'));
          expect(find.byKey(const Key('explanation-core')), findsOneWidget);
          if (partner == MannerPartner.dog) {
            await capture(t, '${stage}_explanation', output);
          }
          if (!application) {
            await click(find.byKey(const Key('explanation-toggle')));
          }
          for (final name
              in application
                  ? ['meeting_room_seating']
                  : [
                      'car_chauffeur',
                      'car_self_driven',
                      'restaurant_seating',
                    ]) {
            final diagram = find.byKey(ValueKey('school05-diagram-$name'));
            expect(diagram, findsOneWidget);
            await t.ensureVisible(diagram);
            await t.pumpAndSettle();
            expect(t.getSize(diagram).aspectRatio, closeTo(1, 0.001));
            if (partner == MannerPartner.dog) {
              await capture(t, 'diagram_$name', output);
            }
          }
          if (!application && partner == MannerPartner.dog) {
            final chauffeur = find.byKey(
              const ValueKey('school05-diagram-car_chauffeur'),
            );
            final selfDriven = find.byKey(
              const ValueKey('school05-diagram-car_self_driven'),
            );
            expect(
              t.getTopLeft(selfDriven).dy,
              greaterThan(t.getTopLeft(chauffeur).dy),
            );
            t.view.physicalSize = const Size(650, 1000);
            await t.pumpAndSettle();
            expect(t.getTopLeft(selfDriven).dy, t.getTopLeft(chauffeur).dy);
            expect(
              t.getTopLeft(selfDriven).dx,
              greaterThan(t.getTopLeft(chauffeur).dx),
            );
            await t.ensureVisible(chauffeur);
            await t.pumpAndSettle();
            await capture(t, 'diagram_vehicle_comparison', output);
            t.view.physicalSize = const Size(390, 1000);
            await t.pumpAndSettle();
          }
          expect(
            find.byKey(const ValueKey('explanation-source-0')),
            findsOneWidget,
          );
          if (!application) {
            expect(
              find.byKey(const ValueKey('explanation-source-1')),
              findsOneWidget,
            );
            expect(saved, isNull);
            await click(find.text('응용 문제로 이동'), settle: false);
          } else {
            await click(find.text('학습 완료'), settle: false);
            await waitFor(t, find.byType(TopicCompletionScreen));
            for (var i = 0; i < 12 && saved == null; i++) {
              await t.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 20)),
              );
              await t.pump(const Duration(milliseconds: 100));
            }
            await t.pumpAndSettle();
            final amount = reveal ? 0 : 20;
            expect(xp, amount);
            expect(saved, contains('school_work_05'));
            expect(progress.session(schoolWork05Id).phase, 'complete');
            expect(progress.session(schoolWork05Id).hasFailed, reveal);
            final award = t.widget<Text>(
              find.byKey(const Key('completion-xp')),
            );
            expect(award.data, '+$amount XP');
            await capture(t, 'completion_$character', output);
            final receipt = await gateway.complete(
              TopicSetOutcome(
                topicId: 'school_work_05',
                basic: LearningEnd.directCorrect,
                application: reveal
                    ? LearningEnd.answerRevealed
                    : LearningEnd.directCorrect,
              ),
              TopicRewardConfig.fromJson(const {
                'rewards': {
                  'FIRST_DIRECT': 20,
                  'FIRST_ANSWER_REVEAL': 0,
                  'REVIEW': 0,
                },
              }),
            );
            expect(receipt.awarded, 0);
          }
          expect(t.takeException(), isNull);
        }
      },
    );
  }
}
