import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'common_result_popup.dart';
import 'digital02_board.dart';
import 'digital02_data.dart';
import 'digital02_game.dart';
import 'digital02_placement.dart';
import 'lesson_explanation_content.dart';
import 'lesson_explanation_screen.dart';
import 'manners_hint_bubble.dart';
import 'manners_learning_header.dart';
import 'manners_lesson_progress.dart';
import 'partner_selection_screen.dart';
import 'result_feedback_overlay.dart';
import 'topic_completion.dart';
import 'topic_completion_screen.dart';
import 'transport_progress.dart';

Widget digital02Progress({bool application = false}) => MannersLessonProgress(
  number: 2,
  application: application,
  categoryName: '디지털 매너',
  categoryIcon: Icons.laptop_mac,
  basicLabel: '기본 02/20 · 1/2',
);

class Digital02ApplicationScreen extends StatefulWidget {
  const Digital02ApplicationScreen({
    super.key,
    required this.partner,
    required this.basicOutcome,
  });
  final MannerPartner partner;
  final LearningEnd basicOutcome;

  @override
  State<Digital02ApplicationScreen> createState() =>
      _Digital02ApplicationScreenState();
}

class _Digital02ApplicationScreenState extends State<Digital02ApplicationScreen>
    with SingleTickerProviderStateMixin {
  late Future<(Digital02Content, List<String>)> _data = _load();
  Digital02Game? _game;
  int _hint = 0;
  bool _busy = false, _showHint = false, _opening = false;
  Digital02Drop? _last;
  final _popup = LessonResultPresenter();
  late final _effect = AnimationController(
    vsync: this,
    duration: ResultFeedbackOverlay.duration,
  );

  Future<(Digital02Content, List<String>)> _load() async {
    final content = await Digital02Content.load();
    final zones = await readDigital02('drop_zones.json');
    return (content, [for (final z in zones['zones']) z['zone_id'] as String]);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final progress = TransportProgress.instance;
      final record = progress.session(digital02Id);
      if (record.phase == 'complete') return;
      record.phase = 'basic_complete';
      progress.changed();
    });
  }

  @override
  void dispose() {
    _popup.dispose();
    _effect.dispose();
    super.dispose();
  }

  Future<void> _drop(
    Digital02Game game,
    String sticker,
    Digital02Decision decision,
  ) async {
    if (_busy) return;
    final result = game.drop(sticker, decision);
    if (result == Digital02Drop.invalid) return;
    setState(() {
      _last = result;
      _showHint = false;
      _busy = true;
    });
    if (result == Digital02Drop.wrong &&
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      unawaited(HapticFeedback.lightImpact().catchError((Object _) {}));
    }
    if (!MediaQuery.disableAnimationsOf(context)) {
      try {
        await _effect.forward(from: 0).orCancel;
      } on TickerCanceled {
        return;
      }
    }
    if (!mounted) return;
    await _popup.show(
      context,
      partner: widget.partner,
      correct: result == Digital02Drop.correct,
      finalFailure: game.failed,
      muted: false,
    );
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _explain(Digital02Content content, bool failed) async {
    if (_opening) return;
    _opening = true;
    try {
      final action = await Navigator.of(context).push<ExplanationAction>(
        MaterialPageRoute(
          builder: (_) => LessonExplanationScreen(
            content: LessonExplanationContent.fromJson(
              content.education('application'),
            ),
            partner: widget.partner,
            progressHeader: digital02Progress(application: true),
            profileAsset: digital02Profile(widget.partner),
            inlineDetails: true,
            answerRevealed: failed,
            hasNextProblem: true,
            nextLabel: '학습 완료',
          ),
        ),
      );
      if (!mounted) return;
      if (action == ExplanationAction.replay) {
        setState(() {
          _game = null;
          _last = null;
          _hint = 0;
          _showHint = false;
        });
      } else if (action == ExplanationAction.next) {
        await _complete(failed);
      }
    } finally {
      _opening = false;
    }
  }

  Future<void> _complete(bool failed) async {
    final gateway = TopicCompletionBinding.of(context);
    if (gateway == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('학습 완료 서비스를 연결해 주세요.')));
      return;
    }
    final files = await Future.wait([
      rootBundle.loadString('assets/application01/completion_screen_spec.json'),
      rootBundle.loadString('assets/application05/content/reward_policy.json'),
    ]);
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => TopicCompletionScreen(
          partner: widget.partner,
          topicTitle: digital02Title,
          spec: jsonDecode(files[0]),
          onNext: null,
          complete: () async {
            final receipt = await gateway.complete(
              TopicSetOutcome(
                topicId: 'digital_02',
                basic: widget.basicOutcome,
                application: failed
                    ? LearningEnd.answerRevealed
                    : LearningEnd.directCorrect,
              ),
              TopicRewardConfig.fromJson(jsonDecode(files[1])),
            );
            final progress = TransportProgress.instance;
            final record = progress.session(digital02Id);
            if (record.phase != 'complete') {
              record.hasFailed =
                  failed || widget.basicOutcome == LearningEnd.answerRevealed;
              record.phase = 'complete';
              record.firstCompletedAt ??= DateTime.now();
              progress.changed();
            }
            return receipt;
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<(Digital02Content, List<String>)>(
        future: _data,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Scaffold(
              appBar: AppBar(),
              body: Center(
                child: TextButton(
                  onPressed: () => setState(() => _data = _load()),
                  child: const Text('학습 자료를 다시 불러오기'),
                ),
              ),
            );
          }
          final data = snapshot.data;
          if (data == null) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          final (content, zones) = data;
          final game = _game ??= Digital02Game(zones, [
            for (final s in content.mapping['shared_stickers'])
              s['sticker_id'] as String,
          ]);
          final copy = content.copy['application'] as Map;
          final finished = game.failed || game.success;
          final message = game.failed
              ? '정답을 확인했어요. 성공으로 기록되지 않아요.'
              : game.success
              ? copy['complete']
              : _last == Digital02Drop.correct
              ? copy['correct']
              : _last == Digital02Drop.wrong
              ? copy['wrong']
              : null;
          return Scaffold(
            backgroundColor: Colors.white,
            body: SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
                children: [
                  const MannersLearningHeader(),
                  const SizedBox(height: 12),
                  digital02Progress(application: true),
                  const Divider(height: 28, color: Color(0xFFEEEEEE)),
                  Text(
                    copy['title'],
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    copy['situation'],
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.5,
                      color: Colors.black54,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Stack(
                    children: [
                      Digital02Board(
                        content: content,
                        partner: widget.partner,
                        covered: game.covered,
                        enabled:
                            !_busy && !finished && _last != Digital02Drop.wrong,
                        onDrop: (id, decision) => _drop(game, id, decision),
                      ),
                      if (_busy && _last != null)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: LayoutBuilder(
                              builder: (context, box) => Stack(
                                children: [
                                  ResultFeedbackOverlay(
                                    correct: _last == Digital02Drop.correct,
                                    animation: _effect,
                                    bounds: Offset.zero & box.biggest,
                                    reduceMotion:
                                        MediaQuery.disableAnimationsOf(context),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Semantics(
                    liveRegion: true,
                    child: Text('남은 기회 ${game.remaining}회'),
                  ),
                  if (_showHint)
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 319),
                        child: MannersHintBubble(
                          partner: widget.partner,
                          stage: _hint,
                          hintMessages: (copy['hints'] as List).cast<String>(),
                          profileAsset: digital02Profile(widget.partner),
                          fitLongestMessage: true,
                        ),
                      ),
                    )
                  else if (message != null)
                    Container(
                      key: const Key('digital02-drop-feedback'),
                      margin: const EdgeInsets.only(top: 8),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF4F4F4),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Semantics(liveRegion: true, child: Text(message)),
                    ),
                  const SizedBox(height: 8),
                  if (finished)
                    _button(
                      '해설 보기',
                      _busy ? null : () => _explain(content, game.failed),
                    )
                  else ...[
                    if (_last == Digital02Drop.wrong)
                      _button(
                        '다시 시도하기',
                        _busy ? null : () => setState(() => _last = null),
                      ),
                    if (_hint < 2)
                      _button(
                        _hint == 0 ? '힌트 보기' : '다음 힌트 보기',
                        _busy
                            ? null
                            : () => setState(() {
                                _hint++;
                                _showHint = true;
                              }),
                      ),
                  ],
                ],
              ),
            ),
          );
        },
      );

  Widget _button(String label, VoidCallback? action) => FilledButton(
    onPressed: action,
    style: FilledButton.styleFrom(
      backgroundColor: const Color(0xFF191D1A),
      minimumSize: const Size.fromHeight(48),
    ),
    child: Text(label),
  );
}
