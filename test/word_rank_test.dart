import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:japanese_universe/services/kanji_index_service.dart';

/// 낱말 순위 = 절벽 단어표 순위(소리가 같은 문법어의 순위가 붙지 않게 — tools/freq/fix_ranks.py).
void main() {
  final table = <String, int>{};
  for (final l in File('assets/data/freq/lang_ja_with_regions.csv').readAsLinesSync().skip(1)) {
    final c = l.split(',');
    if (c.length > 1) table.putIfAbsent(c[1], () => int.parse(c[0]));
  }

  test('표에 있는 낱말은 표의 순위, 田·増す 처럼 소리만 같은 낱말은 순위 없음', () {
    final es = (json.decode(File('assets/data/words/words_jlpt.json').readAsStringSync())['entries'] as List).cast<Map<String, dynamic>>();
    final bad = <String>[];
    for (final e in es) {
      final r = e['rank'] as int?;
      final t = table[e['surface']];
      // 읽기가 여럿인 표기의 드문 읽기(来る=きたる)는 순위에 kNoRank 를 더해 뒤로
      if (t != null ? r != t && !(r == t + kNoRank && es.any((o) => o['surface'] == e['surface'] && o['rank'] == t)) : (r != null && r < kNoRank && table[e['kana']] != r)) bad.add('${e['surface']} $r');
    }
    expect(bad, isEmpty);
    for (final w in ['田', '増す', '照る', '擦る', '尾', '反る', '要る', '鳴る']) {
      expect(es.where((e) => e['surface'] == w).map((e) => e['rank']), everyElement(isNull), reason: w);
    }
  });

  test('한자 예시 낱말도 같은 순위', () {
    final ks = (json.decode(File('assets/data/kanji/kanji_index.json').readAsStringSync())['entries'] as List).cast<Map<String, dynamic>>();
    for (final k in ks) {
      for (final w in (k['words'] as List).cast<Map<String, dynamic>>()) {
        final t = table[w['word']];
        if (t != null) expect(w['rank'], t, reason: '${w['word']}');
      }
    }
  });
}
