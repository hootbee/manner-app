import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mannerfit/fake/preview_topic_completion.dart';
import 'package:mannerfit/screens/learning_catalog.dart';
import 'package:mannerfit/screens/learning_screens.dart';
import 'package:mannerfit/screens/partner_selection_screen.dart';
import 'package:mannerfit/screens/public03_screen.dart';
import 'package:mannerfit/screens/public03_touch.dart';
import 'package:mannerfit/screens/topic_completion.dart';
import 'package:mannerfit/screens/topic_completion_screen.dart';
import 'package:mannerfit/screens/transport_progress.dart';

Future<void> waitFor(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 25));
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

Future<void> capture(WidgetTester tester, String name) async {
  const output = String.fromEnvironment('PUBLIC03_CAPTURE');
  if (output.isEmpty) return;
  final boundary = find.byKey(const Key('capture'));
  await tester.runAsync(
    () => Future.wait([
      for (final element
          in find
              .descendant(of: boundary, matching: find.byType(Image))
              .evaluate())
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Public03Touch touch;
  setUpAll(() async {
    touch = Public03Touch(
      jsonDecode(
        await rootBundle.loadString('${public03Root}touch_zones.json'),
      ),
    );
  });

  test(
    '49 original and rounded normalized boundary cases; all seven zoom targets contain 48dp',
    () {
      final cases =
          jsonDecode(
                File(
                  'test/fixtures/public03_touch_cases.json',
                ).readAsStringSync(),
              )
              as List;
      for (final c in cases) {
        final raw = Offset(
          (c[0][0] as num).toDouble(),
          (c[0][1] as num).toDouble(),
        );
        final normalized = Offset(
          double.parse((raw.dx / touch.size.width).toStringAsFixed(9)) *
              touch.size.width,
          double.parse((raw.dy / touch.size.height).toStringAsFixed(9)) *
              touch.size.height,
        );
        for (final point in [raw, normalized]) {
          expect(
            touch.hit(point, active: c[1])?.id ?? 'invalid',
            c[2],
            reason: '$c -> $point',
          );
        }
      }
      expect(cases.length, 49);
      final scale = touch.zoomWidth / touch.zoom.width;
      final zoom = touch.zoom.size * scale;
      for (final button in touch.buttons) {
        final center = (button.center - touch.zoom.topLeft) * scale;
        for (final dx in [-24.0, 24.0]) {
          for (final dy in [-24.0, 24.0]) {
            expect(
              touch
                  .hit(
                    touch.fromDisplay(
                      center + Offset(dx, dy),
                      zoom,
                      enlarged: true,
                    )!,
                  )
                  ?.id,
              button.id,
            );
          }
        }
      }
      expect(
        touch.fromDisplay(const Offset(0, 10), const Size(420, 240)),
        isNull,
      );
    },
  );

  for (final (partner, width, ratio, fail) in [
    (MannerPartner.cat, 320.0, 2.0, false),
    (MannerPartner.dog, 360.0, 1.0, false),
    (MannerPartner.monkey, 390.0, 3.0, false),
    (MannerPartner.monkey, 430.0, 2.0, true),
  ]) {
    final id = switch (partner) {
      MannerPartner.dog => 'dang',
      MannerPartner.cat => 'nyang',
      MannerPartner.monkey => 'mong',
    };
    testWidgets('$id screen and zoom at ${width.toInt()}dp, failure=$fail', (
      tester,
    ) async {
      rootBundle.clear();
      TransportProgress.instance.sessions.remove(public03Id);
      addTearDown(() => TransportProgress.instance.sessions.remove(public03Id));
      tester.view.devicePixelRatio = ratio;
      tester.view.physicalSize = Size(width, 844) * ratio;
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
      var xp = 0;
      String? saved;
      final gateway = PreviewTopicCompletion(
        userId: 'public03-test',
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
              category: learningCategories.firstWhere((c) => c.id == 'public'),
              partner: partner,
            ),
          ),
        ),
      );
      await tester.tap(find.text(public03Title));
      await waitFor(tester, find.byKey(const Key('public03-basic-ready')));
      final base = find.byKey(const Key('public03-basic-surface'));
      final zoom = find.byKey(const Key('public03-zoom-surface'));
      final baseImage = find.byKey(const Key('public03-basic-image'));
      final zoomButton = find.widgetWithText(TextButton, '조작 패널 확대');
      final popup = find.byKey(const Key('common-result-popup'));
      String image(Finder f) =>
          (tester.widget<Image>(f).image as AssetImage).assetName;
      Offset local(Finder f, Offset scene, {bool enlarged = false}) {
        final box = tester.getRect(f);
        final crop = enlarged ? touch.zoom : Offset.zero & touch.size;
        return box.topLeft + (scene - crop.topLeft) * (box.width / crop.width);
      }

      Future<void> dismiss() async {
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
        expect(popup, findsOneWidget);
        await tester.tap(popup);
        await tester.pumpAndSettle();
      }

      final initialRect = tester.getRect(base);
      expect(image(baseImage), endsWith('basic_${id}_initial_scene.webp'));
      if (!fail) await capture(tester, '${id}_basic_initial');
      await tester.tapAt(local(base, const Offset(150, 200)));
      await tester.pumpAndSettle();
      expect(find.text('남은 기회 4회'), findsOneWidget);
      expect(popup, findsNothing);
      await tap(tester, zoomButton);
      await tester.pumpAndSettle();
      expect(tester.getSize(zoom).width, closeTo(240, .01));
      expect(
        image(find.byKey(const Key('public03-zoom-image'))),
        image(baseImage),
      );
      await capture(tester, 'zoom_${width.toInt()}');
      if (width == 320) {
        tester.view.physicalSize = const Size(320, 568) * ratio;
        await tester.pumpAndSettle();
        expect(tester.getSize(zoom).width, closeTo(240, .01));
        final panelScroll = tester.state<ScrollableState>(
          find
              .descendant(
                of: find.byType(Dialog),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(panelScroll.position.maxScrollExtent, greaterThan(0));
        expect(find.text('닫기').hitTestable(), findsOneWidget);
        await capture(tester, 'zoom_320_short');
      }
      await tap(tester, find.text('닫기'));
      if (width == 320) {
        tester.view.physicalSize = Size(width, 844) * ratio;
      }
      await tester.pumpAndSettle();
      expect(find.text('남은 기회 4회'), findsOneWidget);

      if (partner == MannerPartner.dog) {
        for (final (i, caption) in ['힌트 보기', '다음 힌트 보기'].indexed) {
          await tap(tester, find.text(caption));
          await capture(tester, 'basic_hint_${i + 1}');
        }
        for (final (i, wrongId) in [
          'door_close',
          'floor_1',
          'emergency_call',
        ].indexed) {
          final wrong = touch.buttons.singleWhere((b) => b.id == wrongId);
          if (i == 0) {
            await tap(tester, zoomButton);
            await tester.pumpAndSettle();
            await tester.tapAt(local(zoom, wrong.center, enlarged: true));
            await tester.pump();
          } else {
            await tester.tapAt(local(base, wrong.center));
          }
          // A second tap while the result is active must never consume a try.
          await tester.tapAt(local(base, wrong.center));
          await tester.pump();
          await dismiss();
          expect(find.text('남은 기회 ${3 - i}회'), findsOneWidget);
          if (i == 0) await capture(tester, 'basic_wrong_close');
          await tap(tester, find.text('다시 시도하기'));
        }
      }

      if (fail) {
        for (final (i, wrong)
            in touch.buttons.where((b) => !b.correct).take(4).indexed) {
          await tester.tapAt(local(base, wrong.center));
          await tester.pump();
          await dismiss();
          expect(find.text('남은 기회 ${3 - i}회'), findsOneWidget);
          if (i < 3) await tap(tester, find.text('다시 시도하기'));
        }
        await tap(tester, find.text('정답 확인'));
        await capture(tester, 'basic_revealed');
      } else {
        final right = touch.buttons.singleWhere((b) => b.correct);
        if (partner == MannerPartner.cat) {
          await tester.tapAt(local(base, right.center));
        } else {
          await tap(tester, zoomButton);
          await tester.pumpAndSettle();
          await tester.tapAt(local(zoom, right.center, enlarged: true));
        }
        await tester.pump();
        await dismiss();
        expect(tester.getRect(base), initialRect);
        expect(zoomButton, findsNothing);
        await tester.tapAt(local(base, right.center));
        await tester.pumpAndSettle();
        expect(popup, findsNothing);
        await capture(tester, '${id}_basic_correct');
      }
      expect(image(baseImage), endsWith('basic_${id}_correct_scene.webp'));
      await tap(tester, find.text('해설 보기'));
      await tester.pumpAndSettle();
      if (partner == MannerPartner.dog) {
        await capture(tester, 'basic_explanation');
        await tap(tester, find.byKey(const Key('explanation-toggle')));
        await tester.ensureVisible(
          find.byKey(const ValueKey('explanation-source-0')),
        );
        await tester.pumpAndSettle();
        await capture(tester, 'basic_source');
      }
      await tester.tap(find.text('응용 문제로 이동'));
      await waitFor(
        tester,
        find.byKey(const Key('public03-application-ready')),
      );
      final appImage = find.byKey(const Key('public03-application-image'));
      final primary = find.byKey(const Key('public03-application-primary'));
      expect(image(appImage), endsWith('application_${id}_scene.webp'));
      expect(tester.widget<FilledButton>(primary).onPressed, isNull);
      if (!fail) await capture(tester, '${id}_application_initial');
      if (partner == MannerPartner.dog) {
        for (var i = 1; i <= 2; i++) {
          await tap(tester, find.byKey(const Key('public03-application-hint')));
          await capture(tester, 'application_hint_$i');
        }
        for (final id in ['A', 'B', 'D']) {
          await tap(tester, find.byKey(ValueKey('choice-$id')));
          expect(popup, findsNothing);
          await tester.tap(primary);
          await tester.pump();
          await dismiss();
          await tester.tap(primary);
          await tester.pumpAndSettle();
        }
      }
      await tap(tester, find.byKey(const ValueKey('choice-C')));
      expect(popup, findsNothing);
      await tester.tap(primary);
      await tester.pump();
      await dismiss();
      expect(image(appImage), endsWith('application_${id}_scene.webp'));
      if (!fail) await capture(tester, '${id}_application_correct');
      await tester.tap(primary);
      await tester.pumpAndSettle();
      if (partner == MannerPartner.dog) {
        await capture(tester, 'application_explanation');
      }
      await tester.tap(find.text('학습 완료'));
      await waitFor(tester, find.byType(TopicCompletionScreen));
      expect(xp, fail ? 0 : 20);
      expect(saved, contains('public_03'));
      await capture(tester, fail ? 'completion_failure' : 'completion_$id');
      expect(tester.takeException(), isNull);
    });
  }
}
