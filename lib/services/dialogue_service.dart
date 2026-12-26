import '../core/embed_env.dart';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:flutter/services.dart' show AssetManifest, rootBundle;
import '../core/prefs.dart';
import '../core/ui_lang.dart';

import 'dialogue_audio.dart';
import 'learner_prefs.dart';
import 'script_sync.dart';

/// 새 회화(R0~R4, 주제별 JSON) 로더 — 2026-11-03.
///
/// 파일: `assets/data/dialogues/R<레벨>/<주제>/<편id>.json` (구조는 `assets/data/dialogues/README.md`).
/// 레벨: R0 왕초보(옛 짧은 R1 그대로) · R1 초보(기본) · R2 중급 · R3 고급 · R4 최상급.
/// 사용자 레벨 모드(`dialogue_level`): 기본 R1, "너무 힘들면" R0. R2 이상은 주제 목록에서 그대로 열 수 있다.
/// 문장 내용어 한 개: 표면형(文中)·기본형(사전형)·히라가나 읽기.
class Lemma {
  final String surface, base, reading;
  const Lemma(this.surface, this.base, this.reading);
}

class DialogueTurn {
  final int num;
  final String speaker; // A(학습자)·B·C·D
  final String ja;
  final String kana;
  final String rd; // 한글 독음
  final String ko;
  final String note;
  final List<String> tags;
  final List<String> newWords;
  final String? at; // 채팅 시각
  final String? stamp; // 채팅 스탬프 이모지
  final bool bubble; // 채팅 말풍선 표시
  final String? art; // 장면 그림 URL(나중에 채움)
  final List<Lemma> lemmas; // 문장 내용어(표면형·기본형·읽기) — 단어장 연결(2026-11-04)
  final String? emoji; // 문장 끝 어조사(ね·よ·な·かな…) 턴의 감정 이모지 — 화면에만 붙이고 음성·읽기에는 안 들어간다(2026-11-07)
  const DialogueTurn({
    required this.num,
    required this.speaker,
    required this.ja,
    required this.kana,
    required this.rd,
    required this.ko,
    required this.note,
    required this.tags,
    this.lemmas = const [],
    this.emoji,
    required this.newWords,
    this.at,
    this.stamp,
    this.bubble = false,
    this.art,
  });
  factory DialogueTurn.fromJson(Map<String, dynamic> j) => DialogueTurn(
        num: j['num'] as int? ?? 0,
        speaker: j['speaker'] as String? ?? 'A',
        ja: j['ja'] as String? ?? '',
        kana: j['kana'] as String? ?? '',
        rd: j['rd'] as String? ?? '',
        ko: j['ko'] as String? ?? '',
        note: j['note'] as String? ?? '',
        tags: (j['tags'] as List?)?.cast<String>() ?? const [],
        newWords: (j['new'] as List?)?.cast<String>() ?? const [],
        at: j['at'] as String?,
        stamp: j['stamp'] as String?,
        bubble: j['ui'] == 'bubble',
        art: j['art'] as String?,
        emoji: j['emoji'] as String?,
        lemmas: [for (final l in (j['lemmas'] as List? ?? const [])) if (l is List && l.length >= 2) Lemma('${l[0]}', '${l[1]}', l.length > 2 ? '${l[2]}' : '')],
      );

  /// 본문만 바꾼 사본(생성 음성이 읽은 판 — 이름을 넣었거나 남성판·여성판).
  DialogueTurn withText({String? ja, String? kana, String? rd, String? ko}) => DialogueTurn(
        num: num, speaker: speaker, ja: ja ?? this.ja, kana: kana ?? this.kana, rd: rd ?? this.rd, ko: ko ?? this.ko,
        note: note, tags: tags, lemmas: lemmas, emoji: emoji, newWords: newWords, at: at, stamp: stamp, bubble: bubble, art: art);

  /// 화면에 보이는 본문 = ja + 어조사 이모지. 음성·TTS 는 ja 를 쓴다.
  String get shown => emoji == null || emoji!.isEmpty ? ja : '$ja $emoji';

  /// 그림 조회용 핵심 단어 후보: new → expr 태그 → 없음.
  List<String> get pictureWords {
    final out = <String>[...newWords];
    for (final t in tags) {
      if (t.startsWith('expr:')) out.add(t.substring(5).replaceAll(RegExp(r'[?？!！〜]'), ''));
    }
    return out;
  }
}

