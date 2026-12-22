import 'transport_progress.dart';
import 'conversation04_screen.dart' show conversation04Title;
import 'conversation05_screen.dart'
    show conversation05Title, conversation06Title;
import 'public_choice_lesson_screen.dart' show PublicChoiceLesson;
import 'dining06_screen.dart' show dining06Title;
import 'digital_choice_lesson_screen.dart' show DigitalChoiceLesson;
import 'school_work_lesson_screen.dart' show SchoolWorkLesson;
import 'school_work05_screen.dart' show schoolWork05Title;

enum LessonStatus { notStarted, inProgress, completed }

/// Prototype presentation data; no authentication, persistence or backend calls.
class LearningLesson {
  const LearningLesson({
    required this.id,
    required this.title,
    this.keywords = '',
    LessonStatus status = LessonStatus.notStarted,
  }) : _status = status;
  final String id, title, keywords;
  final LessonStatus _status;
  bool get hasFailed =>
      TransportProgress.instance.sessions[id]?.hasFailed ?? false;
  LessonStatus get status {
    if (!id.startsWith('transport-') &&
        !id.startsWith('public-') &&
        !id.startsWith('dining-') &&
        !id.startsWith('conversation-') &&
        !id.startsWith('school-work-') &&
        !id.startsWith('digital-')) {
      return _status;
    }
    final session = TransportProgress.instance.sessions[id];
    if ((id == 'dining-1' ||
            id == 'dining-2' ||
            id == 'dining-3' ||
            id == 'dining-4' ||
            id == 'dining-5' ||
            id == 'dining-6' ||
            id == 'public-1' ||
            id == 'public-2' ||
            id == 'public-3' ||
            PublicChoiceLesson.values.any((lesson) => lesson.id == id) ||
            id == 'digital-1' ||
            id == 'digital-2' ||
            DigitalChoiceLesson.values.any((lesson) => lesson.id == id) ||
            id == 'conversation-1' ||
            id == 'conversation-2' ||
            id == 'conversation-4' ||
            id == 'conversation-5' ||
            id == 'conversation-6' ||
            id == 'school-work-5' ||
            SchoolWorkLesson.values.any((lesson) => lesson.id == id)) &&
        session?.phase == 'complete') {
      return LessonStatus.completed;
    }
    return session?.firstCompletedAt != null
        ? LessonStatus.completed
        : session != null
        ? LessonStatus.inProgress
        : LessonStatus.notStarted;
  }

  bool matches(String query) => matchesLearningQuery('$title $keywords', query);
}

bool matchesLearningQuery(String text, String query) {
  final normalized = text.toLowerCase().replaceAll(RegExp(r'\s+'), '');
  return query
      .toLowerCase()
      .trim()
      .split(RegExp(r'\s+'))
      .every((term) => normalized.contains(term));
}

class LearningCategory {
  const LearningCategory({
    required this.id,
    required this.title,
    required this.description,
    required this.artIndex,
    required this.lessons,
  });
  final String id, title, description;
  final int artIndex;
  final List<LearningLesson> lessons;
  int get completed =>
      lessons.where((l) => l.status == LessonStatus.completed).length;
  double get progress => lessons.isEmpty ? 0 : completed / lessons.length;
  List<LearningLesson> search(String query) =>
      lessons.where((l) => l.matches(query)).toList();
  bool matches(String query) =>
      matchesLearningQuery('$title $description', query) ||
      search(query).isNotEmpty;
}

List<LearningLesson> _lessons(
  String category,
  List<(String, String)> topics,
  int completed, {
  bool transport = false,
}) => List.unmodifiable(
  List.generate(topics.length, (i) {
    final done = transport ? [0, 2, 3, 4].contains(i) : i < completed;
    final ongoing = transport ? i == 1 : i == completed;
    return LearningLesson(
      id: '$category-${i + 1}',
      title: topics[i].$1,
      keywords: topics[i].$2,
      status: done
          ? LessonStatus.completed
          : ongoing
          ? LessonStatus.inProgress
          : LessonStatus.notStarted,
    );
  }),
);

