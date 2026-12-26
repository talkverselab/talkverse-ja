import '../core/hidden_words.dart';
import '../core/ui_lang.dart';
import 'dart:convert';

import 'package:drift/drift.dart';

import '../data/db/app_database.dart';
import '../embed.dart';
import '../core/l10n.dart';

/// 후리가나 분절 1개 — text 위에 reading (null 이면 가나/기호 그대로)
class FuriSeg {
  final String text;
  final String? reading;
  const FuriSeg(this.text, this.reading);
}

/// JLPT 단어 (DB 행 + 분절 파싱)
class WordEntry {
  final JlptWordRow row;
  final List<FuriSeg> segs;
  WordEntry(this.row) : segs = _parse(row);

  static List<FuriSeg> _parse(JlptWordRow r) {
    final raw = r.segsJson;
    if (raw == null) {
      // 분절 정보 없음: 한자 포함이면 통째 루비, 아니면 그대로
      final hasKanji = r.surface.runes.any((c) => c >= 0x4E00 && c <= 0x9FFF);
      return [FuriSeg(r.surface, hasKanji && r.kana != r.surface ? r.kana : null)];
    }
    final list = json.decode(raw) as List;
    return [for (final s in list) FuriSeg((s as List)[0] as String, s[1] as String?)];
  }

  int get id => row.id;
  String get surface => row.surface;
  String get kana => row.kana;
  int? get jlpt => row.jlpt;
  String get gloss => (row.ko?.isNotEmpty ?? false) ? UiLang.trWord(row.ko!) : (row.en ?? '');
  bool get hasKo => row.ko?.isNotEmpty ?? false;
  String get jlptLabel => jlpt == null ? tr('회화') : 'N$jlpt';
}

/// 한자 1자 ↔ 읽기별 단어 묶음
class ReadingGroup {
  final String reading; // 단어 안 실제 읽기 (예: こと)
  final List<WordEntry> words;
  const ReadingGroup(this.reading, this.words);
}

/// JLPT 단어·후리가나 DB 조회 (Drift)
class WordService {
  WordService._();
  static final WordService instance = WordService._();

  static const int perPage = 200;

  Future<List<WordEntry>> byLevel(int? level, {int offset = 0, int limit = perPage}) async {
    final q = appDb.select(appDb.jlptWords)
      ..where((w) => (level == null ? w.jlpt.isNull() : w.jlpt.equals(level)) & w.surface.isNotIn(kHiddenWords))
      ..orderBy([(w) => OrderingTerm.asc(w.rank.isNull()), (w) => OrderingTerm.asc(w.rank), (w) => OrderingTerm.asc(w.id)])
      ..limit(limit, offset: offset);
    final rows = await q.get();
    return rows.map(WordEntry.new).toList();
  }

  Future<int> countLevel(int? level) async {
    final q = appDb.selectOnly(appDb.jlptWords)
      ..addColumns([appDb.jlptWords.id.count()])
      ..where(appDb.jlptWords.surface.isNotIn(kHiddenWords));
    if (level == null) {
      q.where(appDb.jlptWords.jlpt.isNull());
    } else {
      q.where(appDb.jlptWords.jlpt.equals(level));
    }
    final row = await q.getSingle();
    return row.read(appDb.jlptWords.id.count()) ?? 0;
  }

  /// 표기·가나·뜻(ko/en) 검색
  Future<List<WordEntry>> search(String query, {int limit = 100}) async {
    final t = query.trim();
    if (t.isEmpty) return const [];
    final like = '%$t%';
    // 화면에 보이는 뜻(고른 화면 언어)에서도 찾는다 — DB 에는 한국어·영어 뜻만 있다(2026-12-26)
    final kos = <String>[];
    if (UiLang.code != 'ko') {
      final low = t.toLowerCase();
      final all = await (appDb.selectOnly(appDb.jlptWords, distinct: true)..addColumns([appDb.jlptWords.ko])).map((r) => r.read(appDb.jlptWords.ko)).get();
      for (final k in all) {
        if (k != null && k.isNotEmpty && UiLang.trWord(k).toLowerCase().contains(low)) kos.add(k);
        if (kos.length >= 500) break;
      }
    }
    final q = appDb.select(appDb.jlptWords)
      ..where((w) => (w.surface.like(like) | w.kana.like(like) | w.ko.like(like) | w.en.like(like) | (kos.isEmpty ? const Constant(false) : w.ko.isIn(kos))) & w.surface.isNotIn(kHiddenWords))
      ..orderBy([(w) => OrderingTerm.desc(w.jlpt), (w) => OrderingTerm.asc(w.rank.isNull()), (w) => OrderingTerm.asc(w.rank)])
      ..limit(limit);
    return (await q.get()).map(WordEntry.new).toList();
  }