class Dialogue {
  final String id;
  final String region; // R0..R4
  final String island; // survival friends love life travel culture work study
  final String kind; // survival short long chat
  final String title;
  final String emoji;
  final String scene;
  final Map<String, String> speakers;
  /// 화자 이름표의 읽을 수 있는 꼴 {화자: {ko: 유카, en: Yuka}} — 화면 언어가 한국어면 ko, 그 밖에는 로마자(en). 없으면 [speakers] 그대로(2026-12-25).
  final Map<String, Map<String, String>> names;
  final String register;
  final int twist;
  final List<String> expressions;
  final List<DialogueTurn> turns;
  final String? approved;
  final String? art; // 편 대표 장면 그림 URL(나중에 채움)
  /// 무료 표시 — 편 파일의 `free`(서버 원고로 바꿀 수 있음, 2026-12-03 vi 와 같은 무료 범위). 없으면 [isDialogueFree] 기본 규칙.
  final bool? free;
  /// 묶음 이름(편 파일의 `series`, 서버 원고로 바꿀 수 있음) — 값이 있는 편은 회화 목록 맨 위 줄에 「★ 필수」 뱃지와 함께 보인다(2026-12-14).
  /// 편 id 를 코드에 박지 않는다: 서버 원고에서 태그를 달거나 빼면 빌드 없이 맨 위 줄에 오르내린다.
  final String series;
  bool get essential => series.isNotEmpty;
  const Dialogue({
    required this.id,
    required this.region,
    required this.island,
    required this.kind,
    required this.title,
    required this.emoji,
    required this.scene,
    required this.speakers,
    required this.register,
    required this.twist,
    required this.expressions,
    required this.turns,
    this.approved,
    this.art,
    this.free,
    this.series = '',
    this.names = const {},
  });
  factory Dialogue.fromJson(Map<String, dynamic> j) => Dialogue(
        id: j['id'] as String,
        region: j['region'] as String? ?? 'R1',
        island: j['island'] as String? ?? '',
        kind: j['kind'] as String? ?? 'long',
        title: j['title'] as String? ?? '',
        emoji: j['emoji'] as String? ?? '💬',
        scene: j['scene'] as String? ?? '',
        speakers: ((j['speakers'] as Map?) ?? const {}).map((k, v) => MapEntry(k.toString(), v.toString())),
        register: j['register'] as String? ?? '',
        twist: j['twist'] as int? ?? 0,
        expressions: (j['expressions'] as List?)?.cast<String>() ?? const [],
        turns: ((j['turns'] as List?) ?? const []).map((t) => DialogueTurn.fromJson(t as Map<String, dynamic>)).toList(),
        approved: j['approved'] as String?,
        art: j['art'] as String?,
        free: j['free'] is bool ? j['free'] as bool : null,
        series: (j['series'] as String? ?? '').trim(),
        names: ((j['names'] as Map?) ?? const {}).map((k, v) => MapEntry('$k', (v as Map).map((a, b) => MapEntry('$a', '$b')))),
      );
  bool get isChat => kind == 'chat';
  /// 화면에 보일 턴: 생성 음성이 있으면 그 음성이 읽는 본문(학습자 성별판, 이름이 들어간 글) — 듣는 말과 글이 같아야 한다(2026-11-06).
  DialogueTurn view(DialogueTurn t) {
    final l = DialogueAudio.instance.line(id, t.num, script: t.ja); // 옛 대사 녹음이면 null → 원고 글 그대로
    if (l == null || l.text.isEmpty) return t;
    return t.withText(ja: l.text, kana: l.reading, rd: l.rd, ko: fixAudioKo(l.ko));
  }
  /// 녹음 목록의 뜻(ko)에 남은 오타 — 「괜찬아요」「하겟습니다」「뵙겝습니다」. 그대로 두면 한국어 화면에 오타가 보이고 번역도 못 찾는다(2026-12-25).
  static String fixAudioKo(String s) => s.replaceAll('괜찬', '괜찮').replaceAll('겟', '겠').replaceAll('겝', '겠');
  /// 화면에 보일 장면 설명 — 원고의 「A」(학습자)를 이름(없으면 「나」)으로(사용자 지시 2026-11-17).
  /// 다른 화면 언어는 원문으로 먼저 번역을 찾고 옮긴 글의 {A} 를 이름으로 바꾼다. 이름을 먼저 넣으면 번역을 못 찾아 한국어로 남는다(2026-12-26).
  /// {A} 표시는 tools/i18n/mark_learner.py 가 만든다(열쇠 「@」+원문) — 영어·포르투갈어의 관사 A 를 이름으로 바꾸지 않으려고 따로 둔다.
  String get sceneShown {
    final me = LearnerPrefs.name.value;
    if (UiLang.code != 'ko') {
      final n = me.isNotEmpty ? me : (LearnerPrefs.isFemale ? 'Stella' : 'Alex');
      final t = UiLang.exact('@$scene');
      if (t != null) return _fillScene(t.replaceAll('{A}', n), n);
      final plain = UiLang.exact(scene);
      if (plain != null) return _fillScene(plain, n);
    }
    final out = scene.replaceAllMapped(RegExp(r'(?<![A-Za-z])A(?![A-Za-z])(?: ?(가|는|를|와)(?= )| ?(?=[가-힣]))?'), (m) {
      final j = m[1];
      if (me.isEmpty) return j == '가' ? '내가' : '나${j ?? ''}';
      if (j == null) return me;
      final c = me.codeUnitAt(me.length - 1);
      final closed = c >= 0xAC00 && c <= 0xD7A3 && (c - 0xAC00) % 28 != 0;
      return '$me${closed ? const {'가': '이', '는': '은', '를': '을', '와': '과'}[j] : j}';
    });
    return _fillScene(out, me.isNotEmpty ? me : LearnerPrefs.defaultName(ko: true));
  }

