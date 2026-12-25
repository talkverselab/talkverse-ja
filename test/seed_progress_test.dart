import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:japanese_universe/core/prefs.dart';
import 'package:japanese_universe/data/db/app_database.dart';
import 'package:japanese_universe/data/db/seed_loader.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 회화 자료를 다시 채워도(도중에 끊겨도) 학습 기록은 같은 문장에 남아야 한다.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('턴을 다시 채우는 도중에 끊기면 옛 기록이 남고, 다음에 켤 때 같은 문장에 이어진다', () async {
    SharedPreferences.setMockInitialValues({});
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final seed = SeedLoader(db);
    await seed.seedIfNeeded();
    final prefs = await Prefs.getInstance();
    final t = (await db.select(db.turns).get())[3];
    await db.into(db.userProgress).insert(UserProgressCompanion.insert(
        turnId: Value(t.id), learned: const Value(true), favorite: const Value(true), reviewCount: const Value(5)));
    final turns = await seed.turnCount();

    // 회화 원고가 바뀐 상황 + 기록·턴을 지운 뒤 턴을 넣는 자리에서 실패
    await prefs.setInt('db_version', -1);
    await prefs.setString('seed_sha_turns', 'old');
    await db.customStatement("CREATE TRIGGER boom BEFORE INSERT ON turns BEGIN SELECT RAISE(ABORT, 'boom'); END");
    await expectLater(seed.seedIfNeeded(), throwsA(predicate((e) => '$e'.contains('boom'))));
    final kept = (await db.select(db.userProgress).get()).single;
    expect((kept.turnId, kept.learned, kept.favorite, kept.reviewCount), (t.id, true, true, 5));
    expect(await seed.turnCount(), turns);
    expect(prefs.getInt('db_version'), -1);
    expect(prefs.getString('seed_sha_turns'), 'old');

    // 다음에 켤 때
    await db.customStatement('DROP TRIGGER boom');
    await seed.seedIfNeeded();
    final now = (await db.select(db.turns).get()).singleWhere((r) => r.level == t.level && r.episodeId == t.episodeId && r.num == t.num);
    final p = (await db.select(db.userProgress).get()).single;
    expect((p.turnId, p.learned, p.favorite, p.reviewCount), (now.id, true, true, 5));
    expect(now.ja, t.ja);
    expect(prefs.getInt('db_version'), await SeedLoader.bundledVersion());
  });
}
