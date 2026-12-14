# 식사 매너 01 기본·응용 구현

## 변경 파일
- app/lib/screens/dining01_state.dart: JSON 기반 판정, 물건별 고정·유효 시도, 전체 4라운드.
- app/lib/screens/dining01_screen.dart: 기본·응용 다중 드래그, 장면 합성, 기존 힌트·피드백·해설·완료 화면 연결.
- app/assets/dining01/: 승인 런타임 PNG 13개, 판정 JSON 2개, 매핑 JSON 및 별도 교육 콘텐츠 JSON 2개. QA·전체 화면 참고 이미지는 번들에서 제외.
- app/lib/screens/manners_lesson_progress.dart: 식사 카테고리 이름·아이콘·기본 단계 문구를 선택 인자로 지원. 기존 대중교통 기본값 유지.
- app/lib/screens/learning_screens.dart / learning_catalog.dart: 식사 01 진입·제목 및 완료 상태 연결.
- app/pubspec.yaml: 런타임 에셋 등록.
- app/test/dining01_test.dart: 판정·4라운드·고정·보상 및 3종 캐릭터 320/360/390dp 드래그 검사.

## 구현
- 원본 크기의 AspectRatio와 동일한 SizedBox를 사용해 contain의 여백을 없앰. RenderBox의 실제 원점과 단일 배율로 화면 중심점을 장면 좌표로 역변환.
- 카드 전체에서 드래그 시작, 손가락과 카드 중심 차이를 유지한 루트 Overlay 사용. 취소·화면 크기 변화 시 오버레이 해제. 동시 중복 입력 및 판정 중 입력 차단.
- 각 ID의 허용 사각형 및 식탁 다각형을 승인 JSON에서 직접 읽음. 경계를 포함. 숟가락·젓가락은 같은 허용 영역을 공유하되 각자의 최종 중심·크기·회전으로 고정.
- placed / attempted 집합과 round로 관리. 무효는 집합을 바꾸지 않음. 모든 미해결 물건의 유효 시도가 끝나야 라운드 종료. 재도전은 attempted만 비우며 placed 유지.
- 교육 문구는 전달된 요청서에서 별도 JSON으로 분리. 기본 상세 펼침·출처, 응용 inline 간단 해설, 기존 작은 프로필과 공통 힌트 재사용.
- 기본·응용 라운드·배치·공개·기본 해설 결과는 기존 TransportProgress의 식사 전용 레코드에 저장. 재진입 시 복원. 재풀기는 현재 단계 상태만 초기화.
- 완료 시 기존 TopicCompletionGateway 사용. topicId dining_01로 대중교통 기록과 분리. 기존 공통 보상 정책(현재 application05 공통 설정)을 그대로 읽고, 실패 공개 0 / 복습 0 규칙 유지.
- 물건별 XP 및 legacy firstCompletedAt 증가를 하지 않음. 완료 receipt 후 식사 레코드 phase를 complete로 변경해 목록에만 반영.
- 다음 식사 02의 새 기본·응용 세트는 미구현이므로 완료 화면의 다음 문제 버튼은 비활성. 기존 다른 문제를 새 세트인 것처럼 연결하지 않음.

## 검증
- 승인 런타임 원본 파일 16개 바이트 동일(변경 없음). retry_charge_unit:null은 보존하고 사용자 확정 4라운드 규칙을 상태 코드에 적용.
- 식사 신규 검사 19개 통과: 기본·응용 판정/무효/고정, 1~4라운드 성공, 최종 실패 공개, 중복·복습·실패 보상, 캐릭터 3종 실제 드래그.
- 해설·팝업·기존 대중교통·응용01·재도전·기존 식사 회귀를 포함한 검사 86개 통과(신규 검사와 중복 포함).
- 320/360/390dp에서 레이아웃 오류 없음. 캡처는 Flutter 위젯 테스트 실제 렌더링이며 실기기 캡처가 아님.
- 실제 Android/iOS 기기·OS 소리/진동·출처 웹사이트 접속은 검사하지 않음.
- 보상은 기존 체험용 gateway를 재사용. 운영 서버 지급 API를 새로 구현하거나 검증한 것은 아님.
- 승인 아트 추가 요청 없음. 고해상도 원본이나 PNG를 수정하지 않음.
- 별도 커밋·푸시는 수행하지 않음.

검수 캡처 및 로그: C:/Users/gjo49/Documents/Codex/dining01-review, dining01-tests.log, dining01-regression.log, dining01-analyze-final.log, dining01-build.log.

최종 정적 검사: No issues found, 종료 코드 0. 웹 빌드 main_prototype.dart 성공, Wasm 사전 컴파일 성공. 별도 실기기 테스트 미실행.
