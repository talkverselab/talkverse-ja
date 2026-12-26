import 'dart:convert';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart' show rootBundle;

import '../core/embed_env.dart';
import '../core/ui_lang.dart';

/// 낱말 외우는 힌트(2026-12-26, 사용자 「힌트 지금 상태로 testflight up」) — `assets/data/hints/word_hints.json`
/// {"낱말": {"ko": [많아야 2줄], "en": [...]}}. 화면 언어가 한국어면 ko, 나머지는 모두 en. 그 칸이 없으면 보이지 않는다.
class WordHints {
  WordHints._();
  static final WordHints instance = WordHints._();

  Map<String, dynamic>? _all;
  Future<void>? _loading;

  bool get ready => _all != null;

  Future<void> ensureLoaded() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final raw = await rootBundle.loadString(assetPath('assets/data/hints/word_hints.json'), cache: false);
      _all = await compute(_parse, raw);
    } catch (_) {
      _all = const {};
    }
  }

  static Map<String, dynamic> _parse(String raw) => json.decode(raw) as Map<String, dynamic>;

  /// [ensureLoaded] 뒤에 부른다. [alt] = 표기만 다른 같은 낱말(だれ → 誰).
  List<String> of(String word, {String? alt}) {
    final e = (_all?[word] ?? (alt == null ? null : _all?[alt])) as Map<String, dynamic>?;
    final lines = e?[UiLang.code == 'ko' ? 'ko' : 'en'] as List?;
    return lines == null ? const [] : lines.cast<String>().take(2).toList();
  }
}
