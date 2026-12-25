import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:japanese_universe/core/hidden_words.dart';
import 'package:japanese_universe/data/db/app_database.dart';
import 'package:japanese_universe/data/db/seed_loader.dart';
import 'package:japanese_universe/embed.dart';
import 'package:japanese_universe/services/word_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 낱말 읽기·뜻 바로잡기와 카드에서 뺀 말(2026-12-26).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    appDb = AppDatabase.forTesting(NativeDatabase.memory());
    await SeedLoader(appDb).seedIfNeeded();
  });
  tearDownAll(() => appDb.close());

  test('읽기가 여럿이면 회화에서 흔한 읽기, 대사에 읽기가 있으면 그 읽기', () async {
    final ws = WordService.instance;
    const want = {'来る': 'くる', '人': 'ひと', '私': 'わたし', '日本': 'にほん', '時': 'とき', '夕': 'ゆう', '指示': 'しじ', '他': 'ほか', '分': 'ふん', '背': 'せ', 'うれしい': 'うれしい'};
    final got = await ws.byLemmas(want.keys);
    expect({for (final k in want.keys) k: got[k]?.kana}, want);
    final r = await ws.byLemmas(['私', '分'], readings: {'私': 'わたくし', '分': 'ぶん'});
    expect((r['私']!.kana, r['分']!.kana), ('わたくし', 'ぶん'));
  });

  test('뺀 말은 목록·찾기에 없고, 대사 낱말로 누르면 뜻은 나온다', () async {
    final ws = WordService.instance;
    final all = await ws.byLevel(null, limit: 100000);
    expect(all.where((w) => kHiddenWords.contains(w.surface)), isEmpty);
    expect(await ws.countLevel(null), all.length);
    expect((await ws.search('野郎')).where((w) => w.surface == '野郎'), isEmpty);
    expect((await ws.byLemmas(['野郎']))['野郎']?.gloss, isNotEmpty);
  });
}
