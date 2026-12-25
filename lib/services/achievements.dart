import 'package:csv/csv.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../core/embed_env.dart';
import '../core/hidden_words.dart';
import '../core/l10n.dart';
import '../core/level_label.dart';
import '../core/prefs.dart';
import '../screens/kana_chart_screen.dart' show kKanaTotal;
import '../screens/kanji_practice_screen.dart' show KanjiPractice;
import '../screens/l0_course_screen.dart' show L0Data, L0Item, L0Progress;
import '../screens/sense_course_screen.dart' show SenseCourse;
import '../screens/word_freq_screen.dart' show kWordCap;
import 'achievement_service.dart';
import 'dialogue_service.dart';
import 'mastery.dart';

/// 한 갈래의 달성률 — 한 것 / 전체.
class AchArea {
  final String key, emoji, title, unit; // unit = 「{0} / {1}칸」 꼴 문구 틀(trf)
  final int done, total;
  const AchArea(this.key, this.emoji, this.title, this.done, this.total, this.unit);
  double get rate => total <= 0 ? 0 : (done / total).clamp(0, 1).toDouble();
  int get pct => (rate * 100).round();
  bool get complete => total > 0 && done >= total;
}

class AchBadge {
  final String id, emoji, title, how;
  final bool earned;
  const AchBadge(this.id, this.emoji, this.title, this.how, this.earned);
}

class AchSnapshot {
  final List<AchArea> areas;
  final List<AchBadge> badges;
  final int streak, studyDays;
  const AchSnapshot(this.areas, this.badges, this.streak, this.studyDays);
  AchArea? area(String key) {
    for (final a in areas) {
      if (a.key == key) return a;
    }
    return null;
  }

  int get earned => badges.where((b) => b.earned).length;

  /// 전체 달성률 — 갈래마다 같은 무게.
  int get overall => areas.isEmpty ? 0 : (areas.fold<double>(0, (s, a) => s + a.rate) / areas.length * 100).round();
}

/// 달성률과 배지 — 베트남어앱(vi a7cb28e) 구조를 일본어 자료에 맞춤(2026-12-03, vi 체크리스트 2-8).
/// 기록은 저마다의 저장소(언어감각·L0·회화 완주·카드 숙련도·한자 연습)를 그대로 읽고,
/// 저장소가 없던 곳(50음도 들어 본 칸)과 공부한 날은 여기 [mark]·[touch] 로 적는다. 옛 키는 건드리지 않는다.
class Achieve {
  Achieve._();

  /// 기록이 바뀔 때마다 오른다 — 화면이 이걸 듣고 다시 그린다.
  static final ValueNotifier<int> tick = ValueNotifier<int>(0);

  static String _k(String area) => 'ach_$area';
  static const _kDays = 'ach_days';

  static Future<Set<String>> marks(String area) async => {...?(await Prefs.getInstance()).getStringList(_k(area))};

  static Future<void> mark(String area, String id) async {
    final p = await Prefs.getInstance();
    final s = {...?p.getStringList(_k(area))};
    if (s.add(id)) await p.setStringList(_k(area), s.toList());
    await touch();
  }

