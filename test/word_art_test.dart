import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 절벽 단어의 뜻·그림(2026-12-26).
void main() {
  final notes = (json.decode(File('assets/data/freq/cliff_notes_ja.json').readAsStringSync())['words'] as Map).cast<String, dynamic>();
  final words = (json.decode(File('assets/data/words/words_jlpt.json').readAsStringSync())['entries'] as List).cast<Map<String, dynamic>>();

  test('절벽 단어는 모두 뜻이 있다 — 화면은 표기로만 찾는다', () {
    final has = {for (final e in words) if ('${e['ko'] ?? ''}'.isNotEmpty) e['surface']};
    final bare = [
      for (final l in File('assets/data/freq/lang_ja_with_regions.csv').readAsLinesSync().skip(1))
        if (l.split(',') case [_, final w, ...] when !has.contains(w) && '${(notes[w] as Map?)?['ko'] ?? ''}'.isEmpty) w,
    ];
    expect(bare, isEmpty);
  });

  test('그림은 낱말로만 찾는다 — 순위로 찾으면 남의 그림이 붙는다', () {
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final s = f.readAsStringSync();
      expect(RegExp(r'urlFor(Sync)?\([^)]*rank|_byRank|artRank').hasMatch(s), isFalse, reason: f.path);
    }
  });

  test('L0 낱말 자리는 문장 안에 있고, 글자만 겹친 낱말(はあ·いま)이 없다', () {
    final sets = json.decode(File('assets/data/sentences/ja_l0_sentences.json').readAsStringSync())['sets'] as List;
    for (final s in sets) {
      for (final x in (s as Map)['sentences'] as List) {
        final ja = x['ja'] as String;
        expect(x['w'], isA<List<dynamic>>(), reason: '$ja — tools/freq/l0_words.py 를 돌릴 것');
        var end = 0;
        for (final w in x['w'] as List) {
          expect((w[0] as int) >= end && (w[0] as int) + (w[1] as int) <= ja.length, isTrue, reason: '$ja $w');
          end = (w[0] as int) + (w[1] as int);
          expect(ja.substring(w[0] as int, end)[0], '${w[2]}'[0], reason: '$ja $w');
          expect(['はあ', 'いま', '何で', 'こう'].contains(w[2]), isFalse, reason: '$ja $w');
        }
      }
    }
  });

  test('사람 이름은 학습 낱말에 없다', () {
    final all = {for (final e in words) e['surface']};
    expect(all.intersection({'小春', '桃子', '太郎', '山本', '白石', '小田', '早苗'}), isEmpty);
  });
}
