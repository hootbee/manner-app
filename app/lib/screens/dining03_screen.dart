import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dining03_state.dart';
import 'choice_lesson_screen.dart';
import 'lesson_explanation_screen.dart';
import 'lesson_explanation_content.dart';
import 'manners_learning_header.dart';
import 'manners_lesson_progress.dart';
import 'common_result_popup.dart';
import 'result_feedback_overlay.dart';
import 'partner_selection_screen.dart';
import 'topic_completion.dart';
import 'topic_completion_screen.dart';
import 'transport_progress.dart';
import 'manners_hint_bubble.dart';

const dining03Root = 'assets/dining03/';
Future<Map<String, dynamic>> dining03Json(String file) async =>
    jsonDecode(await rootBundle.loadString('$dining03Root$file'))
        as Map<String, dynamic>;

Map<String, dynamic> dining03Explanation(
  Map<String, dynamic> education,
  bool app,
) {
  final content = education[app ? 'application' : 'basic'] as Map;
  return {
    ...content,
    'sources': [
      for (final id in content['sourceIds'])
        {
          'title': education['sources'][id]['title'],
          'agency': education['sources'][id]['organization'],
          'date': education['sources'][id]['date'] ?? '발행 연도 미확인',
          'url': education['sources'][id]['url'],
          'body': education['sources'][id]['evidenceSummary'],
          'kind': education['sources'][id]['sourceType'],
        },
    ],
  };
}

class Dining03Screen extends StatefulWidget {
  const Dining03Screen({
    super.key,
    required this.partner,
    this.application = false,
    this.basicOutcome,
  });
  final MannerPartner partner;
  final bool application;
  final LearningEnd? basicOutcome;
  @override
  State<Dining03Screen> createState() => _Dining03ScreenState();
}

class _Dining03ScreenState extends State<Dining03Screen> {
  late Future<void> data = load();
  late Map<String, dynamic> spec, mapping, zones, education;
  int hint = 0;
  late Dining03Action state;
  String scene = 'initial';
  String? dragging;
  Offset origin = Offset.zero, offset = Offset.zero, lastPointer = Offset.zero;
  bool busy = false, opening = false;
  bool? feedback;
  final sceneKey = GlobalKey();
  final popup = LessonResultPresenter();
  String get species => switch (widget.partner) {
    MannerPartner.dog => 'dog',
    MannerPartner.cat => 'cat',
    MannerPartner.monkey => 'monkey',
  };
  String get character =>
      {'dog': 'dangdang', 'cat': 'nyangnyang', 'monkey': 'mongmong'}[species]!;
  Map sceneMap(String stage, String char) => (mapping['scenes'] as List)
      .cast<Map>()
      .singleWhere((m) => m['stage'] == stage && m['character_key'] == char);
  Future<void> load() async {
    final all = await Future.wait([
      dining03Json('03_spec/question_asset_spec.json'),
      dining03Json('03_spec/scene_asset_mapping.json'),
      dining03Json('03_spec/basic_drag_zones.json'),
      dining03Json('education_content.json'),
    ]);
    spec = all[0];
    mapping = all[1];
    zones = all[2];
    education = all[3];
    state = Dining03Action(zones, character);
  }

  @override
  void dispose() {
    popup.dispose();
    super.dispose();
  }

  Widget progress(bool app) => MannersLessonProgress(
    number: 3,
    application: app,
    categoryName: '식사 매너',
    categoryIcon: Icons.restaurant,
    basicLabel: '기본 03/20 · 1/2',
  );
  LessonExplanationContent explanationContent(bool app) =>
      LessonExplanationContent.fromJson(dining03Explanation(education, app));
  List<String> get basicHints => [
    for (final text in education['basicHints'])
      (text as String).replaceAll('{name}', widget.partner.name),
  ];
  Offset local(Offset global) {
    final box = sceneKey.currentContext!.findRenderObject()! as RenderBox;
    return box.globalToLocal(global) /
        (box.size.width / (zones['coordinate_space']['width'] as num));
  }

  void start(DragStartDetails d) {
    if (busy) return;
    final p = local(d.globalPosition), id = state.pickup(p);
    if (id == null) return;
    origin = state.point(
      state.object(id)['initial_sprite_rect']['px'].sublist(0, 2),
    );
    offset = p - origin;
    lastPointer = p;
    setState(() {
      dragging = id;
      scene = state.object(id)['drag_background_state_key'];
    });
  }

  void cancel() {
    if (dragging != null && mounted) {
      setState(() {
        dragging = null;
        scene = 'initial';
      });
    }
  }

