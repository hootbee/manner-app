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

enum PublicChoiceLesson {
  four(4, '도서관 소음 매너 및 갈등 대처'),
  five(5, '쓰레기 배출 책임과 공동체 배려'),
  six(6, '올바른 흡연 장소와 간접흡연 피해 방지');

  const PublicChoiceLesson(this.number, this.title);
  final int number;
  final String title;
  String get code => number.toString().padLeft(2, '0');
  String get keyPrefix => 'public$code';
  String get id => 'public-$number';
  String get topicId => 'public_$code';
  String get root => 'assets/$keyPrefix/';
}

Future<Map<String, dynamic>> loadPublicChoice(PublicChoiceLesson lesson) async {
  final files = await Future.wait([
    rootBundle.loadString('${lesson.root}content.json'),
    rootBundle.loadString('${lesson.root}asset_manifest.json'),
  ]);
  return {
    ...jsonDecode(files[0]) as Map<String, dynamic>,
    'assets': jsonDecode(files[1])['assets'],
  };
}

Map<String, dynamic> publicChoiceEducation(
  Map<String, dynamic> data,
  bool app,
) => data[app ? 'application' : 'basic']['education'] as Map<String, dynamic>;

ChoiceLessonData publicChoiceData(
  PublicChoiceLesson lesson,
  Map<String, dynamic> data,
  bool app,
) {
  final stage = app ? 'application' : 'basic';
  final q = data[stage];
  final assets = (data['assets'] as List).cast<Map>().where(
    (asset) => (asset['question_stage'] ?? asset['stage']) == stage,
  );
  const ids = {'dog': 'dang', 'cat': 'nyang', 'monkey': 'mong'};
  String sceneFor(String id) {
    final asset = assets.singleWhere((asset) => asset['character_id'] == id);
    return (asset['relative_path'] ?? asset['path']) as String;
  }

  return ChoiceLessonData(
    {
      'problem_id': app ? '${lesson.keyPrefix}_application' : lesson.id,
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
    publicChoiceEducation(data, app),
    {
      'canvasSize': assets.first['resolution'],
      'sceneDescription': q['sceneDescription'],
      'completedScenes': {
        for (final entry in ids.entries) entry.key: sceneFor(entry.value),
      },
      'profiles': {
        for (final species in ids.keys)
          species: 'assets/subway01/${species}_thinking.webp',
      },
    },
  );
}

class PublicChoiceLessonScreen extends StatefulWidget {
  const PublicChoiceLessonScreen({
    super.key,
    required this.partner,
    required this.lesson,
    this.application = false,
    this.basicOutcome,
    this.openSource,
  });
  final MannerPartner partner;
  final PublicChoiceLesson lesson;
  final bool application;
  final LearningEnd? basicOutcome;
  final ExplanationSourceOpener? openSource;
  @override
  State<PublicChoiceLessonScreen> createState() =>
      _PublicChoiceLessonScreenState();
}

class _PublicChoiceLessonScreenState extends State<PublicChoiceLessonScreen> {
  late final data = loadPublicChoice(widget.lesson);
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
            topicTitle: widget.lesson.title,
            spec: jsonDecode(resources[0]),
            onNext: null,
            complete: () async {
              final receipt = await gateway.complete(
                TopicSetOutcome(
                  topicId: widget.lesson.topicId,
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
                widget.lesson.id,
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
      return ChoiceLessonScreen(
        key: ValueKey(
          '${widget.lesson.keyPrefix}-${widget.application}-${widget.partner.name}',
        ),
        partner: widget.partner,
        application: widget.application,
        number: widget.lesson.number,
        keyPrefix: widget.lesson.keyPrefix,
        assetRoot: widget.lesson.root,
        progressHeader: MannersLessonProgress(
          number: widget.lesson.number,
          application: widget.application,
          categoryName: '공공장소 매너',
          categoryIcon: Icons.people_outline,
          basicLabel: '기본 ${widget.lesson.code}/20 · 1/2',
        ),
        enhancedFeedback: true,
        filledHints: true,
        fitLongestHint: true,
        dataLoader: () async =>
            publicChoiceData(widget.lesson, d, widget.application),
        inlineExplanation: widget.application,
        openSource: widget.openSource,
        shortDetails: widget.application
            ? LessonExplanationContent.fromJson(
                publicChoiceEducation(d, true),
              ).reasons
            : null,
        applicationBuilder: widget.application
            ? null
            : (_, revealed) {
                final record = TransportProgress.instance.session(
                  widget.lesson.id,
                );
                if (record.phase != 'complete') record.phase = 'basic_complete';
                TransportProgress.instance.changed();
                return PublicChoiceLessonScreen(
                  partner: widget.partner,
                  application: true,
                  lesson: widget.lesson,
                  openSource: widget.openSource,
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
