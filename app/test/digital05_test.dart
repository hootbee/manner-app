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
  const dir = String.fromEnvironment('DIGITAL05_CAPTURE');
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
      jsonDecode(File('assets/digital05/content.json').readAsStringSync())
          as Map<String, dynamic>;
  const lesson = DigitalChoiceLesson.five;
  data['assetMapping'] = jsonDecode(
    File('assets/digital05/asset_mapping.json').readAsStringSync(),
  )['assets'];
  for (final app in [false, true]) {
    test('digital05 app=$app final failure and reveal', () {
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
  final diagram = find.byKey(const Key('explanation-context-diagram'));
  for (final partner in MannerPartner.values) {
    for (final app in [false, true]) {
      final correct = app ? '4' : '3';
      testWidgets('digital05 ${partner.name} app=$app responsive and flow', (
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
                    index: 4,
                  ),
          ),
        );
        await loadFrames(t);
        expect(find.byKey(const Key('digital05-ready')), findsOneWidget);
        expect(
          find.text(app ? '응용 05/20 · 2/2' : '기본 05/20 · 1/2'),
          findsOneWidget,
        );
        final primary = find.byKey(const Key('digital05-primary'));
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
          endsWith('${app ? 'application' : 'basic'}_05_${id}_scene.webp'),
        );
        final stage = app ? 'application' : 'basic';
        t.view.physicalSize = const Size(390, 1120);
        await capture(t, '${id}_${stage}_initial');
        final question = data[stage] as Map<String, dynamic>;
        expect(find.text(question['situation']), findsOneWidget);
        expect(find.byType(MannersHintBubble), findsNothing);
        expect(diagram, findsNothing);
        await t.tap(find.byKey(const Key('completed-choice-scene')));
        await t.pumpAndSettle();
        expect(t.widget<FilledButton>(primary).onPressed, isNull);
        final hint = find.byKey(const Key('digital05-hint'));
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
        expect(diagram, app ? findsOneWidget : findsNothing);
        if (app) {
          final image = t.widget<Image>(diagram);
          expect(
            (image.image as AssetImage).assetName,
            'assets/digital05/assets/explanation/application_05_context_diagram.webp',
          );
          expect(image.fit, BoxFit.contain);
          final ordered = [
            find.byKey(const Key('explanation-core')),
            diagram,
            find.text('확인된 사실'),
            find.text('확인되지 않은 정보'),
            find.text('핵심 교육 해설'),
            find.byKey(const Key('explanation-learning')),
            find.byKey(const ValueKey('explanation-source-0')),
          ].map((finder) => t.getTopLeft(finder).dy).toList();
          expect(ordered, ordered.toList()..sort());
          for (final (width, dpr) in [
            (390.0, 1.0),
            (360.0, 2.0),
            (320.0, 2.0),
          ]) {
            t.view.devicePixelRatio = dpr;
            t.view.physicalSize = Size(width * dpr, 740 * dpr);
            await t.pumpAndSettle();
            expect(t.getSize(diagram).aspectRatio, closeTo(976 / 440, 0.001));
            expect(t.takeException(), isNull);
          }
          await t.ensureVisible(diagram);
          await loadFrames(t);
          await t.tap(diagram);
          await t.pumpAndSettle();
          expect(diagram, findsOneWidget);
          if (partner == MannerPartner.dog) {
            await capture(t, 'application_diagram_320');
          }
        }
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      });
    }
  }

  for (final reveal in [false, true]) {
    testWidgets('digital05 full flow and reward reveal=$reveal', (t) async {
      t.view.physicalSize = const Size(390, 1120);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await loadCaptureFonts(t);
      final opened = <Uri>[];
      String? saved;
      var xp = 0;
      final gateway = PreviewTopicCompletion(
        userId: 'digital05-flow-$reveal',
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
      addTearDown(() => progress.restart('digital-5'));
      progress.restart('digital-5');
      final primary = find.byKey(const Key('digital05-primary'));

      Future<void> checkLinks(String stage) async {
        final sources = data[stage]['education']['sources'] as List;
        for (var i = 0; i < sources.length; i++) {
          final card = find.byKey(ValueKey('explanation-source-$i'));
          await t.ensureVisible(card);
          await t.pumpAndSettle();
          await t.tap(card);
          await t.pumpAndSettle();
          expect(opened.last.toString(), sources[i]['url']);
        }
      }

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
        await submit('3');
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
        expect(
          find.textContaining('밴드왜건 효과', findRichText: true),
          findsOneWidget,
        );
        expect(find.textContaining('확증편향', findRichText: true), findsOneWidget);
        final reason = find.text('왜 우리는 여론에 쉽게 휩쓸릴까요?');
        await t.ensureVisible(reason);
        await t.pumpAndSettle();
        if (!reveal && round == 0) {
          await capture(t, 'basic_explanation_reasons');
        }
        await checkLinks('basic');
        if (!reveal && round == 0) await capture(t, 'basic_sources');
        expect(xp, round == 0 ? 0 : 20);
        await t.tap(find.text('응용 문제로 이동'));
        await loadFrames(t);
        expect(find.text('응용 05/20 · 2/2'), findsOneWidget);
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
        expect(
          find.byKey(const ValueKey('explanation-source-1')),
          findsOneWidget,
        );
        if (!reveal && round == 0) await capture(t, 'application_explanation');
        expect(diagram, findsOneWidget);
        await checkLinks('application');
        if (!reveal && round == 0) await capture(t, 'application_sources');
        expect(find.byType(TopicCompletionScreen), findsNothing);
        await t.tap(find.text('학습 완료'));
        await loadFrames(t);
        await t.pump(const Duration(seconds: 4));
        await t.pumpAndSettle();
        expect(find.byType(TopicCompletionScreen), findsOneWidget);
        expect(xp, reveal ? 0 : 20);
        expect(saved, contains('digital_05'));
        final record = progress.session('digital-5');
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
