import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'choice_lesson_screen.dart';
import 'sequence_lesson_screen.dart';
import 'sequence_lesson_state.dart';
import 'lesson_explanation_content.dart';
import 'manners_lesson_progress.dart';
import 'partner_selection_screen.dart';
import 'topic_completion.dart';
import 'topic_completion_screen.dart';
import 'transport_progress.dart';

const dining02Root = 'assets/dining02/';
Future<Map<String, dynamic>> dining02Json(String path) async =>
    jsonDecode(await rootBundle.loadString('$dining02Root$path'))
        as Map<String, dynamic>;

class Dining02Data {
  Dining02Data(
    this.spec,
    this.mapping,
    this.basic,
    this.application,
    this.completion,
    this.rewards,
  );
  final Map<String, dynamic> spec, mapping, basic, application, completion;
  final TopicRewardConfig rewards;
}

Future<Dining02Data> loadDining02() async {
  final all = await Future.wait([
    dining02Json('03_spec/question_asset_spec.json'),
    dining02Json('03_spec/scene_asset_mapping.json'),
    dining02Json('basic_content.json'),
    dining02Json('application_content.json'),
    rootBundle
        .loadString('assets/application01/completion_screen_spec.json')
        .then((v) => jsonDecode(v) as Map<String, dynamic>),
    rootBundle
        .loadString('assets/application05/content/reward_policy.json')
        .then((v) => jsonDecode(v) as Map<String, dynamic>),
  ]);
  return Dining02Data(
    all[0],
    all[1],
    all[2],
    all[3],
    all[4],
    TopicRewardConfig.fromJson({...all[5], 'allow_success_after_reveal': true}),
  );
}

const dining02CharacterIds = {
  'dog': 'dangdang',
  'cat': 'nyangnyang',
  'monkey': 'mongmong',
};
String dining02Species(MannerPartner p) => switch (p) {
  MannerPartner.dog => 'dog',
  MannerPartner.cat => 'cat',
  MannerPartner.monkey => 'monkey',
};
Widget dining02Progress(bool app) => MannersLessonProgress(
  number: 2,
  application: app,
  categoryName: '식사 매너',
  categoryIcon: Icons.restaurant,
  basicLabel: '기본 02/20 · 1/2',
);
ChoiceLessonData dining02Choice(Dining02Data d) {
  final q = d.spec['basic'] as Map;
  return ChoiceLessonData(
    {
      'problem_id': q['problem_id'],
      'title': q['title_ko'],
      'instruction': q['instruction_ko'],
      'situationByCharacter': {
        for (final id in dining02CharacterIds.values)
          id: (q['description_ko'] as String).replaceAll(
            '{name}',
            d.mapping['basic'][id]['character_name_ko'],
          ),
      },
      'choices': [
        for (final c in q['choices']) {'id': c['id'], 'text': c['text_ko']},
      ],
      'correct_choice_id': q['correct_id'],
      'hints': [
        for (final h in d.basic['hints']) {'text': h},
      ],
      'attempts': {'max_valid_submissions': d.spec['shared']['max_attempts']},
      'feedback': {
        'A': '기다려 주는 것도 배려일 수 있지만, 친구의 생각을 자연스럽게 물어보면 어떨까요?',
        'B': '좋아요! 상대방의 의사를 먼저 확인했어요.',
        'C': '먼저 먹기 전에 친구에게 양해를 구해 보세요.',
      },
    },
    d.basic,
    {
      'canvasSize': [907, 549],
      'completedScenes': {
        for (final e in dining02CharacterIds.entries)
          e.key: d.mapping['basic'][e.value]['scene'],
      },
      'profiles': {
        for (final id in dining02CharacterIds.keys)
          id: 'assets/subway01/${id}_thinking.webp',
      },
    },
  );
}

SequenceQuestion dining02Sequence(Dining02Data d, MannerPartner partner) {
  final q = d.spec['application'] as Map;
  return SequenceQuestion.fromJson({
    'problemId': q['problem_id'],
    'title': q['title_ko'],
    'scenario': (q['description_ko'] as String).replaceAll(
      '{name}',
      partner.name,
    ),
    'instruction': q['instruction_ko'],
    'cards': [
      for (final c in q['cards'])
        {
          'id': c['id'],
          'label': c['text_ko'],
          'thumbnail': c['icon_path'],
          'thumbnailAspectRatio': 174 / 100,
        },
    ],
    'initialOrder': q['initial_order'],
    'correctOrder': q['correct_order'],
    'requireChangedOrder': true,
    'maxValidSubmissions': d.spec['shared']['max_attempts'],
    'hints': d.application['hints'],
    'feedback': {
      'correct': '좋아요! 의사를 확인하고 필요한 도움을 함께 결정했어요.',
      'wrong': '의사 확인, 정중한 문의, 식사 시작 조율의 순서를 생각해 보세요.',
    },
  });
}

