import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mannerfit/screens/digital_choice_lesson_screen.dart';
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
  const dir = String.fromEnvironment('DIGITAL06_CAPTURE');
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
      jsonDecode(File('assets/digital06/content.json').readAsStringSync())
          as Map<String, dynamic>;
  const lesson = DigitalChoiceLesson.six;
  data['assetMapping'] = jsonDecode(
    File('assets/digital06/asset_mapping.json').readAsStringSync(),
  )['assets'];
  for (final app in [false, true]) {
    test('digital06 app=$app final failure and reveal', () {
      final problem = ChoiceProblem.fromJson(
        digitalChoiceData(lesson, data, app).problem,
      );
      expect(problem.choices.map((c) => c.id), ['1', '2', '3', '4']);
      final state = ChoiceLessonState(problem);
      addTearDown(state.dispose);
      state.showHint();
      state.showHint();
      state.select('2');
      state.select('1');
      expect(state.validSubmissions, 0);
      for (var attempt = 0; attempt < 4; attempt++) {
        state.select('1');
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
      final correct = app ? '4' : '2';
      testWidgets('digital06 ${partner.name} app=$app responsive and flow', (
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
                ? DigitalChoiceLessonScreen(
                    lesson: lesson,
                    partner: partner,
                    application: true,
                  )
                : TransportLessonScreen(
                    categoryId: 'digital',
                    partner: partner,
                    index: 5,
                  ),
          ),
        );
        await loadFrames(t);
        expect(find.byKey(const Key('digital06-ready')), findsOneWidget);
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
        final primary = find.byKey(const Key('digital06-primary'));
        expect(t.widget<FilledButton>(primary).onPressed, isNull);
        for (final width in [320.0, 360.0, 390.0]) {
          t.view.physicalSize = Size(width, 844);
          await t.pump();
          expect(t.takeException(), isNull);
          expect(
            t
                .getSize(find.byKey(const Key('completed-choice-scene')))
                .aspectRatio,
            closeTo(976 / 542, 0.001),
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
        final id = switch (partner) {
          MannerPartner.dog => 'dangdang',
          MannerPartner.cat => 'nyangnyang',
          MannerPartner.monkey => 'mongmong',
        };
        expect(
          imagePath,
          endsWith('${app ? 'application' : 'basic'}_06_${id}_scene.webp'),
        );
        final stage = app ? 'application' : 'basic';
        t.view.physicalSize = const Size(390, 1120);
        await capture(t, '${id}_${stage}_initial');
        final question = data[stage] as Map<String, dynamic>;
        expect(find.text(question['situation']), findsOneWidget);
        expect(find.byType(MannersHintBubble), findsNothing);
        await t.tap(find.byKey(const Key('completed-choice-scene')));
        await t.pumpAndSettle();
        expect(t.widget<FilledButton>(primary).onPressed, isNull);
        final hint = find.byKey(const Key('digital06-hint'));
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
          expect(t.widget<FilledButton>(primary).onPressed, isNotNull);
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
          expect(find.text(question['feedback'][id]), findsOneWidget);
          if (partner == MannerPartner.dog && (id == '1' || id == correct)) {
            await capture(t, '${stage}_${id == correct ? 'correct' : 'wrong'}');
          }
          if (id != correct) {
            await t.tap(primary);
            await t.pumpAndSettle();
            expect(t.widget<FilledButton>(primary).onPressed, isNull);
            if (partner == MannerPartner.dog && id == '1') {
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
    testWidgets('digital06 full flow and reward reveal=$reveal', (t) async {
      t.view.physicalSize = const Size(390, 1120);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await loadCaptureFonts(t);
      final opened = <Uri>[];
      String? saved;
      var xp = 0;
      final gateway = PreviewTopicCompletion(
        userId: 'digital06-flow-$reveal',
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
      addTearDown(() => progress.restart('digital-6'));
      progress.restart('digital-6');
      final primary = find.byKey(const Key('digital06-primary'));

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
              home: DigitalChoiceLessonScreen(
                lesson: lesson,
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
        await submit('2');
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
        expect(
          find.byKey(const ValueKey('explanation-source-1')),
          findsOneWidget,
        );
        final basicExample = find.byKey(const Key('explanation-practice'));
        expect(t.widget<Text>(basicExample).data, contains('오후 6시 15분'));
        await t.ensureVisible(basicExample);
        await t.pumpAndSettle();
        if (!reveal && round == 0) await capture(t, 'basic_message_example');
        final basicLink = find.byKey(const ValueKey('explanation-source-0'));
        await t.ensureVisible(basicLink);
        await t.pumpAndSettle();
        await t.tap(basicLink);
        await t.pumpAndSettle();
        expect(
          opened.last.toString(),
          'https://cs.kr.karrotmarket.com/wv/faqs/27?type=karrot',
        );
        if (!reveal && round == 0) await capture(t, 'basic_sources');
        final policy = find.byKey(const ValueKey('explanation-source-1'));
        await t.ensureVisible(policy);
        await t.pumpAndSettle();
        await t.tap(policy);
        await t.pumpAndSettle();
        expect(
          opened.last.toString(),
          data['basic']['education']['sources'][1]['url'],
        );
        expect(xp, round == 0 ? 0 : 20);
        await t.tap(find.text('응용 문제로 이동'));
        await loadFrames(t);
        expect(find.text('응용 06/20 · 2/2'), findsOneWidget);
        expect(t.widget<FilledButton>(primary).onPressed, isNull);
        if (reveal) {
          for (var i = 0; i < 4; i++) {
            await submit('1');
            await t.tap(primary);
            await t.pumpAndSettle();
          }
        } else {
          await submit('4');
        }
        await t.tap(primary);
        await t.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('explanation-source-0')),
          findsOneWidget,
        );
        final appExample = find.text('실제로 사용할 수 있는 메시지');
        expect(appExample, findsOneWidget);
        expect(
          find.textContaining('이 상태로도 구매하실 의향이 있으실까요?', findRichText: true),
          findsOneWidget,
        );
        if (!reveal && round == 0) await capture(t, 'application_explanation');
        await t.ensureVisible(appExample);
        await t.pumpAndSettle();
        if (!reveal && round == 0) {
          await capture(t, 'application_message_example');
        }
        final appLink = find.byKey(const ValueKey('explanation-source-0'));
        await t.ensureVisible(appLink);
        await t.pumpAndSettle();
        await t.tap(appLink);
        await t.pumpAndSettle();
        expect(
          opened.last.toString(),
          'https://www.easylaw.go.kr/CSA/template/hwp/csm/2850/2-1-1-2/parsed/content.view.html?v=20261127',
        );
        if (!reveal && round == 0) await capture(t, 'application_sources');
        expect(find.byType(TopicCompletionScreen), findsNothing);
        await t.tap(find.text('학습 완료'));
        await loadFrames(t);
        await t.pump(const Duration(seconds: 4));
        await t.pumpAndSettle();
        expect(find.byType(TopicCompletionScreen), findsOneWidget);
        expect(xp, reveal ? 0 : 20);
        expect(saved, contains('digital_06'));
        final record = progress.session('digital-6');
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
