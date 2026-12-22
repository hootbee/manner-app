import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mannerfit/fake/preview_topic_completion.dart';
import 'package:mannerfit/screens/action_drag_state.dart';
import 'package:mannerfit/screens/dining05_data.dart';
import 'package:mannerfit/screens/learning_catalog.dart';
import 'package:mannerfit/screens/learning_screens.dart';
import 'package:mannerfit/screens/partner_selection_screen.dart';
import 'package:mannerfit/screens/topic_completion.dart';
import 'package:mannerfit/screens/topic_completion_screen.dart';
import 'package:mannerfit/screens/transport_progress.dart';

Offset point(Map region) => Offset(
  (region['center'][0] as num).toDouble(),
  (region['center'][1] as num).toDouble(),
);

Future<void> waitFor(WidgetTester tester, Finder target) async {
  for (var i = 0; i < 100 && target.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 25));
  }
  expect(target, findsOneWidget);
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pump();
}

Future<void> capture(WidgetTester tester, String file) async {
  const dir = String.fromEnvironment('DINING05_CAPTURE');
  if (dir.isEmpty) return;
  final boundary = find.byKey(const Key('capture'));
  await tester.runAsync(
    () => Future.wait([
      for (final e
          in find
              .descendant(of: boundary, matching: find.byType(Image))
              .evaluate())
        precacheImage((e.widget as Image).image, e),
    ]),
  );
  await tester.pump();
  final rendered = tester.renderObject<RenderRepaintBoundary>(boundary);
  await tester.runAsync(() async {
    final image = await rendered.toImage(pixelRatio: 2);
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    image.dispose();
    await Directory(dir).create(recursive: true);
    await File('$dir/$file.png').writeAsBytes(bytes.buffer.asUint8List());
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Dining05Data data;
  setUpAll(() async => data = await Dining05Data.load());

  test(
    '18 mapped region centers, normalized overlap, tie and invalid edges',
    () {
      var checks = 0;
      for (final partner in MannerPartner.values) {
        for (final stage in ['pour', 'receive']) {
          final scene = data.scene(partner, stage);
          for (final region in scene.regions) {
            final center = point(region);
            final result = scene.judge(center, center);
            expect(result.reason, region['result'] ?? 'chin');
            if (region['status'] == 'correct') checks++;
          }
          for (final invalid in [
            scene.anchor,
            const Offset(7, 20),
            const Offset(902, 200),
          ]) {
            expect(scene.judge(invalid, invalid).phase, ActionPhase.initial);
          }
          expect(
            scene.judge(const Offset(-1, 1), scene.anchor).phase,
            ActionPhase.initial,
          );
        }
      }
      expect(checks, 18);
      final overlap = Dining05Scene({
        'regions': [
          {
            'status': 'correct',
            'center': [100, 100],
            'radii': [32, 10],
            'result': 'one',
          },
          {
            'status': 'correct',
            'center': [124, 100],
            'radii': [16, 10],
            'result': 'two',
          },
        ],
      });
      const tie = Offset(116, 100);
      expect(overlap.judge(tie, tie).reason, 'one');
      const closer = Offset(117, 100);
      expect(overlap.judge(closer, closer).reason, 'two');
    },
  );

  for (final partner in MannerPartner.values) {
    final id = dining05Characters[partner]!.$2;
    for (final variant in [0, 1, 2, if (partner == MannerPartner.monkey) 3]) {
      testWidgets('$id pose pair $variant', (tester) async {
        rootBundle.clear();
        TransportProgress.instance.sessions.remove(dining05Id);
        addTearDown(
          () => TransportProgress.instance.sessions.remove(dining05Id),
        );
        final width = [390.0, 320.0, 430.0, 390.0][variant];
        final dpr = [1.0, 2.0, 3.0, 1.0][variant];
        tester.view.devicePixelRatio = dpr;
        tester.view.physicalSize = Size(width, 844) * dpr;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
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
        final full = variant == 0 || variant == 3;
        final fail = variant == 3;
        var xp = 0;
        String? saved;
        final gateway = PreviewTopicCompletion(
          userId: 'dining05-test',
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
        await tester.pumpWidget(
          TopicCompletionBinding(
            gateway: gateway,
            child: MaterialApp(
              theme: ThemeData(fontFamily: 'Pretendard'),
              builder: (_, child) =>
                  RepaintBoundary(key: const Key('capture'), child: child!),
              home: LearningLessonScreen(
                preview: true,
                category: learningCategories.firstWhere(
                  (c) => c.id == 'dining',
                ),
                partner: partner,
              ),
            ),
          ),
        );
        await tester.tap(find.text(dining05Title));
        await waitFor(tester, find.byKey(const Key('dining05-basic-ready')));
        final scene = find.byKey(const Key('dining05-drag-scene'));
        final patch = find.byKey(const Key('dining05-static-patch'));
        final paw = find.byKey(const Key('dining05-moving-paw'));
        final art = find.byKey(const Key('dining05-scene-image'));
        final popup = find.byKey(const Key('common-result-popup'));
        String asset(Finder finder) =>
            (tester.widget<Image>(finder).image as AssetImage).assetName;

        Future<void> dismiss() async {
          await tester.pump(const Duration(seconds: 2));
          await tester.pumpAndSettle();
          expect(popup, findsOneWidget);
          await tester.tap(popup);
          await tester.pumpAndSettle();
        }

        Future<void> dragTo(
          Dining05Scene source,
          Offset anchor, {
          bool cancelled = false,
          String? preview,
        }) async {
          await tester.ensureVisible(scene);
          await tester.pumpAndSettle();
          final rect = tester.getRect(scene);
          expect(rect.size.aspectRatio, closeTo(902 / 507, .001));
          final scale = rect.width / 902;
          Offset global(Offset local) => rect.topLeft + local * scale;
          const pressOffset = Offset(6, -5);
          final gesture = await tester.startGesture(
            global(source.anchor + pressOffset),
          );
          await tester.pump();
          expect(patch, findsNothing);
          expect(paw, findsOneWidget);
          expect(
            (tester.getTopLeft(paw) - global(source.paw.topLeft)).distance,
            lessThan(.001),
          );
          final target = anchor + pressOffset;
          await gesture.moveTo(global(target));
          await tester.pump();
          final moved = source.paw.topLeft + anchor - source.anchor;
          expect(
            (tester.getTopLeft(paw) - global(moved)).distance,
            lessThan(.001),
          );
          if (preview != null) await capture(tester, preview);
          if (cancelled) {
            await gesture.cancel();
          } else {
            await gesture.up();
          }
          await tester.pump();
        }

        final stepCount = fail ? 1 : 2;
        for (var i = 0; i < stepCount; i++) {
          final stage = i == 0 ? 'pour' : 'receive';
          final spec = data.scene(partner, stage);
          final good = spec.regions
              .where((r) => r['status'] == 'correct')
              .toList();
          final bad = point(spec.regions.singleWhere((r) => r['id'] == 'chin'));
          expect(asset(art), '$dining05Root${spec.base}');
          expect(asset(patch), '$dining05Root${spec.initialPatch}');
          expect(paw, findsNothing);
          expect(find.text('제출하기'), findsNothing);
          if (variant == 0) await capture(tester, '${id}_${stage}_initial');
          if (variant == 0 && partner == MannerPartner.dog) {
            for (final (j, label) in ['힌트 보기', '다음 힌트 보기'].indexed) {
              await tap(tester, find.text(label));
              await capture(tester, '${stage}_hint_${j + 1}');
            }
            if (i == 0) {
              await dragTo(spec, const Offset(90, 80), preview: 'invalid_drag');
              await tester.pump(const Duration(milliseconds: 379));
              expect(paw, findsOneWidget);
              await tester.pumpAndSettle();
              expect(patch, findsOneWidget);
              expect(find.text('남은 기회 4회'), findsOneWidget);
              await dragTo(spec, bad, cancelled: true);
              await tester.pumpAndSettle();
              expect(find.text('남은 기회 4회'), findsOneWidget);
              await dragTo(spec, const Offset(-15, 150));
              await tester.pumpAndSettle();
              expect(find.text('남은 기회 4회'), findsOneWidget);
              await dragTo(spec, bad);
              await dismiss();
              expect(find.text('남은 기회 3회'), findsOneWidget);
              expect(patch, findsOneWidget);
              await capture(tester, 'wrong_chin');
              await tap(tester, find.text('다시 시도하기'));
            } else {
              expect(find.text('남은 기회 3회'), findsOneWidget);
            }
          }
          if (fail) {
            for (var count = 1; count <= 4; count++) {
              await dragTo(spec, bad);
              await dismiss();
              expect(find.text('남은 기회 ${4 - count}회'), findsOneWidget);
              if (count < 4) await tap(tester, find.text('다시 시도하기'));
            }
            await tap(tester, find.text('정답 확인'));
            await tester.pumpAndSettle();
            expect(find.text('정답을 확인했어요. 성공으로 기록되지 않아요.'), findsOneWidget);
            await capture(tester, 'basic_failure_reveal');
            break;
          }
          final target = good[variant];
          await dragTo(
            spec,
            point(target),
            preview: variant == 0 && partner == MannerPartner.dog && i == 0
                ? 'moving_correct'
                : null,
          );
          expect(patch, findsNothing);
          expect(paw, findsNothing);
          expect(
            asset(art),
            '$dining05Root${spec.correctAsset(target['result'])}',
          );
          if (i == 1) {
            final next = find.widgetWithText(FilledButton, '다음');
            expect(tester.widget<FilledButton>(next).onPressed, isNull);
          }
          if (i == 0) {
            if (partner == MannerPartner.dog && variant == 0) {
              await tester.pump(const Duration(milliseconds: 700));
              await capture(tester, 'correct_effect');
              await tester.pump(const Duration(milliseconds: 1049));
            } else {
              await tester.pump(const Duration(milliseconds: 1749));
            }
            expect(
              asset(art),
              '$dining05Root${spec.correctAsset(target['result'])}',
            );
            await capture(tester, '${id}_${stage}_${target['result']}');
          }
          if (i == 1 && partner == MannerPartner.monkey && variant == 2) {
            await capture(tester, '${id}_${stage}_${target['result']}');
            await tester.pumpWidget(const SizedBox.shrink());
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            return;
          }
          await tester.pumpAndSettle();
          if (i == 1) {
            await capture(tester, '${id}_${stage}_${target['result']}');
          }
          if (i == 1) {
            final next = find.widgetWithText(FilledButton, '다음');
            expect(tester.widget<FilledButton>(next).onPressed, isNotNull);
          }
        }
        if (!full) {
          expect(tester.takeException(), isNull);
          return;
        }
        await tap(tester, find.text('다음'));
        await tester.pumpAndSettle();
        final core = find.byKey(const Key('explanation-core'));
        expect(core, findsOneWidget);
        if (partner == MannerPartner.dog) {
          await capture(tester, 'basic_explanation');
          await tap(tester, find.byKey(const Key('explanation-toggle')));
          await tester.ensureVisible(
            find.byKey(const ValueKey('explanation-source-0')),
          );
          await tester.pumpAndSettle();
          await capture(tester, 'basic_sources');
        }
        await tester.tap(find.text('응용 문제로 이동'));
        await waitFor(
          tester,
          find.byKey(const Key('dining05-application-ready')),
        );
        final appArt = find.byKey(const Key('dining05-application-scene'));
        expect(asset(appArt), endsWith('application_${id}_initial.webp'));
        final primary = find.byKey(const Key('dining05-application-primary'));
        expect(tester.widget<FilledButton>(primary).onPressed, isNull);
        if (!fail) await capture(tester, '${id}_application_initial');
        if (partner == MannerPartner.dog) {
          for (var i = 1; i <= 2; i++) {
            await tap(
              tester,
              find.byKey(const Key('dining05-application-hint')),
            );
            await capture(tester, 'application_hint_$i');
          }
          for (final wrong in ['A', 'C']) {
            await tap(tester, find.byKey(ValueKey('choice-$wrong')));
            await tester.tap(primary);
            await tester.pump();
            await dismiss();
            expect(asset(appArt), endsWith('application_${id}_initial.webp'));
            await tester.tap(primary);
            await tester.pumpAndSettle();
          }
        }
        await tap(tester, find.byKey(const ValueKey('choice-B')));
        expect(popup, findsNothing);
        await tester.tap(primary);
        await tester.pump();
        await dismiss();
        expect(asset(appArt), endsWith('application_${id}_correct.webp'));
        if (!fail) await capture(tester, '${id}_application_correct');
        await tester.tap(primary);
        await tester.pumpAndSettle();
        expect(core, findsOneWidget);
        if (partner == MannerPartner.dog) {
          await capture(tester, 'application_explanation');
        }
        await tester.tap(find.text('학습 완료'));
        await waitFor(tester, find.byType(TopicCompletionScreen));
        expect(xp, fail ? 0 : 20);
        expect(saved, contains('dining_05'));
        await capture(tester, fail ? 'completion_failure' : 'completion_$id');
        expect(tester.takeException(), isNull);
      });
    }
  }
}
