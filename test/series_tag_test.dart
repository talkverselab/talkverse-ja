import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:japanese_universe/services/dialogue_service.dart';

/// 토크버스 필수 회화 — 편 파일의 series 태그만으로 맨 위 줄·뱃지가 정해진다(편 id 를 코드에 박지 않음, 2026-12-14).
void main() {
  Map<String, dynamic> ep(String id, {String? series}) => {
        'id': id,
        'region': 'R1',
        'island': 'life',
        if (series != null) 'series': series,
        'turns': [
          {'num': 1, 'speaker': 'A', 'ja': 'はい', 'kana': 'はい', 'rd': '하이', 'ko': '네'}
        ],
      };

  test('series 가 있으면 필수, 없거나 빈 값이면 아님', () {
    expect(Dialogue.fromJson(ep('tv_01', series: '토크버스 필수 회화')).essential, isTrue);
    expect(Dialogue.fromJson(ep('tv_01')).essential, isFalse);
    expect(Dialogue.fromJson(ep('tv_01', series: '  ')).essential, isFalse);
    expect(Dialogue.fromJson(ep('x_99', series: '토크버스 필수 회화')).series, '토크버스 필수 회화');
  });

  test('앱 안 필수 5편 — tv_01~05 모두 태그·무료·R1', () {
    for (final f in Directory('assets/data/dialogues/R1').listSync(recursive: true).whereType<File>().where((f) => RegExp(r'tv_0\d\.json$').hasMatch(f.path))) {
      final d = Dialogue.fromJson(json.decode(f.readAsStringSync()) as Map<String, dynamic>);
      expect(d.series, '토크버스 필수 회화', reason: f.path);
      expect(d.free, isTrue, reason: f.path);
      expect(d.region, 'R1', reason: f.path);
      expect(d.turns.length, greaterThanOrEqualTo(14), reason: f.path);
    }
  });
}