  /// 한자 1자가 들어간 단어를 "그 단어 안 읽기" 별로 묶어 반환 (읽기 그룹은 단어 수 내림차순).
  Future<List<ReadingGroup>> wordsForKanji(String char, {int maxPerReading = 12}) async {
    final segs = await (appDb.select(appDb.wordSegments)..where((s) => s.char.equals(char))).get();
    if (segs.isEmpty) return const [];
    final byReading = <String, List<int>>{};
    for (final s in segs) {
      byReading.putIfAbsent(s.reading ?? '?', () => []).add(s.wordId);
    }
    final ids = segs.map((s) => s.wordId).toSet().toList();
    final rows = await (appDb.select(appDb.jlptWords)..where((w) => w.id.isIn(ids) & w.surface.isNotIn(kHiddenWords))).get();
    final byId = {for (final r in rows) r.id: r};
    int score(JlptWordRow r) => -(r.jlpt ?? 0) * 100000 + (r.rank ?? 99999);
    final groups = <ReadingGroup>[];
    for (final e in byReading.entries) {
      final ws = e.value.map((id) => byId[id]).whereType<JlptWordRow>().toList()..sort((a, b) => score(a).compareTo(score(b)));
      final dedup = <String>{};
      final entries = <WordEntry>[];
      for (final r in ws) {
        if (dedup.add('${r.surface}|${r.kana}')) entries.add(WordEntry(r));
        if (entries.length >= maxPerReading) break;
      }
      if (entries.isNotEmpty) groups.add(ReadingGroup(e.key, entries));
    }
    groups.sort((a, b) => b.words.length.compareTo(a.words.length));
    return groups;
  }

  Future<List<KanjiReadingRow>> readingsFor(String char) =>
      (appDb.select(appDb.kanjiReadings)..where((r) => r.char.equals(char))).get();

  /// 기본형(표면형) 또는 읽기(가나)로 단어장 항목 찾기 — 문장 레마 칩용(2026-11-04). 반환: 기본형 → 단어(표면형 일치 우선, 없으면 가나 일치).
  Future<Map<String, WordEntry>> byLemmas(Iterable<String> bases, {Map<String, String> readings = const {}}) async {
    final keys = bases.toSet().where((b) => b.isNotEmpty).toList();
    if (keys.isEmpty) return const {};
    final rds = readings.values.where((r) => r.isNotEmpty).toSet().toList();
    final rows = await (appDb.select(appDb.jlptWords)..where((w) => w.surface.isIn(keys) | (rds.isEmpty ? const Constant(false) : w.kana.isIn(rds)))).get();
    final out = <String, WordEntry>{};
    for (final b in keys) {
      final bySurface = rows.where((r) => r.surface == b).toList()
        ..sort((a, c) => a.rank != c.rank ? (a.rank ?? 1 << 30).compareTo(c.rank ?? 1 << 30) : a.id.compareTo(c.id));
      final rd = readings[b];
      if (bySurface.isNotEmpty) {
        // 읽기가 여럿인 표기(来る=くる·きたる)는 대사에서 쓰인 읽기를 먼저, 모르면 회화에서 흔한 읽기(순위가 앞선 줄 — tools/freq/fix_ranks.py PREF)
        // 활용형 읽기(辛く=からく)는 끝 글자를 뗀 앞부분으로 맞춘다
        bool stem(JlptWordRow r) => rd != null && r.kana.length > 1 && rd.startsWith(r.kana.substring(0, r.kana.length - 1));
        out[b] = WordEntry(bySurface.firstWhere((r) => r.kana == rd || r.kana == '～$rd', orElse: () => bySurface.firstWhere(stem, orElse: () => bySurface.first)));
        continue;
      }
      if (rd != null && rd.isNotEmpty) {
        final byKana = rows.where((r) => r.kana == rd && !r.surface.runes.any((c) => c >= 0x4E00 && c <= 0x9FFF)).toList();
        if (byKana.isNotEmpty) out[b] = WordEntry(byKana.first);
      }
    }
    return out;
  }

  Future<WordEntry?> byId(int id) async {
    final r = await (appDb.select(appDb.jlptWords)..where((w) => w.id.equals(id))).getSingleOrNull();
    return r == null ? null : WordEntry(r);
  }
}
