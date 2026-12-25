import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:japanese_universe/core/embed_env.dart';
import 'package:japanese_universe/core/ui_lang.dart';
import 'package:japanese_universe/screens/dialogue_screen.dart';
import 'package:japanese_universe/services/dialogue_service.dart';
import 'package:japanese_universe/services/script_sync.dart';
import 'package:shared_preferences/shared_preferences.dart';

String sha(String s) => sha1.convert(utf8.encode(s)).toString().substring(0, 12);

/// 앱이 열린 뒤에 서버 원고가 온다(2026-12-25: 첫 화면을 먼저 그리게 된 뒤).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dir = Directory.systemTemp.createTempSync('late_script');
  });
  tearDown(() {
    embedded = false;
    UiLang.code = 'ko';
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  const pack = 'i18n/en.json';
  final v1 = json.encode({'s': {'시험낱말': 'old'}}), v2 = json.encode({'s': {'시험낱말': 'new'}});

  /// 받아 둔 판 2(번역 old)가 있고, 서버에는 판 3(번역 new)이 있다. [gate] 가 열려야 서버가 답한다.
  ScriptSync make(Completer<void> gate) {
    File('${dir.path}/files/$pack')
      ..createSync(recursive: true)
      ..writeAsStringSync(v1);
    File('${dir.path}/state.json').writeAsStringSync(json.encode({'rev': 2, 'files': {pack: sha(v1)}, 'removed': []}));
    return ScriptSync.forTest(
      dir: dir,
      baseline: {'rev': 1, 'files': {pack: 'base'}},
      fetch: (url) async {
        await gate.future;
        return url.endsWith('/index.json') ? json.encode({'rev': 3, 'files': {pack: sha(v2)}}) : v2;
      },
    );
  }

  for (final e in [false, true]) {
    test('나란히 불러도 기기 상태를 읽은 다음 확인한다(통합 앱 $e)', () async {
      embedded = e;
      final gate = Completer<void>()..complete();
      final s = make(gate);
      final r = s.init();
      final got = s.refresh(); // init 이 끝나기 전
      expect(await s.load(pack), anyOf(v1, v2)); // 앱 안 옛 원고가 아니라 받아 둔 판
      await r;
      expect(await got, isTrue);
      expect(s.rev, 3);
    });
  }

  test('늦게 온 번역은 한꺼번에 바뀌고 그사이 한국어로 비치지 않는다', () async {
    final gate = Completer<void>();
    ScriptSync.instance = make(gate);
    UiLang.code = 'en';
    await UiLang.reload();
    expect(UiLang.tr('시험낱말'), 'old');
    gate.complete();
    expect(await ScriptSync.instance.refresh(), isTrue);
    final f = UiLang.reload();
    expect(UiLang.tr('시험낱말'), 'old');
    await f;
    expect(UiLang.tr('시험낱말'), 'new');
  });

  test('읽는 사이에 언어를 바꾸면 읽은 것을 버린다', () async {
    ScriptSync.instance = make(Completer<void>());
    ScriptSync.applied.value++;
    UiLang.code = 'en';
    final f = UiLang.reload();
    UiLang.code = 'vi';
    await f;
    expect(UiLang.tr('시험낱말'), isNot('old'));
  });

  testWidgets('열려 있는 편 목록이 늦게 온 원고로 다시 그려진다', (t) async {
    await t.pumpWidget(const MaterialApp(home: DialogueListScreen(region: 'R0', island: 'friends')));
    final before = t.widget(find.byType(ListView));
    DialogueService.instance.revision.value++;
    await t.pump();
    expect(identical(before, t.widget(find.byType(ListView))), isFalse);
  });
}
