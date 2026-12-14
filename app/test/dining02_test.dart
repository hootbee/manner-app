import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mannerfit/screens/dining02_screen.dart';
import 'package:mannerfit/screens/choice_lesson_state.dart';
import 'package:mannerfit/screens/sequence_lesson_state.dart';
import 'package:mannerfit/screens/partner_selection_screen.dart';
import 'package:mannerfit/screens/transport_progress.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Future<Dining02Data> load() {
    rootBundle.clear();
    return loadDining02();
  }

  test(
    'choice B only, four submissions, hints do not consume attempts',
    () async {
      final d = await load();
      final p = ChoiceProblem.fromJson(dining02Choice(d).problem);
      for (final id in ['A', 'B', 'C']) {
        final s = ChoiceLessonState(p);
        expect(s.canSubmit, false);
        s.select(id);
        expect(s.validSubmissions, 0);
        expect(s.submit(), true);
        expect(s.success, id == 'B');
        expect(s.feedback, isNotEmpty);
      }
      final s = ChoiceLessonState(p);
      for (var i = 0; i < 4; i++) {
        s.select('A');
        s.submit();
        s.settle();
        if (i < 3) {
          s.retry();
          expect(s.selectedId, isNull);
        }
      }
      expect(s.canSubmit, false);
      s.reveal();
      expect(s.solutionRevealed, true);
    },
  );
  test('sequence identity, change gating and retry retain order', () async {
    final q = dining02Sequence(await load(), MannerPartner.cat);
    final s = SequenceLessonState(q);
    expect(s.order, ['C', 'B', 'A']);
    expect(s.canSubmit, false);
    s.reorder(0, 0);
    expect(s.canSubmit, false);
    s.reorder(0, 2);
    s.reorder(1, 0);
    expect(s.canSubmit, false);
    for (var i = 0; i < 4; i++) {
      s.reorder(0, 2);
      expect(s.canSubmit, true);
      expect(s.validSubmissions, i);
      final before = List.of(s.order);
      s.submit();
      s.settle();
      if (i < 3) {
        s.retry();
        expect(s.order, before);
        expect(s.canSubmit, false);
      }
    }
    s.reveal();
    expect(s.order, ['A', 'B', 'C']);
    expect(s.solutionRevealed, true);
    expect(s.success, false);
  });
  test('all six orders: exact ABC acceptance', () async {
    final q = dining02Sequence(await load(), MannerPartner.dog);
    for (final order in [
      ['A', 'B', 'C'],
      ['A', 'C', 'B'],
      ['B', 'A', 'C'],
      ['B', 'C', 'A'],
      ['C', 'A', 'B'],
      ['C', 'B', 'A'],
    ]) {
      final s = SequenceLessonState(q);
      for (var i = 0; i < 3; i++) {
        final old = s.order.indexOf(order[i]);
        if (old != i) s.reorder(old, old < i ? i + 1 : i);
      }
      if (order.join() == 'CBA') {
        expect(s.canSubmit, false);
        continue;
      }
      expect(s.submit(), true);
      expect(s.success, order.join() == 'ABC');
    }
  });
  for (final p in MannerPartner.values) {
    for (final app in [false, true]) {
      testWidgets('dining02 ${p.name} app=$app responsive', (t) async {
        rootBundle.clear();
        t.view.physicalSize = const Size(390, 844);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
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
        TransportProgress.instance.session('dining-2').phase = 'complete';
        await t.pumpWidget(
          MaterialApp(
            theme: ThemeData(
              fontFamily: 'Pretendard',
              colorScheme: ColorScheme.fromSeed(
                seedColor: const Color(0xFF191D1A),
              ),
            ),
            home: RepaintBoundary(
              key: const Key('capture'),
              child: Dining02Screen(partner: p, application: app),
            ),
          ),
        );
        for (var i = 0; i < 25; i++) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          await t.pump(const Duration(milliseconds: 100));
        }
        expect(
          find.byKey(Key(app ? 'sequence-ready' : 'dining02-ready')),
          findsOneWidget,
        );
        for (final w in [320.0, 360.0, 390.0]) {
          t.view.physicalSize = Size(w, 844);
          await t.pump(const Duration(milliseconds: 100));
          expect(t.takeException(), isNull);
        }
        const dir = String.fromEnvironment('DINING02_CAPTURE');
        if (dir.isNotEmpty) {
          final boundary = t.renderObject<RenderRepaintBoundary>(
            find.byKey(const Key('capture')),
          );
          await t.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: 2);
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            await Directory(dir).create(recursive: true);
            await File(
              '$dir/${p.name}_${app ? 'application' : 'basic'}.png',
            ).writeAsBytes(png!.buffer.asUint8List());
            image.dispose();
          });
        }
        if (!app) {
          for (final id in ['A', 'C', 'B']) {
            final choice = find.byKey(ValueKey('choice-$id'));
            await t.ensureVisible(choice);
            await t.pump();
            await t.tap(choice);
            await t.pump();
            await t.tap(find.byKey(const Key('dining02-primary')));
            await t.pump(const Duration(milliseconds: 1800));
            await t.pump();
            expect(
              find.byKey(const Key('common-result-popup')),
              findsOneWidget,
            );
            expect(t.takeException(), isNull);
            await t.tap(find.byKey(const Key('common-result-popup')));
            await t.pumpAndSettle();
            expect(find.byKey(const Key('choice-feedback')), findsOneWidget);
            if (id != 'B') {
              await t.tap(find.byKey(const Key('dining02-primary')));
              await t.pump();
            }
          }
          await t.tap(find.byKey(const Key('dining02-primary')));
          await t.pumpAndSettle();
          expect(find.byKey(const Key('explanation-core')), findsOneWidget);
          expect(t.takeException(), isNull);
        }
        await t.pumpWidget(const SizedBox());
      });
    }
  }
}
