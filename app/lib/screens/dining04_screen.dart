import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'choice_lesson_screen.dart';
import 'lesson_explanation_content.dart';
import 'manners_lesson_progress.dart';
import 'partner_selection_screen.dart';
import 'topic_completion.dart';
import 'topic_completion_screen.dart';
import 'transport_progress.dart';

const dining04Root = 'assets/dining04/';

Future<Map<String, dynamic>> loadDining04() async {
  final files = await Future.wait([
    rootBundle.loadString('${dining04Root}content.json'),
    rootBundle.loadString('${dining04Root}state_mapping.json'),
  ]);
  return {
    ...jsonDecode(files[0]) as Map<String, dynamic>,
    'stateMapping': jsonDecode(files[1]),
  };
}

Map<String, dynamic> dining04Education(Map<String, dynamic> data, bool app) =>
    Map<String, dynamic>.from(data[app ? 'application' : 'basic']['education']);

ChoiceLessonData dining04Choice(
  Map<String, dynamic> data,
  bool app,
  MannerPartner partner,
) {
  final stage = app ? 'application' : 'basic';
  final q = data[stage];
  const ids = {'dog': 'dang', 'cat': 'nyang', 'monkey': 'mong'};
  Map problem(String id) =>
      data['stateMapping']['characters'][id]['problems'][stage];
  Map scenes(String state) => {
    for (final e in ids.entries)
      e.key: problem(e.value)['state_assets'][state]['asset_path'],
  };
  final initial = problem('dang')['state_assets']['initial']['scene_size_px'];
  final sequence = problem('dang')['correct_transition_sequence'] as List;
  return ChoiceLessonData(
    {
      'problem_id': app ? 'dining04_application' : 'dining-4',
      'title': q['title'],
      'situation': (q['situation'] as String).replaceAll(
        '{characterName}',
        partner.name,
      ),
      'instruction': q['instruction'],
      'choices': q['choices'],
      'correct_choice_id': q['correctId'],
      'feedback': q['feedback'],
      'hints': [
        for (final h in q['hints'])
          {'text': (h as String).replaceAll('{characterName}', partner.name)},
      ],
      'attempts': {'max_valid_submissions': 4},
    },
    dining04Education(data, app),
    {
      'canvasSize': [initial['width'], initial['height']],
      'sceneDescription': app
          ? '음식을 씹는 중 선배가 이번 팀 프로젝트 진행 상황을 묻는 장면'
          : '입을 벌리고 음식을 씹어 친구들이 불편해하는 장면',
      'completedScenes': scenes('initial'),
      'correctSequence': [
        for (final state in sequence)
          {
            'scenes': scenes(state as String),
            'durationMs': app
                ? (data['applicationStateDurationMs'][state] ?? 0)
                : 0,
            'description': !app
                ? '입을 다물고 씹으며 친구들이 편안해하는 장면'
                : switch (state) {
                    'correct_01' => '가벼운 몸짓으로 양해를 구하는 장면',
                    'correct_02' => '손을 내리고 음식을 삼킨 장면',
                    _ => '음식을 삼킨 뒤 자료 조사를 마치고 발표를 준비하고 있다고 대답하는 장면',
                  },
          },
      ],
      'profiles': {
        for (final species in ids.keys)
          species: 'assets/subway01/${species}_thinking.webp',
      },
    },
  );
}

class Dining04Screen extends StatefulWidget {
  const Dining04Screen({
    super.key,
    required this.partner,
    this.application = false,
    this.basicOutcome,
  });
  final MannerPartner partner;
  final bool application;
  final LearningEnd? basicOutcome;
  @override
  State<Dining04Screen> createState() => _Dining04ScreenState();
}

class _Dining04ScreenState extends State<Dining04Screen> {
  final data = loadDining04();
  bool completing = false;

  Future<void> complete(bool revealed) async {
    if (completing) return;
    final gateway = TopicCompletionBinding.of(context);
    if (gateway == null || widget.basicOutcome == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('기본 해설과 학습 완료 서비스를 먼저 연결해 주세요.')),
      );
      return;
    }
    completing = true;
    try {
      final resources = await Future.wait([
        rootBundle.loadString(
          'assets/application01/completion_screen_spec.json',
        ),
        rootBundle.loadString(
          'assets/application05/content/reward_policy.json',
        ),
      ]);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TopicCompletionScreen(
            partner: widget.partner,
            topicTitle: '음식 씹기와 식사 중 대화 매너',
            spec: jsonDecode(resources[0]),
            onNext: null,
            complete: () async {
              final receipt = await gateway.complete(
                TopicSetOutcome(
                  topicId: 'dining_04',
                  basic: widget.basicOutcome,
                  application: revealed
                      ? LearningEnd.answerRevealed
                      : LearningEnd.directCorrect,
                ),
                TopicRewardConfig.fromJson(
                  jsonDecode(resources[1]) as Map<String, dynamic>,
                ),
              );
              final record = TransportProgress.instance.session('dining-4');
              if (record.phase != 'complete') {
                record.hasFailed =
                    revealed ||
                    widget.basicOutcome == LearningEnd.answerRevealed;
              }
              record.phase = 'complete';
              TransportProgress.instance.changed();
              return receipt;
            },
          ),
        ),
      );
    } finally {
      completing = false;
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: data,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const Scaffold(body: Center(child: Text('학습 자료를 불러오지 못했어요.')));
      }
      final d = snapshot.data;
      if (d == null) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      return ChoiceLessonScreen(
        key: ValueKey('dining04-${widget.application}-${widget.partner.name}'),
        partner: widget.partner,
        application: widget.application,
        number: 4,
        keyPrefix: 'dining04',
        assetRoot: dining04Root,
        progressHeader: MannersLessonProgress(
          number: 4,
          application: widget.application,
          categoryName: '식사 매너',
          categoryIcon: Icons.restaurant,
          basicLabel: '기본 04/20 · 1/2',
        ),
        enhancedFeedback: true,
        filledHints: true,
        fitLongestHint: true,
        dataLoader: () async =>
            dining04Choice(d, widget.application, widget.partner),
        inlineExplanation: widget.application,
        shortDetails: widget.application
            ? [
                ExplanationReason(
                  '근거의 적용 범위',
                  d['application']['education']['sourceIntro'],
                ),
                ExplanationReason(
                  '참고 사항',
                  d['application']['education']['disclaimer'],
                ),
              ]
            : null,
        applicationBuilder: widget.application
            ? null
            : (_, revealed) {
                final record = TransportProgress.instance.session('dining-4');
                if (record.phase != 'complete') record.phase = 'basic_complete';
                TransportProgress.instance.changed();
                return Dining04Screen(
                  partner: widget.partner,
                  application: true,
                  basicOutcome: revealed
                      ? LearningEnd.answerRevealed
                      : LearningEnd.directCorrect,
                );
              },
        onLearningComplete: widget.application ? complete : null,
      );
    },
  );
}
