import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mannerfit/fake/preview_topic_completion.dart';
import 'package:mannerfit/screens/action_drag_state.dart';
import 'package:mannerfit/screens/learning_catalog.dart';
import 'package:mannerfit/screens/learning_screens.dart';
import 'package:mannerfit/screens/partner_selection_screen.dart';
import 'package:mannerfit/screens/public02_application_screen.dart';
import 'package:mannerfit/screens/public02_placement.dart';
import 'package:mannerfit/screens/topic_completion.dart';
import 'package:mannerfit/screens/topic_completion_screen.dart';
import 'package:mannerfit/screens/transport_progress.dart';

const _popupKey = Key('common-result-popup');
const _sceneKey = Key('public02-drag-scene');

Future<void> _waitFor(WidgetTester tester, Finder target) async {
  for (var i = 0; i < 150 && target.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 25));
  }
  expect(target, findsOneWidget);
}

Future<void> _tapVisible(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pump();
}

Future<void> _capture(WidgetTester tester, String name) async {
  const output = String.fromEnvironment('PUBLIC02_CAPTURE');
  if (output.isEmpty) return;
  final boundary = find.byKey(const Key('capture'));
  final images = find.descendant(of: boundary, matching: find.byType(Image));
  await tester.runAsync(
    () => Future.wait([
      for (final element in images.evaluate())
        precacheImage((element.widget as Image).image, element),
    ]),
  );
  await tester.pump();
  final rendered = tester.renderObject<RenderRepaintBoundary>(boundary);
  await tester.runAsync(() async {
    final image = await rendered.toImage(pixelRatio: 2);
    final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    image.dispose();
    await Directory(output).create(recursive: true);
    await File('$output/$name.png').writeAsBytes(png.buffer.asUint8List());
  });
}

