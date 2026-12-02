import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:japanese_universe/screens/l0_course_screen.dart';

void main() {
  final all = L0Data.parse(File('assets/data/sentences/ja_l0_sentences.json').readAsStringSync());

  test('L0 문장 — 200개, 하루 20문장 10일, 번호 겹침 없음', () {
    expect(all.length, 200);
    expect(L0Data.dayCount(all), 10);
    expect(all.map((x) => x.id).toSet().length, 200);
    expect(all.every((x) => x.ja.isNotEmpty && x.kana.isNotEmpty && x.ko.isNotEmpty), isTrue);
    expect(all.every((x) => !RegExp(r'[一-龥]').hasMatch(x.kana)), isTrue); // 읽기에 한자가 남지 않음
  });

  test('누적 복습 범위 — 3일차는 앞 40문장을 복습하고 새 20문장', () {
    expect(L0Data.reviewOf(all, 1), isEmpty);
    expect(L0Data.reviewOf(all, 3).length, 40);
    expect(L0Data.newOf(all, 3).first.id, all[40].id);
    expect(L0Data.rate({all[0].id, all[1].id}, L0Data.newOf(all, 1)), 10);
  });

  test('칭찬 — 넘은 고지에서만 달성률 칭찬, 꾸짖는 말 없음', () {
    expect(L0Cheer.rate(0, 9), isNull);
    expect(L0Cheer.rate(0, 12), isNotNull);
    expect(L0Cheer.rate(10, 15), isNull);
    expect(L0Cheer.gap(null, 1), contains('첫 복습'));
    expect(L0Cheer.gap(30, 1), contains('돌아왔어요'));
  });
}
