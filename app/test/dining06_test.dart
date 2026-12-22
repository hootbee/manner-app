import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mannerfit/screens/dining06_screen.dart';
import 'package:mannerfit/screens/choice_lesson_state.dart';
import 'package:mannerfit/screens/choice_lesson_screen.dart';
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
  const dir = String.fromEnvironment('DINING06_CAPTURE');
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
      jsonDecode(File('assets/dining06/content.json').readAsStringSync())
          as Map<String, dynamic>;
  data['stateMapping'] = jsonDecode(
    File('assets/dining06/state_mapping.json').readAsStringSync(),
  );
  testWidgets(
    'last-scene timer cancels on exit and each submission plays one sound',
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
            assetRoot: dining06Root,
            keyPrefix: 'sequence-check',
            application: true,
            enhancedFeedback: true,
            dataLoader: () async =>
                dining06Choice(data, true, MannerPartner.dog),
            playSound: (_) async {
              sounds++;
            },
          ),
        ),
      );
      await loadFrames(t);
      final card = find.byKey(const ValueKey('choice-C'));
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
      await t.pump(const Duration(milliseconds: 2500));
      await t.pump(const Duration(milliseconds: 1000));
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
      await t.pump(const Duration(milliseconds: 2500));
      expect(sounds, 2);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 5));
      expect(t.takeException(), isNull);
      expect(sounds, 2);
    },
  );
  for (final app in [false, true]) {
    test('dining06 app=$app final failure and reveal', () {
      final problem = ChoiceProblem.fromJson(
        dining06Choice(data, app, MannerPartner.dog).problem,
      );
      expect(
        problem.choices.map((c) => c.id),
        app ? ['A', 'B', 'C', 'D'] : ['A', 'B', 'C'],
      );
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
      testWidgets('dining06 ${partner.name} app=$app responsive and flow', (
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
                ? Dining06Screen(partner: partner, application: true)
                : TransportLessonScreen(
                    categoryId: 'dining',
                    partner: partner,
                    index: 5,
                  ),
          ),
        );
        await loadFrames(t);
        expect(find.byKey(const Key('dining06-ready')), findsOneWidget);
        expect(
          find.text(app ? '응용 06/20 · 2/2' : '기본 06/20 · 1/2'),
          findsOneWidget,
        );
        final primary = find.byKey(const Key('dining06-primary'));
        expect(t.widget<FilledButton>(primary).onPressed, isNull);
        for (final width in [320.0, 360.0, 390.0]) {
          t.view.physicalSize = Size(width, 844);
          await t.pump();
          expect(t.takeException(), isNull);
          expect(
            t
                .getSize(find.byKey(const Key('completed-choice-scene')))
                .aspectRatio,
            closeTo(900 / (app ? 477 : 490), 0.001),
          );
          if (width == 320 && partner == MannerPartner.dog) {
            await capture(t, '${app ? 'application' : 'basic'}_320_initial');
          }
        }
        final sceneImage = t.widget<Image>(
          find.byKey(const Key('completed-choice-scene')),
        );
        expect(sceneImage.fit, BoxFit.contain);
        expect(sceneImage.semanticLabel, isNotEmpty);
        final imagePath = (sceneImage.image as AssetImage).assetName;
        final character = switch (partner) {
          MannerPartner.dog => 'dang',
          MannerPartner.cat => 'nyang',
          MannerPartner.monkey => 'mong',
        };
        expect(
          imagePath,
          endsWith(
            '${app ? 'application' : 'basic'}_06_${character}_initial.webp',
          ),
        );
        final stage = app ? 'application' : 'basic';
        t.view.physicalSize = const Size(390, 1120);
        await capture(t, '${character}_${stage}_initial');
        final question = data[stage] as Map<String, dynamic>;
        expect(
          find.text(
            (question['situation'] as String).replaceAll(
              '{characterName}',
              partner.name,
            ),
          ),
          findsOneWidget,
        );
        expect(find.byType(MannersHintBubble), findsNothing);
        await t.tap(find.byKey(const Key('completed-choice-scene')));
        await t.pumpAndSettle();
        expect(t.widget<FilledButton>(primary).onPressed, isNull);
        final hint = find.byKey(const Key('dining06-hint'));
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
          if (app) 'D',
        ].where((id) => id != correct).followedBy([correct])) {
          final card = find.byKey(ValueKey('choice-$id'));
          await t.ensureVisible(card);
          await t.pumpAndSettle();
          await t.tap(card);
          await t.pump();
          expect(find.byKey(const Key('common-result-popup')), findsNothing);
          expect(t.widget<FilledButton>(primary).onPressed, isNotNull);
          await t.tap(primary);
          await t.pump();
          final scene = find.byKey(const Key('completed-choice-scene'));
          String scenePath() =>
              (t.widget<Image>(scene).image as AssetImage).assetName;
          final initialSize = t.getSize(scene);
          if (id == correct && app) {
            expect(scenePath(), endsWith('_correct_01.webp'));
            expect(find.text('다음'), findsOneWidget);
            expect(t.widget<FilledButton>(primary).onPressed, isNull);
            final chosen = t.widget<InkWell>(card);
            expect(chosen.onTap, isNull);
            await capture(t, '${character}_application_correct_01');
            await t.pump(const Duration(milliseconds: 2499));
            expect(scenePath(), endsWith('_correct_01.webp'));
            expect(find.byKey(const Key('common-result-popup')), findsNothing);
            await t.pump(const Duration(milliseconds: 1));
            expect(scenePath(), endsWith('_correct_02.webp'));
            expect(t.getSize(scene), initialSize);
            expect(t.widget<FilledButton>(primary).onPressed, isNull);
            await capture(t, '${character}_application_correct_02_waiting');
            await t.pump(const Duration(milliseconds: 999));
            expect(find.byKey(const Key('common-result-popup')), findsNothing);
            await t.pump(const Duration(milliseconds: 1));
          } else {
            expect(
              scenePath(),
              id == correct ? endsWith('_correct.webp') : imagePath,
            );
            await t.pump(const Duration(milliseconds: 1800));
          }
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
          if (partner == MannerPartner.dog && (id == 'A' || id == correct)) {
            await capture(t, '${stage}_${id == correct ? 'correct' : 'wrong'}');
          }
          if (id != correct) {
            await t.tap(primary);
            await t.pumpAndSettle();
            expect(t.widget<FilledButton>(primary).onPressed, isNull);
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
    testWidgets('dining06 full flow and reward reveal=$reveal', (t) async {
      t.view.physicalSize = const Size(390, 1120);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await loadCaptureFonts(t);
      String? saved;
      var xp = 0;
      final gateway = PreviewTopicCompletion(
        userId: 'dining06-flow-$reveal',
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
      addTearDown(() => progress.restart('dining-6'));
      progress.restart('dining-6');
      final primary = find.byKey(const Key('dining06-primary'));

      Future<void> submit(String id) async {
        final choice = find.byKey(ValueKey('choice-$id'));
        await t.ensureVisible(choice);
        await t.pumpAndSettle();
        await t.tap(choice);
        await t.pump();
        await t.tap(primary);
        await t.pump(const Duration(milliseconds: 2500));
        await t.pump(const Duration(milliseconds: 1000));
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
              home: const Dining06Screen(partner: MannerPartner.dog),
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
        final basicLink = find.byKey(const ValueKey('explanation-source-0'));
        await t.ensureVisible(basicLink);
        await t.pumpAndSettle();
        if (!reveal && round == 0) await capture(t, 'basic_sources');
        expect(xp, round == 0 ? 0 : 20);
        await t.tap(find.text('응용 문제로 이동'));
        await loadFrames(t);
        expect(find.text('응용 06/20 · 2/2'), findsOneWidget);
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
        expect(
          find.byKey(const ValueKey('explanation-source-1')),
          findsOneWidget,
        );
        if (!reveal && round == 0) await capture(t, 'application_explanation');
        final appLink = find.byKey(const ValueKey('explanation-source-1'));
        await t.ensureVisible(appLink);
        await t.pumpAndSettle();
        if (!reveal && round == 0) await capture(t, 'application_sources');
        expect(find.byType(TopicCompletionScreen), findsNothing);
        await t.tap(find.text('학습 완료'));
        await loadFrames(t);
        await t.pump(const Duration(seconds: 4));
        await t.pumpAndSettle();
        expect(find.byType(TopicCompletionScreen), findsOneWidget);
        expect(xp, reveal ? 0 : 20);
        expect(saved, contains('dining_06'));
        final record = progress.session('dining-6');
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