final List<LearningCategory> learningCategories = List.unmodifiable([
  LearningCategory(
    id: 'transport',
    title: '대중교통 매너',
    artIndex: 0,
    description: '모두가 더 편안한 이동을 위해\n지켜야 할 대중교통 매너를 배워요.',
    lessons: _lessons(
      'transport',
      [
        ('혼잡한 지하철에서 백팩 관리하기', '가방 백팩 지하철 승객 배려'),
        ('지하철 출입문 앞 통로 비우기', '지하철 하차 우선 통로 이동 몽몽이'),
        ('임산부 배려석 비워 두기', '서울 지하철 임산부 배지 좌석 자리 배려'),
        ('버스에서 배려하며 하차하기', '버스 정차 손잡이 어르신 순서 하차 통로'),
        ('버스에 음료를 가지고 탈 때', '서울 시내버스 컵 커피 밀폐 물병 음식물 반입'),
        ('기차 등받이 배려하기', '기차 좌석 등받이 양해 뒷승객 노트북'),
        ('노약자석 이용 예절', '좌석 자리 교통약자'),
        ('혼잡 시간대 매너', '출퇴근 공간 밀치기'),
        ('좌석에 바르게 앉기', '다리 자세 자리'),
        ('분실물 발견 시 대처 방법', '유실물 신고 물건'),
      ],
      4,
      transport: true,
    ),
  ),
  LearningCategory(
    id: 'dining',
    title: '식사 매너',
    artIndex: 1,
    description: '함께하는 식사 시간을 즐겁게!\n서로를 배려하는 식사 매너를 배워요.',
    lessons: _lessons('dining', [
      ('한국식 밥상 차리기와 함께 식사하는 배려', '밥 국 반찬 숟가락 젓가락 물컵 상차림'),
      ('음식이 나오는 시간 차이를 배려하기', '식사 시작 의사 확인 주문 누락 직원 문의'),
      ('공용 반찬과 집게 위생 지키기', '공용 집게 개인 젓가락 떨어진 도구 김치'),
      ('식사 중 대화 예절', '식사 중 대화 예절 지키기'),
      ('술을 따르고 받고 마시는 예절', '식사 술자리 주도 따르기 받기'),
      (dining06Title, '술자리 음주 거절 선택 존중'),
      ('식사 중 기침 예절', '식사 중 기침 예절 지키기'),
      ('흘린 음식 대처하기', '식탁에서 음식을 흘렸을 때 대처하기'),
      ('식사 후 자리 정돈하기', '식사 후 자리 정돈하기'),
      ('알레르기와 취향 존중하기', '음식 알레르기와 식사 취향 존중하기'),
    ], 3),
  ),
  LearningCategory(
    id: 'public',
    title: '공공장소 매너',
    artIndex: 2,
    description: '여럿이 함께 쓰는 공간에서\n모두가 편안해지는 배려를 배워요.',
    lessons: _lessons('public', [
      ('공공장소에서 줄 서기', '공공장소에서 줄 서기'),
      ('보행 공간 배려', '좁은 인도에서 다른 사람의 통행 공간 확보하기'),
      ('엘리베이터 이용 예절', '엘리베이터 이용 예절 지키기'),
      (PublicChoiceLesson.four.title, '도서관 정숙 열람실 키보드 소음 노트북 대화 관리자'),
      (PublicChoiceLesson.five.title, '쓰레기 무단투기 영화관 수거함 공동체 청소'),
      (PublicChoiceLesson.six.title, '흡연구역 금연 전자담배 간접흡연 골목 보행'),
      ('사진 촬영 권리 존중하기', '다른 사람의 사진 촬영 권리 존중하기'),
      ('공용 좌석 함께 쓰기', '공용 좌석을 혼자 차지하지 않기'),
      ('공중화장실 청결 지키기', '공중화장실을 청결하게 이용하기'),
      ('공공장소 기침 예절', '공공장소에서 기침 예절 지키기'),
    ], 2),
  ),
  LearningCategory(
    id: 'conversation',
    title: '대화 매너',
    artIndex: 3,
    description: '말 한마디에 배려를 담아\n기분 좋은 대화를 시작해 봐요.',
    lessons: _lessons('conversation', [
      ('호칭과 말 놓기', '동갑 존댓말 반말 상대방 의사 확인 존중'),
      ('대화 참여와 발언 순서', '말할 차례 존중하기 동시에 말하기 막차'),
      ('오해를 차분히 확인하기', '오해가 생겼을 때 차분하게 확인하기'),
      (conversation04Title, '대화 사생활 취미 첫인사 연봉 질문'),
      (conversation05Title, '외모 평가 농담 욕설 존중 중재'),
      (conversation06Title, '비밀 신뢰 휴학 전과 동의 사생활'),
      ('진심으로 사과하기', '실수했을 때 진심으로 사과하기'),
      ('감사한 마음 표현하기', '감사한 마음을 적절하게 표현하기'),
      ('정중히 부탁하고 거절하기', '정중하게 부탁하고 거절하기'),
      ('갈등 후 대화 마무리하기', '갈등 후 대화 마무리하기'),
    ], 5),
  ),
  LearningCategory(
    id: 'school-work',
    title: '학교 · 직장 매너',
    artIndex: 4,
    description: '함께 배우고 일하는 공간에서\n믿음을 만드는 기본 매너를 배워요.',
    lessons: _lessons('school-work', [
      (SchoolWorkLesson.one.title, '학교·직장 호칭 예절'),
      (SchoolWorkLesson.two.title, '학교·직장 충전기 허락 업무 공간 서랍'),
      (SchoolWorkLesson.three.title, '학교·직장 인사 교수님 상사 목례'),
      (SchoolWorkLesson.four.title, '수업 강의 지각 회의 조기 퇴실 집중 시간 배려'),
      (schoolWork05Title, '상석 좌석 자리 안내 차량 조수석 회의실'),
      (SchoolWorkLesson.six.title, '약속 시간 이동 계획 보고서 업무 마감 지연 협의'),
      ('업무 메일·메신저 예절', '업무 메일과 메신저 예절 지키기'),
      ('팀원 의견과 역할 존중하기', '팀원의 의견과 역할 존중하기'),
      ('공용 기기 사용 후 정리하기', '공용 기기 사용 후 정리하기'),
      ('실수를 책임 있게 보고하기', '실수했을 때 책임 있게 보고하기'),
    ], 6),
  ),
  LearningCategory(
    id: 'digital',
    title: '디지털 매너',
    artIndex: 5,
    description: '화면 너머에도 사람이 있어요.\n서로를 존중하는 디지털 매너를 배워요.',
    lessons: _lessons('digital', [
      ('단체 채팅방 소통 예절', '단체 채팅방에서 배려하며 소통하기'),
      ('타인의 사생활 존중', '사진 게시 전 동의와 채팅 캡처 개인정보 가리기'),
      ('AI·딥페이크 이용 윤리', 'AI 합성 동의 딥페이크 신고'),
      (DigitalChoiceLesson.four.title, '악플 비판 조롱 댓글 책임 있는 표현'),
      (DigitalChoiceLesson.five.title, '여론 군중심리 확증편향 영상 맥락 출처 검증'),
      (DigitalChoiceLesson.six.title, '중고거래 약속 시간 지각 상품 하자 정직'),
      ('화면 공유 전 정보 정리하기', '화면 공유 전에 개인정보 정리하기'),
      ('콘텐츠 저작권 존중하기', '다른 사람의 콘텐츠 저작권 존중하기'),
      ('온라인 괴롭힘에 대응하기', '온라인 괴롭힘 상황에 안전하게 대응하기'),
      ('기기 잠금과 정보 보호하기', '디지털 기기 잠금과 정보 보호하기'),
    ], 4),
  ),
]);
