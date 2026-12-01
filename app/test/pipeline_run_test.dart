import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../tool/pipeline.dart';

// 파이프라인 1~5단계를 잇는 runPipeline (ADR 0009 §3). 네트워크는 MockClient, 코드 검사는 가짜, 파일은 임시 리포다.
const _files = [
  'pipeline/prompts/common.md',
  'pipeline/prompts/generate.md',
  'pipeline/prompts/blind.md',
  'pipeline/prompts/judge.md',
  'pipeline/sources/sources.json',
  'docs/concept.md',
  'app/assets/content.schema.json',
  'app/assets/content.json',
];

http.Response _reply(String text) => http.Response.bytes(
      utf8.encode(jsonEncode({
        'content': [
          {'type': 'text', 'text': text},
        ],
        'stop_reason': 'end_turn',
        'usage': {'input_tokens': 10, 'cache_creation_input_tokens': 5, 'cache_read_input_tokens': 0, 'output_tokens': 7},
      })),
      200,
      headers: {'content-type': 'application/json'},
    );

void main() {
  late Directory root;
  late List<String> users; // 호출마다 사용자 메시지
  late String before;

  // 매너 2의 기존 시나리오를 id만 바꿔 새 시나리오로 돌려준다.
  final original = (jsonDecode(File('assets/content.json').readAsStringSync())['scenarios'] as List)
      .cast<Map<String, Object?>>()
      .firstWhere((s) => s['id'] == 'A-umbrella-01');
  final generated = {...original, 'id': 'A-umbrella-09'};

  MockClient mock({String judge = '[{"id": "A-umbrella-09", "kind": "형식", "note": "메모"}]', Object? gen}) =>
      MockClient((r) async {
        final body = jsonDecode(r.body) as Map;
        users.add(((body['messages'] as List).single as Map)['content'] as String);
        return switch (users.length) {
          // 앞뒤 설명과 코드 블록 표시가 붙어도 읽는다(§8 "첫 { 부터 마지막 }까지").
          1 => _reply('여기 있다\n```json\n${jsonEncode(gen ?? {'manner': null, 'scenarios': [generated]})}\n```'),
          2 => _reply('[{"id": "A-umbrella-09", "picked": "블라인드답"}]'),
          _ => _reply(judge),
        };
      });

  late String previousPath;
  Future<String> run(http.Client client,
          {List<Map<String, Object?>> open = const [], String Function()? check, int manner = 2}) =>
      runPipeline(
        client: client,
        apiKey: 'test-key-dummy',
        manner: manner,
        openPulls: open,
        root: root.path,
        runUrl: 'https://example.test/run/1',
        sha: 'abc1234',
        random: Random(1),
        check: (content, previous) async {
          previousPath = previous;
          expect(File(previous).readAsStringSync(), before, reason: '이전 파일은 실행 전 content.json이다');
          expect(File(content).readAsStringSync(), contains('A-umbrella-09'));
          return check?.call() ?? 'app/assets/content.json valid';
        },
      );

  setUp(() {
    users = [];
    root = Directory.systemTemp.createTempSync('pipeline_run_test');
    for (final f in _files) {
      File('${root.path}/$f')
        ..createSync(recursive: true)
        ..writeAsBytesSync(File('../$f').readAsBytesSync());
    }
    before = File('${root.path}/app/assets/content.json').readAsStringSync();
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('세 호출 뒤 content.json에 시나리오가 붙고 PR 본문을 돌려준다', () async {
    final body = await run(mock());
    final after = jsonDecode(File('${root.path}/app/assets/content.json').readAsStringSync()) as Map;
    expect(after['version'], ((jsonDecode(before) as Map)['version'] as int) + 1);
    expect([for (final s in after['scenarios'] as List) (s as Map)['id']], contains('A-umbrella-09'));

    expect(users, hasLength(3));
    expect(users[0], startsWith(File('../pipeline/prompts/generate.md').readAsStringSync()));
    expect(users[0], contains('A-umbrella-01'), reason: '생성 호출은 같은 매너의 기존 시나리오를 본다');
    expect(users[1], startsWith(File('../pipeline/prompts/blind.md').readAsStringSync()));
    expect(users[1], contains('A-umbrella-09'));
    expect(users[1], isNot(contains('"grade"')), reason: '블라인드 호출에는 정답이 없다');
    expect(users[1], isNot(contains('"feedback"')));
    expect(users[2], startsWith(File('../pipeline/prompts/judge.md').readAsStringSync()));
    expect(users[2], contains('"grade"'), reason: '판정 호출은 원래 문제를 본다');
    expect(users[2], contains('블라인드답'));

    expect(body, contains('| `A-umbrella-09` | 형식 | 메모 |'));
    expect(body, contains('https://example.test/run/1'));
    expect(body, contains('abc1234'));
    expect(body, contains('valid'));
    expect(body, contains('10/5/0/7'));
    expect(body, contains('펼친 문제 1개'));
  });

  test('열린 content/ PR이 있으면 호출 없이 실패한다', () async {
    final client = mock();
    await expectLater(
      run(client, open: [
        {'head': {'ref': 'content/manner-2-1'}},
      ]),
      throwsA(isA<Exception>()),
    );
    expect(users, isEmpty);
    expect(File('${root.path}/app/assets/content.json').readAsStringSync(), before);
  });

  test('코드 검사가 실패하면 블라인드·판정을 부르지 않고 실패한다', () async {
    await expectLater(run(mock(), check: () => throw Exception('검사 오류')), throwsA(isA<Exception>()));
    expect(users, hasLength(1));
  });

  test('판정 응답이 JSON이 아니면 실패한다', () async {
    await expectLater(run(mock(judge: '표시 없음')), throwsA(isA<FormatException>()));
  });

  Map<String, Object?> fileJson() =>
      jsonDecode(File('${root.path}/app/assets/content.json').readAsStringSync()) as Map<String, Object?>;
  const newManner = {'id': 99, 'name': '새 매너', 'principle': 'A', 'places': ['집']};

  test('파일에 없는 매너면 모델이 준 매너 항목이 붙고 본문에 적힌다', () async {
    final body = await run(mock(gen: {'manner': newManner, 'scenarios': [{...generated, 'manner': 99}]}), manner: 99);
    expect([for (final m in fileJson()['manners'] as List) (m as Map)['id']], contains(99));
    expect(body, contains('매너 99 "새 매너"'));
    expect(body, contains('매너 항목도 더한다'));
  });

  test('이미 있는 매너면 모델이 준 매너 항목을 무시한다', () async {
    final manners = jsonEncode((jsonDecode(before) as Map)['manners']);
    final body = await run(mock(gen: {'manner': {...newManner, 'id': 2}, 'scenarios': [generated]}));
    expect(jsonEncode(fileJson()['manners']), manners);
    expect(body, isNot(contains('매너 항목도 더한다')));
  });

  test('시나리오의 매너가 입력과 다르면 검사 전에 실패한다', () async {
    await expectLater(run(mock(gen: {'manner': null, 'scenarios': [{...generated, 'manner': 3}]})),
        throwsA(isA<FormatException>()));
    expect(users, hasLength(1));
    expect(File('${root.path}/app/assets/content.json').readAsStringSync(), before);
  });

  test('새 매너 항목의 id가 입력과 다르면 실패한다', () async {
    await expectLater(
        run(mock(gen: {'manner': {...newManner, 'id': 98}, 'scenarios': [{...generated, 'manner': 99}]}), manner: 99),
        throwsA(isA<FormatException>()));
  });

  test('이전 파일을 둔 임시 폴더는 실행 뒤 지운다', () async {
    await run(mock());
    expect(File(previousPath).parent.existsSync(), isFalse);
  });

  test('코드 검사가 실패하면 생성 응답을 stderr에 남긴다', () async {
    final err = _Capture();
    await IOOverrides.runZoned(
      () => expectLater(run(mock(), check: () => throw Exception('검사 오류')), throwsA(isA<Exception>())),
      stderr: () => err,
    );
    expect('${err.buf}', contains('A-umbrella-09'));
    expect(File(previousPath).parent.existsSync(), isFalse, reason: '실패해도 지운다');
  });

  group('checkContent', () {
    late Directory fake;
    setUp(() {
      fake = Directory.systemTemp.createTempSync('pipeline_check_test');
      File('${fake.path}/.github/scripts/check_content.sh')
        ..createSync(recursive: true)
        ..writeAsStringSync('echo "key=\${ANTHROPIC_API_KEY-unset} args=\$*"; exit \${FAIL:-0}\n');
    });
    tearDown(() => fake.deleteSync(recursive: true));

    test('Claude 키를 뺀 환경에서 check_content.sh를 부르고 출력을 돌려준다', () async {
      final out = await checkContent(fake.path, 'new.json', 'prev.json', environment: {'ANTHROPIC_API_KEY': 'secret'});
      expect(out, contains('key=unset'));
      expect(out, contains('args=new.json prev.json'));
    });

    test('dart run이 찍는 "Running build hooks..."는 출력에서 뺀다', () async {
      File('${fake.path}/.github/scripts/check_content.sh')
          .writeAsStringSync('printf "Running build hooks...Running build hooks...경고: x\\n"\n');
      expect(await checkContent(fake.path, 'a', 'b'), '경고: x\n');
    });

    test('종료 코드가 0이 아니면 예외', () async {
      await expectLater(checkContent(fake.path, 'a', 'b', environment: {'FAIL': '1'}), throwsException);
    });
  });

  group('modelJson', () {
    test('앞뒤 글과 코드 블록 표시를 떼고 읽는다', () {
      expect(modelJson('설명\n```json\n{"a": [1]}\n```\n끝'), {'a': [1]});
      expect(modelJson('[{"id": "x"}] 이상'), [{'id': 'x'}]);
    });
    test('JSON이 없으면 FormatException', () {
      expect(() => modelJson('없다'), throwsFormatException);
    });
  });
}

// stderr 받기 (IOOverrides). writeln 말고는 쓰지 않는다.
class _Capture implements Stdout {
  final buf = StringBuffer();
  @override
  void writeln([Object? o = '']) => buf.writeln(o);
  @override
  dynamic noSuchMethod(Invocation i) => null;
}
