import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'choice_lesson_state.dart';
import 'common_result_popup.dart';
import 'lesson_explanation_content.dart';
import 'lesson_explanation_screen.dart';
import 'manners_hint_bubble.dart';
import 'manners_learning_header.dart';
import 'manners_lesson_progress.dart';
import 'partner_selection_screen.dart';
import 'result_feedback_overlay.dart';
import 'scene_touch_geometry.dart';
import 'school_work05_touch.dart';
import 'topic_completion.dart';
import 'topic_completion_screen.dart';
import 'transport_progress.dart';

const schoolWork05Root = 'assets/school_work_05/';
const schoolWork05Id = 'school-work-5';
const schoolWork05Title = '상황에 맞는 상석 및 자리 안내 예절';

class SchoolWork05Screen extends StatefulWidget {
  const SchoolWork05Screen({
    super.key,
    required this.partner,
    this.application = false,
    this.basicOutcome,
  });

  final MannerPartner partner;
  final bool application;
  final LearningEnd? basicOutcome;

  @override
  State<SchoolWork05Screen> createState() => _SchoolWork05ScreenState();
}

class _SchoolWork05ScreenState extends State<SchoolWork05Screen>
    with SingleTickerProviderStateMixin {
  ChoiceLessonState? _state;
  late SchoolWork05Touch _touch;
  late LessonExplanationContent _education;
  bool _error = false;
  bool _showHint = false;
  bool _locked = false;
  bool _opening = false;
  final _popup = LessonResultPresenter();
  late final _effect = AnimationController(
    vsync: this,
    duration: ResultFeedbackOverlay.duration,
  );

  String get _stage => widget.application ? 'application' : 'basic';
  String get _character => switch (widget.partner) {
    MannerPartner.dog => 'dangdang',
    MannerPartner.cat => 'nyangnyang',
    MannerPartner.monkey => 'mongmong',
  };
  String get _scenePath => '$schoolWork05Root${_stage}_${_character}_scene.webp';
  String get _profile =>
      'assets/subway01/${switch (widget.partner) {
        MannerPartner.dog => 'dog',
        MannerPartner.cat => 'cat',
        MannerPartner.monkey => 'monkey',
      }}_thinking.webp';

  Widget _progress() => MannersLessonProgress(
    number: 5,
    application: widget.application,
    categoryName: '학교·직장 매너',
    categoryIcon: Icons.school_outlined,
    basicLabel: '기본 05/20 · 1/2',
  );

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final files = await Future.wait([
        rootBundle.loadString('${schoolWork05Root}content.json'),
        rootBundle.loadString(
          '${schoolWork05Root}interaction/${_stage}_touch_regions.json',
        ),
      ]);
      if (!mounted) return;
      await Future.wait([
        precacheImage(AssetImage(_scenePath), context),
        precacheImage(AssetImage(_profile), context),
      ]);
      if (!mounted) return;
      final copy = jsonDecode(files[0])[_stage] as Map<String, dynamic>;
      _touch = SchoolWork05Touch(jsonDecode(files[1]));
      _education = LessonExplanationContent.fromJson(copy['education']);
      setState(() {
        _state = ChoiceLessonState(
          ChoiceProblem.fromJson({
            'problem_id': schoolWork05Id,
            'title': copy['title'],
            'situation': '',
            'instruction': copy['instruction'],
            'correct_choice_id': _touch.answer.id,
            'choices': [
              for (final region in _touch.regions)
                {'id': region.id, 'text': region.label},
            ],
            'feedback': copy['feedback'],
            'hints': [
              for (final text in copy['hints']) {'text': text},
            ],
            'attempts': {'max_valid_submissions': 4},
          }),
        );
      });
    } catch (error) {
      debugPrint('School-work 05 assets: $error');
      if (mounted) setState(() => _error = true);
    }
  }

  @override
  void dispose() {
    _popup.dispose();
    _effect.dispose();
    _state?.dispose();
    super.dispose();
  }

  Future<void> _judge(SeatRegion seat) async {
    final state = _state!;
    if (_locked || !state.canSelect) return;
    state.select(seat.id);
    if (!state.submit()) return;
    setState(() {
      _locked = true;
      _showHint = false;
    });
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (!state.success &&
        !kIsWeb &&
        !reduceMotion &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      unawaited(HapticFeedback.lightImpact().catchError((Object _) {}));
    }
    if (!reduceMotion) {
      try {
        await _effect.forward(from: 0).orCancel;
      } on TickerCanceled {
        return;
      }
    }
    if (!mounted) return;
    setState(state.settle);
    await _popup.show(
      context,
      partner: widget.partner,
      correct: state.success,
      finalFailure: state.phase == ChoicePhase.finalFailure,
      muted: false,
    );
    if (mounted) setState(() => _locked = false);
  }

  Widget _diagram(String name, String label) => AspectRatio(
    aspectRatio: 1,
    child: Image.asset(
      '${schoolWork05Root}education_$name.webp',
      key: ValueKey('school05-diagram-$name'),
      fit: BoxFit.contain,
      semanticLabel: label,
    ),
  );

  Map<String, Widget> _diagrams() {
    if (widget.application) {
      return {'회의실 좌석 배치': _diagram('meeting_room_seating', '회의실 상석 안내 그림')};
    }
    return {
      '차량의 상석을 비교해 봐요!': LayoutBuilder(
        builder: (context, constraints) {
          final chauffeur = _diagram(
            'car_chauffeur',
            '전담 운전기사가 운전하는 차량의 좌석 안내',
          );
          final selfDriven = _diagram(
            'car_self_driven',
            '일행이 직접 운전하는 차량의 좌석 안내',
          );
          if (constraints.maxWidth < 460) {
            return Column(
              children: [chauffeur, const SizedBox(height: 12), selfDriven],
            );
          }
          return Row(
            children: [
              Expanded(child: chauffeur),
              const SizedBox(width: 12),
              Expanded(child: selfDriven),
            ],
          );
        },
      ),
      '추가 교육 — 식당에서는 어디가 상석일까요?': _diagram('restaurant_seating', '식당 상석 안내 그림'),
    };
  }

  Future<void> _explain() async {
    if (_opening) return;
    _opening = true;
    final state = _state!;
    final revealed = state.solutionRevealed;
    try {
      final action = await Navigator.of(context).push<ExplanationAction>(
        MaterialPageRoute(
          builder: (_) => LessonExplanationScreen(
            content: _education,
            partner: widget.partner,
            progressHeader: _progress(),
            profileAsset: _profile,
            answerRevealed: revealed,
            hasNextProblem: true,
            nextLabel: widget.application ? '학습 완료' : '응용 문제로 이동',
            inlineDetails: widget.application,
            shortDetails: widget.application ? _education.reasons : null,
            sectionIllustrations: _diagrams(),
          ),
        ),
      );
      if (!mounted) return;
      if (action == ExplanationAction.replay) {
        setState(() {
          state.resetAttempt();
          _showHint = false;
        });
      } else if (action == ExplanationAction.next) {
        if (widget.application) {
          await _complete(revealed);
        } else {
          final progress = TransportProgress.instance;
          final record = progress.session(schoolWork05Id);
          if (record.phase != 'complete') {
            record.phase = 'basic_complete';
            progress.changed();
          }
          await Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => SchoolWork05Screen(
                partner: widget.partner,
                application: true,
                basicOutcome: revealed
                    ? LearningEnd.answerRevealed
                    : LearningEnd.directCorrect,
              ),
            ),
          );
        }
      }
    } finally {
      _opening = false;
    }
  }

  Future<void> _complete(bool revealed) async {
    final gateway = TopicCompletionBinding.of(context);
    if (gateway == null || widget.basicOutcome == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('학습 완료 서비스를 연결해 주세요.')));
      return;
    }
    final resources = await Future.wait([
      rootBundle.loadString('assets/application01/completion_screen_spec.json'),
      rootBundle.loadString('assets/application05/content/reward_policy.json'),
    ]);
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => TopicCompletionScreen(
          partner: widget.partner,
          topicTitle: schoolWork05Title,
          spec: jsonDecode(resources[0]),
          onNext: null,
          complete: () async {
            final receipt = await gateway.complete(
              TopicSetOutcome(
                topicId: 'school_work_05',
                basic: widget.basicOutcome,
                application: revealed
                    ? LearningEnd.answerRevealed
                    : LearningEnd.directCorrect,
              ),
              TopicRewardConfig.fromJson(jsonDecode(resources[1])),
            );
            final progress = TransportProgress.instance;
            final record = progress.session(schoolWork05Id);
            if (record.phase != 'complete') {
              record.hasFailed =
                  revealed || widget.basicOutcome == LearningEnd.answerRevealed;
            }
            record.phase = 'complete';
            record.firstCompletedAt ??= DateTime.now();
            progress.changed();
            return receipt;
          },
        ),
      ),
    );
  }

  Widget _surface(ChoiceLessonState state) => AspectRatio(
    aspectRatio: _touch.size.aspectRatio,
    child: LayoutBuilder(
      builder: (context, box) => GestureDetector(
        key: const Key('school05-scene'),
        onTapUp: _locked || !state.canSelect
            ? null
            : (event) {
                final seat = _touch.hitDisplay(
                  event.localPosition,
                  box.biggest,
                );
                if (seat != null) unawaited(_judge(seat));
              },
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              _scenePath,
              fit: BoxFit.contain,
              semanticLabel: widget.application
                  ? '출입문과 테이블, 좌석 여섯 개가 있는 회의실'
                  : '교수님이 운전석에 앉아 있고 나머지 좌석이 비어 있는 차량',
            ),
            if (state.success || state.solutionRevealed)
              CustomPaint(
                painter: _SeatHighlight(_touch.size, _touch.answer.vertices),
              ),
            if (state.busy && !MediaQuery.disableAnimationsOf(context))
              IgnorePointer(
                child: Stack(
                  children: [
                    ResultFeedbackOverlay(
                      correct: state.success,
                      animation: _effect,
                      bounds: Offset.zero & box.biggest,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final state = _state;
    if (state == null) {
      return Scaffold(
        appBar: _error ? AppBar() : null,
        body: Center(
          child: _error
              ? TextButton(
                  onPressed: () {
                    setState(() => _error = false);
                    unawaited(_load());
                  },
                  child: const Text('학습 자료 다시 불러오기'),
                )
              : const CircularProgressIndicator(),
        ),
      );
    }
    final problem = state.problem;
    return Scaffold(
      key: ValueKey('school05-$_stage-ready'),
      backgroundColor: Colors.white,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            const MannersLearningHeader(),
            const SizedBox(height: 12),
            _progress(),
            const Divider(height: 28, color: Color(0xFFEEEEEE)),
            Text(
              problem.title,
              style: const TextStyle(
                fontSize: 20,
                height: 1.45,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 12),
            Center(
              child: Chip(
                avatar: const Icon(Icons.touch_app_outlined, size: 19),
                label: Text(problem.instruction),
                side: BorderSide.none,
                backgroundColor: const Color(0xFFF4F4F4),
              ),
            ),
            const SizedBox(height: 8),
            _surface(state),
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              child: Text(
                '남은 기회 ${problem.maxSubmissions - state.validSubmissions}회',
              ),
            ),
            if (_showHint)
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 319),
                  child: MannersHintBubble(
                    partner: widget.partner,
                    stage: state.hintStep,
                    hintMessages: problem.hints,
                    profileAsset: _profile,
                    fitLongestMessage: true,
                  ),
                ),
              )
            else if (!state.canSelect)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF4F4F4),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    state.solutionRevealed
                        ? '정답은 ${_touch.answer.label}이에요. 성공으로 기록되지 않아요.'
                        : state.feedback,
                  ),
                ),
              ),
            const SizedBox(height: 8),
            if (state.success || state.solutionRevealed)
              _button(problem.correctLabel, _locked ? null : _explain)
            else if (state.phase == ChoicePhase.finalFailure)
              _button(
                problem.failLabel,
                _locked ? null : () => setState(state.reveal),
              )
            else ...[
              if (state.phase == ChoicePhase.wrongComplete)
                _button(
                  problem.retryLabel,
                  _locked ? null : () => setState(state.retry),
                ),
              if (state.canHint)
                _button(
                  state.hintStep == 0 ? '힌트 보기' : '다음 힌트 보기',
                  _locked
                      ? null
                      : () => setState(() {
                          state.showHint();
                          _showHint = true;
                        }),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _button(String label, VoidCallback? onPressed) => FilledButton(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      backgroundColor: const Color(0xFF191D1A),
      minimumSize: const Size.fromHeight(48),
    ),
    child: Text(label),
  );
}

class _SeatHighlight extends CustomPainter {
  const _SeatHighlight(this.sceneSize, this.vertices);
  final Size sceneSize;
  final List<Offset> vertices;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = containedSceneFrame(sceneSize, size);
    final path = Path()
      ..addPolygon([
        for (final point in vertices)
          frame.topLeft + point * (frame.width / sceneSize.width),
      ], true);
    canvas.drawPath(path, Paint()..color = const Color(0x334CA86A));
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF24834D)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_SeatHighlight oldDelegate) =>
      sceneSize != oldDelegate.sceneSize || vertices != oldDelegate.vertices;
}
