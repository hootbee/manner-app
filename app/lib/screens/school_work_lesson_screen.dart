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

enum SchoolWorkLesson {
  one(1, '호칭 예절'),
  two(2, '타인의 개인 공간과 물건 존중하기'),
  three(3, '상황에 맞는 인사 예절'),
  four(4, '수업·회의 중 타인의 집중과 시간 존중하기'),
  six(6, '일정과 마감 준수');

  const SchoolWorkLesson(this.number, this.title);
  final int number;
  final String title;
  String get code => number.toString().padLeft(2, '0');
  String get id => 'school-work-$number';
  String get topicId => 'school_work_$code';
  String get root => 'assets/$topicId/';
  String get keyPrefix => 'school-work-$code';

  String sceneDescription(bool application) => switch ((this, application)) {
    (one, false) => '학교에서 학과 선배와 만나는 장면',
    (one, true) => '직장에서 함께 일할 직원과 만나는 장면',
    (two, false) => '자리를 비운 친구의 충전기가 보이는 장면',
    (two, true) => '직장 동료의 닫힌 서랍이 보이는 장면',
    (three, false) => '학교 복도에서 멀리 있는 교수님과 눈이 마주치는 장면',
    (three, true) => '직장 복도에서 상사와 다시 마주치는 장면',
    (four, false) => '대학교 강의실에서 수업 시작 10분 뒤 착석하고 필기 중인 친구를 보는 장면',
    (six, false) => '집에서 다음 날 팀 프로젝트 회의에 갈 시간을 계획하는 장면',
    (six, true) => '사무실에서 보고서 마감과 팀장 회의 일정을 확인하는 장면',
    (four, true) => '회의 시작 전 휴대전화에 오후 3시 병원 예약과 오후 2시 40분 출발 일정이 표시된 장면',
  };
}

Future<Map<String, dynamic>> _loadLesson(SchoolWorkLesson lesson) async {
  final files = await Future.wait([
    rootBundle.loadString('${lesson.root}state_asset_mapping.json'),
    rootBundle.loadString('${lesson.root}asset_rules.json'),
    rootBundle.loadString('${lesson.root}education.json'),
  ]);
  return {
    ...jsonDecode(files[0]) as Map<String, dynamic>,
    'rules': jsonDecode(files[1]),
    'education': jsonDecode(files[2]),
  };
}

ChoiceLessonData _lessonChoice(
  SchoolWorkLesson lesson,
  Map<String, dynamic> data,
  bool application,
  Map<String, dynamic> education,
) {
  final stage = application ? 'application' : 'basic';
  final question = data['questions'][stage];
  final rules = data['rules'];
  return ChoiceLessonData(
    {
      'problem_id': application ? '${lesson.topicId}_application' : lesson.id,
      'title': question['question'],
      'situation': '',
      'instruction': question['instruction'] ?? rules['instruction_ko'],
      'choices': [
        for (final id in question['choice_order'])
          {'id': id, 'text': question['choices'][id]},
      ],
      'correct_choice_id': question['correct'],
      'feedback': {
        for (final id in question['choice_order'])
          id:
              question['feedback']?[id] ??
              (id == question['correct'] ? '정답이에요!' : '다시 생각해 볼까요?'),
      },
      'hints': [
        for (final text in question['hints']) {'text': text},
      ],
      'attempts': {'max_valid_submissions': data['attempt_limit']},
    },
    education,
    {
      'canvasSize': rules['scene_crop'][stage]['size_px'],
      'sceneDescription': lesson.sceneDescription(application),
      'completedScenes': {
        'dog': question['assets']['dangdang']['scene'],
        'cat': question['assets']['nyangnyang']['scene'],
        'monkey': question['assets']['mongmong']['scene'],
      },
      'profiles': {
        for (final species in ['dog', 'cat', 'monkey'])
          species: 'assets/subway01/${species}_thinking.webp',
      },
    },
  );
}

class SchoolWorkLessonScreen extends StatefulWidget {
  const SchoolWorkLessonScreen({
    super.key,
    required this.partner,
    required this.lesson,
    this.application = false,
    this.basicOutcome,
  });
  final MannerPartner partner;
  final SchoolWorkLesson lesson;
  final bool application;
  final LearningEnd? basicOutcome;
  @override
  State<SchoolWorkLessonScreen> createState() => _SchoolWorkLessonScreenState();
}

class _SchoolWorkLessonScreenState extends State<SchoolWorkLessonScreen> {
  late final data = _loadLesson(widget.lesson);
  bool completing = false;

  @override
  void initState() {
    super.initState();
    if (widget.basicOutcome != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final progress = TransportProgress.instance;
        final record = progress.session(widget.lesson.id);
        if (record.phase == 'complete') return;
        record.phase = 'basic_complete';
        progress.changed();
      });
    }
  }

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
              if (widget.lesson == SchoolWorkLesson.six) {
                record.firstCompletedAt ??= DateTime.now();
              }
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
      final education =
          d['education'][widget.application ? 'application' : 'basic']
              as Map<String, dynamic>;
      return ChoiceLessonScreen(
        key: ValueKey(
          '${widget.lesson.topicId}-${widget.application}-${widget.partner.name}',
        ),
        partner: widget.partner,
        application: widget.application,
        number: widget.lesson.number,
        keyPrefix: widget.lesson.keyPrefix,
        assetRoot: widget.lesson.root,
        progressHeader: MannersLessonProgress(
          number: widget.lesson.number,
          application: widget.application,
          categoryName: '학교·직장 매너',
          categoryIcon: Icons.school_outlined,
          basicLabel: d['questions']['basic']['progress_label'],
        ),
        enhancedFeedback: true,
        filledHints: true,
        fitLongestHint: true,
        dataLoader: () async =>
            _lessonChoice(widget.lesson, d, widget.application, education),
        showSituation: false,
        inlineExplanation: widget.application,
        shortDetails: widget.application
            ? LessonExplanationContent.fromJson(education).reasons
            : null,
        applicationBuilder: widget.application
            ? null
            : (_, revealed) => SchoolWorkLessonScreen(
                partner: widget.partner,
                lesson: widget.lesson,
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
