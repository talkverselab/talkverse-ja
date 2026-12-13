// 토크버스 필수 회화(12-14) — 회화 목록 맨 위 줄·★ 필수 뱃지, 서버 원고에서 series 를 빼면 내려가는지.
// 실행: SHOT_MODE=test python3 tools/pane_shots.py <UDID> <출력폴더> integration_test/essential_test.dart
// 서버 판은 ScriptSync.forTest 로 바꿔 끼운다(앱이 서버에서 받을 때와 같은 길 — 실제 서버는 건드리지 않음).
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:japanese_universe/core/l10n.dart';
import 'package:japanese_universe/core/ui_lang.dart';
import 'package:japanese_universe/data/db/app_database.dart';
import 'package:japanese_universe/data/db/seed_loader.dart';
import 'package:japanese_universe/main.dart';
import 'package:japanese_universe/review/review_service.dart';
import 'package:japanese_universe/screens/dialogue_screen.dart';
import 'package:japanese_universe/services/dialogue_service.dart';
import 'package:japanese_universe/services/ko_reading.dart';
import 'package:japanese_universe/services/script_sync.dart';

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

  Future<void> shot(WidgetTester t, String name) async {
    await wait(t, 1800);
    // ignore: avoid_print
    print('SHOT:$name');
    await wait(t, 2200);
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

  testWidgets('essential series', timeout: const Timeout(Duration(minutes: 10)), (t) async {
    appDb = AppDatabase();
    await SeedLoader(appDb).seedIfNeeded();
    await KoReadingPrefs.load();
    await AppLangPrefs.load();
    await ReviewService.instance.load();
    await UiLang.set('ko');
    await t.pumpWidget(const JapaneseUniverseApp());
    await wait(t, 12000);
    for (final l in ['나중에']) {
      final f = find.textContaining(l);
      if (f.evaluate().isNotEmpty) {
        await t.tap(f.first);
        await wait(t, 1000);
      }
    }
    final svc = DialogueService.instance;
    await svc.ensureLoaded();
    // ignore: avoid_print
    print('SERIES:before:${svc.seriesNames}:${svc.seriesList('토크버스 필수 회화').map((d) => d.id).toList()}');
    expect(svc.seriesList('토크버스 필수 회화').map((d) => d.id).toList(), ['tv_01', 'tv_02', 'tv_03', 'tv_04', 'tv_05']);

    await push(t, const DialogueHomeScreen());
    expect(find.byType(SeriesRow), findsOneWidget);
    await shot(t, '01_dialogue_top');
    await t.tap(find.byType(SeriesRow));
    await wait(t, 2500);
    expect(find.byType(EssentialBadge), findsWidgets);
    await shot(t, '02_series_list');
    await back(t);

    // 서버 판: tv_01~05 에서 series 만 뺀 원고(rev = 앱 안 rev + 1)
    final base = json.decode(await rootBundle.loadString('assets/data/script_rev.json')) as Map<String, dynamic>;
    final files = Map<String, String>.from((base['files'] as Map).map((k, v) => MapEntry('$k', '$v')));
    final served = <String, String>{};
    for (final p in files.keys.where((p) => RegExp(r'/tv_0\d\.json$').hasMatch(p)).toList()) {
      final j = json.decode(await rootBundle.loadString('assets/data/$p')) as Map<String, dynamic>..remove('series');
      final text = const JsonEncoder.withIndent(' ').convert(j);
      served[p] = text;
      files[p] = sha1.convert(utf8.encode(text)).toString().substring(0, 12);
    }
    final dir = await Directory.systemTemp.createTemp('tvsync');
    ScriptSync.instance = ScriptSync.forTest(
      dir: dir,
      baseline: base,
      fetch: (url) async {
        if (url.endsWith('/index.json')) return json.encode({'rev': (base['rev'] as int) + 1, 'files': files});
        final rel = url.substring(ScriptSync.root.length + 1).split('?').first;
        return served[rel];
      },
    );
    expect(await ScriptSync.instance.refresh(), isTrue);
    await svc.reload();
    // ignore: avoid_print
    print('SERIES:after:${svc.seriesNames}:${svc.all.where((d) => d.id.startsWith('tv_')).map((d) => d.id).toList()}');
    expect(svc.seriesNames, isEmpty);
    expect(svc.byId('tv_01'), isNotNull); // 편은 그대로(주제 목록에 남음), 맨 위 줄에서만 내려감
    await push(t, const DialogueHomeScreen());
    expect(find.byType(SeriesRow), findsNothing);
    await shot(t, '03_series_removed');
  });
}
