import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../services/script_sync.dart';
import 'embed_env.dart';
import 'prefs.dart';

/// 화면 언어(설명 언어) — 출시 43개국에서 쓰는 말 가운데 고른다(사용자 지시 2026-12-03).
/// 처음 로그인할 때 고르고 프로필에서 바꾼다. 원문은 한국어이고, 번역 묶음 `i18n/<코드>.json` 이
/// 「한국어 문장 → 그 언어 문장」 표다. 묶음은 서버 원고(ScriptSync)로도 받아 빌드 없이 고칠 수 있다.
/// 묶음에 없는 문장은 한국어 그대로 나온다.
class UiLang {
  UiLang._();

  /// (코드, 그 언어로 쓴 이름, 한국어 이름)
  static const langs = <(String, String, String)>[
    ('ko', '한국어', '한국어'),
    ('en', 'English', '영어'),
    ('zh-Hant', '繁體中文', '중국어 번체'),
    ('vi', 'Tiếng Việt', '베트남어'),
    ('th', 'ไทย', '태국어'),
    ('id', 'Bahasa Indonesia', '인도네시아어'),
    ('ms', 'Bahasa Melayu', '말레이어'),
    ('fil', 'Filipino', '필리핀어'),
    ('my', 'မြန်မာ', '미얀마어'),
    ('km', 'ខ្មែរ', '크메르어'),
    ('lo', 'ລາວ', '라오어'),
    ('hi', 'हिन्दी', '힌디어'),
    ('uz', 'Oʻzbekcha', '우즈베크어'),
    ('kk', 'Қазақша', '카자흐어'),
    ('mn', 'Монгол', '몽골어'),
    ('es', 'Español', '스페인어'),
    ('pt', 'Português', '포르투갈어'),
    ('de', 'Deutsch', '독일어'),
    ('fr', 'Français', '프랑스어'),
    ('it', 'Italiano', '이탈리아어'),
    ('nl', 'Nederlands', '네덜란드어'),
  ];

  static String code = 'ko';
  static bool chosen = false;

  /// 바뀌면 앱 전체를 다시 그린다(main.dart 가 듣는다).
  static final ValueNotifier<String> notifier = ValueNotifier<String>('ko');

  /// 고른 언어의 뜻풀이 묶음을 **처음** 받았을 때 올라간다 — 떠 있는 홈이 한국어로 남지 않게 앱이 다시 그린다(NOTICES 12-08 23:50).
  static final ValueNotifier<int> contentRev = ValueNotifier<int>(0);

  static const _key = 'ui_lang';
  static Map<String, String> _s = const {};
  static List<(RegExp, String)> _t = const [];
  static Map<String, String> _c = const {}; // 화면 문구와 한국어가 겹치는 낱말 뜻(「기타」= Other / guitar, 「목」= Thu / neck)
  static final Map<String, String> _memo = {};
  static final _hangul = RegExp('[가-힣]');
  static final _lead = RegExp(r'^([^\p{L}\p{N}]+)(\p{L}[\s\S]*)$', unicode: true);

  static final _emoji = RegExp(r'^([^\p{L}\p{N}\p{P}\s〜～~]+\s+)([\s\S]+)$', unicode: true);

  static String nameOf(String c) => langs.firstWhere((l) => l.$1 == c, orElse: () => langs.first).$2;

  static Future<void> init() async {
    final p = await Prefs.getInstance();
    var c = p.getString(_key);
    // 옛 표시 언어(한·영·일·중, 2026-12-03 이전) → 새 화면 언어. 일본어 화면은 이 앱에서 빠져 영어로.
    if (c == null) {
      final old = p.getString('app_lang');
      c = switch (old) { 'ko' => 'ko', 'en' => 'en', 'zh' => 'zh-Hant', 'ja' => 'en', _ => null };
      if (c != null) await p.setString(_key, c);
    }
    chosen = c != null;
    c ??= guess(); // 아직 안 골랐으면 기기 언어로 — 첫 실행 내려받기 화면이 그 언어로 보인다(고르기 화면은 그 뒤)
    if (langs.any((l) => l.$1 == c)) {
      code = c;
      await _load();
    }
    notifier.value = code;
  }

