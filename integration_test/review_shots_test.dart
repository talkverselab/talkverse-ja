// 심사용 화면별 스크린샷(uk 12-08 「앱 화면별로 찍어서」) — 한국어 화면 + 영어 화면 일부.
// 실행: python3 tools/pane_shots.py <아이폰 UDID> <출력폴더> integration_test/review_shots_test.dart
// 한 단계가 실패해도 다음 단계로 넘어간다(실패는 'SKIP:' 줄로 남김).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:japanese_universe/core/l10n.dart';
import 'package:japanese_universe/core/ui_lang.dart';
import 'package:japanese_universe/core/prefs.dart';
import 'package:japanese_universe/data/db/app_database.dart';
import 'package:japanese_universe/data/db/seed_loader.dart';
import 'package:japanese_universe/main.dart';
import 'package:japanese_universe/review/review_service.dart';
import 'package:japanese_universe/screens/dialogue_screen.dart';
import 'package:japanese_universe/screens/login_screen.dart';
import 'package:japanese_universe/screens/paywall_screen.dart';
import 'package:japanese_universe/screens/ui_lang_select_screen.dart';
import 'package:japanese_universe/services/dialogue_service.dart';
import 'package:japanese_universe/services/ko_reading.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  Future<void> wait(WidgetTester t, int ms) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await t.pump(const Duration(milliseconds: 100));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  var lang = 'ko';
  var n = 0;
  Future<void> shot(WidgetTester t, String name) async {
    await wait(t, 1800);
    n++;
    // ignore: avoid_print
    print('SHOT:${n.toString().padLeft(2, '0')}_${name}_$lang');
    await wait(t, 2200);
  }

  Future<void> skip(String what, Object e) async {
    // ignore: avoid_print
    print('SKIP:$what $e');
  }

  Future<void> tab(WidgetTester t, String ko) async {
    await t.tap(find.text(tr(ko)).last);
    await wait(t, 1500);
  }

  Future<void> back(WidgetTester t) async {
    try {
      await t.pageBack();
    } catch (_) {
      final nav = t.state<NavigatorState>(find.byType(Navigator).last);
      nav.maybePop();
    }
    await wait(t, 1200);
  }

  /// 이용권은 앱이 여는 그대로 시트로 열어 위·아래 두 장.
  Future<void> paywall(WidgetTester t) async {
    try {
      final nav = t.state<NavigatorState>(find.byType(Navigator).last);
      PaywallScreen.show(nav.context).ignore();
      await shot(t, 'paywall_top');
      // 상품을 못 받으면 10초 안에 「다시 시도·닫기」로 넘어가야 한다(uk 리뷰 12-09) — 그 안내가 뜬 뒤 한 장 더
      for (var i = 0; i < 14 && find.text(tr('다시 시도')).evaluate().isEmpty; i++) {
        await wait(t, 1000);
      }
      await shot(t, find.text(tr('다시 시도')).evaluate().isEmpty ? 'paywall_loaded' : 'paywall_failed');
      final sc = find.descendant(of: find.byType(PaywallScreen), matching: find.byType(Scrollable));
      if (sc.evaluate().isNotEmpty) {
        await t.drag(sc.first, const Offset(0, -1400));
        await shot(t, 'paywall_bottom');
      }
      nav.pop();
      await wait(t, 1200);
    } catch (e) {
      await skip('paywall', e);
    }
  }

  /// 지금 화면에서 제목을 찾아(아래로 굴려 가며) 누르고 찍은 뒤 돌아온다.
  Future<void> openItem(WidgetTester t, String ko, String name, {bool goBack = true}) async {
    try {
      final f = find.text(tr(ko));
      if (f.evaluate().isEmpty) {
        try {
          await t.scrollUntilVisible(f, 300, scrollable: find.byType(Scrollable).first, maxScrolls: 40);
        } catch (_) {
          await t.scrollUntilVisible(f, -300, scrollable: find.byType(Scrollable).first, maxScrolls: 80);
        }
      }
      await t.ensureVisible(f.first);
      await wait(t, 300);
      await t.tap(f.first);
      await wait(t, 2500);
      final later = find.text(tr('나중에'));
      if (later.evaluate().isNotEmpty) {
        await t.tap(later.first);
        await wait(t, 800);
      }
      await shot(t, name);
      if (goBack) await back(t);
    } catch (e) {
      await skip(name, e);
    }
  }

  Future<void> push(WidgetTester t, Widget w, String name) async {
    try {
      final ctx = t.element(find.byType(Scaffold).first);
      Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => w));
      await wait(t, 3000);
      await shot(t, name);
      await back(t);
    } catch (e) {
      await skip(name, e);
    }
  }

  Future<void> topOfLearn(WidgetTester t) async {
    await tab(t, '복습');
    await tab(t, '배우기');
  }

  testWidgets('review shots', timeout: const Timeout(Duration(minutes: 25)), (t) async {
    appDb = AppDatabase();
    await SeedLoader(appDb).seedIfNeeded();
    await KoReadingPrefs.load();
    await AppLangPrefs.load();
    await ReviewService.instance.load();
    // ⓪ 첫 실행 3컷: 내려받기 → 화면 언어 고르기 → 홈 (고른 적 없는 상태로 되돌려 연다)
    var pumped = false;
    try {
      final p = await Prefs.getInstance();
      await p.remove('ui_lang');
      await p.remove('app_lang');
      await UiLang.init();
      lang = UiLang.code;
      await t.pumpWidget(const JapaneseUniverseApp(syncFirst: true));
      pumped = true;
      await wait(t, 1500);
      await shot(t, 'first_run_download');
      for (var i = 0; i < 90 && find.byType(UiLangSelectScreen).evaluate().isEmpty; i++) {
        await wait(t, 1000);
      }
      await shot(t, 'first_run_language');
      await t.tap(find.descendant(of: find.byType(UiLangSelectScreen), matching: find.byType(FilledButton)).first);
      await wait(t, 3000);
      lang = UiLang.code;
      await shot(t, 'first_run_home');
    } catch (e) {
      await skip('first_run', e);
    }
    await UiLang.set('ko');
    lang = 'ko';
    if (!pumped || find.byType(UiLangSelectScreen).evaluate().isNotEmpty) await t.pumpWidget(const JapaneseUniverseApp());
    await wait(t, 4000);
    final later = find.text('나중에');
    if (later.evaluate().isNotEmpty) {
      await t.tap(later.first);
      await wait(t, 1200);
    }

    // ① 첫 화면 ② 탭마다 첫 화면
    await shot(t, 'home_learn');
    for (final (ko, name) in [('복습', 'tab_review'), ('탐색', 'tab_explore'), ('달성률', 'tab_progress'), ('설정 및 프로필', 'tab_profile')]) {
      try {
        await tab(t, ko);
        await shot(t, name);
      } catch (e) {
        await skip(name, e);
      }
    }

    // ③ L0 ⑦ 글자와 발음 ⑧ 언어감각 ⑨ 문법·JLPT ⑩ 한자 등 일본어앱 메뉴
    await topOfLearn(t);
    for (final (ko, name) in [
      ('JLPT 대비', 'jlpt_plan'),
      ('급별 JLPT', 'jlpt_course'),
      ('JLPT 문형 누적 읽기', 'grammar_patterns'),
      ('JLPT 단어', 'word_list'),
      ('언어감각 익히기', 'sense_course'),
      ('L0 · 화자들이 가장 많이 쓰는 문장', 'l0_sentences'),
      ('절벽 단어 L0~L3', 'cliff_words'),
      ('50음도와 발음', 'kana_chart'),
      ('글자와 발음', 'letters_sounds'),
      ('외국어 발음 규칙', 'foreign_sound_rules'),
      ('한자 연습', 'kanji_practice'),
    ]) {
      await openItem(t, ko, name);
      await topOfLearn(t);
    }

    // ④ 회화 목록 · ⑥ 낱말 카드 · 한자 사전
    await tab(t, '탐색');
    await openItem(t, '주제별 회화 L0~L4', 'dialogue_list');
    await tab(t, '탐색');
    await openItem(t, '한자 사전', 'kanji_dictionary');
    await tab(t, '탐색');
    await openItem(t, '영어등유래단어', 'gairaigo');
    await tab(t, '복습');
    await openItem(t, '문장 플래시카드', 'sentence_flashcard');

    // ⑤ 옛 회화(그림·녹음 있음) · 12-03 새 회화
    final old = DialogueService.instance.byId('r1_life_a7');
    final fresh = DialogueService.instance.byId('l1_life_01');
    if (old != null) await push(t, DialogueScreen(dialogue: old), 'dialogue_old_with_art');
    if (fresh != null) await push(t, DialogueScreen(dialogue: fresh), 'dialogue_new_1203');
    // 잠긴 편(R2 유료) 눌렀을 때
    final lockedEp = DialogueService.instance.list(region: 'R2').where((d) => d.free != true).firstOrNull;
    if (lockedEp != null) await push(t, DialogueScreen(dialogue: lockedEp), 'locked_episode');

    // ⑪ 화면 언어 고르기 ⑫ 이용권 ⑬ 로그인
    await tab(t, '프로필');
    await push(t, const UiLangSelectScreen(), 'ui_language');
    await paywall(t);
    await push(t, const LoginScreen(), 'login');

    // 영어 화면: ① ④ ⑤ ⑥ ⑫
    await UiLang.set('en');
    lang = 'en';
    await wait(t, 3000);
    await tab(t, '배우기');
    await shot(t, 'home_learn');
    await tab(t, '탐색');
    await openItem(t, '주제별 회화 L0~L4', 'dialogue_list');
    if (old != null) await push(t, DialogueScreen(dialogue: old), 'dialogue_old_with_art');
    if (fresh != null) await push(t, DialogueScreen(dialogue: fresh), 'dialogue_new_1203');
    await tab(t, '배우기');
    await openItem(t, 'JLPT 단어', 'word_list');
    await openItem(t, '절벽 단어 L0~L3', 'cliff_words');
    await paywall(t);
    // 이용권 두 번째 길: 잠긴 편 → 이용권
    if (lockedEp != null) {
      try {
        final ctx = t.element(find.byType(Scaffold).first);
        Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => DialogueScreen(dialogue: lockedEp)));
        await wait(t, 3000);
        await shot(t, 'locked_episode');
        await t.tap(find.byType(FilledButton).last);
        await shot(t, 'paywall_from_locked');
        t.state<NavigatorState>(find.byType(Navigator).last).pop();
        await wait(t, 1000);
        await back(t);
      } catch (e) {
        await skip('paywall_from_locked', e);
      }
    }
    await UiLang.set('ko');
  });
}