  Future<void> end() async {
    final id = dragging;
    if (id == null) return;
    final result = state.drop(id, origin, lastPointer);
    setState(() {
      dragging = null;
      scene = 'initial';
    });
    if (result == Dining03Drop.invalid) return;
    setState(() {
      busy = true;
      feedback = result == Dining03Drop.correct;
      if (feedback!) scene = 'correct_holding_tongs';
    });
    if (feedback!) {
      HapticFeedback.lightImpact();
    } else {
      HapticFeedback.mediumImpact();
    }
    await Future<void>.delayed(const Duration(milliseconds: 850));
    if (!mounted) return;
    if (feedback!) setState(() => scene = 'success_serving_kimchi');
    await popup.show(
      context,
      partner: widget.partner,
      correct: feedback!,
      finalFailure: state.failed,
      muted: false,
    );
    if (mounted) {
      setState(() {
        busy = false;
        feedback = null;
      });
    }
  }

  Future<void> explanation() async {
    if (busy || opening) return;
    if (state.failed && !state.revealed) {
      setState(() {
        state.revealed = true;
        scene = 'success_serving_kimchi';
      });
      return;
    }
    opening = true;
    final result = await Navigator.of(context).push<ExplanationAction>(
      MaterialPageRoute(
        builder: (_) => LessonExplanationScreen(
          content: explanationContent(false),
          partner: widget.partner,
          progressHeader: progress(false),
          hasNextProblem: true,
          nextLabel: '응용 문제로 이동',
          answerRevealed: state.revealed,
        ),
      ),
    );
    if (!mounted) return;
    if (result == ExplanationAction.replay) {
      setState(() {
        state = Dining03Action(zones, character);
        scene = 'initial';
        hint = 0;
      });
    }
    if (result == ExplanationAction.next) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => Dining03Screen(
            partner: widget.partner,
            application: true,
            basicOutcome: state.revealed
                ? LearningEnd.answerRevealed
                : LearningEnd.directCorrect,
          ),
        ),
      );
    }
    opening = false;
  }

  Future<void> complete(bool revealed) async {
    if (opening) return;
    final gateway = TopicCompletionBinding.of(context);
    if (gateway == null || widget.basicOutcome == null) return;
    opening = true;
    try {
      final j =
          jsonDecode(
                await rootBundle.loadString(
                  'assets/application05/content/reward_policy.json',
                ),
              )
              as Map<String, dynamic>;
      final completion =
          jsonDecode(
                await rootBundle.loadString(
                  'assets/application01/completion_screen_spec.json',
                ),
              )
              as Map<String, dynamic>;
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TopicCompletionScreen(
            partner: widget.partner,
            topicTitle: spec['application']['title'],
            spec: completion,
            onNext: null,
            complete: () async {
              final receipt = await gateway.complete(
                TopicSetOutcome(
                  topicId: 'dining_03',
                  basic: widget.basicOutcome,
                  application: revealed
                      ? LearningEnd.answerRevealed
                      : LearningEnd.directCorrect,
                ),
                TopicRewardConfig.fromJson({
                  ...j,
                  'allow_success_after_reveal': true,
                }),
              );
              final record = TransportProgress.instance.session('dining-3');
              record.phase = 'complete';
              TransportProgress.instance.changed();
              return receipt;
            },
          ),
        ),
      );
    } finally {
      opening = false;
    }
  }

  ChoiceLessonData choice() {
    final q = spec['application'];
    return ChoiceLessonData(
      {
        'problem_id': q['id'],
        'title': q['title'],
        'instruction': q['instruction'],
        'situationByCharacter': {
          for (final c in ['dangdang', 'nyangnyang', 'mongmong'])
            c: (q['description'] as List)
                .join('\n')
                .replaceAll(
                  '{name}',
                  sceneMap('application', c)['display_name'],
                ),
        },
        'choices': q['choices'],
        'correct_choice_id': q['correct_id'],
        'hints': [
          for (final text in education['applicationHints']) {'text': text},
        ],
        'attempts': {'max_valid_submissions': q['max_attempts']},
        'feedback': education['feedback'],
      },
      {...dining03Explanation(education, true), 'extraSections': []},
      {
        'canvasSize': [890, 535],
        'completedScenes': {
          for (final e in {
            'dog': 'dangdang',
            'cat': 'nyangnyang',
            'monkey': 'mongmong',
          }.entries)
            e.key: sceneMap('application', e.value)['scene_path'],
        },
        'profiles': {
          for (final id in ['dog', 'cat', 'monkey'])
            id: 'assets/subway01/${id}_thinking.webp',
        },
      },
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: data,
    builder: (c, snapshot) {
      if (snapshot.hasError) {
        return Scaffold(
          appBar: AppBar(),
          body: Center(child: Text('자료를 불러오지 못했어요: ${snapshot.error}')),
        );
      }
      if (snapshot.connectionState != ConnectionState.done) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      if (widget.application) {
        return ChoiceLessonScreen(
          key: ValueKey(widget.partner),
          partner: widget.partner,
          assetRoot: dining03Root,
          keyPrefix: 'dining03',
          number: 3,
          application: true,
          progressHeader: progress(true),
          filledHints: true,
          enhancedFeedback: true,
          dataLoader: () async => choice(),
          inlineExplanation: true,
          shortDetails: [
            ...explanationContent(true).reasons,
            ...explanationContent(true).extraSections,
          ],
          onLearningComplete: complete,
        );
      }
      final q = spec['basic'];
      final m = sceneMap('basic', character);
      return Scaffold(
        backgroundColor: Colors.white,
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton(
                    key: const Key('dining03-basic-hint'),
                    onPressed: busy || state.success || state.failed
                        ? null
                        : () => setState(() => hint = hint == 0 ? 1 : hint),
                    child: const Text('힌트 보기'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: busy || !state.success && !state.failed
                        ? null
                        : explanation,
                    child: Text(
                      state.failed && !state.revealed
                          ? '정답 확인'
                          : state.revealed
                          ? '해설 보기'
                          : '다음으로',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        body: SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            physics: dragging != null
                ? const NeverScrollableScrollPhysics()
                : null,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const MannersLearningHeader(),
                progress(false),
                const SizedBox(height: 20),
                Text(
                  q['title'],
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  (q['description'] as List)
                      .join('\n')
                      .replaceAll('{name}', widget.partner.name),
                ),
                const SizedBox(height: 16),
                LayoutBuilder(
                  builder: (c, b) {
                    final k =
                        b.maxWidth /
                        (zones['coordinate_space']['width'] as num);
                    return Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: (e) =>
                          start(DragStartDetails(globalPosition: e.position)),
                      onPointerMove: (d) {
                        if (dragging != null) {
                          setState(() {
                            lastPointer = local(d.position);
                            origin = lastPointer - offset;
                          });
                        }
                      },
                      onPointerUp: (_) => end(),
                      onPointerCancel: (_) => cancel(),
                      child: SizedBox(
                        key: sceneKey,
                        width: b.maxWidth,
                        height:
                            (zones['coordinate_space']['height'] as num) * k,
                        child: Stack(
                          clipBehavior: Clip.hardEdge,
                          children: [
                            Positioned.fill(
                              child: Image.asset(
                                '$dining03Root${m['state_paths'][scene]}',
                                fit: BoxFit.contain,
                              ),
                            ),
                            if (dragging != null)
                              Positioned(
                                left: origin.dx * k,
                                top: origin.dy * k,
                                child: IgnorePointer(
                                  child: Image.asset(
                                    '$dining03Root${state.object(dragging!)['path']}',
                                    width:
                                        (state.object(
                                              dragging!,
                                            )['display_size_px'][0]
                                            as num) *
                                        k,
                                    height:
                                        (state.object(
                                              dragging!,
                                            )['display_size_px'][1]
                                            as num) *
                                        k,
                                    fit: BoxFit.contain,
                                  ),
                                ),
                              ),
                            if (feedback != null)
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: Center(
                                    child: ResultFeedbackSymbol(
                                      correct: feedback!,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                Text(
                  (q['instruction'] as String).replaceAll(
                    '{name}',
                    widget.partner.name,
                  ),
                ),
                Text('남은 시도 ${(4 - state.attempts).clamp(0, 4)}회'),
                if (hint > 0) ...[
                  const SizedBox(height: 12),
                  MannersHintBubble(
                    partner: widget.partner,
                    stage: hint,
                    hintMessages: basicHints,
                    fitLongestMessage: true,
                    profileAsset: 'assets/subway01/${species}_thinking.webp',
                  ),
                  if (hint == 1)
                    TextButton(
                      onPressed: () => setState(() => hint = 2),
                      child: const Text('다음 힌트 보기'),
                    ),
                ],
                if (state.failed)
                  const Text('정답을 함께 확인해 볼까요? 정답 공개는 성공으로 기록되지 않아요.'),
              ],
            ),
          ),
        ),
      );
    },
  );
}
