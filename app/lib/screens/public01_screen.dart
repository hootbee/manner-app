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

const public01Root = 'assets/public01/';

Future<Map<String, dynamic>> loadPublic01() async =>
    jsonDecode(await rootBundle.loadString('${public01Root}content.json'))
        as Map<String, dynamic>;

Map<String, dynamic> public01Education(Map<String, dynamic> data, bool app) {
  final source = data['source'];
  return {
    ...data[app ? 'application' : 'basic']['education'],
    'sources': [
      {
        'agency': source['organization'],
        'title': source['title'],
        'date': source['date'],
        'url': source['url'],
        'body': source['evidenceSummary'],
        'kind': source['sourceType'],
      },
    ],
  };
}

ChoiceLessonData public01Choice(Map<String, dynamic> data, bool app) {
  final q = data[app ? 'application' : 'basic'];
  final stage = app ? 'application' : 'basic';
  return ChoiceLessonData(
    {
      'problem_id': app ? 'public01_application' : 'public-1',
      'title': q['title'],
      'situation': q['situation'],
      'instruction': q['instruction'],
      'choices': q['choices'],
      'correct_choice_id': q['correctId'],
      'feedback': q['feedback'],
      'hints': [
        for (final h in q['hints']) {'text': h},
      ],
      'attempts': {'max_valid_submissions': 4},
    },
    public01Education(data, app),
    {
      'canvasSize': [880, 528],
      'sceneFrame': true,
      'sceneDescription': app ? '대기 중 화장실 이용을 고민하는 장면' : '친구가 먼저 줄을 서 있는 장면',
      'completedScenes': {
        'dog': 'assets/${stage}_dang_scene.webp',
        'cat': 'assets/${stage}_nyang_scene.webp',
        'monkey': 'assets/${stage}_mong_scene.webp',
      },
      'profiles': {
        for (final id in ['dog', 'cat', 'monkey'])
          id: 'assets/subway01/${id}_thinking.webp',
      },
    },
  );
}

class Public01Screen extends StatefulWidget {
  const Public01Screen({
    super.key,
    required this.partner,
    this.application = false,
    this.basicOutcome,
  });
  final MannerPartner partner;
  final bool application;
  final LearningEnd? basicOutcome;
  @override
  State<Public01Screen> createState() => _Public01ScreenState();
}

class _Public01ScreenState extends State<Public01Screen> {
  final data = loadPublic01();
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
            topicTitle: '줄 서기 매너',
            spec: jsonDecode(resources[0]),
            onNext: null,
            complete: () async {
              final receipt = await gateway.complete(
                TopicSetOutcome(
                  topicId: 'public_01',
                  basic: widget.basicOutcome,
                  application: revealed
                      ? LearningEnd.answerRevealed
                      : LearningEnd.directCorrect,
                ),
                TopicRewardConfig.fromJson(
                  jsonDecode(resources[1]) as Map<String, dynamic>,
                ),
              );
              final record = TransportProgress.instance.session('public-1');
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
        key: ValueKey('public01-${widget.application}-${widget.partner.name}'),
        partner: widget.partner,
        application: widget.application,
        number: 1,
        keyPrefix: 'public01',
        assetRoot: public01Root,
        progressHeader: MannersLessonProgress(
          number: 1,
          application: widget.application,
          categoryName: '공공장소 매너',
          categoryIcon: Icons.people_outline,
          basicLabel: '기본 01/20 · 1/2',
        ),
        enhancedFeedback: true,
        filledHints: true,
        fitLongestHint: true,
        dataLoader: () async => public01Choice(d, widget.application),
        inlineExplanation: widget.application,
        shortDetails: widget.application
            ? [
                ExplanationReason(
                  '시설 규칙과 일반 매너 권고',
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
                final record = TransportProgress.instance.session('public-1');
                if (record.phase != 'complete') record.phase = 'basic_complete';
                TransportProgress.instance.changed();
                return Public01Screen(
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