  static String _day(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// 오늘 공부했음을 적는다 — 어떤 연습이든 한 번 하면 부른다.
  static Future<void> touch({DateTime? now}) async {
    try {
      final p = await Prefs.getInstance();
      final s = {...?p.getStringList(_kDays)};
      if (s.add(_day(now ?? DateTime.now()))) await p.setStringList(_kDays, s.toList());
    } catch (_) {}
    tick.value++;
  }

  /// 오늘(또는 어제)까지 이어진 날 수.
  static int streakOf(Set<String> days, DateTime now) {
    var d = DateTime(now.year, now.month, now.day);
    if (!days.contains(_day(d))) d = d.subtract(const Duration(days: 1));
    var n = 0;
    while (days.contains(_day(d))) {
      n++;
      d = d.subtract(const Duration(days: 1));
    }
    return n;
  }

  static Future<T> _safe<T>(Future<T> Function() f, T fallback) async {
    try {
      return await f();
    } catch (_) {
      return fallback;
    }
  }

  static (int, Future<AchSnapshot>)? _cache;

  /// 같은 기록 상태에서는 한 번만 계산한다(줄마다 동그라미가 같은 것을 읽는다).
  static Future<AchSnapshot> cached() {
    final k = tick.value;
    if (_cache?.$1 == k) return _cache!.$2;
    final f = snapshot();
    _cache = (k, f);
    return f;
  }

  static List<String>? _cliffWords;
  static Future<List<String>> _loadCliff() async {
    if (_cliffWords != null) return _cliffWords!;
    final raw = await rootBundle.loadString(assetPath('assets/data/freq/lang_ja_with_regions.csv'));
    final rows = const CsvToListConverter(eol: '\n').convert(raw);
    final out = <String>[];
    for (var i = 1; i < rows.length; i++) {
      final row = rows[i];
      if (row.length < 5) continue;
      final rank = int.tryParse('${row[0]}') ?? 0;
      if (rank < 1 || rank > kWordCap || kHiddenWords.contains('${row[1]}'.trim())) continue;
      out.add('${row[1]}');
    }
    return _cliffWords = out;
  }

  static Future<AchSnapshot> snapshot({DateTime? now}) async {
    final p = await Prefs.getInstance();

    // 50음도 — 눌러 들어 본 칸(히라가나·가타카나)
    final kanaSeen = (await marks('kana')).length.clamp(0, kKanaTotal);

    // 언어감각 — 마친 회차(참고 회차는 기록하지 않으므로 뺀다)
    final senseAll = await _safe(() async => {for (final x in SenseCourse.flat(await SenseCourse.load())) if (x.$2['kind'] != 'ref') x.$2['id'] as String}, <String>{});
    final senseDone = (await _safe(() => SenseCourse.done(), <String>{})).intersection(senseAll).length;

    // L0 — 본 날, 말할 수 있는 문장
    final l0 = await _safe(() => L0Data.load(), const <L0Item>[]);
    // 완주 배지는 기본 5일(200문장) 기준 — 6일차부터는 덧붙인 여행 문장이라 배지 조건에 넣지 않는다(12-23)
    final l0Days = l0.isEmpty ? 5 : L0Data.dayCount(l0).clamp(1, 5);
    final l0Done = (await L0Progress.days()).length.clamp(0, l0Days);
    final l0Known = (await L0Progress.known()).length;

    // 회화 — 끝까지 들은 편(단계별 R1~R4 = 화면 L1~L4, R0 왕초보 묶음은 편 수에만)
    await _safe(() async {
      await DialogueService.instance.ensureLoaded();
      await AchievementService.instance.load();
    }, null);
    final ach = AchievementService.instance;
    final byLv = <String, (int, int)>{};
    var dlgDone = 0, dlgAll = 0;
    for (final d in DialogueService.instance.all) {
      final ok = ach.isDone(d.id);
      final (a, b) = byLv[d.region] ?? (0, 0);
      byLv[d.region] = (a + (ok ? 1 : 0), b + 1);
      dlgAll++;
      if (ok) dlgDone++;
    }

    // 절벽 단어 — 「알았음」으로 한 번 이상 올린 낱말(숙련도 20% 이상)
    await _safe(() => Mastery.load(), null);
    final cliff = await _safe(() => _loadCliff(), const <String>[]);
    final cliffKnown = cliff.where((w) => Mastery.pct('w:$w') >= Mastery.step).length;

    // 한자 연습 — 마친 날
    final kanjiDays = await _safe(() async => (await KanjiPractice.days()).length, 0);
    final kanjiDone = (await _safe(() => KanjiPractice.done(), <String>{})).length.clamp(0, kanjiDays == 0 ? 9999 : kanjiDays);

    final days = {...?p.getStringList(_kDays)};
    final streak = streakOf(days, now ?? DateTime.now());

    final areas = [
      AchArea('kana', 'あ', '50음도와 발음', kanaSeen, kKanaTotal, '{0} / {1}칸'),
      AchArea('sense', '🧠', '언어감각 익히기', senseDone, senseAll.length, '{0} / {1}회'),
      AchArea('l0', '🗣️', 'L0 자주 쓰는 문장', l0Done, l0Days, '{0} / {1}일'),
      for (final r in ['R1', 'R2', 'R3', 'R4'])
        if ((byLv[r]?.$2 ?? 0) > 0) AchArea('dlg_$r', '💬', trf('{0} 회화', [dialogueLevelLabel(r)]), byLv[r]!.$1, byLv[r]!.$2, '{0} / {1}편'),
      AchArea('cliff', '⛰️', '절벽 단어', cliffKnown, cliff.isEmpty ? kWordCap : cliff.length, '{0} / {1}낱말'),
      if (kanjiDays > 0) AchArea('kanji', '漢', '한자 연습', kanjiDone, kanjiDays, '{0} / {1}일'),
    ];
    bool has(String k) => areas.any((a) => a.key == k && a.complete);
    final badges = [
      AchBadge('kana1', 'あ', '첫 가나', '50음도에서 글자 하나 눌러 듣기', kanaSeen >= 1),
      AchBadge('kana', '🔤', '가나 박사', '50음도를 모두 눌러 듣기', has('kana')),
      AchBadge('sense1', '🧠', '감각의 시작', '언어감각 한 회 마치기', senseDone >= 1),
      AchBadge('sense', '🎓', '언어감각 완주', '언어감각을 모두 마치기', has('sense')),
      AchBadge('l0d1', '🌱', 'L0 첫날', 'L0 첫날 문장 보기', l0Done >= 1),
      AchBadge('l0', '🌳', 'L0 완주', 'L0 5일을 모두 마치기', has('l0')),
      AchBadge('l0k100', '💯', '문장 100개', '말할 수 있는 L0 문장 100개', l0Known >= 100),
      AchBadge('dlg1', '💬', '첫 회화', '회화 한 편 끝까지 듣기', dlgDone >= 1),
      AchBadge('dlg10', '🗨️', '회화 10편', '회화 10편 끝까지 듣기', dlgDone >= 10),
      AchBadge('dlg50', '📚', '회화 50편', '회화 50편 끝까지 듣기', dlgDone >= 50),
      AchBadge('dlgL1', '🥉', 'L1 정복', 'L1 회화를 모두 듣기', has('dlg_R1')),
      AchBadge('dlgL2', '🥈', 'L2 정복', 'L2 회화를 모두 듣기', has('dlg_R2')),
      AchBadge('dlgAll', '🏆', '회화 정복', '회화를 모두 듣기', dlgAll > 0 && dlgDone >= dlgAll),
      AchBadge('cliff20', '⛰️', '낱말 20개', '절벽 단어 20개를 「알았음」으로', cliffKnown >= 20),
      AchBadge('cliff100', '🏔️', '낱말 100개', '절벽 단어 100개를 「알았음」으로', cliffKnown >= 100),
      AchBadge('kanji1', '漢', '첫 한자', '한자 연습 하루 마치기', kanjiDone >= 1),
      AchBadge('kanji10', '🀄', '한자 열흘', '한자 연습 10일 마치기', kanjiDone >= 10),
      AchBadge('popup50', '🔍', '한자 50자 보기', '한자를 눌러 50자 살펴보기', ach.kanjiSeen >= 50),
      AchBadge('streak3', '✨', '3일 연속', '3일 이어서 공부하기', streak >= 3),
      AchBadge('streak7', '🔥', '7일 연속', '7일 이어서 공부하기', streak >= 7),
    ];
    return AchSnapshot(areas, badges, streak, days.length);
  }
}