  /// 기기 언어에서 짐작한 첫 제안.
  static String guess() {
    final l = PlatformDispatcher.instance.locale;
    if (l.languageCode == 'zh') return 'zh-Hant';
    if (l.languageCode == 'tl') return 'fil';
    return langs.any((x) => x.$1 == l.languageCode) ? l.languageCode : 'en';
  }

  static Future<void> set(String c) async {
    code = c;
    chosen = true;
    final p = await Prefs.getInstance();
    await p.setString(_key, c);
    await _load();
    notifier.value = c;
  }

  static Future<void> _load() => _load0();

  /// 「{0}편 남음」 → ^(.+?)편 남음$
  static (RegExp, String) _tpl(String ko, String tr) {
    final parts = ko.split(RegExp(r'\{\d+\}'));
    final order = RegExp(r'\{(\d+)\}').allMatches(ko).map((m) => m[1]!).toList();
    var out = tr;
    for (var i = 0; i < order.length; i++) {
      out = out.replaceAll('{${order[i]}}', '\u0001$i\u0002');
    }
    return (RegExp('^${parts.map(RegExp.escape).join('(.+?)')}\$', dotAll: true), out);
  }

  static int _seq = 0, _shown = 0; // 읽기 차례 — 늦게 끝난 옛 읽기가 새 것을 덮지 않게

  /// 서버 원고가 뒤늦게 왔을 때 화면 문구 묶음을 다시 읽는다. 같은 판에 여러 번 불러도 한 번만.
  static Future<void> reload() {
    final n = ScriptSync.applied.value;
    if (_reloadFor != n || _reloading == null) {
      _reloadFor = n;
      _reloading = _load0(fetch: false);
    }
    return _reloading!;
  }

  static int _reloadFor = -1;
  static Future<void>? _reloading;

  /// 다 읽은 다음 한꺼번에 바꾼다 — 먼저 비우면 그사이 화면이 한국어로 비친다(2026-12-25).
  static Future<void> _load0({bool fetch = true}) async {
    final code = UiLang.code; // 읽는 사이에 언어를 바꾸면 이 읽기는 버린다
    final seq = ++_seq;
    if (code == 'ko') {
      _shown = seq;
      _memo.clear();
      _s = const {};
      _t = const [];
      _c = const {};
      return;
    }
    final s = <String, String>{};
    final c = <String, String>{};
    final t = <(RegExp, String)>[];
    // 화면 문구 묶음(앱 안 + 서버 원고) → 학습 자료 뜻풀이 묶음(기기에 받아 둔 것, 고른 언어 것만)
    final texts = <String>[];
    try {
      texts.add(await ScriptSync.instance.load('i18n/$code.json'));
    } catch (_) {}
    try {
      final f = await _contentFile(code);
      if (f.existsSync()) texts.add(await f.readAsString());
    } catch (_) {}
    for (final text in texts) {
      try {
        final j = json.decode(text) as Map<String, dynamic>;
        (j['s'] as Map<String, dynamic>? ?? const {}).forEach((k, v) {
          if (v is String && v.isNotEmpty) s[k] = v;
        });
        (j['c'] as Map<String, dynamic>? ?? const {}).forEach((k, v) {
          if (v is String && v.isNotEmpty) c[k] = v;
        });
        for (final e in (j['t'] as List? ?? const [])) {
          final ko = e[0] as String, tr = e[1] as String;
          if (tr.isEmpty) continue;
          t.add(_tpl(ko, tr));
        }
      } catch (_) {/* 묶음이 없으면 한국어 그대로 */}
    }
    if (code != UiLang.code || seq < _shown) return;
    _shown = seq;
    _memo.clear();
    _s = s;
    _t = t;
    _c = c;
    if (fetch) _fetchContent(code).ignore();
  }

  /// 학습 자료 뜻풀이 묶음 — 언어마다 크므로(수만 문장) 고른 언어 것만, 서버 자리
  /// `script/<앱>/i18n_content/<코드>.json` 에서 받는다. 서버 파일이 바뀌면(ETag) 다시 받아 다음 화면부터 쓴다.
  static Future<File> _contentFile(String c) async =>
      File('${await dataDir()}/i18n_content_$c.json');

