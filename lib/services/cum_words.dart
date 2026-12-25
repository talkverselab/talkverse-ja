import 'dart:convert';

import 'package:csv/csv.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../core/embed_env.dart';
import '../core/ui_lang.dart';

/// 「누적 단어 포함」(vi 체크리스트 2-6, 2026-12-03) — 앞 단계에서 배운 것으로 치는 낱말 = 절벽 단어 1~2,000위.
/// 회화 문장에서 내용어(레마)는 이미 밑줄·단어창이 있으므로, 켜면 레마 밖의 **가나 낱말**(だ·よ·って·です·ます…)에도
/// 노란 줄을 긋고 누르면 단어 카드를 띄운다. 뜻은 분류표(cliff_notes_ja.json) → 단어 DB 순.
class CumWords {
  CumWords._();
  static final CumWords instance = CumWords._();

  static const int cap = 2000;
  static const int maxLen = 5;
  static final _kana = RegExp(r'^[ぁ-ゟ゠-ヿ]+$');

  Future<void>? _loading;
  final Map<String, int> _rank = {}; // 가나 낱말 → 순위
  final Map<String, ({String ko, String kana})> _notes = {}; // 분류표 뜻·읽기

  bool get ready => _rank.isNotEmpty;

  Future<void> ensureLoaded() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final raw = await rootBundle.loadString(assetPath('assets/data/freq/lang_ja_with_regions.csv'));
      final rows = const CsvToListConverter(eol: '\n').convert(raw);
      for (var i = 1; i < rows.length; i++) {
        final r = rows[i];
        if (r.length < 2) continue;
        final rank = int.tryParse('${r[0]}') ?? 0;
        final w = '${r[1]}'.trim();
        if (rank < 1 || rank > cap || w.isEmpty || w.length > maxLen || !_kana.hasMatch(w)) continue;
        _rank.putIfAbsent(w, () => rank);
      }
    } catch (_) {}
    try {
      final j = json.decode(await rootBundle.loadString(assetPath('assets/data/freq/cliff_notes_ja.json'))) as Map<String, dynamic>;
      for (final e in (j['words'] as Map).cast<String, dynamic>().entries) {
        final n = e.value as Map<String, dynamic>;
        _notes[e.key] = (ko: (n['ko'] as String?) ?? '', kana: (n['k'] as String?) ?? '');
      }
    } catch (_) {}
  }

  /// 가나 낱말이 누적 단어인가(불러오기 전이면 false).
  bool has(String w) => _rank.containsKey(w);

  /// 분류표의 뜻(없으면 '').
  String ko(String w) => UiLang.trWord(_notes[w]?.ko ?? '');

  /// 분류표 뜻 — 낱말 → 뜻(문법 한 장이 조사 설명에 쓴다).
  Future<String> meaning(String w) async {
    await ensureLoaded();
    return ko(w);
  }
}
