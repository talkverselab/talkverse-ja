import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:japanese_universe/core/ui_lang.dart';
import 'package:japanese_universe/services/dialogue_service.dart';

void main() {
  final eps = [
    for (final f in Directory('assets/data/dialogues').listSync(recursive: true).whereType<File>().where((f) => RegExp(r'/R[0-4]/.*\.json$').hasMatch(f.path)))
      if (jsonDecode(f.readAsStringSync()) case final Map<String, dynamic> j when j['speakers'] is Map) Dialogue.fromJson(j),
  ];
  tearDown(() => UiLang.code = 'ko');

  test('조연은 모두 읽을 수 있는 이름표가 있다 — 한국어는 한글, 그 밖은 로마자', () {
    expect(eps, isNotEmpty);
    for (final d in eps) {
      for (final e in d.speakers.entries.where((e) => e.value != '{name}')) {
        UiLang.code = 'ko';
        expect(d.speakerName(e.key), matches(RegExp(r'^[가-힣 ]+$')), reason: '${d.id} ${e.key}');
        UiLang.code = 'vi';
        expect(d.speakerName(e.key), matches(RegExp(r'^[A-Za-zé. -]+$')), reason: '${d.id} ${e.key}');
      }
    }
  });

  test('역할로만 적힌 이름표가 남지 않았다', () {
    const roles = {'店員', '駅員', '大家', '大家さん', '部長', '課長', '店長', 'フロント', '客', '医者', '教授', '店の人', '運転手', '係員', 'おばあさん'};
    expect([for (final d in eps) for (final v in d.speakers.values) if (roles.contains(v)) '${d.id} $v'], isEmpty);
  });

  test('녹음 목록의 뜻 오타를 바로잡는다', () {
    expect(Dialogue.fixAudioKo('괜찬아요. 처음 뵙겝습니다. 표를 확인하겟습니다.'), '괜찮아요. 처음 뵙겠습니다. 표를 확인하겠습니다.');
  });
}