  /// 장면 설명 속 자리 표시 — {name} 이름 · {name_jp} 가타카나 이름 · {lang} 학습자의 말(화면 언어, 한국어 화면은 「모국어」).
  static String _fillScene(String s, String name) => !s.contains('{')
      ? s
      : s
          .replaceAll('{name}', name)
          .replaceAll('{name_jp}', LearnerPrefs.name.value.isEmpty ? LearnerPrefs.defaultName() : '〇〇')
          .replaceAll('{lang}', _langIn[UiLang.code] ?? UiLang.nameOf(UiLang.code));
  static const _langIn = {
    'ko': '모국어', 'zh-Hant': '中文', 'id': 'Indonesia', 'es': 'español', 'pt': 'português', 'fr': 'français', 'it': 'italiano',
    'uz': 'oʻzbek', 'kk': 'қазақ', 'vi': 'tiếng Việt', 'km': 'ភាសាខ្មែរ', 'my': 'မြန်မာစကား',
  };

  /// 화자 표시 이름: `{name}`(학습자 자리) → 「나」, 그 밖의 중괄호는 뗀다.
  String speakerName(String sp) {
    final raw = speakers[sp] ?? sp;
    if (raw.contains('{name}')) return LearnerPrefs.name.value.isNotEmpty ? LearnerPrefs.name.value : '나';
    return names[sp]?[UiLang.code == 'ko' ? 'ko' : 'en'] ?? raw.replaceAll(RegExp(r'[{}]'), '');
  }
  /// 편 순서 키: survival → a → b → c, 번호 순.
  String get orderKey {
    final m = RegExp(r'_([abcs])(\d+)$').firstMatch(id);
    if (m == null) return id;
    const o = {'s': 0, 'a': 1, 'b': 2, 'c': 3};
    return '${o[m.group(1)]}${m.group(2)!.padLeft(2, '0')}';
  }
}

class DialogueService {
  DialogueService._();
  static final DialogueService instance = DialogueService._();

  static const islands = ['survival', 'friends', 'love', 'life', 'travel', 'culture', 'work', 'study'];
  static const islandKo = {
    'survival': '서바이벌',
    'friends': '친구',
    'love': '사랑',
    'life': '생활',
    'travel': '여행',
    'culture': '문화',
    'work': '일',
    'study': '학업',
  };
  static const islandEmoji = {
    'survival': '🆘',
    'friends': '🤝',
    'love': '💘',
    'life': '🏠',
    'travel': '✈️',
    'culture': '🎬',
    'work': '💼',
    'study': '🎓',
  };
  static const levels = ['R0', 'R1', 'R2', 'R3', 'R4'];
  static const levelKo = {'R0': '왕초보', 'R1': '초보', 'R2': '중급', 'R3': '고급', 'R4': '최상급'};
  static const _prefLevel = 'dialogue_level';
  static const _prefLast = 'dialogue_last';
  String? _lastOpened;
  /// 마지막으로 연 편(홈 「이어서 읽기」).
  String? get lastOpenedId => _lastOpened;
  Future<void> setLastOpened(String id) async {
    _lastOpened = id;
    (await Prefs.getInstance()).setString(_prefLast, id);
  }

