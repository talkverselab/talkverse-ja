import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:japanese_universe/core/ui_lang.dart';
import 'package:japanese_universe/embed.dart';
import 'package:japanese_universe/screens/sync_screen.dart';
import 'package:japanese_universe/screens/ui_lang_select_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('첫 실행: 「나중에」 뒤 화면 언어가 바뀌어도 내려받기를 또 묻지 않는다', (t) async {
    SharedPreferences.setMockInitialValues({});
    UiLang.chosen = false;
    await t.pumpWidget(const JapaneseUniverseApp(syncFirst: true));
    await t.pump();
    expect(find.byType(SyncScreen), findsOneWidget);
    await t.tap(find.textContaining('나중에').first);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(UiLangSelectScreen), findsOneWidget);
    UiLang.notifier.value = 'vi'; // 언어를 고르면 앱이 새로 그려진다
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(SyncScreen), findsNothing);
    expect(find.byType(UiLangSelectScreen), findsOneWidget);
    UiLang.notifier.value = 'ko';
    await t.pumpWidget(const SizedBox());
  });
}
