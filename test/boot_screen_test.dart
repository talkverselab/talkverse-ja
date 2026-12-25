import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:japanese_universe/main.dart';
import 'package:japanese_universe/services/script_sync.dart';

void main() {
  testWidgets('준비를 기다리는 첫 화면은 아무 준비 없이 그려진다', (t) async {
    await t.pumpWidget(const BootScreen());
    expect(find.text('日本語'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  test('서버 원고는 3초까지만 기다린다', () => expect(ScriptSync.startupWait, const Duration(seconds: 3)));
}