Future<Public02Placement> _placement() async {
  final config = await loadPublic02Json(
    '${public02Root}config/application_drag_zones.json',
  );
  return Public02Placement(config, {
    for (final entry in public02Characters.entries)
      entry.key: await Public02Sprite.load(config['characters'][entry.value]),
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Public02Placement placement;
  setUpAll(() async => placement = await _placement());

  for (final partner in MannerPartner.values) {
    final id = public02Characters[partner]!;
    test('$id continuous geometry and optional correction', () {
      final sprite = placement.sprites[partner]!;
      for (final check
          in (placement.config['static_validation'][id]['tests'] as Map)
              .entries) {
        final sample = check.value as Map;
        final position = sample['anchor_px'] as List?;
        if (position == null) continue;
        final at = Offset(
          (position[0] as num).toDouble(),
          (position[1] as num).toDouble(),
        );
        final expected = switch (sample['result']) {
          'correct' => ActionPhase.correctJustJudged,
          'incorrect' => ActionPhase.wrongJustJudged,
          _ => ActionPhase.initial,
        };
        expect(
          placement.judge(partner, at, at).phase,
          expected,
          reason: '$id ${check.key}',
        );
      }
      final direct = sprite.approved + const Offset(.05, -.15);
      expect(
        placement.judge(partner, direct, direct, assist: true).anchor,
        direct,
      );
      const near = Offset(147.13, 520.2);
      expect(
        placement.judge(partner, near, near).phase,
        ActionPhase.wrongJustJudged,
      );
      final assisted = placement.judge(partner, near, near, assist: true);
      expect(assisted.phase, ActionPhase.correctJustJudged);
      expect((assisted.anchor - near).distance, lessThanOrEqualTo(32.0));
      expect(
        placement.judge(partner, assisted.anchor, assisted.anchor).phase,
        ActionPhase.correctJustJudged,
      );
      for (final danger in [
        const Offset(390.2, 370.1),
        const Offset(735.1, 625.2),
        const Offset(860, 740),
        const Offset(275, 580),
        const Offset(168.2, 545.1),
        const Offset(100, 380),
        const Offset(-.1, 520),
      ]) {
        expect(
          placement.judge(partner, danger, danger, assist: true).phase,
          isNot(ActionPhase.correctJustJudged),
        );
      }
    });

    for (final width in [320.0, 360.0, 390.0, 430.0]) {
      testWidgets('$id true drag at ${width.toInt()}dp', (tester) async {
        rootBundle.clear();
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        TransportProgress.instance.sessions.remove('public-2');
        addTearDown(
          () => TransportProgress.instance.sessions.remove('public-2'),
        );
        final full = width == 390;
        final sprite = placement.sprites[partner]!;
        var xp = 0;
        String? saved;
        final reward = PreviewTopicCompletion(
          userId: 'public02',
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
        if (full) {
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
        }
        await tester.pumpWidget(
          TopicCompletionBinding(
            gateway: reward,
            child: MaterialApp(
              theme: ThemeData(fontFamily: full ? 'Pretendard' : null),
              builder: (_, child) =>
                  RepaintBoundary(key: const Key('capture'), child: child!),
              home: full
                  ? LearningLessonScreen(
                      preview: true,
                      category: learningCategories.firstWhere(
                        (c) => c.id == 'public',
                      ),
                      partner: partner,
                    )
                  : Public02ApplicationScreen(
                      partner: partner,
                      basicOutcome: LearningEnd.directCorrect,
                    ),
            ),
          ),
        );

        final popup = find.byKey(_popupKey);
        Future<void> dismissPopup() async {
          await tester.pump(const Duration(seconds: 2));
          await tester.pumpAndSettle();
          expect(popup, findsOneWidget);
          await tester.tap(popup);
          await tester.pumpAndSettle();
        }

        if (full) {
          await tester.tap(find.text('보행 공간 배려'));
          await tester.pump();
          await _waitFor(tester, find.byKey(const Key('public02-ready')));
          await tester.pumpAndSettle();
          final primary = find.byKey(const Key('public02-primary'));
          expect(tester.widget<FilledButton>(primary).onPressed, isNull);
          await _capture(tester, 'basic_$id');
          if (partner == MannerPartner.dog) {
            for (final (i, label) in ['힌트 보기', '다음 힌트 보기'].indexed) {
              await _tapVisible(tester, find.text(label));
              final hint = find.textContaining(i == 0 ? '얼마나 많은 공간' : '걷는 대형');
              await tester.ensureVisible(hint);
              await tester.pumpAndSettle();
              await _capture(tester, 'basic_hint_${i + 1}');
            }
            await _tapVisible(tester, find.byKey(const ValueKey('choice-A')));
            expect(popup, findsNothing);
            await tester.tap(primary);
            await tester.pump();
            await dismissPopup();
            expect(find.textContaining('먼저 비켜주기만 기다리면'), findsOneWidget);
            await tester.tap(primary);
            await tester.pumpAndSettle();
            expect(tester.widget<FilledButton>(primary).onPressed, isNull);
          }
          await _tapVisible(tester, find.byKey(const ValueKey('choice-B')));
          expect(popup, findsNothing);
          await tester.tap(primary);
          await tester.pump();
          await dismissPopup();
          await tester.tap(primary);
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('explanation-core')), findsOneWidget);
          if (partner == MannerPartner.dog) {
            await _tapVisible(
              tester,
              find.byKey(const Key('explanation-toggle')),
            );
            await tester.ensureVisible(
              find.byKey(const ValueKey('explanation-source-0')),
            );
            await tester.pumpAndSettle();
            await _capture(tester, 'basic_source');
            final scrollable = tester.state<ScrollableState>(
              find.byType(Scrollable).first,
            );
            scrollable.position.jumpTo(0);
            await tester.pumpAndSettle();
            await _capture(tester, 'basic_explanation');
          }
          await tester.tap(find.text('응용 문제로 이동'));
          await tester.pump();
        }
        final scene = find.byKey(_sceneKey);
        await _waitFor(tester, scene);
        await tester.pumpAndSettle();
        expect(find.text('응용 02/20 · 2/2'), findsOneWidget);
        expect(find.text('제출하기'), findsNothing);
        if (full) await _capture(tester, 'application_$id');

        Future<Rect> positionScene() async {
          await tester.ensureVisible(scene);
          await tester.pumpAndSettle();
          return tester.getRect(scene);
        }

        final dragPoint = Offset(
          sprite.body(sprite.initial).center.dx,
          sprite.body(sprite.initial).center.dy,
        );
        Offset screen(Rect rect, Offset local) =>
            rect.topLeft + local * (rect.width / placement.size.width);
        const characterKey = Key('public02-character');
        var start = dragPoint;
        if (!sprite.opaque(
          (start.dx - sprite.body(sprite.initial).left).floor(),
          (start.dy - sprite.body(sprite.initial).top).floor(),
        )) {
          final first = [
            for (var y = 45; y < sprite.size.height - 40; y++)
              if (sprite.opaque(sprite.foot.dx.toInt(), y)) y,
          ].first;
          start =
              sprite.body(sprite.initial).topLeft +
              Offset(sprite.foot.dx + .5, first + .5);
        }

        Future<void> dragTo(Offset anchor, {bool cancel = false}) async {
          final rect = await positionScene();
          final before = tester.getRect(find.byKey(characterKey));
          final message = find.byKey(const Key('public02-message'));
          final shadow = find.byKey(const Key('public02-shadow'));
          final messageOffset = tester.getTopLeft(message) - before.topLeft;
          final shadowOffset = tester.getTopLeft(shadow) - before.topLeft;
          final gesture = await tester.startGesture(screen(rect, start));
          await tester.pump();
          expect(tester.getRect(find.byKey(characterKey)), before);
          final destination = screen(rect, start + anchor - sprite.initial);
          await gesture.moveTo(destination);
          await tester.pump();
          final moving = tester.getRect(find.byKey(characterKey));
          expect(moving.width, closeTo(before.width, .001));
          expect(
            (tester.getTopLeft(message) - moving.topLeft - messageOffset)
                .distance,
            lessThan(.001),
          );
          expect(
            (tester.getTopLeft(shadow) - moving.topLeft - shadowOffset)
                .distance,
            lessThan(.001),
          );
          if (cancel) {
            await gesture.cancel();
          } else {
            await gesture.up();
          }
          await tester.pump();
        }

        if (full && partner == MannerPartner.dog) {
          for (final (i, label) in ['힌트 보기', '다음 힌트 보기'].indexed) {
            await _tapVisible(tester, find.text(label));
            final hint = find.textContaining(i == 0 ? '내 뒤에서 걷던' : '출입하는 데');
            await tester.ensureVisible(hint);
            await tester.pumpAndSettle();
            await _capture(tester, 'application_hint_${i + 1}');
          }
          final rect = await positionScene();
          final initial = tester.getTopLeft(find.byKey(characterKey));
          await tester.tapAt(screen(rect, start));
          await tester.pumpAndSettle();
          expect(tester.getTopLeft(find.byKey(characterKey)), initial);
          await dragTo(const Offset(100, 380));
          await tester.pumpAndSettle();
          expect(tester.getTopLeft(find.byKey(characterKey)), initial);
          expect(popup, findsNothing);
          await _capture(tester, 'application_invalid');
          await dragTo(const Offset(390, 370), cancel: true);
          await tester.pumpAndSettle();
          expect(tester.getTopLeft(find.byKey(characterKey)), initial);
          await dragTo(const Offset(-25, 540));
          await tester.pumpAndSettle();
          expect(tester.getTopLeft(find.byKey(characterKey)), initial);
          expect(popup, findsNothing);
          for (final (name, point, copy) in [
            ('entrance', const Offset(390, 370), '출입구 앞에서는'),
            ('tactile', const Offset(735, 625), '점자블록은'),
            ('road', const Offset(860, 740), '차도로 이동하는'),
          ]) {
            await dragTo(point);
            await dismissPopup();
            await _tapVisible(tester, find.textContaining(copy));
            await _capture(tester, 'application_wrong_$name');
            await _tapVisible(tester, find.text('다시 시도하기'));
          }
        }

        final exhaust = width == 430 && partner == MannerPartner.monkey;
        if (exhaust) {
          for (var i = 0; i < 4; i++) {
            await dragTo(const Offset(390, 370));
            await dismissPopup();
            if (i < 3) await _tapVisible(tester, find.text('다시 시도하기'));
          }
          await _tapVisible(tester, find.text('정답 확인'));
        } else {
          await dragTo(sprite.approved);
          await dismissPopup();
          expect(find.textContaining('안전한 곳에서 휴대전화를 확인했어요'), findsOneWidget);
        }

        if (full || exhaust) {
          await positionScene();
          if (full) await _capture(tester, 'application_correct_$id');
          await _tapVisible(tester, find.text('해설 보기'));
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('explanation-core')), findsOneWidget);
          expect(find.byKey(const Key('explanation-toggle')), findsNothing);
          if (full && partner == MannerPartner.dog) {
            await _capture(tester, 'application_explanation');
            await tester.ensureVisible(
              find.byKey(const ValueKey('explanation-source-0')),
            );
            await tester.pumpAndSettle();
            await _capture(tester, 'application_source');
          }
          await tester.tap(find.text('학습 완료'));
          await tester.pump();
          await _waitFor(tester, find.byType(TopicCompletionScreen));
          await tester.pumpAndSettle();
          expect(xp, exhaust ? 0 : 20);
          expect(saved, contains('public_02'));
          expect(
            TransportProgress.instance.todayRecords.map((r) => r.key),
            contains('public-2'),
          );
          if (full) {
            final config = await tester.runAsync(
              () => loadPublic02Json(
                'assets/application05/content/reward_policy.json',
              ),
            );
            final duplicate = await reward.complete(
              const TopicSetOutcome(
                topicId: 'public_02',
                basic: LearningEnd.directCorrect,
                application: LearningEnd.directCorrect,
              ),
              TopicRewardConfig.fromJson(config!),
            );
            expect(duplicate.awarded, 0);
            expect(xp, 20);
          }
          if (full) await _capture(tester, 'completion_$id');
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
