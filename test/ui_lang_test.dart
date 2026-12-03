import 'package:flutter_test/flutter_test.dart';
import 'package:japanese_universe/core/ui_lang.dart';

void main() {
  test('한국어일 때는 그대로', () => expect(UiLang.tr('저장'), '저장'));
  test('한글이 없으면 그대로', () => expect('ありがとう'.tr, 'ありがとう'));
  test('일본어는 목록에 없고 베트남어가 있다', () {
    expect(UiLang.langs.any((l) => l.$1 == 'ja'), isFalse);
    expect(UiLang.langs.any((l) => l.$1 == 'vi'), isTrue);
    expect(UiLang.langs.length, 21);
  });
}
