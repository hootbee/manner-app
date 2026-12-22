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

const conversation02Root = 'assets/conversation02/';
const conversation02Title = '대화 참여와 발언 순서';
const conversation02Id = 'conversation-2';

Future<Map<String, dynamic>> loadConversation02() async =>
    jsonDecode(await rootBundle.loadString('${conversation02Root}content.json'))
        as Map<String, dynamic>;

ChoiceLessonData conversation02Choice(Map<String, dynamic> data, bool app) {
  final q = data[app ? 'application' : 'basic'];
  final correct = q['correct'];
  final choices = q['choices'] as Map;
  return ChoiceLessonData(
    {
      'problem_id': app ? 'conversation02_application' : conversation02Id,
      'title': q['title'],
      'situation': '',
      'instruction': '가장 적절한 행동을 선택해 주세요.',
      'choices': [
        for (final entry in choices.entries)
          {'id': entry.key, 'text': entry.value},
      ],
      'correct_choice_id': correct,
      'feedback': {
        for (final id in choices.keys)
          id: id == correct ? '정답이에요!' : '다시 생각해 볼까요?',
      },
      'hints': [
        for (final text in q['hints']) {'text': text},
      ],
      'attempts': {'max_valid_submissions': 4},
    },
    q['education'] as Map<String, dynamic>,
    {
      'canvasSize': q['size'],
      'sceneDescription': app
          ? '막차 시간에 맞춰 떠나야 하는 친구와 대화하는 장면'
          : '두 친구가 동시에 말을 시작하는 장면',
      'completedScenes': {
        for (final entry in {
          'dog': 'dang',
          'cat': 'nyang',
          'monkey': 'mong',
        }.entries)
          entry.key: q['images'][entry.value],
      },
      'profiles': {
        for (final species in ['dog', 'cat', 'monkey'])
          species: 'assets/subway01/${species}_thinking.webp',
      },
    },
  );
}

class Conversation02Screen extends StatefulWidget {
  const Conversation02Screen({
    super.key,
    required this.partner,
    this.application = false,
    this.basicOutcome,
  });
  final MannerPartner partner;
  final bool application;
  final LearningEnd? basicOutcome;
  @override
  State<Conversation02Screen> createState() => _Conversation02ScreenState();
}

class _Conversation02ScreenState extends State<Conversation02Screen> {
  final data = loadConversation02();

  @override
  void initState() {
    super.initState();
    if (widget.basicOutcome == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final progress = TransportProgress.instance;
      final record = progress.session(conversation02Id);
      if (record.phase == 'complete') return;
      record.phase = 'basic_complete';
      progress.changed();
    });
  }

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
            topicTitle: conversation02Title,
            spec: jsonDecode(resources[0]),
            onNext: null,
            complete: () async {
              final receipt = await gateway.complete(
                TopicSetOutcome(
                  topicId: 'conversation_02',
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
                conversation02Id,
              );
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
      final lesson = conversation02Choice(d, widget.application);
      final stage = d[widget.application ? 'application' : 'basic'];
      final number = stage['number'] as int;
      return ChoiceLessonScreen(
        key: ValueKey(
          'conversation02-${widget.application}-${widget.partner.name}',
        ),
        partner: widget.partner,
        application: widget.application,
        number: number,
        keyPrefix: 'conversation02',
        assetRoot: conversation02Root,
        progressHeader: MannersLessonProgress(
          number: number,
          application: widget.application,
          categoryName: '대화 매너',
          categoryIcon: Icons.chat_bubble_outline,
          basicLabel: '기본 03/20 · 1/2',
        ),
        enhancedFeedback: true,
        filledHints: true,
        fitLongestHint: true,
        dataLoader: () async => lesson,
        showSituation: false,
        inlineExplanation: widget.application,
        shortDetails: widget.application
            ? LessonExplanationContent.fromJson(lesson.education).reasons
            : null,
        applicationBuilder: widget.application
            ? null
            : (_, revealed) => Conversation02Screen(
                partner: widget.partner,
                application: true,
                basicOutcome: revealed
                    ? LearningEnd.answerRevealed
                    : LearningEnd.directCorrect,
              ),
        onLearningComplete: widget.application ? complete : null,
      );
    },
  );
}
