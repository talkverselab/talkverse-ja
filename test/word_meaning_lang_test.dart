// 낱말 뜻이 화면 문구 번역으로 바뀌어 나오지 않는지(목 → 목요일, 수 → 수요일) — 2026-12-26.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:japanese_universe/core/ui_lang.dart';
import 'package:japanese_universe/screens/jlpt_course_screen.dart';
import 'package:japanese_universe/services/cum_words.dart';

/// 화면 문구와 낱말 뜻이 같은 말이라 따로 옮기지 않아도 되는 것.
const kSame = {'공원', '그대로', '다시', '다음', '병원', '시험', '식당', '카페', '편의점', '학교'};

dynamic _json(String p) => json.decode(File(p).readAsStringSync());

Set<String> _meanings() {
  final out = <String>{};
  for (final e in _json('assets/data/words/words_jlpt.json')['entries'] as List) {
    out.add('${e['ko'] ?? ''}');
  }
  for (final e in (_json('assets/data/freq/cliff_notes_ja.json')['words'] as Map).values) {
    out.add('${e['ko'] ?? ''}');
  }
  for (final e in _json('assets/data/freq/conv_words_ja.json')['words'] as List) {
    out.add('${e['ko'] ?? ''}');
  }
  for (final b in _json('assets/data/vocab/gairaigo.json')['branches'] as List) {
    for (final w in b['words'] as List) {
      out.add('${w['ko'] ?? ''}');
    }
  }
  for (final l in _json('assets/data/jlpt/course.json') as List) {
    for (final c in l['chapters'] as List) {
      for (final g in (c['words'] as List? ?? const [])) {
        for (final w in g['w'] as List) {
          out.add('${w[2]}');
        }
      }
    }
  }
  for (final k in _json('assets/data/kanji/kanji_index.json')['entries'] as List) {
    for (final w in k['words'] as List) {
      out.add('${w['ko'] ?? ''}');
    }
    for (final r in (k['readings'] as List? ?? const [])) {
      out.add('${r['gloss'] ?? ''}');
    }
  }
  return out..remove('');
}

void main() {
  test('화면 문구와 글자가 같은 낱말 뜻은 20개 언어 모두 따로 옮겨져 있다', () {
    final words = _meanings();
    final miss = <String>[];
    for (final (code, _, _) in UiLang.langs) {
      if (code == 'ko') continue;
      final ui = (_json('assets/data/i18n/$code.json')['s'] as Map).keys.toSet();
      final extra = _json('data/i18n/content_tr/$code/word_extra.json') as Map;
      for (final w in words.intersection(ui.cast<String>())) {
        if (!kSame.contains(w) && '${extra[w] ?? ''}'.isEmpty) miss.add('$code $w');
      }
    }
    expect(miss, isEmpty);
  });

  test('낱말 뜻을 보이는 자리는 낱말 번역을 먼저 쓴다', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    UiLang.debugSet('en', s: {'목': 'Thu', '다시': 'Again'}, c: {'목': 'neck', '다시': 'once more'});
    addTearDown(() => UiLang.debugSet('ko'));
    expect(UiLang.tr('목'), 'Thu');
    expect(UiLang.trWord('목'), 'neck');
    final ws = JlptCourse.words({'words': [{'w': [['首', 'くび', '목']]}]});
    expect(ws.single.gloss, 'neck');
    await CumWords.instance.ensureLoaded();
    expect(UiLang.trWord(UiLang.trWord('목')), 'neck', reason: '이미 옮긴 글을 다시 넣어도 그대로');
  });

  test('낱말 뜻을 화면 문구 번역으로 그리는 코드가 없다', () {
    final bad = RegExp(r"Text\((w|card|c)\.(row\.ko!|ko|back)\b|gloss: '\$\{w\[2\]\}'");
    final hits = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      for (final l in f.readAsLinesSync()) {
        if (bad.hasMatch(l)) hits.add('${f.path}: ${l.trim()}');
      }
    }
    expect(hits, isEmpty);
  });
}
