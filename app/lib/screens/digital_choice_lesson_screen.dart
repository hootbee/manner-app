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

enum DigitalChoiceLesson {
  three(3, 'AI·딥페이크 이용 윤리'),
  four(4, '악성 댓글과 책임 있는 표현'),
  five(5, '온라인 여론과 비판적 사고'),
  six(6, '온라인 중고거래 매너');

  const DigitalChoiceLesson(this.number, this.title);
  final int number;
  final String title;
  String get code => number.toString().padLeft(2, '0');
  String get keyPrefix => 'digital$code';
  String get id => 'digital-$number';
  String get topicId => 'digital_$code';
  String get root => 'assets/$keyPrefix/';
}

Future<Map<String, dynamic>> loadDigitalChoice(
  DigitalChoiceLesson lesson,
) async {
  final files = await Future.wait([
    rootBundle.loadString('${lesson.root}content.json'),
    rootBundle.loadString('${lesson.root}asset_mapping.json'),
  ]);
  final mapping = jsonDecode(files[1]) as Map<String, dynamic>;
  return {
    ...jsonDecode(files[0]) as Map<String, dynamic>,
    'assetMapping': mapping['assets'],
    'sharedAssets': mapping['shared_assets'],
  };
}

Map<String, dynamic> digitalChoiceEducation(
  Map<String, dynamic> data,
  bool app,
) =>
    Map<String, dynamic>.from(data[app ? 'application' : 'basic']['education']);

ChoiceLessonData digitalChoiceData(
  DigitalChoiceLesson lesson,
  Map<String, dynamic> data,
  bool app,
) {
  final q = data[app ? 'application' : 'basic'];
  final stage = app ? 'application' : 'basic';
  final assets = (data['assetMapping'] as List)
      .cast<Map>()
      .where((a) => a['stage'] == stage)
      .toList();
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
        for (final h in q['hints']) {'text': h},
      ],
      'attempts': {'max_valid_submissions': 4},
    },
    digitalChoiceEducation(data, app),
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

class DigitalChoiceLessonScreen extends StatefulWidget {
  const DigitalChoiceLessonScreen({
    super.key,
    required this.partner,
    required this.lesson,
    this.application = false,
    this.basicOutcome,
    this.openSource,
  });
  final MannerPartner partner;
  final DigitalChoiceLesson lesson;
  final bool application;
  final LearningEnd? basicOutcome;
  final ExplanationSourceOpener? openSource;
  @override
  State<DigitalChoiceLessonScreen> createState() =>
      _DigitalChoiceLessonScreenState();
}

class _DigitalChoiceLessonScreenState extends State<DigitalChoiceLessonScreen> {
  late final data = loadDigitalChoice(widget.lesson);

  @override
  void initState() {
    super.initState();
    if (!widget.application || widget.basicOutcome == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final progress = TransportProgress.instance;
      final record = progress.session(widget.lesson.id);
      if (record.phase != 'complete') {
        record.phase = 'basic_complete';
        progress.changed();
      }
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
      final illustration = widget.application
          ? (d['sharedAssets'] as List?)?.cast<Map>().singleWhere(
              (asset) =>
                  asset['asset_role'] == 'explanation_diagram' &&
                  asset['stage'] == 'application' &&
                  asset['screen'] == 'explanation',
            )
          : null;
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
          categoryName: '디지털 매너',
          categoryIcon: Icons.laptop_mac,
          basicLabel: '기본 ${widget.lesson.code}/20 · 1/2',
        ),
        enhancedFeedback: true,
        filledHints: true,
        fitLongestHint: true,
        dataLoader: () async =>
            digitalChoiceData(widget.lesson, d, widget.application),
        inlineExplanation: widget.application,
        explanationIllustration: illustration == null
            ? null
            : AspectRatio(
                aspectRatio:
                    (illustration['width'] as int) /
                    (illustration['height'] as int),
                child: Image.asset(
                  '${widget.lesson.root}${illustration['asset_path']}',
                  key: const Key('explanation-context-diagram'),
                  fit: BoxFit.contain,
                  semanticLabel: '짧은 영상에서 본 장면과 영상 전후의 확인되지 않은 상황을 비교하는 도식',
                ),
              ),
        openSource: widget.openSource,
        shortDetails: widget.application
            ? LessonExplanationContent.fromJson(
                digitalChoiceEducation(d, true),
              ).reasons
            : null,
        applicationBuilder: widget.application
            ? null
            : (_, revealed) => DigitalChoiceLessonScreen(
                partner: widget.partner,
                lesson: widget.lesson,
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
