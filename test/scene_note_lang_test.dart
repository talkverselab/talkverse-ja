// 장면 설명·메모·낱말 뜻이 다른 화면 언어에서 한국어로 남지 않는지, 장면 컷이 대사와 같이 가는지, 힌트 자료 — 2026-12-26.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:japanese_universe/core/ui_lang.dart';
import 'package:japanese_universe/services/art_service.dart';
import 'package:japanese_universe/services/dialogue_service.dart';
import 'package:japanese_universe/services/learner_prefs.dart';
import 'package:japanese_universe/services/word_hints.dart';

final _ko = RegExp('[가-힣]');
dynamic _json(String p) => json.decode(File(p).readAsStringSync());
Iterable<Map<String, dynamic>> _raw() => [for (final f in Directory('assets/data/dialogues').listSync(recursive: true).whereType<File>()) if (RegExp(r'/R\d/').hasMatch(f.path)) _json(f.path) as Map<String, dynamic>];
Dialogue _d(String scene) => Dialogue.fromJson({'id': 'x', 'region': 'R1', 'title': 't', 'scene': scene, 'turns': []});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() {
    UiLang.debugSet('ko');
    LearnerPrefs.name.value = '';
    LearnerPrefs.gender.value = 'male';
  });

  test('장면 설명: 번역을 먼저 찾고 학습자 자리만 이름으로 — 관사 A 는 그대로', () {
    const ko = '약국. A 가 두통약을 찾는다';
    UiLang.debugSet('en', s: {'@$ko': 'A drugstore. {A} asks for headache medicine.', ko: 'A drugstore. A asks for headache medicine.'});
    expect(_d(ko).sceneShown, 'A drugstore. Alex asks for headache medicine.');
    LearnerPrefs.gender.value = 'female';
    expect(_d(ko).sceneShown, 'A drugstore. Stella asks for headache medicine.');
    LearnerPrefs.name.value = 'Mia';
    expect(_d(ko).sceneShown, 'A drugstore. Mia asks for headache medicine.');
  });

  test('한국어 장면 설명: 이름과 조사', () {
    expect(_d('A 가 웃는다. 켄이 A 를 본다').sceneShown, '내가 웃는다. 켄이 나를 본다');
    LearnerPrefs.name.value = '민준';
    expect(_d('A 가 웃는다. 켄이 A 를 본다').sceneShown, '민준이 웃는다. 켄이 민준을 본다');
    LearnerPrefs.name.value = '';
    for (final d in _raw()) {
      final s = _d('${d['scene'] ?? ''}').sceneShown;
      expect(RegExp(r'(?<![A-Za-z])A(?![A-Za-z])|\{').hasMatch(s), isFalse, reason: '${d['id']} $s');
    }
  });

  test('앞에 그림 글자가 붙은 메모는 틀에 걸리지 않고 제 번역을 찾는다', () {
    UiLang.debugSet('en', s: {'〜より = ~보다': '〜より = than', '3일 = 사흘': 'three days'}, t: [('{0}일', '{0} days'), ('{0}어', '{0} words')]);
    expect(UiLang.tr('💡 〜より = ~보다'), '💡 〜より = than');
    expect(UiLang.tr('💡 3일 = 사흘'), '💡 three days');
    expect(UiLang.tr('5일'), '5 days');
  });

  test('장면 컷: 줄 수를 컷 수로 고르게 나눈다', () {
    List<int> cut(int n, int c) => [for (var i = 1; i <= n; i++) ArtService.cutNo(i, n, c)];
    expect(cut(8, 4), [1, 1, 2, 2, 3, 3, 4, 4]);
    expect(cut(12, 4), [1, 1, 1, 2, 2, 2, 3, 3, 3, 4, 4, 4]);
    expect(cut(10, 4), [1, 1, 1, 2, 2, 3, 3, 3, 4, 4]);
    expect(cut(14, 4), [1, 1, 1, 1, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4]);
    expect(cut(6, 3), [1, 1, 2, 2, 3, 3]);
    expect(cut(8, 3), [1, 1, 2, 2, 3, 3, 4, 4]); // 4번이 아직 없는 편 — 앞 컷 자리는 그대로
    expect(ArtService.cutNo(0, 0, 4), 1);
  });

  test('힌트: 낱말마다 많아야 2줄, 앱 낱말표에 있는 낱말만', () async {
    final h = _json('assets/data/hints/word_hints.json') as Map<String, dynamic>;
    final words = {for (final e in _json('assets/data/words/words_jlpt.json')['entries'] as List) e['surface'], ...(_json('assets/data/freq/cliff_notes_ja.json')['words'] as Map).keys, for (final e in _json('assets/data/freq/conv_words_ja.json')['words'] as List) e['word'], for (final l in File('assets/data/freq/lang_ja_with_regions.csv').readAsLinesSync().skip(1)) l.split(',')[1]};
    expect(h.keys.where((k) => !words.contains(k)), isEmpty);
    for (final v in h.values) {
      for (final lines in (v as Map).values) {
        expect((lines as List).length, inInclusiveRange(1, 2));
      }
    }
    await WordHints.instance.ensureLoaded();
    expect(WordHints.instance.of('上手').join(), contains('下手'));
    expect(WordHints.instance.of('없는말'), isEmpty);
    expect(WordHints.instance.of('だれだれ', alt: '上手'), isNotEmpty);
    UiLang.debugSet('fr');
    expect(WordHints.instance.of('上手').join(), contains('Opposite'));
  });

  // 진짜 묶음(python3 tools/i18n/pack_content.py 로 만든 것)으로 모든 장면·메모·칩 뜻을 앱과 같은 길로 옮겨 본다
  final dir = Directory('build/i18n_content');
  test('모든 장면·메모·칩 뜻이 20개 언어로 나온다', () {
    final ds = _raw().toList();
    final words = <String, String>{};
    for (final e in _json('assets/data/words/words_jlpt.json')['entries'] as List) {
      words.putIfAbsent('${e['surface']}', () => '${e['ko'] ?? ''}');
    }
    var bad = 0;
    for (final f in dir.listSync().whereType<File>()) {
      final code = f.path.split('/').last.split('.').first;
      final s = <String, String>{}, c = <String, String>{};
      final t = <(String, String)>[];
      for (final p in ['assets/data/i18n/$code.json', f.path]) {
        final j = _json(p) as Map<String, dynamic>;
        (j['s'] as Map? ?? {}).forEach((k, v) => '$v'.isEmpty ? null : s['$k'] = '$v');
        (j['c'] as Map? ?? {}).forEach((k, v) => '$v'.isEmpty ? null : c['$k'] = '$v');
        for (final e in j['t'] as List? ?? []) {
          if ('${e[1]}'.isNotEmpty) t.add(('${e[0]}', '${e[1]}'));
        }
      }
      UiLang.debugSet(code, s: s, c: c, t: t);
      void check(String what, String shown, String id) {
        if (_ko.hasMatch(shown) || RegExp(r'\{[A-Za-z_]+\}').hasMatch(shown)) {
          if (bad++ < 60) print('$code $what $id $shown'); // ignore: avoid_print
        }
      }

      final chips = <String>{};
      for (final d in ds) {
        final scene = '${d['scene'] ?? ''}';
        check('장면', UiLang.tr(_d(scene).sceneShown), '${d['id']}');
        for (final u in d['turns'] as List) {
          final n = '${u['note'] ?? ''}';
          if (n.isNotEmpty) {
            final shown = UiLang.tr('💡 ${UiLang.tr(LearnerPrefs.fill(n, ko: true))}');
            check('메모', shown, '${d['id']}#${u['num']}');
            if (!n.contains('{') && _ko.hasMatch(n) && shown != '💡 ${s[n]}') {
              if (bad++ < 60) print('$code 메모가 제 번역이 아님 ${d['id']}#${u['num']} $n → $shown'); // ignore: avoid_print
            }
          }
          for (final l in u['lemmas'] as List? ?? []) {
            chips.add('${l[1]}');
          }
        }
      }
      for (final w in chips) {
        final k = words[w] ?? '';
        if (k.isNotEmpty) check('칩', UiLang.trWord(k), w);
      }
    }
    expect(bad, 0);
  }, skip: dir.existsSync() ? false : '묶음 없음 — tools/i18n/pack_content.py 를 먼저');
}
