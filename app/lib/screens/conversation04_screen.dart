import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'choice_lesson_screen.dart';
import 'lesson_explanation_content.dart';
import 'lesson_explanation_screen.dart' show ExplanationSourceOpener;
import 'manners_lesson_progress.dart';
import 'partner_selection_screen.dart';
import 'topic_completion.dart';
import 'topic_completion_screen.dart';
import 'transport_progress.dart';

const conversation04Root = 'assets/conversation04/';
const conversation04Title = '대화 중 사생활 존중';
const conversation04Id = 'conversation-4';

Future<Map<String, dynamic>> loadConversation04() async =>
    jsonDecode(await rootBundle.loadString('${conversation04Root}content.json'))
        as Map<String, dynamic>;

ChoiceLessonData conversation04Choice(Map<String, dynamic> data, bool app) {
  final q = data[app ? 'application' : 'basic'];
  final correct = q['correct'];
  final choices = q['choices'] as Map;
  return ChoiceLessonData(
    {
      'problem_id': app ? 'conversation04_application' : conversation04Id,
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
      'sceneDescription': q['sceneDescription'],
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

class Conversation04Screen extends StatefulWidget {
  const Conversation04Screen({
    super.key,
    required this.partner,
    this.application = false,
    this.basicOutcome,
    this.openSource,
  });
  final MannerPartner partner;
  final bool application;
  final LearningEnd? basicOutcome;
  final ExplanationSourceOpener? openSource;
  @override
  State<Conversation04Screen> createState() => _Conversation04ScreenState();
}

class _Conversation04ScreenState extends State<Conversation04Screen> {
  final data = loadConversation04();

  @override
  void initState() {
    super.initState();
    if (widget.basicOutcome == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final progress = TransportProgress.instance;
      final record = progress.session(conversation04Id);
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
            topicTitle: conversation04Title,
            spec: jsonDecode(resources[0]),
            onNext: null,
            complete: () async {
              final receipt = await gateway.complete(
                TopicSetOutcome(
                  topicId: 'conversation_04',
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
                conversation04Id,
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
      final lesson = conversation04Choice(d, widget.application);
      final stage = d[widget.application ? 'application' : 'basic'];
      final number = stage['number'] as int;
      return ChoiceLessonScreen(
        key: ValueKey(
          'conversation04-${widget.application}-${widget.partner.name}',
        ),
        partner: widget.partner,
        application: widget.application,
        number: number,
        keyPrefix: 'conversation04',
        assetRoot: conversation04Root,
        progressHeader: MannersLessonProgress(
          number: number,
          application: widget.application,
          categoryName: '대화 매너',
          categoryIcon: Icons.chat_bubble_outline,
          basicLabel: '기본 07/20 · 1/2',
        ),
        enhancedFeedback: true,
        filledHints: true,
        fitLongestHint: true,
        dataLoader: () async => lesson,
        showSituation: false,
        inlineExplanation: widget.application,
        openSource: widget.openSource,
        shortDetails: widget.application
            ? LessonExplanationContent.fromJson(lesson.education).reasons
            : null,
        applicationBuilder: widget.application
            ? null
            : (_, revealed) => Conversation04Screen(
                partner: widget.partner,
                application: true,
                openSource: widget.openSource,
                basicOutcome: revealed
                    ? LearningEnd.answerRevealed
                    : LearningEnd.directCorrect,
              ),
        onLearningComplete: widget.application ? complete : null,
      );
    },
  );
}
