// 영어 화면 네 곳 확인(uk 12-10 EN_SCREEN_CHECK) — 언어감각·어근/한자 가족·커리큘럼·글자/소리 + 새 회화 한 편.
// 실행: python3 tools/pane_shots.py <아이폰 UDID> <출력폴더> integration_test/en_check_test.dart
// 컷마다 화면에 남은 한글을 `HANGUL:<컷>:<글>` 로 찍는다(로그에서 grep).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:japanese_universe/core/l10n.dart';
import 'package:japanese_universe/core/ui_lang.dart';
import 'package:japanese_universe/data/db/app_database.dart';
import 'package:japanese_universe/data/db/seed_loader.dart';
import 'package:japanese_universe/main.dart';
import 'package:japanese_universe/review/review_service.dart';
import 'package:japanese_universe/screens/curriculum_screen.dart';
import 'package:japanese_universe/screens/dialogue_screen.dart';
import 'package:japanese_universe/screens/hanja_family_screen.dart';
import 'package:japanese_universe/screens/kana_chart_screen.dart';
import 'package:japanese_universe/screens/paywall_screen.dart';
import 'package:japanese_universe/screens/letters_sounds_screen.dart';
import 'package:japanese_universe/screens/phonetic_roots_screen.dart';
import 'package:japanese_universe/screens/sense_course_screen.dart';
import 'package:japanese_universe/services/dialogue_service.dart';
import 'package:japanese_universe/services/ko_reading.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  final hangul = RegExp(r'[가-힣]');

  Future<void> wait(WidgetTester t, int ms) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await t.pump(const Duration(milliseconds: 100));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  void scan(String name) {
    final seen = <String>{};
    for (final e in find.byType(RichText).evaluate()) {
      final s = (e.widget as RichText).text.toPlainText();
      if (hangul.hasMatch(s) && seen.add(s)) {
        // ignore: avoid_print
        print('HANGUL:$name:${s.replaceAll('\n', ' ')}');
      }
    }
  }

  Future<void> shot(WidgetTester t, String name) async {
    await wait(t, 1800);
    scan(name);
    // ignore: avoid_print
    print('SHOT:$name');
    await wait(t, 2200);
  }

  Future<void> step(String name, Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      // ignore: avoid_print
      print('SKIP:$name $e');
    }
  }

  NavigatorState nav(WidgetTester t) => t.state<NavigatorState>(find.byType(Navigator).last);

  Future<void> back(WidgetTester t) async {
    for (var i = 0; i < 4 && nav(t).canPop(); i++) {
      nav(t).pop();
      await wait(t, 600);
    }
  }

  Future<void> push(WidgetTester t, Widget w, {int ms = 3500}) async {
    nav(t).push(MaterialPageRoute<void>(builder: (_) => w));
    await wait(t, ms);
  }

  Future<void> down(WidgetTester t, [double dy = -700]) async {
    await t.drag(find.byType(Scrollable).last, Offset(0, dy));
    await wait(t, 800);
  }

  testWidgets('en check', timeout: const Timeout(Duration(minutes: 15)), (t) async {
    appDb = AppDatabase();
    await SeedLoader(appDb).seedIfNeeded();
    await KoReadingPrefs.load();
    await AppLangPrefs.load();
    await ReviewService.instance.load();
    await UiLang.set('en');
    await t.pumpWidget(const JapaneseUniverseApp());
    await wait(t, 12000); // 서버 화면 문구·뜻풀이 묶음 받기
    final later = find.text('Later');
    if (later.evaluate().isNotEmpty) {
      await t.tap(later.first);
      await wait(t, 1000);
    }

    await step('sense', () async {
      await push(t, const SenseCourseScreen());
      await shot(t, '01_sense_list');
      await back(t);
      await push(t, const SenseLessonScreen(index: 0), ms: 5000);
      await shot(t, '02_sense_lesson');
      await down(t);
      await shot(t, '03_sense_lesson_lower');
      await back(t);
    });
    await step('roots', () async {
      await push(t, const PhoneticRootsScreen());
      await shot(t, '04_roots_list');
      await t.tap(find.byWidgetPredicate((w) => w.runtimeType.toString() == '_RootCard').first);
      await wait(t, 2000);
      await shot(t, '05_roots_family');
      await back(t);
      await push(t, const HanjaFamilyScreen());
      await shot(t, '06_hanja_family');
      await back(t);
    });
    await step('curriculum', () async {
      await push(t, const CurriculumScreen());
      await shot(t, '07_curriculum');
      await back(t);
    });
    await step('letters', () async {
      await push(t, const LettersSoundsScreen());
      await shot(t, '08_letters_sounds');
      await down(t);
      await shot(t, '09_letters_sounds_lower');
      await back(t);
      await push(t, const KanaChartScreen());
      await shot(t, '10_kana_chart');
      await t.tap(find.text('か').first);
      await wait(t, 2000);
      await shot(t, '11_kana_sheet');
      await back(t);
    });
    await step('dialogue', () async {
      final d = DialogueService.instance.byId('l3_work_01');
      if (d != null) {
        await push(t, DialogueScreen(dialogue: d), ms: 5000);
        await shot(t, '12_dialogue_new');
        await back(t);
      }
    });
    await step('paywall', () async {
      PaywallScreen.show(nav(t).context).ignore();
      await shot(t, '13_paywall_top');
      nav(t).pop();
      await wait(t, 1000);
    });
    await UiLang.set('ko');
  });
}
