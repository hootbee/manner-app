// 공통 문제 화면(ADR 0013 §5). Session 하나의 phase만 보고 네 단계를 그린다.
import 'package:flutter/material.dart';

import '../backend.dart';
import 'common_result_popup.dart';
import 'keep_words.dart';
import 'manners_learning_header.dart';
import 'partner_artwork.dart';
import 'partner_selection_screen.dart';
import 'result_feedback_overlay.dart';
import 'stages/stages.dart';

class SessionScreen extends StatefulWidget {
  const SessionScreen({super.key, required this.session, required this.partner});
  final Session session;
  final MannerPartner partner;

  @override
  State<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends State<SessionScreen> {
  final _popup = LessonResultPresenter();

  @override
  void dispose() {
    _popup.dispose();
    super.dispose();
  }

  Session get _s => widget.session;

  void _answer(Answer a) {
    if (_s.phase.value is! Asking) return;
    _s.answer(a);
    if (_s.phase.value case Answered(:final e)) {
      _popup.show(context, partner: widget.partner, correct: e.grade == Grade.best, finalFailure: false, muted: false);
    }
  }

  Future<void> _confirmQuit() async {
    final quit = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('그만 풀까요?'),
        content: const Text('이미 답한 기록과 XP는 남아요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('계속 풀기')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('그만하기')),
        ],
      ),
    );
    if (quit != true || !mounted) return;
    _s.quit();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: _s.phase,
        builder: (context, phase, _) => PopScope(
          canPop: phase is Finished,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _confirmQuit();
          },
          child: Scaffold(
            body: SafeArea(
              child: Column(
                children: [
                  const MannersLearningHeader(),
                  LinearProgressIndicator(value: phase.progress),
                  Expanded(
                    child: ListView(
                      key: ObjectKey(phase), // 단계마다 스크롤 위치와 답 위젯 상태를 새로 시작한다
                      padding: const EdgeInsets.all(20),
                      children: switch (phase) {
                        Intro() => _intro(phase),
                        Asking() => _asking(phase),
                        Answered() => _answered(phase),
                        Finished() => _finished(phase),
                      },
                    ),
                  ),
                  if (_button(phase) case (final label, final onPressed))
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton(onPressed: onPressed, child: Text(label)),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );

  (String, VoidCallback)? _button(Phase p) => switch (p) {
        Intro() => ('시작', _s.next),
        Asking() => null,
        Answered() => ('다음', _s.next),
        Finished() => ('완료', () => Navigator.pop(context)),
      };

  List<Widget> _intro(Intro p) => [
        Text(p.dayTitle, style: const TextStyle(color: Colors.black54)),
        const SizedBox(height: 8),
        Text(keepWords('${p.scene.time}  ${p.scene.title}'), semanticsLabel: '${p.scene.time}  ${p.scene.title}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        Text(keepWords(p.intro), semanticsLabel: p.intro, style: const TextStyle(fontSize: 16)),
      ];

  List<Widget> _question(Question q, {bool retry = false}) => [
        Wrap(spacing: 8, children: [
          Chip(label: Text(q.area)),
          if (retry) const Chip(label: Text('다시 풀기')),
        ]),
        const SizedBox(height: 12),
        Text(keepWords(q.prompt), semanticsLabel: q.prompt, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Text(keepWords(q.motto), semanticsLabel: q.motto, style: const TextStyle(color: Colors.black54)),
        const SizedBox(height: 20),
      ];

  List<Widget> _asking(Asking p) => [
        ..._question(p.q, retry: p.retry),
        answerArea(p.q, null, _answer),
      ];

  List<Widget> _answered(Answered p) {
    final e = p.e;
    return [
      ..._question(p.q),
      answerArea(p.q, e, _answer),
      const Divider(height: 32),
      Row(children: [
        ResultFeedbackSymbol(correct: e.grade == Grade.best, size: 32),
        const SizedBox(width: 12),
        Expanded(child: Text(keepWords(e.title), semanticsLabel: e.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
      ]),
      const SizedBox(height: 8),
      Text(keepWords(e.why), semanticsLabel: e.why),
      if (p.q case ChoiceQuestion(:final options))
        for (final o in options)
          if (e.options[o.id] case final g?)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(keepWords(o.text), semanticsLabel: o.text),
              subtitle: g.note == null ? null : Text(keepWords(g.note!), semanticsLabel: g.note),
              trailing: Text(_gradeLabel[g.grade]!),
            ),
      if (e.evidence case final ev?)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(onPressed: () => _showEvidence(ev), child: const Text('근거 보기')),
        ),
    ];
  }

  static const _gradeLabel = {Grade.best: '최선', Grade.ok: '괜찮음', Grade.avoid: '피해야 함'};

  void _showEvidence(Evidence ev) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (c) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(20),
            children: [
              Text(keepWords(ev.summary), semanticsLabel: ev.summary),
              for (final s in ev.sources)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(s.title),
                  subtitle: Text([s.publisher, s.date, ?s.locator, s.url].join('\n')),
                ),
            ],
          ),
        ),
      );

  List<Widget> _finished(Finished p) => [
        SizedBox(height: 160, child: PartnerArtwork(partner: widget.partner)),
        const SizedBox(height: 16),
        Text('+${p.xpGained} XP', textAlign: TextAlign.center, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        Text('처음에 맞힌 문제 ${p.firstTry} / ${p.total}', textAlign: TextAlign.center),
        Text('최고 콤보 ${p.bestCombo}', textAlign: TextAlign.center),
        if (p.streak case final streak?) Text('$streak일 연속 학습', textAlign: TextAlign.center),
        if (p.retryTomorrow.isNotEmpty) ...[
          const SizedBox(height: 20),
          const Text('내일 다시 볼 매너', style: TextStyle(fontWeight: FontWeight.w700)),
          for (final m in p.retryTomorrow) Text(keepWords('· $m'), semanticsLabel: '· $m'),
        ],
      ];
}
