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

const dining06Root = 'assets/dining06/';
const dining06Title = '정중한 음주 거절 및 상대방의 음주 의사 존중';

Future<Map<String, dynamic>> loadDining06() async {
  final files = await Future.wait([
    rootBundle.loadString('${dining06Root}content.json'),
    rootBundle.loadString('${dining06Root}state_mapping.json'),
  ]);
  return {
    ...jsonDecode(files[0]) as Map<String, dynamic>,
    'stateMapping': jsonDecode(files[1]),
  };
}

Map<String, dynamic> dining06Education(Map<String, dynamic> data, bool app) =>
    Map<String, dynamic>.from(data[app ? 'application' : 'basic']['education']);

ChoiceLessonData dining06Choice(
  Map<String, dynamic> data,
  bool app,
  MannerPartner partner,
) {
  final stage = app ? 'application' : 'basic';
  final q = data[stage];
  const ids = {'dog': 'dang', 'cat': 'nyang', 'monkey': 'mong'};
  Map problem(String id) => data['stateMapping']['characters'][id][stage];
  Map scenes(String state) => {
    for (final e in ids.entries)
      e.key: problem(e.value)['states'][state]['asset_path'],
  };
  final initial = problem('dang')['states']['initial']['scene_size'];
  final sequence = problem('dang')['correct_sequence'] as List;
  return ChoiceLessonData(
    {
      'problem_id': app ? 'dining06_application' : 'dining-6',
      'title': q['title'],
      'situation': (q['situation'] as String).replaceAll(
        '{characterName}',
        partner.name,
      ),
      'instruction': q['instruction'],
      'choices': q['choices'],
      'correct_choice_id': problem('dang')['correct_choice_id'],
      'post_correct_button': '다음',
      'feedback': q['feedback'],
      'hints': [
        for (final h in q['hints'])
          {'text': (h as String).replaceAll('{characterName}', partner.name)},
      ],
      'attempts': {
        'max_valid_submissions':
            data['stateMapping']['common_ux']['max_attempts'],
      },
    },
    dining06Education(data, app),
    {
      'canvasSize': initial,
      'sceneDescription': app
          ? '친구 한 명이 술을 거절하고 다른 친구가 첫 잔을 권하는 장면'
          : '선배가 주인공에게 술을 권하는 장면',
      'completedScenes': scenes('initial'),
      'correctSequence': [
        for (final state in sequence)
          {
            'scenes': scenes(state as String),
            if (state == 'correct_01')
              'durationMs': data['applicationStateDurationMs'][state],
            if (state == 'correct_02')
              'holdBeforeCompletionMs':
                  data['applicationStateDurationMs'][state],
            'description': switch (state) {
              'correct_01' => '술병을 내려놓고 친구의 선택을 존중하는 장면',
              'correct_02' => '친구가 물컵을 들고 함께 식사를 이어가는 장면',
              _ => '정중히 거절한 주인공이 물컵을 든 장면',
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

class Dining06Screen extends StatefulWidget {
  const Dining06Screen({
    super.key,
    required this.partner,
    this.application = false,
    this.basicOutcome,
  });
  final MannerPartner partner;
  final bool application;
  final LearningEnd? basicOutcome;
  @override
  State<Dining06Screen> createState() => _Dining06ScreenState();
}

class _Dining06ScreenState extends State<Dining06Screen> {
  final data = loadDining06();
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
            topicTitle: dining06Title,
            spec: jsonDecode(resources[0]),
            onNext: null,
            complete: () async {
              final receipt = await gateway.complete(
                TopicSetOutcome(
                  topicId: 'dining_06',
                  basic: widget.basicOutcome,
                  application: revealed
                      ? LearningEnd.answerRevealed
                      : LearningEnd.directCorrect,
                ),
                TopicRewardConfig.fromJson(
                  jsonDecode(resources[1]) as Map<String, dynamic>,
                ),
              );
              final record = TransportProgress.instance.session('dining-6');
              if (record.phase != 'complete') {
                record.hasFailed =
                    revealed ||
                    widget.basicOutcome == LearningEnd.answerRevealed;
              }
              record.phase = 'complete';
              record.firstCompletedAt ??= DateTime.now();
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
        key: ValueKey('dining06-${widget.application}-${widget.partner.name}'),
        partner: widget.partner,
        application: widget.application,
        number: 6,
        keyPrefix: 'dining06',
        assetRoot: dining06Root,
        progressHeader: MannersLessonProgress(
          number: 6,
          application: widget.application,
          categoryName: '식사 매너',
          categoryIcon: Icons.restaurant,
          basicLabel: '기본 06/20 · 1/2',
        ),
        enhancedFeedback: true,
        filledHints: true,
        fitLongestHint: true,
        dataLoader: () async =>
            dining06Choice(d, widget.application, widget.partner),
        inlineExplanation: widget.application,
        shortDetails: widget.application
            ? LessonExplanationContent.fromJson(
                dining06Education(d, true),
              ).reasons
            : null,
        applicationBuilder: widget.application
            ? null
            : (_, revealed) {
                final record = TransportProgress.instance.session('dining-6');
                if (record.phase != 'complete') record.phase = 'basic_complete';
                TransportProgress.instance.changed();
                return Dining06Screen(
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
