import 'package:flutter_test/flutter_test.dart';
import 'package:japanese_universe/core/ui_lang.dart';

void main() {
  test('한국어일 때는 그대로', () => expect(UiLang.tr('저장'), '저장'));
  test('한글이 없으면 그대로', () => expect('ありがとう'.tr, 'ありがとう'));
  test('일본어는 목록에 없고 베트남어가 있다', () {
    expect(UiLang.langs.any((l) => l.$1 == 'ja'), isFalse);
    expect(UiLang.langs.any((l) => l.$1 == 'vi'), isTrue);
    expect(UiLang.langs.length, 29);
  });
  test('화면 언어 29개(한국어 맨 앞) — 12-13 추가 8개는 끝에, 아랍어·페르시아어만 RTL', () {
    expect(UiLang.langs.first.$1, 'ko');
    expect(UiLang.langs.map((l) => l.$1).skip(21).toList(), ['zh-Hans', 'ru', 'tr', 'pl', 'hu', 'el', 'ar', 'fa']);
    expect(UiLang.langs.map((l) => l.$1).where(UiLang.isRtl).toList(), ['ar', 'fa']);
    expect(arrowFwd, '→');
  });
}
