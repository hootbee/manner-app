import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mannerfit/screens/digital02_data.dart';
import 'package:mannerfit/screens/digital02_game.dart';
import 'package:mannerfit/screens/digital02_placement.dart';
import 'package:mannerfit/screens/learning_catalog.dart';
import 'package:mannerfit/screens/learning_screens.dart';
import 'package:mannerfit/screens/partner_selection_screen.dart';
import 'package:mannerfit/screens/topic_completion.dart';
import 'package:mannerfit/screens/topic_completion_screen.dart';
import 'package:mannerfit/screens/transport_progress.dart';
import 'package:mannerfit/fake/preview_topic_completion.dart';

Set<int> mask(Map data) => {
  for (final row in data['rows'])
    for (final run in row[1])
      for (var x = run[0] as int; x < (run[0] as int) + (run[1] as int); x++)
        (row[0] as int) * 976 + x,
};

Iterable<List<String>> permutations(List<String> ids) sync* {
  if (ids.isEmpty) {
    yield [];
    return;
  }
  for (final id in ids) {
    for (final rest in permutations([...ids]..remove(id))) {
      yield [id, ...rest];
    }
  }
}

Future<void> capture(WidgetTester tester, String name) async {
  const dir = String.fromEnvironment('DIGITAL02_CAPTURE');
  if (dir.isEmpty) return;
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
    final result = await rendered.toImage(pixelRatio: 2);
    final png = (await result.toByteData(format: ui.ImageByteFormat.png))!;
    result.dispose();
    await Directory(dir).create(recursive: true);
    await File('$dir/$name.png').writeAsBytes(png.buffer.asUint8List());
  });
}

