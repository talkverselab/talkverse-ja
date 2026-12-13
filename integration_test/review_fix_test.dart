// 외부 리뷰 수정 확인(12-13) — L0 상황 지도와 N1·N2 잠금 결제창(영어 화면).
// 실행: SIM_DISPLAY=1 python3 tools/pane_shots.py <UDID> <출력폴더> integration_test/review_fix_test.dart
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
import 'package:japanese_universe/screens/paywall_screen.dart';
import 'package:japanese_universe/screens/l0_course_screen.dart';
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

  testWidgets('review fix', timeout: const Timeout(Duration(minutes: 10)), (t) async {
    appDb = AppDatabase();
    await SeedLoader(appDb).seedIfNeeded();
    await KoReadingPrefs.load();
    await AppLangPrefs.load();
    await ReviewService.instance.load();
    await UiLang.set('en');
    await t.pumpWidget(const JapaneseUniverseApp());
    await wait(t, 12000);
    for (final l in ['Later — open the app first', 'Later']) {
      final f = find.textContaining(l);
      if (f.evaluate().isNotEmpty) {
        await t.tap(f.first);
        await wait(t, 1000);
        break;
      }
    }
    await step('l0map', () async {
      await push(t, const L0CourseScreen());
      await shot(t, '01_l0_map');
      await back(t);
    });
    await step('paywall', () async {
      PaywallScreen.show(nav(t).context, exam: true);
      await wait(t, 6000);
      await shot(t, '02_paywall_exam');
      await back(t);
    });
  });
}
