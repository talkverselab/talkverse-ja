/// 화면 표기 — 단계·구간 이름은 Level 약자 L 로 보인다(사용자 2026-11-29, 베트남어 기준 VI_STANDARD §1).
/// 내부 키(`R1`, 편 id `r1_…`, 경로 `dialogues/R1/`, 열람 기록 page id)는 서버·잠금 때문에 그대로 두고 화면 글자만 바꾼다.
library;

final _r = RegExp(r'^R(\d)$');

/// 회화 단계: 번호 그대로 R0~R5 → L0~L5.
String dialogueLevelLabel(String region) {
  final m = _r.firstMatch(region);
  return m == null ? region : 'L${m.group(1)}';
}

/// 절벽 구간: R1~R5 → L0·L0·L1·L2·L3. 앞 두 구간(옛 L0)은 화면에서 L0 하나로 합친다(사용자 2026-12-03, 전 언어 L0~L4 표기 — 내부 키 R1·R2 는 그대로).
const kCliffNames = ['L0', 'L0', 'L1', 'L2', 'L3'];

/// 화면에서 한 구간으로 보이게 R2 를 R1 로 합친다(필터·묶음용).
String cliffMerged(String region) => region == 'R2' ? 'R1' : region;
String cliffLabel(String region) {
  final m = _r.firstMatch(region);
  if (m == null) return region;
  final i = int.parse(m.group(1)!) - 1;
  return i >= 0 && i < kCliffNames.length ? kCliffNames[i] : region;
}

/// 언어감각 급: 화면 이름은 S(세션) — 커리큘럼 L 단계와 헷갈리지 않게(사용자 11-29). 내부 id·page id·영상 주소는 `L<n>` 그대로.
/// 일본어는 L0(영상 소개 급)이 있어 S0~S10.
String senseLabel(String id) => id.replaceFirst(RegExp(r'^L(?=\d)'), 'S');