Future<void> waitFor(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 120 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pump(const Duration(milliseconds: 30));
  }
  expect(finder, findsOneWidget);
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Digital02Content data;
  late Digital02Placement placement;
  late Map<String, dynamic> zones;
  late List<String> stickers;
  setUpAll(() async {
    data = await Digital02Content.load();
    zones = await readDigital02('drop_zones.json');
    placement = Digital02Placement(
      zones,
      await readDigital02('sticker_placement_mapping.json'),
    );
    stickers = [
      for (final spec in data.mapping['shared_stickers'])
        spec['sticker_id'] as String,
    ];
  });

  test(
    '25 Flutter raster placements fully cover approved masks; 120 permutations',
    () async {
      final required = <String, Set<int>>{};
      final envelopes = <String, Set<int>>{};
      for (final zone in zones['zones']) {
        required[zone['zone_id']] = mask(zone['required_cover']);
        envelopes[zone['zone_id']] = mask(zone['auto_placement_envelope']);
      }
      final maskByPlacement = <(String, String), Set<int>>{};
      for (final sticker in data.mapping['shared_stickers']) {
        final raster = await Digital02Raster.load(sticker['path']);
        for (final zone in placement.targets.keys) {
          final key = (sticker['sticker_id'] as String, zone);
          final spec = placement.placements[key]!;
          final patch = raster.place(spec);
          final at = digital02Rect(spec['placement_xywh']);
          final image = await patch.toImage();
          final rendered = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          final opaque = <int>{};
          final visible = <int>{};
          for (var y = 0; y < patch.height; y++) {
            for (var x = 0; x < patch.width; x++) {
              final alpha = rendered.getUint8((y * patch.width + x) * 4 + 3);
              final index = (at.top.toInt() + y) * 976 + at.left.toInt() + x;
              if (alpha == 255) opaque.add(index);
              if (alpha != 0) visible.add(index);
            }
          }
          image.dispose();
          const alphaDir = String.fromEnvironment('DIGITAL02_ALPHA_QA');
          if (alphaDir.isNotEmpty) {
            Directory(alphaDir).createSync(recursive: true);
            File('$alphaDir/${key.$1}-${key.$2}.alpha').writeAsBytesSync([
              for (var i = 3; i < rendered.lengthInBytes; i += 4)
                rendered.getUint8(i),
            ]);
          }
          expect(
            required[zone]!.difference(opaque),
            isEmpty,
            reason: '$key required privacy',
          );
          expect(
            visible.difference(envelopes[zone]!),
            isEmpty,
            reason: '$key envelope',
          );
          for (final other in required.entries.where(
            (item) => item.key != zone,
          )) {
            expect(
              visible.intersection(other.value),
              isEmpty,
              reason: '$key other privacy',
            );
          }
          maskByPlacement[key] = visible;
        }
      }
      expect(maskByPlacement.length, 25);
      var count = 0;
      for (final order in permutations(stickers)) {
        final game = Digital02Game(placement.targets.keys, stickers);
        final union = <int>{};
        for (final (index, zone) in placement.targets.entries.indexed) {
          final pixels = maskByPlacement[(order[index], zone.key)]!;
          expect(union.intersection(pixels), isEmpty);
          union.addAll(pixels);
          expect(
            game.drop(
              order[index],
              placement.judge(zone.value.center, game.covered.keys.toSet()),
            ),
            Digital02Drop.correct,
          );
        }
        expect(game.success, isTrue);
        expect(game.remaining, 4);
        count++;
      }
      expect(count, 120);
    },
  );

  test(
    'letterbox, half-open boundaries and shared failures keep previous sticker',
    () {
      for (final size in [const Size(320, 700), const Size(430, 240)]) {
        final render = Digital02Placement.imageRect(size);
        expect(
          Digital02Placement.scenePoint(size, render.topLeft),
          Offset.zero,
        );
        expect(Digital02Placement.scenePoint(size, render.bottomRight), isNull);
        final center = Digital02Placement.scenePoint(size, render.center)!;
        expect((center - const Offset(488, 380.5)).distance, lessThan(1e-8));
      }
      final game = Digital02Game(placement.targets.keys, stickers);
      final first = placement.targets.entries.first;
      final wrong = placement.wrong.first.center;
      expect(placement.judge(first.value.topLeft, {}).zone, first.key);
      expect(
        placement.judge(first.value.bottomRight, {}).zone,
        isNot(first.key),
      );
      game.drop(stickers[0], placement.judge(first.value.center, {}));
      expect(
        game.drop(
          stickers[1],
          placement.judge(first.value.center, {first.key}),
        ),
        Digital02Drop.invalid,
      );
      expect(game.remaining, 4);
      for (var i = 1; i <= 4; i++) {
        expect(
          game.drop(
            stickers[i],
            placement.judge(wrong, game.covered.keys.toSet()),
          ),
          Digital02Drop.wrong,
        );
        expect(game.remaining, 4 - i);
        expect(game.covered[first.key], stickers.first);
      }
      expect(game.covered.length, 5);
      expect(game.failed, isTrue);
      expect(game.success, isFalse);
    },
  );

  for (final (partner, fail) in [
    for (final partner in MannerPartner.values) (partner, false),
    (MannerPartner.monkey, true),
  ]) {
    final id = digital02Characters[partner]!.$2;
    testWidgets('$id catalog, basic, drops and reward (failure=$fail)', (
      tester,
    ) async {
      rootBundle.clear();
      TransportProgress.instance.sessions.remove(digital02Id);
      addTearDown(
        () => TransportProgress.instance.sessions.remove(digital02Id),
      );
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.runAsync(() async {
        await (FontLoader('Pretendard')..addFont(
              rootBundle.load('assets/fonts/pretendard/Pretendard-Regular.otf'),
            ))
            .load();
        await (FontLoader(
          'MaterialIcons',
        )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
      });
      String? saved;
      var xp = 0;
      final gateway = PreviewTopicCompletion(
        userId: 'digital02-test',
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
              category: learningCategories.firstWhere((c) => c.id == 'digital'),
              partner: partner,
            ),
          ),
        ),
      );
      await tester.tap(find.text(digital02Title));
      final basic = find.byKey(const Key('digital02-basic-ready'));
      await waitFor(tester, basic);
      final primary = find.byKey(const Key('digital02-basic-primary'));
      expect(tester.widget<FilledButton>(primary).onPressed, isNull);
      final baseImage = tester.widget<Image>(
        find.byKey(const Key('completed-choice-scene')),
      );
      expect(
        (baseImage.image as AssetImage).assetName,
        contains('basic_02_${id}_scene.webp'),
      );
      if (!fail) await capture(tester, 'basic_$id');
      final popup = find.byKey(const Key('common-result-popup'));
      Future<void> dismiss() async {
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
        expect(popup, findsOneWidget);
        await tester.tap(popup);
        await tester.pumpAndSettle();
      }

      if (partner == MannerPartner.dog) {
        final hint = find.byKey(const Key('digital02-basic-hint'));
        for (var i = 1; i <= 2; i++) {
          await tap(tester, hint);
          await capture(tester, 'basic_hint_$i');
        }
        for (final wrong in ['1', '3']) {
          await tap(tester, find.byKey(ValueKey('choice-$wrong')));
          await tester.tap(primary);
          await tester.pump();
          await dismiss();
          await tester.tap(primary);
          await tester.pumpAndSettle();
        }
      }
      await tap(tester, find.byKey(const ValueKey('choice-2')));
      expect(popup, findsNothing);
      await tester.tap(primary);
      await tester.pump();
      await dismiss();
      await tester.tap(primary);
      await tester.pumpAndSettle();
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
      final board = find.byKey(const Key('digital02-board-ready'));
      await waitFor(tester, board);
      final scene = find.byKey(const Key('digital02-application-scene'));
      expect(find.text('제출하기'), findsNothing);
      expect(find.text('남은 기회 4회'), findsOneWidget);
      if (!fail) await capture(tester, 'application_$id');
      if (partner == MannerPartner.dog) {
        for (final (i, label) in ['힌트 보기', '다음 힌트 보기'].indexed) {
          await tap(tester, find.text(label));
          await capture(tester, 'application_hint_${i + 1}');
        }
      }
      Future<void> drop(
        String sticker,
        Offset local, {
        bool cancel = false,
        String? preview,
      }) async {
        final source = find.byKey(ValueKey('digital02-sticker-$sticker'));
        await tester.ensureVisible(source);
        await tester.pumpAndSettle();
        final box = tester.getRect(scene);
        final desired = box.topLeft + local * (box.width / 976);
        final gesture = await tester.startGesture(tester.getCenter(source));
        await gesture.moveBy(const Offset(0, -25));
        await tester.pump();
        await gesture.moveTo(desired);
        await tester.pump();
        if (preview != null) await capture(tester, preview);
        if (cancel) {
          await gesture.cancel();
        } else {
          await gesture.up();
        }
        await tester.pump();
      }

      final display = switch (partner) {
        MannerPartner.dog => (390.0, 1.0),
        MannerPartner.cat => (320.0, 2.0),
        MannerPartner.monkey => (430.0, 3.0),
      };
      tester.view.devicePixelRatio = display.$2;
      tester.view.physicalSize = Size(display.$1, 844) * display.$2;
      await tester.pumpAndSettle();
      expect(tester.getSize(scene).aspectRatio, closeTo(976 / 761, .001));
      final targets = placement.targets.values.toList();
      if (partner == MannerPartner.dog) {
        await drop(
          stickers[0],
          const Offset(100, 180),
          preview: 'application_invalid_drag',
        );
        expect(popup, findsNothing);
        expect(find.text('남은 기회 4회'), findsOneWidget);
        await drop(stickers[0], targets[0].center, cancel: true);
        expect(popup, findsNothing);
        await drop(stickers[0], placement.wrong.first.center);
        await dismiss();
        expect(find.text('남은 기회 3회'), findsOneWidget);
        await tester.ensureVisible(
          find.byKey(const Key('digital02-drop-feedback')),
        );
        await tester.pumpAndSettle();
        await capture(tester, 'application_wrong');
        await tap(tester, find.text('다시 시도하기'));
      }
      final layout = partner == MannerPartner.dog
          ? stickers.reversed.toList()
          : stickers;
      if (fail) {
        await drop(layout.first, targets.first.center);
        await dismiss();
        for (final (i, sticker) in layout.skip(1).indexed) {
          await drop(sticker, placement.wrong.first.center);
          await dismiss();
          expect(find.text('남은 기회 ${3 - i}회'), findsOneWidget);
          expect(
            find.byKey(ValueKey('digital02-sticker-${layout.first}')),
            findsNothing,
          );
          if (i < 3) await tap(tester, find.text('다시 시도하기'));
        }
        expect(find.text('정답을 확인했어요. 성공으로 기록되지 않아요.'), findsOneWidget);
        for (final sticker in stickers) {
          expect(
            find.byKey(ValueKey('digital02-sticker-$sticker')),
            findsNothing,
          );
        }
        await tester.ensureVisible(scene);
        await tester.pumpAndSettle();
        await capture(tester, 'application_failure_reveal');
      } else {
        for (final (index, target) in targets.indexed) {
          await drop(layout[index], target.center);
          await dismiss();
          expect(
            find.byKey(ValueKey('digital02-sticker-${layout[index]}')),
            findsNothing,
          );
          if (index == 0 && partner == MannerPartner.dog) {
            await drop(layout[1], target.center);
            expect(popup, findsNothing);
            expect(find.text('남은 기회 3회'), findsOneWidget);
            await tester.ensureVisible(
              find.byKey(const Key('digital02-drop-feedback')),
            );
            await tester.pumpAndSettle();
            await capture(tester, 'application_correct_one');
          }
        }
        expect(find.text('잘했어요! 친구의 이름과 프로필 사진을 모두 가렸어요.'), findsOneWidget);
        await tester.ensureVisible(scene);
        await tester.pumpAndSettle();
        await capture(tester, 'application_complete_$id');
      }
      await tap(tester, find.text('해설 보기'));
      await tester.pumpAndSettle();
      if (partner == MannerPartner.dog) {
        await capture(tester, 'application_explanation');
        await tester.ensureVisible(
          find.byKey(const ValueKey('explanation-source-0')),
        );
        await tester.pumpAndSettle();
        await capture(tester, 'application_source');
      }
      await tester.tap(find.text('학습 완료'));
      await waitFor(tester, find.byType(TopicCompletionScreen));
      expect(xp, fail ? 0 : 20);
      expect(saved, contains('digital_02'));
      final policy = await tester.runAsync(
        () => rootBundle.loadString(
          'assets/application05/content/reward_policy.json',
        ),
      );
      final review = await gateway.complete(
        const TopicSetOutcome(
          topicId: 'digital_02',
          basic: LearningEnd.directCorrect,
          application: LearningEnd.directCorrect,
        ),
        TopicRewardConfig.fromJson(jsonDecode(policy!)),
      );
      expect(review.awarded, 0);
      expect(xp, fail ? 0 : 20);
      await capture(tester, fail ? 'completion_failure' : 'completion_$id');
      expect(tester.takeException(), isNull);
    });
  }
}
