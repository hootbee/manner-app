# 식사 01 UX 및 재학습 수정 (2026-12-01)

이번 요청은 이전 4라운드 명세를 대체한다. 승인 PNG 및 정답 JSON은 변경하지 않았다.

## 원인 및 수정
- 기존 드래그는 global 좌표를 가운데 Navigator Overlay의 local 좌표로 사용해, 브라우저 가로 여백만큼 이미지가 밀렸다. Overlay RenderBox.globalToLocal로 변환한다. 카드가 아니라 실제 식기 그림의 contain 영역을 계산해 잡은 상대 지점을 feedback 크기에 반영한다.
- 물건별 attempts(최대4), placed 집합으로 변경. 무효·취소는 차감하지 않고, 오답 직후 팝업을 닫으면 같은 물건을 재시도할 수 있다. 한 물건이4회 소진되면 문제 실패이며 다른 미완료 물건도 입력을 멈춘다.
- 상태 표시는 배치 완료 수와 선택 물건의 남은 시도. 실패 후 버튼은 정답 확인 → 해설 보기, 전체 성공만 다음으로.
- 기본 설명을 화면 아래쪽 친구의 식사 방향으로 수정하고 baked label 위치에 Flutter 안내로 덮어쓴다. 음식/식기 정답 위치와 PNG는 보존한다.
- 새 route는 항상 빈 배치·시도·힌트로 시작한다. 기존 완료 레코드 및 reward ledger는 삭제하지 않는다. 재풀기와 기본→응용 전환은 스크롤을 처음으로 돌린다.
- 5개 카드를 반응형 한 줄로 배치하며 최소 폭보다 좁으면 가로 스크롤 지원. 고정 하단은 Scaffold.bottomNavigationBar+SafeArea이며 본문 끝에24dp 추가 여백. 힌트는 명시적 검은색 FilledButton.
- 기존 0XP 공개 완료 뒤 첫 직접 성공 보상이 가능하도록 TopicRewardConfig에 allow_success_after_reveal opt-in 추가. 식사01만 활성화한다. 기존 대중교통 기본값은 false. 보상 ledger 동일 키를 직렬 처리해 최초 성공만 지급하며 과거 최초 완료일은 유지한다. 지급액은 기존 정책 그대로다.

## 파일
- app/lib/screens/dining01_screen.dart
- app/lib/screens/dining01_state.dart
- app/lib/backend.dart (보상 설정 선택 필드만)
- app/lib/fake/preview_topic_completion.dart (선택 정책만)
- app/test/dining01_test.dart

## 검사 범위
- 관련 검사48개 통과: 식사 기본·응용/3종 캐릭터/320·360·390dp, 가운데 배치된390dp Navigator와1000dp 창의 좌표 변환, 재진입에서 과거 배치를 무시하며 기록을 보존하는지, 즉시 재시도 및4회 실패, 무효 차감 없음, 기본·응용 독립 세션, 중복 보상 및0XP 공개→첫 성공 회복, 기존 응용01·대중교통·재도전 회귀.
- 기존 대중교통 재풀기 UX는 변경하지 않았으며 관련 회귀 검사로 확인했다. 전체 카테고리의 완료 문제를 실제 기기에서 각각 재진입한 검사는 아니다.
- Flutter 렌더 캡처: C:/Users/gjo49/Documents/Codex/dining01-ux-review (캐릭터3종 기본·응용).
- 실제 Android/iOS 터치·음향·진동과 운영 서버의 보상 지급은 미검증. 현재 기존 체험 보상 adapter의 회복 정책만 구현했다.
- 별도 커밋/푸시 없음. 실행 폴더는 frontend-publish-commits-20261127/app.

최종 검증: flutter analyze 문제 없음. 관련 검사48개 전부 통과, 종료 코드0. 로그: dining01-ux-analyze-final.log / dining01-ux-checked.log.
