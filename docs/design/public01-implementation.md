# 공공장소 01번 기본·응용 구현

## 범위와 진입

공공장소 카테고리 첫 문제(`public-1`)는 `Public01Screen`을 사용한다. 기존 `TransportLessonScreen(categoryId: 'public', index: 0)` 진입을 연결하여 같은 진입점을 사용하는 화면에서도 새 구현을 표시한다. 홈 데일리 화면의 기존 대중교통 선택 규칙은 변경하지 않았다. 별도 문제 순번 잠금 정책을 추가하지 않았다.

기본 선택형 → 기본 상세 해설 → 응용 선택형 → 응용 간단 해설 → 기존 학습 완료·리워드 화면 순서다. 두 문제 모두 C 정답이며, 선택 후 제출해야 판정한다. 각각 최대 4회, 힌트 2단계, 정답 공개·재도전은 기존 공통 상태 관리로 처리한다.

## 공통 컴포넌트

`ChoiceLessonScreen`, `ChoiceLessonState`, `MannersHintBubble`, `LessonExplanationScreen`, `MannersLessonProgress`, 공통 O/X·결과 팝업·완료 화면을 재사용한다. 승인 PNG에 말풍선이 포함되어 있으므로 별도로 그리지 않는다.

공통 완성 장면 렌더러에 선택적 `sceneFrame` 설정을 추가했다. 공공장소 01번에서만 중립 배경과 외곽 테두리를 활성화하며 기존 문제의 기본 표시 방식은 유지한다. PNG는 880×528 원본 비율과 `BoxFit.contain`을 사용한다.

## 파일

- `app/lib/screens/public01_screen.dart`: 기본·응용 데이터 변환, 해설 및 완료 연결.
- `app/assets/public01/content.json`: 승인 요청서의 문제·선택지·힌트·피드백·교육 문구·출처.
- `app/assets/public01/assets/`: 원본 런타임 PNG 6종.
- `app/assets/public01/asset_manifest.json`: 원본 에셋 매핑.
- `app/lib/screens/subway03_scene.dart`: 선택적 장면 프레임.
- `app/lib/screens/transport_lesson_screen.dart`: 새 화면 진입 및 기존 완료 기록 보존.
- `app/lib/screens/learning_catalog.dart`: `public-1` 완료 단계 인식.
- `app/pubspec.yaml`: 런타임 파일 등록.
- `app/test/public01_test.dart`: 판정·힌트·캐릭터·반응형·해설·완료·보상 검사 및 화면 캡처.

기본/응용의 dog·cat·monkey는 각각 `_dang_scene.png`, `_nyang_scene.png`, `_mong_scene.png`에 대응한다. 응용 문제 ID는 `public01_application`, 기본·응용 보상 주제 키는 `public_01`이다.

## 출처 보완

사용자가 추가 확인한 `https://www.legoland.kr/security-privacy/연간이용권-이용약관/`에서 v.1.1, 2024.09.12, 제5조 제7항을 확인했다. 확인일은 2026.12.04다. 최초 제공된 www 없는 페이지에서는 해당 조항이 검색되지 않았으므로 www 링크로 통일했다.

타인 대신 줄 서기 제한 및 대기 중 화장실 이용 시 양해 구하기는 해당 시설 약관의 내용으로 안내한다. 직원에게 재합류 가능 여부 확인하기와 짐만 두어 자리를 맡지 않기는 일반적인 매너 권고로 구분한다. 양해가 원래 순서를 무조건 보장하지 않으며, 모든 공공장소에 적용되는 법적 의무라고 설명하지 않는다.

## 보상과 기록

기존 보상 정책 파일 및 주입된 `TopicCompletionGateway`를 재사용하며 새로운 XP 수치를 만들지 않았다. 주제의 기본·응용 해설을 마친 뒤 완료 요청한다. 정답 공개를 거친 세트는 기존 정책에 따라 0 XP다. 동시에 발생하는 완료 요청과 복습은 기존 보상 키로 중복 지급을 방지한다. 재학습은 풀이 상태만 초기화하며 기존 완료 기록과 지급 기록을 삭제하지 않는다. 꾸미기 코인 규칙은 수정하지 않았다.

## 검증과 제한

- 원본 6개 PNG의 SHA-256이 Manifest와 일치하고 880×528, RGBA임을 확인했다. references/qa는 런타임에 포함하지 않았다.
- 캐릭터 3종 × 기본·응용의 실제 위젯 조작, A/B/D 오답 후 C 정답, 제출 전 미판정, 힌트 두 단계, 해설 및 완료 이동을 검사한다.
- 320·360·390dp 레이아웃 검사와 실패·중복 완료 보상 검사를 포함한다.
- 캡처 폴더: `C:/Users/gjo49/Documents/Codex/public01-review`. Flutter 위젯 렌더링 캡처이며 실제 휴대전화 사진은 아니다.
- 실제 휴대전화에서 효과음·진동·터치 및 운영 서버 보상 지급은 미검증이다. 실제 데일리 분배에서 공공장소를 고르는 정책은 이번 범위에서 변경하거나 검증하지 않았다.

## 최종 결과

- `flutter analyze --no-pub`: 문제 없음.
- 공공장소 01·식사 01/02/03·응용 04 묶음: 57개 통과.
- 공공장소 01·기존 대중교통 03 선택형/화면 묶음: 22개 통과. 공공장소 테스트 9개는 두 묶음에서 재실행했으며, 두 묶음의 서로 다른 테스트는 총 70개다.
- 6개 초기 화면, 단계별 힌트·정답·오답·팝업·해설·완료를 포함해 PNG 21장을 저장했다.
- 관련 테스트에서 실행 중 예외나 레이아웃 overflow는 발견되지 않았다. 실제 기기 및 운영 서버 관련 미검증 범위는 위 제한을 따른다.
- 커밋·푸시는 실행하지 않았다.