  static Future<void> _fetchContent(String c) async {
    try {
      final p = await Prefs.getInstance();
      final tagKey = 'i18n_content_etag_$c';
      final f = await _contentFile(c);
      final had = f.existsSync();
      final r = await http.get(
        Uri.parse('https://auth.talkverse.uk/art/script/ja/i18n_content/$c.json'),
        headers: {if (f.existsSync() && p.getString(tagKey) != null) 'If-None-Match': p.getString(tagKey)!},
      ).timeout(const Duration(seconds: 40));
      if (r.statusCode != 200) return;
      json.decode(utf8.decode(r.bodyBytes)); // 깨진 것은 쓰지 않는다
      await f.writeAsBytes(r.bodyBytes, flush: true);
      final tag = r.headers['etag'];
      if (tag != null) await p.setString(tagKey, tag);
      if (c == code) {
        await _load0(fetch: false);
        if (!had) contentRev.value++;
      }
    } catch (_) {/* 없거나 끊기면 다음에 */}
  }

  @visibleForTesting
  static void debugSet(String lang, {Map<String, String> s = const {}, Map<String, String> c = const {}, List<(String, String)> t = const []}) {
    code = lang;
    _memo.clear();
    _s = s;
    _c = c;
    _t = [for (final (ko, tr) in t) _tpl(ko, tr)];
  }

  /// 낱말 뜻(학습 자료)을 화면 언어로 — 같은 한국어가 화면 문구에도 있으면 학습 자료 쪽 번역을 쓴다. 낱말 뜻은 꼭 이것으로.
  static String trWord(String ko) => code == 'ko' ? ko : (_c[ko] ?? tr(ko));

  /// 표에 그 열쇠가 그대로 있을 때만(없으면 null) — 틀·앞 기호 떼기를 거치지 않는다.
  static String? exact(String key) => code == 'ko' ? null : _s[key];

  /// 한국어 문장을 고른 화면 언어로. 표에 없으면 그대로.
  static String tr(String ko) {
    if (code == 'ko' || ko.isEmpty || !_hangul.hasMatch(ko)) return ko;
    final hit = _s[ko];
    if (hit != null) return hit;
    final m = _memo[ko];
    if (m != null) return m;
    var out = ko;
    final trimmed = ko.trim();
    final h2 = trimmed.length != ko.length ? _s[trimmed] : null;
    // 「💡 메모」「💬 장면」은 틀({0}어·{0}일…)에 걸리기 전에, 앞의 그림 글자만 떼고 표에서 그대로 찾는다(메모가 「〜·숫자로 시작해도 찾게)
    final em = h2 == null ? _emoji.firstMatch(trimmed) : null;
    final h3 = em == null ? null : _s[em[2]!];
    if (h2 != null) {
      out = ko.replaceFirst(trimmed, h2);
    } else if (h3 != null) {
      out = ko.replaceFirst(trimmed, '${em![1]}$h3');
    } else {
      for (final (re, tpl) in _t) {
        final mm = re.firstMatch(ko);
        if (mm == null) continue;
        out = tpl.replaceAllMapped(RegExp('\u0001(\\d+)\u0002'), (x) => tr(mm.group(int.parse(x[1]!) + 1) ?? ''));
        break;
      }
      // 「💡 まだ = 아직」「☕ 수업 끝나고」처럼 앞에 그림 글자·기호가 붙은 글 — 앞을 떼고 뒤만 옮긴다
      if (identical(out, ko)) {
        final pm = _lead.firstMatch(trimmed);
        if (pm != null) {
          final rest = tr(pm[2]!);
          if (rest != pm[2]) out = ko.replaceFirst(trimmed, '${pm[1]}$rest');
        }
      }
    }
    if (_memo.length > 4000) _memo.clear();
    return _memo[ko] = out;
  }
}

extension UiLangString on String {
  /// 화면 언어로 옮긴 문장.
  String get tr => UiLang.tr(this);
}
