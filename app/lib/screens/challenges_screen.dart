import 'package:flutter/material.dart';

import '../backend.dart';

/// 도전과제 탭(ADR 0010). 값과 목표는 backend가 계산하고, 여기서는 제목·설명·아이콘만 정한다.
class ChallengesScreen extends StatefulWidget {
  const ChallengesScreen({super.key});
  @override
  State<ChallengesScreen> createState() => _ChallengesScreenState();
}

class _ChallengesScreenState extends State<ChallengesScreen> {
  int _tab = 0;
  static const _green = Color(0xFF476B5B);

  /// 카테고리 마스터의 이름과 아이콘. 키는 카테고리 id(ADR 0010 §3).
  static const _categories = <String, (String, IconData)>{
    'transport': ('대중교통', Icons.directions_bus_outlined),
    'public': ('공공장소', Icons.park_outlined),
    'dining': ('식사', Icons.restaurant),
    'conversation': ('대화', Icons.forum_outlined),
    'school-work': ('학교·직장', Icons.business_center_outlined),
    'digital': ('디지털', Icons.devices_outlined),
  };

  static (String title, String description, IconData icon) _look(Mission m) {
    final n = m.goal;
    switch (m.id) {
      case MissionId.todayStart:
        return ('오늘의 첫걸음', '오늘 문제 $n개 풀기', Icons.directions_walk);
      case MissionId.todayHalf:
        return ('배려를 쌓는 하루', '오늘 문제 $n개 풀기', Icons.favorite_outline);
      case MissionId.todayDone:
        return ('오늘의 매너 완주', '오늘의 데일리 학습 마치기', Icons.flag_outlined);
      case MissionId.weekDays:
        return ('꾸준한 매너 습관', '이번 주 데일리 $n일 마치기', Icons.calendar_month_outlined);
      case MissionId.weekManners:
        return ('다양한 매너 배우기', '서로 다른 매너 $n개 풀기', Icons.auto_stories_outlined);
      case MissionId.weekCategories:
        return ('매너 탐험가', '서로 다른 카테고리 $n개 학습하기', Icons.explore_outlined);
      case MissionId.weekReviews:
        return ('복습하는 습관', '배운 매너를 다른 날에 $n번 다시 풀기', Icons.history);
      case MissionId.firstStep:
        return ('첫걸음', '문제 $n개 풀기', Icons.directions_walk);
      case MissionId.collector:
        return (
          '매너 수집가',
          '서로 다른 매너 $n개 풀기',
          Icons.collections_bookmark_outlined,
        );
      case MissionId.steady:
        return ('꾸준함', '데일리 $n일 마치기', Icons.local_fire_department_outlined);
      case MissionId.explorer:
        return ('탐험가', '서로 다른 카테고리 $n개 학습하기', Icons.explore_outlined);
      case MissionId.positionBest:
        return ('행동 달인', '위치형 문제에서 최선 $n회 달성하기', Icons.touch_app_outlined);
      case MissionId.orderBest:
        return ('순서 고수', '순서형 문제에서 최선 $n회 달성하기', Icons.format_list_numbered);
      case MissionId.reviews:
        return ('복습 습관', '배운 매너를 다른 날에 $n번 다시 풀기', Icons.history);
      case MissionId.categoryMaster:
        final (name, icon) = _categories[m.category]!;
        return ('$name 마스터', '$name에서 최선 $n회 달성하기', icon);
      case MissionId.allCategories:
        return ('매너스 마스터', '카테고리 마스터 $n개 달성하기', Icons.emoji_events_outlined);
    }
  }

  Widget _bar(double value, double height) => LinearProgressIndicator(
    value: value,
    minHeight: height,
    color: _green,
    backgroundColor: const Color(0xFFE9EAEC),
    borderRadius: const BorderRadius.all(Radius.circular(8)),
  );

  Widget _mission(Mission m) {
    final (title, description, icon) = _look(m);
    return _panel(
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 30, color: _green),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (_achieved(m))
                      const Icon(
                        Icons.check_circle,
                        size: 18,
                        color: _green,
                        semanticLabel: '달성',
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  description,
                  style: const TextStyle(fontSize: 11, color: Colors.black54),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: _bar(m.value / m.goal, 6)),
                    const SizedBox(width: 10),
                    Text(
                      '${m.value} / ${m.goal}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static bool _achieved(Mission m) => m.value == m.goal;

  Widget _panel(Widget child) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xFFE7E8EA)),
    ),
    child: child,
  );
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Challenges>(
    valueListenable: backend.challenges,
    builder: (context, challenges, _) => _page(context, challenges),
  );

  Widget _page(BuildContext context, Challenges c) {
    final missions = [c.daily, c.weekly, c.achievements][_tab];
    final achieved = missions.where(_achieved).length;
    final ratio = achieved / missions.length;
    return Scaffold(
      backgroundColor: const Color(0xFFF9F9F9),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Material(
          color: Colors.white,
          child: Row(
            children: [
              _navigation(
                Icons.home_outlined,
                '홈',
                () => Navigator.of(context).pop('home'),
              ),
              _navigation(
                Icons.menu_book_outlined,
                '학습하기',
                () => Navigator.of(context).pop('learn'),
              ),
              _navigation(Icons.emoji_events, '도전과제', () {}, selected: true),
              _navigation(
                Icons.person_outline,
                '마이페이지',
                () => Navigator.of(context).pop('profile'),
              ),
            ],
          ),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 24),
          children: [
            const Text(
              '도전과제',
              style: TextStyle(fontSize: 25, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 6),
            const Text(
              '작은 도전을 하며 매너 습관을 쌓아보세요.',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: const Color(0xFFEEEEEE),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                children: List.generate(
                  3,
                  (i) => Expanded(
                    child: Semantics(
                      selected: _tab == i,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(22),
                        onTap: () => setState(() => _tab = i),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: _tab == i
                                ? const Color(0xFF191D1A)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(22),
                          ),
                          child: Text(
                            ['일일', '주간', '업적'][i],
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: _tab == i ? Colors.white : Colors.black54,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            _panel(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ['오늘의 달성 현황', '이번 주 학습 현황', '나의 업적'][_tab],
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '$achieved / ${missions.length} 달성',
                        style: const TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        '${(ratio * 100).round()}%',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _bar(ratio, 8),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _panel(
              Row(
                children: [
                  Icon(
                    _tab == 2
                        ? Icons.workspace_premium_outlined
                        : Icons.insights_outlined,
                    color: _green,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _tab == 1
                          ? '이번 주 획득 XP  ${c.weekXp}'
                          : _tab == 2
                          ? '획득한 배지  $achieved'
                          : '오늘 획득 XP  ${c.todayXp}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            for (final m in missions) ...[
              _mission(m),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
  }

  Widget _navigation(
    IconData icon,
    String label,
    VoidCallback onTap, {
    bool selected = false,
  }) => Expanded(
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 25, color: selected ? Colors.black : Colors.grey),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                color: selected ? Colors.black : Colors.grey,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
