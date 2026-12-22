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

const digital01Root = 'assets/digital01/';

Future<Map<String, dynamic>> loadDigital01() async {
  final files = await Future.wait([
    rootBundle.loadString('${digital01Root}content.json'),
    rootBundle.loadString('${digital01Root}asset_mapping.json'),
  ]);
  return {
    ...jsonDecode(files[0]) as Map<String, dynamic>,
    'assetMapping': jsonDecode(files[1])['assets'],
  };
}

Map<String, dynamic> digital01Education(Map<String, dynamic> data, bool app) =>
    Map<String, dynamic>.from(data[app ? 'application' : 'basic']['education']);

ChoiceLessonData digital01Choice(Map<String, dynamic> data, bool app) {
  final q = data[app ? 'application' : 'basic'];
  final stage = app ? 'application' : 'basic';
  final assets = (data['assetMapping'] as List)
      .cast<Map>()
      .where((a) => a['stage'] == stage)
      .toList();
  return ChoiceLessonData(
    {
      'problem_id': app ? 'digital01_application' : 'digital-1',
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
    digital01Education(data, app),
    {
      'canvasSize': [assets.first['width'], assets.first['height']],
      'sceneDescription': q['sceneDescription'],
      'completedScenes': {
        for (final e in {
          'dog': 'dangdang',
          'cat': 'nyangnyang',
          'monkey': 'mongmong',
        }.entries)
          e.key: assets.singleWhere(
            (a) => a['character_id'] == e.value,
          )['asset_path'],
      },
      'profiles': {
        for (final id in ['dog', 'cat', 'monkey'])
          id: 'assets/subway01/${id}_thinking.webp',
      },
    },
  );
}

class Digital01Screen extends StatefulWidget {
  const Digital01Screen({
    super.key,
    required this.partner,
    this.application = false,
    this.basicOutcome,
  });
  final MannerPartner partner;
  final bool application;
  final LearningEnd? basicOutcome;
  @override
  State<Digital01Screen> createState() => _Digital01ScreenState();
}

class _Digital01ScreenState extends State<Digital01Screen> {
  final data = loadDigital01();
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
            topicTitle: '메시지 송수신 매너',
            spec: jsonDecode(resources[0]),
            onNext: null,
            complete: () async {
              final receipt = await gateway.complete(
                TopicSetOutcome(
                  topicId: 'digital_01',
                  basic: widget.basicOutcome,
                  application: revealed
                      ? LearningEnd.answerRevealed
                      : LearningEnd.directCorrect,
                ),
                TopicRewardConfig.fromJson(
                  jsonDecode(resources[1]) as Map<String, dynamic>,
                ),
              );
              final record = TransportProgress.instance.session('digital-1');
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
        key: ValueKey('digital01-${widget.application}-${widget.partner.name}'),
        partner: widget.partner,
        application: widget.application,
        number: 1,
        keyPrefix: 'digital01',
        assetRoot: digital01Root,
        progressHeader: MannersLessonProgress(
          number: 1,
          application: widget.application,
          categoryName: '디지털 매너',
          categoryIcon: Icons.smartphone,
          basicLabel: '기본 01/20 · 1/2',
        ),
        enhancedFeedback: true,
        filledHints: true,
        fitLongestHint: true,
        dataLoader: () async => digital01Choice(d, widget.application),
        showSituation: widget.application,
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
                final record = TransportProgress.instance.session('digital-1');
                if (record.phase != 'complete') record.phase = 'basic_complete';
                TransportProgress.instance.changed();
                return Digital01Screen(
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