  final Map<String, Dialogue> _byId = {};
  bool _loaded = false;
  String _level = 'R1';

  /// 사용자 레벨 모드(R0 왕초보 / R1 초보). 기본 R1.
  String get level => _level;
  Future<void> setLevel(String lv) async {
    _level = lv;
    (await Prefs.getInstance()).setString(_prefLevel, lv);
  }

  Future<void>? _loading;
  Future<void> ensureLoaded() => _loaded ? Future.value() : (_loading ??= _load().whenComplete(() => _loading = null));

  Future<void> _load() async {
    final prefs = await Prefs.getInstance();
    _level = prefs.getString(_prefLevel) ?? 'R1';
    _lastOpened = prefs.getString(_prefLast);
    int seen;
    do {
      seen = ScriptSync.applied.value; // 읽는 사이에 받기가 끝났으면 다시 읽는다
      await _readAll();
    } while (seen != ScriptSync.applied.value);
    _loaded = true;
    // 서버에 더 새 원고가 있으면 뒤에서 받아 다시 읽는다(없거나 실패하면 그대로)
    ScriptSync.applied.addListener(_onScript);
    ScriptSync.instance.refresh().ignore();
  }

  Future<void> _onScript() async {
    await UiLang.reload(); // 새 대사의 번역이 먼저 있어야 한국어로 비치지 않는다
    await reload();
  }

  /// 원고를 다시 읽는다(서버 판을 바꿔 끼운 뒤 — 시험·설정 화면).
  Future<void> reload() async {
    await _readAll();
    revision.value++;
  }

  /// 원고가 서버 판으로 바뀌어 다시 읽힐 때마다 오른다.
  final ValueNotifier<int> revision = ValueNotifier(0);

  /// 앱 안 편 + 서버에서 받은 새 편을 읽는다. 각 파일은 덮어쓴 판이 있으면 그것([ScriptSync]).
  Future<void> _readAll() async {
    final sync = ScriptSync.instance;
    await sync.init();
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final pat = RegExp(r'^assets/data/dialogues/R[0-4]/[^/]+/[^/]+\.json$');
    // 매니페스트 키는 통합 앱이면 packages/japanese_universe/ 가 붙어 있다 — 접두를 떼고 견준다
    final rels = <String>{
      for (final p in manifest.listAssets().map(stripAssetPrefix).where(pat.hasMatch)) p.substring('assets/data/'.length),
      ...sync.added.where((p) => pat.hasMatch('assets/data/$p')),
    }..removeAll(sync.removed);
    final next = <String, Dialogue>{};
    for (final rel in rels) {
      try {
        final d = Dialogue.fromJson(json.decode(await sync.load(rel)) as Map<String, dynamic>);
        if (d.turns.isNotEmpty) next[d.id] = d;
      } catch (_) {}
    }
    _byId
      ..clear()
      ..addAll(next);
  }

  Dialogue? byId(String id) => _byId[id];
  List<Dialogue> get all => _byId.values.toList();

  /// 레벨·주제의 편 목록(편 순서대로). R0/R1 은 사용자 모드로 묶어서 본다.
  List<Dialogue> list({String? region, String? island}) {
    final r = region ?? _level;
    final out = _byId.values.where((d) => d.region == r && (island == null || d.island == island)).toList();
    out.sort((a, b) => a.orderKey.compareTo(b.orderKey));
    return out;
  }

  /// 묶음(series) 이름들 — 편이 있는 것만, 이름 순.
  List<String> get seriesNames => (_byId.values.where((d) => d.essential).map((d) => d.series).toSet().toList()..sort());

  /// 묶음의 편 — 편 id 순(tv_01, tv_02 …).
  List<Dialogue> seriesList(String series) => _byId.values.where((d) => d.series == series).toList()..sort((a, b) => a.id.compareTo(b.id));

  /// 레벨별 주제 목록(편이 있는 주제만, 고정 순서).
  List<String> islandsOf(String region) {
    final has = _byId.values.where((d) => d.region == region).map((d) => d.island).toSet();
    return islands.where(has.contains).toList();
  }

  int count(String region) => _byId.values.where((d) => d.region == region).length;
}
