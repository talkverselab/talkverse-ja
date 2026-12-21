import 'package:flutter/foundation.dart';

import 'ui_lang.dart';

export 'ui_lang.dart' show arrowFwd;

/// 화면 문구 번역 — 원문은 한국어, 고른 화면 언어(29개, [UiLang])의 번역 묶음에서 찾는다(2026-12-03, vi 방식).
/// 묶음 = assets/data/i18n/<코드>.json(서버 원고로도 받음). 없는 문장은 한국어 그대로.
/// 옛 한·영·일·중 사전(l10n_dict.dart)은 영어 번역 원고의 씨앗으로만 썼다.
class AppLangPrefs {
  AppLangPrefs._();

  /// 화면 언어 코드(ko·en·zh-Hant·vi…). 바뀌면 앱 전체를 다시 그린다.
  static ValueNotifier<String> get lang => UiLang.notifier;

  static bool get isKo => UiLang.code == 'ko';
  static bool get isEn => UiLang.code == 'en';

  static Future<void> load() => UiLang.init();
}

String tr(String ko) => UiLang.tr(ko);

String trf(String template, List<Object?> args) {
  var s = UiLang.tr(template);
  for (var i = 0; i < args.length; i++) {
    s = s.replaceAll('{$i}', '${args[i]}');
  }
  // 영어 단수: 「1 episodes」「1 days」→「1 episode」「1 day」(uk 12-10 EN_SCREEN_CHECK)
  if (UiLang.code == 'en' && args.contains(1)) {
    s = s.replaceAllMapped(RegExp(r'(^|[^\d.,])1 ([A-Za-z]+?)s\b'), (m) => '${m[1]}1 ${m[2]}');
  }
  return s;
}
