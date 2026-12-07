# 식사 매너 02 기본·응용 통합 구현 (2026-12-02)

## 파일과 ID
- app/lib/screens/dining02_screen.dart: 원본 JSON → 기존 ChoiceLessonData / SequenceQuestion 변환, 기본·응용·해설·완료 연결.
- app/assets/dining02/: 승인 장면6개, 행동 아이콘3개, 원본 spec/mapping JSON2개 및 별도로 분리한 교육 콘텐츠 JSON2개. 원본11파일 바이트 동일. QA·전체화면 참고 이미지는 런타임 제외.
- app/lib/screens/choice_lesson_screen.dart / sequence_lesson_screen.dart: optional progressHeader 및 filledHints 추가. 기존 기본값 유지.
- app/lib/screens/sequence_lesson_state.dart: requireChangedOrder opt-in. 식사02만 초기/직전 제출 배열과 같으면 제출 차단.
- app/lib/screens/learning_screens.dart / learning_catalog.dart: 목록 dining-2 진입 및 제목·완료 상태.
- app/lib/screens/dining01_screen.dart: 완료 후 실제 식사02로 이동.
- app/pubspec.yaml: 에셋 등록.
- app/test/dining02_test.dart: 정답/제출/시도/배열 유지/화면 검증.

목록 ID dining-2, 문제 ID dining_02_basic / dining_02_application, 보상 topicId dining_02. 대중교통 및 dining_01과 분리.
선택 캐릭터 dog/cat/monkey를 dangdang/nyangnyang/mongmong 매핑에 연결. spec 및 mapping을 실제로 읽어 장면과 문구를 결정한다.

## 동작
- 기본 선택형은 B, 선택 후 제출해야 판정. 재도전은 선택 해제, 총4회 유효 제출, 최종 공개는 성공과 분리.
- 응용 순서형은 CBA 초기화, ABC만 정답. 초기 배열과 실제로 달라야 제출 가능. 오답 배열은 재도전 후 유지하고 동일 배열 재제출을 막음. 그림·텍스트·ID는 기존 SequenceCardList로 함께 이동.
- 선택/드래그/힌트는 제출 횟수를 차감하지 않음. 정답 이후 중복 입력 차단은 기존 state와 popup 사용.
- 기존2단계 힌트, 중앙O/X·효과음·진동·결과 팝업, 기본 상세/응용 inline 해설 및 완료 화면 재사용.
- A도 배려가 될 수 있다는 설명 및 ABC는 이번 상황의 권장 절차라는 주의 문구 유지. 출처·기관·연도를 새로 만들지 않음.
- 907×549 / 907×486 장면 비율 유지. 응용 프레임 중복 없음. 행동 아이콘은174×100 비율 contain.
- 새 route마다 선택·순서·힌트·시도는 새 state로 생성. 영구 완료 및 보상 기록은 유지.
- 기존 TopicCompletionGateway 및 공통 보상량을 사용. 기본·응용 결과를 함께 전달하고 dining_02 키로 중복 방지. 식사01에서 추가한 미보상 공개→첫 성공 회복 옵션 적용.
- 운영 서버 지급 API는 새로 구현하지 않음. 기존 체험 gateway 검수 범위.
- 식사03 새 세트는 미구현이므로 완료 화면 다음 버튼 비활성.

## 검수
- 관련41개 검사 통과(식사02 신규9개, 식사01·기존 선택형·순서형·응용04 회귀 포함).
- 선택A/B/C, 총4회 실패 및 공개, 초기CBA·무변경 차단·6개 순열 비교·재도전 배열 유지 확인.
- 캐릭터3종 기본·응용 실제Flutter 렌더,320/360/390dp 레이아웃 확인.
- 캡처: C:/Users/gjo49/Documents/Codex/dining02-review
- 실제기기 터치/음향/진동·OS공유·운영 서버 지급과 전체 카테고리 전수 검사는 미수행.
- 임시로 새로운 이미지를 제작하거나 승인 아트를 수정하지 않음.
- 커밋·푸시 없음. 실행 폴더: C:/Users/gjo49/Documents/Codex/frontend-publish-commits-20261127/app.

최종 검사: flutter analyze 문제 없음, 관련41개 검사 통과(종료0), main_prototype.dart 웹 빌드 성공(종료0), Wasm 사전 컴파일 성공. 로그는 dining02-checked-analyze.log / dining02-checked-tests.log / dining02-checked-build.log.
아트 참고: ZIP README에 명시된 승인 PNG의 벽면 연결 흔적·가장자리 잔여 픽셀 및 몽몽이 김 표현은 원본 그대로 유지했습니다. 추가 아트 제작은 하지 않았습니다.

## 정답 후 null 오류 수정
선택형 피드백 데이터가 correct/wrong 키였으나 공통 ChoiceLessonState는 A/B/C 키로 조회하고 있었습니다. dining02_screen.dart의 매핑을 선택지 ID별 문구로 수정했습니다. dining02_test.dart에 선택지별 feedback 조회와 실제 A/C 오답→재도전→B 정답→공통 팝업→해설 진입 검사를 추가했습니다. 캐릭터3종 포함 신규 검사9개 통과(종료0). 기존 정답 기준·에셋·보상은 변경하지 않았습니다.