class Dining02Screen extends StatefulWidget {
  const Dining02Screen({
    super.key,
    required this.partner,
    this.application = false,
    this.basicOutcome,
  });
  final MannerPartner partner;
  final bool application;
  final LearningEnd? basicOutcome;
  @override
  State<Dining02Screen> createState() => _Dining02ScreenState();
}

class _Dining02ScreenState extends State<Dining02Screen> {
  late Future<Dining02Data> data = loadDining02();
  bool completing = false;
  @override
  void didUpdateWidget(Dining02Screen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.partner != widget.partner ||
        oldWidget.application != widget.application) {
      data = loadDining02();
    }
  }

  Future<void> complete(SequenceLessonState state, Dining02Data d) async {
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
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TopicCompletionScreen(
            partner: widget.partner,
            topicTitle: LessonExplanationContent.fromJson(
              d.application,
            ).learningPlain,
            spec: d.completion,
            onNext: null,
            complete: () async {
              final receipt = await gateway.complete(
                TopicSetOutcome(
                  topicId: 'dining_02',
                  basic: widget.basicOutcome,
                  application: state.solutionRevealed
                      ? LearningEnd.answerRevealed
                      : LearningEnd.directCorrect,
                ),
                d.rewards,
              );
              final record = TransportProgress.instance.session('dining-2');
              if (record.phase != 'complete') {
                record.hasFailed =
                    state.solutionRevealed ||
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
  Widget build(BuildContext context) => FutureBuilder<Dining02Data>(
    future: data,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Scaffold(
          appBar: AppBar(),
          body: Center(
            child: TextButton(
              onPressed: () => setState(() => data = loadDining02()),
              child: const Text('자료 다시 불러오기'),
            ),
          ),
        );
      }
      final d = snapshot.data;
      if (d == null) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      if (!widget.application) {
        return ChoiceLessonScreen(
          key: ValueKey('dining02-basic-${widget.partner.name}'),
          number: 2,
          partner: widget.partner,
          keyPrefix: 'dining02',
          assetRoot: dining02Root,
          progressHeader: dining02Progress(false),
          dataLoader: () async => dining02Choice(d),
          enhancedFeedback: true,
          filledHints: true,
          fitLongestHint: true,
          applicationBuilder: (_, revealed) => Dining02Screen(
            partner: widget.partner,
            application: true,
            basicOutcome: revealed
                ? LearningEnd.answerRevealed
                : LearningEnd.directCorrect,
          ),
        );
      }
      final education = LessonExplanationContent.fromJson(d.application);
      final species = dining02Species(widget.partner);
      return SequenceLessonScreen(
        key: ValueKey('dining02-application-${widget.partner.name}'),
        question: dining02Sequence(d, widget.partner),
        questionAsset: '',
        explanationAsset: '',
        educationContent: education,
        assetPrefix: dining02Root,
        sceneAsset:
            '$dining02Root${d.mapping['application'][dining02CharacterIds[species]]['scene']}',
        sceneAspectRatio: 907 / 486,
        sceneLabel: '함께 식사하는 선배들의 주문을 확인하는 장면',
        clipScene: false,
        filledHints: true,
        number: 2,
        application: true,
        partner: widget.partner,
        progressHeader: dining02Progress(true),
        profileAsset: 'assets/subway01/${species}_thinking.webp',
        fitLongestHint: true,
        showRemainingAttempts: true,
        inlineExplanation: true,
        shortDetails: [
          ...education.reasons,
          ...education.extraSections,
          ExplanationReason('교육적 주의사항', education.disclaimer),
        ],
        revealExplanation:
            '이번 상황의 권장 절차는 A → B → C입니다. 상황에 따라 대화와 문의의 순서는 달라질 수 있어요.',
        onLearningComplete: (s) => complete(s, d),
      );
    },
  );
}
