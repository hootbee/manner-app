import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mannerfit/screens/public_choice_lesson_screen.dart';
import 'package:mannerfit/screens/choice_lesson_state.dart';
import 'package:mannerfit/screens/manners_hint_bubble.dart';
import 'package:mannerfit/screens/partner_selection_screen.dart';
import 'package:mannerfit/screens/transport_lesson_screen.dart';

import 'package:mannerfit/fake/preview_topic_completion.dart';
import 'package:mannerfit/screens/topic_completion.dart';
import 'package:mannerfit/screens/topic_completion_screen.dart';
import 'package:mannerfit/screens/transport_progress.dart';

Future<void> loadCaptureFonts(WidgetTester t) async {
  await t.runAsync(() async {
    await (FontLoader('Pretendard')..addFont(
          rootBundle.load('assets/fonts/pretendard/Pretendard-Regular.otf'),
        ))
        .load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
}

Future<void> loadFrames(WidgetTester t) async {
  for (var i = 0; i < 22; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> capture(WidgetTester t, String name) async {
  const dir = String.fromEnvironment('PUBLIC06_CAPTURE');
  if (dir.isEmpty) return;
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
      jsonDecode(File('assets/public06/content.json').readAsStringSync())
          as Map<String, dynamic>;
  data['assets'] = jsonDecode(
    File('assets/public06/asset_manifest.json').readAsStringSync(),
  )['assets'];
  for (final app in [false, true]) {
    test('public06 app=$app final failure and reveal', () {
      final problem = ChoiceProblem.fromJson(
        publicChoiceData(PublicChoiceLesson.six, data, app).problem,
      );
      expect(problem.choices.map((c) => c.id), ['A', 'B', 'C', 'D']);
      final state = ChoiceLessonState(problem);
      addTearDown(state.dispose);
      state.showHint();
      state.showHint();
      state.select('B');
      state.select('A');
      expect(state.validSubmissions, 0);
      for (var attempt = 0; attempt < 4; attempt++) {
        state.select('A');
        expect(state.validSubmissions, attempt);
        expect(state.submit(), true);
        expect(state.submit(), false);
        state.settle();
        if (attempt < 3) state.retry();
      }
      expect(state.phase, ChoicePhase.finalFailure);
      state.reveal();
      expect(state.solutionRevealed, true);
      expect(state.success, false);
    });
  }
  for (final partner in MannerPartner.values) {
    for (final app in [false, true]) {
      final correct = app ? 'C' : 'B';
      testWidgets('public06 ${partner.name} app=$app responsive and flow', (
        t,
      ) async {
        rootBundle.clear();
        t.view.physicalSize = const Size(390, 844);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        await loadCaptureFonts(t);
        await t.pumpWidget(
          MaterialApp(
            theme: ThemeData(fontFamily: 'Pretendard'),
            builder: (context, child) =>
                RepaintBoundary(key: const Key('capture'), child: child!),
            home: app
                ? PublicChoiceLessonScreen(
                    lesson: PublicChoiceLesson.six,
                    partner: partner,
                    application: true,
                  )
                : TransportLessonScreen(
                    categoryId: 'public',
                    partner: partner,
                    index: 5,
                  ),
          ),
        );
        await loadFrames(t);
        expect(find.byKey(const Key('public06-ready')), findsOneWidget);
        expect(
          find.text(app ? '응용 06/20 · 2/2' : '기본 06/20 · 1/2'),
          findsOneWidget,
        );
        expect(
          t
              .widget<LinearProgressIndicator>(
                find.byType(LinearProgressIndicator),
              )
              .value,
          0.3,
        );
        final primary = find.byKey(const Key('public06-primary'));
        expect(t.widget<FilledButton>(primary).onPressed, isNull);
        for (final width in [320.0, 360.0, 390.0, 430.0]) {
          t.view.physicalSize = Size(width, 844);
          await t.pump();
          expect(t.takeException(), isNull);
          expect(
            t
                .getSize(find.byKey(const Key('completed-choice-scene')))
                .aspectRatio,
            closeTo(960 / 520, 0.001),
          );
          if (width == 320 && partner == MannerPartner.dog) {
            await capture(t, '${app ? 'application' : 'basic'}_320_initial');
          }
        }
        t.view.physicalSize = const Size(640, 1688);
        t.view.devicePixelRatio = 2;
        t.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(430, 844);
        t.platformDispatcher.clearTextScaleFactorTestValue();
        await t.pumpAndSettle();
        final sceneImage = t.widget<Image>(
          find.byKey(const Key('completed-choice-scene')),
        );
        expect(sceneImage.fit, BoxFit.contain);
        expect(sceneImage.semanticLabel, contains(app ? '전자담배' : '일반담배'));
        final imagePath = (sceneImage.image as AssetImage).assetName;
        final id = switch (partner) {
          MannerPartner.dog => 'dang',
          MannerPartner.cat => 'nyang',
          MannerPartner.monkey => 'mong',
        };
        expect(
          imagePath,
          endsWith('${app ? 'application' : 'basic'}_${id}_scene.webp'),
        );
        final stage = app ? 'application' : 'basic';
        t.view.physicalSize = const Size(390, 1120);
        await capture(t, '${id}_${stage}_initial');
        final question = data[stage] as Map<String, dynamic>;
        expect(
          find.byWidgetPredicate(
            (w) => w is Text && w.semanticsLabel == question['title'],
          ),
          findsOneWidget,
        );
        expect(find.text(question['situation']), findsOneWidget);
        for (final choice in question['choices']) {
          expect(
            find.byWidgetPredicate(
              (w) => w is Text && w.semanticsLabel == choice['text'],
            ),
            findsOneWidget,
          );
        }
        expect(find.text(question['situation']), findsOneWidget);
        expect(find.byType(MannersHintBubble), findsNothing);
        await t.tap(find.byKey(const Key('completed-choice-scene')));
        await t.pumpAndSettle();
        expect(t.widget<FilledButton>(primary).onPressed, isNull);
        final hint = find.byKey(const Key('public06-hint'));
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
          'A',
          'B',
          'C',
          'D',
        ].where((id) => id != correct).followedBy([correct])) {
          final card = find.byKey(ValueKey('choice-$id'));
          await t.ensureVisible(card);
          await t.pumpAndSettle();
          await t.tap(card);
          await t.pump();
          expect(find.byKey(const Key('common-result-popup')), findsNothing);
          expect(t.widget<FilledButton>(primary).onPressed, isNotNull);
          await t.tap(primary);
          await t.pump(const Duration(milliseconds: 1800));
          await t.pump();
          expect(find.byKey(const Key('common-result-popup')), findsOneWidget);
          if (partner == MannerPartner.dog && (id == 'A' || id == correct)) {
            await capture(
              t,
              '${stage}_${id == correct ? 'correct' : 'wrong'}_popup',
            );
          }
          await t.tap(find.byKey(const Key('common-result-popup')));
          await t.pumpAndSettle();
          expect(find.byKey(const Key('choice-feedback')), findsOneWidget);
          expect(find.text(question['feedback'][id]), findsOneWidget);
          final judgedScene = t.widget<Image>(
            find.byKey(const Key('completed-choice-scene')),
          );
          expect((judgedScene.image as AssetImage).assetName, imagePath);
          if (partner == MannerPartner.dog && (id == 'A' || id == correct)) {
            await capture(t, '${stage}_${id == correct ? 'correct' : 'wrong'}');
          }
          if (id != correct) {
            await t.tap(primary);
            await t.pumpAndSettle();
            expect(t.widget<FilledButton>(primary).onPressed, isNull);
            if (partner == MannerPartner.dog && id == 'A') {
              await capture(t, '${stage}_retry');
            }
          }
        }
        expect(t.widget<FilledButton>(primary).onPressed, isNotNull);
        await t.tap(primary);
        await t.pumpAndSettle();
        expect(find.byKey(const Key('explanation-core')), findsOneWidget);
        expect(
          find.text(
            question['education']['core'].toString().replaceAll('**', ''),
            findRichText: true,
          ),
          findsOneWidget,
        );
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      });
    }
  }

  for (final reveal in [false, true]) {
    testWidgets('public06 full flow and reward reveal=$reveal', (t) async {
      t.view.physicalSize = const Size(390, 1120);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await loadCaptureFonts(t);
      final opened = <Uri>[];
      String? saved;
      var xp = 0;
      final gateway = PreviewTopicCompletion(
        userId: 'public06-flow-$reveal',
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
      addTearDown(() => progress.restart('public-6'));
      progress.restart('public-6');
      final primary = find.byKey(const Key('public06-primary'));

      Future<void> submit(String id) async {
        final choice = find.byKey(ValueKey('choice-$id'));
        await t.ensureVisible(choice);
        await t.pumpAndSettle();
        await t.tap(choice);
        await t.pump();
        await t.tap(primary);
        await t.pump(const Duration(milliseconds: 1800));
        await t.pump();
        await t.tap(find.byKey(const Key('common-result-popup')));
        await t.pumpAndSettle();
      }

      for (var round = 0; round < (reveal ? 1 : 2); round++) {
        rootBundle.clear();
        await t.pumpWidget(
          TopicCompletionBinding(
            gateway: gateway,
            child: MaterialApp(
              key: ValueKey(round),
              theme: ThemeData(fontFamily: 'Pretendard'),
              builder: (context, child) =>
                  RepaintBoundary(key: const Key('capture'), child: child!),
              home: PublicChoiceLessonScreen(
                lesson: PublicChoiceLesson.six,
                partner: MannerPartner.dog,
                openSource: (uri) async {
                  opened.add(uri);
                  return true;
                },
              ),
            ),
          ),
        );
        await loadFrames(t);
        await submit('B');
        await t.tap(primary);
        await t.pumpAndSettle();
        expect(find.byKey(const Key('explanation-core')), findsOneWidget);
        if (!reveal && round == 0) await capture(t, 'basic_explanation');
        final toggle = find.byKey(const Key('explanation-toggle'));
        await t.ensureVisible(toggle);
        await t.pumpAndSettle();
        await t.tap(toggle);
        await t.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('explanation-source-0')),
          findsOneWidget,
        );
        expect(find.text('법률과 매너 구분'), findsOneWidget);
        expect(find.byIcon(Icons.map_outlined), findsOneWidget);
        expect(find.byIcon(Icons.location_on_outlined), findsOneWidget);
        expect(find.byIcon(Icons.support_agent), findsOneWidget);
        await t.ensureVisible(find.text('흡연구역을 확인하는 3가지 방법'));
        await t.pumpAndSettle();
        if (!reveal && round == 0) await capture(t, 'basic_location_methods');
        final basicSources = data['basic']['education']['sources'] as List;
        expect(basicSources, hasLength(5));
        for (var i = 0; i < basicSources.length; i++) {
          final link = find.byKey(ValueKey('explanation-source-$i'));
          await t.ensureVisible(link);
          await t.pumpAndSettle();
          await t.tap(link);
          await t.pumpAndSettle();
          expect(opened.last.toString(), basicSources[i]['url']);
        }
        if (!reveal && round == 0) await capture(t, 'basic_sources');
        expect(xp, round == 0 ? 0 : 20);
        await t.tap(find.text('응용 문제로 이동'));
        await loadFrames(t);
        expect(find.text('응용 06/20 · 2/2'), findsOneWidget);
        final applicationScene = t.widget<Image>(
          find.byKey(const Key('completed-choice-scene')),
        );
        expect(
          (applicationScene.image as AssetImage).assetName,
          endsWith('application_dang_scene.webp'),
        );
        expect(t.widget<FilledButton>(primary).onPressed, isNull);
        if (reveal) {
          for (var i = 0; i < 4; i++) {
            await submit('A');
            await t.tap(primary);
            await t.pumpAndSettle();
          }
        } else {
          await submit('C');
        }
        await t.tap(primary);
        await t.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('explanation-source-0')),
          findsOneWidget,
        );
        expect(find.text('친구에게 이렇게 말해 보세요.'), findsOneWidget);
        if (!reveal && round == 0) await capture(t, 'application_explanation');
        final sources = data['application']['education']['sources'] as List;
        expect(sources, hasLength(1));
        for (var i = 0; i < sources.length; i++) {
          final link = find.byKey(ValueKey('explanation-source-$i'));
          await t.ensureVisible(link);
          await t.pumpAndSettle();
          await t.tap(link);
          await t.pumpAndSettle();
          expect(opened.last.toString(), sources[i]['url']);
        }
        if (!reveal && round == 0) await capture(t, 'application_sources');
        expect(find.byType(TopicCompletionScreen), findsNothing);
        await t.tap(find.text('학습 완료'));
        await loadFrames(t);
        await t.pump(const Duration(seconds: 4));
        await t.pumpAndSettle();
        expect(find.byType(TopicCompletionScreen), findsOneWidget);
        expect(xp, reveal ? 0 : 20);
        expect(saved, contains('public_06'));
        final record = progress.session('public-6');
        expect(record.phase, 'complete');
        expect(record.hasFailed, reveal);
        final xpLabel = t.widget<Text>(find.byKey(const Key('completion-xp')));
        final expectedAward = reveal || round > 0 ? 0 : 20;
        expect(xpLabel.data, contains('$expectedAward XP'));
        await capture(t, reveal ? 'completion_revealed' : 'completion_$round');
        expect(t.takeException(), isNull);
      }
    });
  }
}
