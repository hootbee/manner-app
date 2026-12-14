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

const conversation01Root = 'assets/conversation01/';

Future<Map<String, dynamic>> loadConversation01() async {
  final files = await Future.wait([
    rootBundle.loadString('${conversation01Root}content.json'),
    rootBundle.loadString('${conversation01Root}scene_asset_mapping.json'),
  ]);
  return {
    ...jsonDecode(files[0]) as Map<String, dynamic>,
    'sceneMapping': jsonDecode(files[1]),
  };
}

Map<String, dynamic> conversation01Education(
  Map<String, dynamic> data,
  bool app,
) {
  final content = data[app ? 'application' : 'basic']['education'] as Map;
  return {
    ...content,
    'sources': [for (final id in content['sourceIds']) data['sources'][id]],
  };
}

ChoiceLessonData conversation01Choice(Map<String, dynamic> data, bool app) {
  final stage = app ? 'application' : 'basic';
  final q = data[stage];
  final mapping = data['sceneMapping']['stages'][stage];
  return ChoiceLessonData(
    {
      'problem_id': app ? 'conversation01_application' : 'conversation-1',
      'title': q['title'],
      'situation': q['situation'],
      'instruction': q['instruction'],
      'choices': q['choices'],
      'correct_choice_id': q['correctId'],
      'feedback': q['feedback'],
      'hints': [
        for (final text in q['hints']) {'text': text},
      ],
      'attempts': {'max_valid_submissions': 4},
    },
    conversation01Education(data, app),
    {
      'canvasSize': [mapping['crop']['width'], mapping['crop']['height']],
      'sceneDescription': app
          ? '주변에서 말을 놓으라고 권유하는 상황'
          : '처음 만난 동갑과 말투를 이야기하는 장면',
      'completedScenes': {
        for (final e in {
          'dog': 'dang',
          'cat': 'nyang',
          'monkey': 'mong',
        }.entries)
          e.key: mapping['assets'][e.value]['asset_path'],
      },
      'profiles': {
        for (final species in ['dog', 'cat', 'monkey'])
          species: 'assets/subway01/${species}_thinking.webp',
      },
    },
  );
}

class Conversation01Screen extends StatefulWidget {
  const Conversation01Screen({
    super.key,
    required this.partner,
    this.application = false,
    this.basicOutcome,
  });
  final MannerPartner partner;
  final bool application;
  final LearningEnd? basicOutcome;
  @override
  State<Conversation01Screen> createState() => _Conversation01ScreenState();
}

class _Conversation01ScreenState extends State<Conversation01Screen> {
  final data = loadConversation01();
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
            topicTitle: '호칭과 말 놓기',
            spec: jsonDecode(resources[0]),
            onNext: null,
            complete: () async {
              final receipt = await gateway.complete(
                TopicSetOutcome(
                  topicId: 'conversation_01',
                  basic: widget.basicOutcome,
                  application: revealed
                      ? LearningEnd.answerRevealed
                      : LearningEnd.directCorrect,
                ),
                TopicRewardConfig.fromJson(
                  jsonDecode(resources[1]) as Map<String, dynamic>,
                ),
              );
              final record = TransportProgress.instance.session(
                'conversation-1',
              );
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
        key: ValueKey(
          'conversation01-${widget.application}-${widget.partner.name}',
        ),
        partner: widget.partner,
        application: widget.application,
        number: widget.application ? 2 : 1,
        keyPrefix: 'conversation01',
        assetRoot: conversation01Root,
        progressHeader: MannersLessonProgress(
          number: widget.application ? 2 : 1,
          application: widget.application,
          categoryName: '대화 매너',
          categoryIcon: Icons.chat_bubble_outline,
          basicLabel: '기본 01/20 · 1/2',
        ),
        enhancedFeedback: true,
        filledHints: true,
        fitLongestHint: true,
        dataLoader: () async => conversation01Choice(d, widget.application),
        showSituation: false,
        inlineExplanation: widget.application,
        shortDetails: widget.application
            ? [
                ExplanationReason(
                  '참고 사항',
                  d['application']['education']['disclaimer'],
                ),
              ]
            : null,
        applicationBuilder: widget.application
            ? null
            : (_, revealed) {
                final record = TransportProgress.instance.session(
                  'conversation-1',
                );
                if (record.phase != 'complete') record.phase = 'basic_complete';
                TransportProgress.instance.changed();
                return Conversation01Screen(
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
