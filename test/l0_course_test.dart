import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:japanese_universe/screens/l0_course_screen.dart';

void main() {
  final all = L0Data.parse(File('assets/data/sentences/ja_l0_sentences.json').readAsStringSync());

  test('L0 문장 — 280개(200 + 여행 80), 하루 40문장 7일, 번호 겹침 없음', () {
    expect(all.length, 280);
    expect(L0Data.dayCount(all), 7);
    expect(all.map((x) => x.id).toSet().length, 280);
    expect(all.every((x) => x.ja.isNotEmpty && x.kana.isNotEmpty && x.ko.isNotEmpty), isTrue);
    expect(all.every((x) => !RegExp(r'[一-龥]').hasMatch(x.kana)), isTrue); // 읽기에 한자가 남지 않음
  });

  test('누적 복습 범위 — 3일차는 앞 80문장을 복습하고 새 40문장', () {
    expect(L0Data.reviewOf(all, 1), isEmpty);
    expect(L0Data.reviewOf(all, 3).length, 80);
    expect(L0Data.newOf(all, 3).first.id, all[80].id);
    expect(L0Data.rate({all[0].id, all[1].id, all[2].id, all[3].id}, L0Data.newOf(all, 1)), 10);
  });

  test('한자 — 문장에 나오는 차례로 하루 50·40·30·20·18자(6·7일차 여행은 새 한자 없음), 겹침 없이 158자', () {
    final k = L0Data.parseKanji(File('assets/data/sentences/ja_l0_sentences.json').readAsStringSync());
    expect(k.map((d) => d.length), [50, 40, 30, 20, 18, 0, 0]);
    expect(k.expand((d) => d).map((x) => x.c).toSet().length, 158);
    for (var d = 0; d < 5; d++) {
      final text = all.take((d + 1) * 40).map((x) => x.ja).join();
      expect(k[d].every((x) => text.contains(x.c)), isTrue); // 그날까지의 문장에 나온 글자
    }
  });

  test('칭찬 — 넘은 고지에서만 달성률 칭찬, 꾸짖는 말 없음', () {
    expect(L0Cheer.rate(0, 9), isNull);
    expect(L0Cheer.rate(0, 12), isNotNull);
    expect(L0Cheer.rate(10, 15), isNull);
    expect(L0Cheer.gap(null, 1), contains('첫 복습'));
    expect(L0Cheer.gap(30, 1), contains('돌아왔어요'));
  });
}
