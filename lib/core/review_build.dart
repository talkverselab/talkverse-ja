/// 리뷰 전용 빌드 — 이용권 없이 모든 편·단계·시험 내용을 연다(사용자 리뷰용, 2026-12-10, 영어 앱과 같은 방식).
/// `--dart-define=REVIEW_OPEN=true` 로 빌드할 때만 켜진다(손으로만 빌드 — tools/review_build.sh). 기본값은 꺼짐.
/// 켜진 빌드는 화면 오른쪽 위에 「리뷰용」 띠가 보이고 앱 ID 도 다르다(`.review`) — 제출 후보와 나란히 깔린다.
const bool kReviewOpen = bool.fromEnvironment('REVIEW_OPEN');
