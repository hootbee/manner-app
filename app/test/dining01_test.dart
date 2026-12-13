import 'package:mannerfit/fake/preview_topic_completion.dart';
import 'package:mannerfit/screens/topic_completion.dart';
import 'package:flutter/services.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mannerfit/screens/dining01_state.dart';
import 'package:mannerfit/screens/dining01_screen.dart';
import 'package:mannerfit/screens/partner_selection_screen.dart';
import 'package:mannerfit/screens/transport_progress.dart';

void main() {
  Map<String, dynamic> spec(bool app) => jsonDecode(
    File(
      'assets/dining01/${app ? '02_application/spec/application' : '01_basic/spec/basic'}_drag_zones.json',
    ).readAsStringSync(),
  );
  Offset target(Map<String, dynamic> i) => Offset(
    (i['final_placement']['center_px'][0] as num).toDouble(),
    (i['final_placement']['center_px'][1] as num).toDouble(),
  );
  for (final app in [false, true]) {
    test('JSON geometry, lock, invalid and shared cutlery: app=$app', () {
      final state = DiningRound(spec(app));
      for (final i in state.items) {
        final id = i['asset_id'] as String;
        expect(state.drop(id, const Offset(-10, -10)), DiningDrop.invalid);
        expect(state.attempted.contains(id), isFalse);
        final p = i['correct_region']['px'];
        expect(
          state.drop(
            id,
            Offset(
              ((p[0] + p[2]) / 2).toDouble(),
              ((p[1] + p[3]) / 2).toDouble(),
            ),
          ),
          DiningDrop.correct,
        );
        expect(state.drop(id, target(i)), DiningDrop.ignored);
      }
      expect(state.success, isTrue);
    });
    test('independent immediate retry and four attempt limit app=$app', () {
      final state = DiningRound(spec(app));
      final i = state.items.first;
      final id = i['asset_id'];
      for (var n = 1; n <= 3; n++) {
        expect(state.drop(id, const Offset(450, 560)), DiningDrop.wrong);
        expect(state.attempts[id], n);
        expect(state.enabled(id), isTrue);
        expect(state.drop(id, const Offset(-1, -1)), DiningDrop.invalid);
        expect(state.attempts[id], n);
      }
      expect(state.drop(id, target(i)), DiningDrop.correct);
      expect(state.enabled(id), isFalse);
      final other = DiningRound(spec(app));
      for (var n = 0; n < 4; n++) {
        other.drop(id, const Offset(450, 560));
      }
      expect(other.failed, isTrue);
      expect(other.enabled(other.items.last['asset_id']), isFalse);
      other.reveal();
      expect(other.revealed, isTrue);
      expect(other.success, isFalse);
    });
  }
  test('dining set rewards are idempotent and reveal grants zero', () async {
    final config = TopicRewardConfig.fromJson(
      jsonDecode(
        File(
          'assets/application05/content/reward_policy.json',
        ).readAsStringSync(),
      ),
    );
    for (final reveal in [false, true]) {
      String? ledger;
      var total = 0;
      PreviewTopicCompletion gateway() => PreviewTopicCompletion(
        userId: 'dining-test',
        read: () async => ledger,
        write: (v) async {
          ledger = v;
        },
        applyTotal: (v) => total = v,
        profile: () => CompletionProfile(
          totalXp: total,
          level: 1 + total ~/ 100,
          levelXp: total % 100,
          levelMax: 100,
        ),
      );
      final outcome = TopicSetOutcome(
        topicId: 'dining_01',
        basic: LearningEnd.directCorrect,
        application: reveal
            ? LearningEnd.answerRevealed
            : LearningEnd.directCorrect,
      );
      final receipts = await Future.wait([
        gateway().complete(outcome, config),
        gateway().complete(outcome, config),
      ]);
      expect(
        receipts.map((r) => r.awarded).fold<int>(0, (a, b) => a + b),
        reveal ? 0 : config.direct,
      );
      expect((await gateway().complete(outcome, config)).awarded, 0);
    }
  });
  test('first success can recover a zero-XP dining reveal once', () async {
    String? raw;
    var total = 0;
    final config = TopicRewardConfig.fromJson({
      'rewards': {'FIRST_DIRECT': 20, 'FIRST_ANSWER_REVEAL': 0},
      'allow_success_after_reveal': true,
    });
    final gateway = PreviewTopicCompletion(
      userId: 'recovery',
      read: () async => raw,
      write: (v) async {
        raw = v;
      },
      applyTotal: (v) => total = v,
      profile: () => CompletionProfile(
        totalXp: total,
        level: 1,
        levelXp: total,
        levelMax: 100,
      ),
    );
    const failed = TopicSetOutcome(
      topicId: 'dining_01',
      basic: LearningEnd.answerRevealed,
      application: LearningEnd.directCorrect,
    );
    const success = TopicSetOutcome(
      topicId: 'dining_01',
      basic: LearningEnd.directCorrect,
      application: LearningEnd.directCorrect,
    );
    expect((await gateway.complete(failed, config)).awarded, 0);
    final receipts = await Future.wait([
      gateway.complete(success, config),
      gateway.complete(success, config),
    ]);
    expect(receipts.map((r) => r.awarded).reduce((a, b) => a + b), 20);
    expect((await gateway.complete(success, config)).awarded, 0);
  });
  for (final partner in MannerPartner.values) {
    for (final app in [false, true]) {
      testWidgets('scene and responsive drag ${partner.name} app=$app', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        rootBundle.clear();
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
        TransportProgress.instance.sessions.clear();
        final record = TransportProgress.instance.session('dining-1');
        record.phase = 'complete';
        record.placements = {'01_basic_placed': 'rice_bowl'};

        await tester.pumpWidget(
          Center(
            child: SizedBox(
              width: 390,
              child: MaterialApp(
                theme: ThemeData(
                  fontFamily: 'Pretendard',
                  colorScheme: ColorScheme.fromSeed(
                    seedColor: const Color(0xFF191D1A),
                  ),
                ),
                home: RepaintBoundary(
                  key: const Key('capture'),
                  child: Dining01Screen(
                    partner: partner,
                    startWithApplication: app,
                  ),
                ),
              ),
            ),
          ),
        );
        for (var k = 0; k < 20; k++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump();
        }
        expect(find.textContaining('배치 완료 0/'), findsOneWidget);
        for (final width in [320.0, 360.0, 390.0]) {
          tester.view.physicalSize = Size(width, 844);
          await tester.pump();
          expect(tester.takeException(), isNull);
        }
        final dir = const String.fromEnvironment('DINING_CAPTURE');
        if (dir.isNotEmpty) {
          final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(const Key('capture')),
          );
          await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: 2);
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            await Directory(dir).create(recursive: true);
            await File(
              '$dir/${partner.name}_${app ? 'application' : 'basic'}.png',
            ).writeAsBytes(png!.buffer.asUint8List());
            image.dispose();
          });
        }
        tester.view.physicalSize = const Size(1000, 844);
        await tester.pump();
        final first = spec(app)['items'][0];
        final card = find.byKey(ValueKey(first['asset_id']));
        await tester.ensureVisible(card);
        await tester.pump();
        final scene = find.byWidgetPredicate(
          (w) =>
              w is Image &&
              w.image is AssetImage &&
              (w.image as AssetImage).assetName.endsWith('_scene.webp'),
        );
        final rect = tester.getRect(scene);
        final goal = rect.topLeft + target(first) * (rect.width / 906);
        final gesture = await tester.startGesture(tester.getCenter(card));
        await gesture.moveTo(goal);
        await gesture.up();
        await tester.pump(const Duration(milliseconds: 900));
        await tester.pump();
        expect(find.textContaining('배치 완료 1/'), findsOneWidget);
        if (find
            .byKey(const Key('common-result-popup'))
            .evaluate()
            .isNotEmpty) {
          await tester.tap(find.byKey(const Key('common-result-popup')));
          await tester.pump();
        }
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
