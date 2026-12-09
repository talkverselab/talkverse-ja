#!/bin/bash
# 리뷰 전용 빌드(이용권 없이 전부 열림 · 「리뷰용」 띠 · 앱 ID com.talkverse.japanese_universe.review)를 만들어 Zealot 「일본어 유니버스 리뷰용」에 올린다.
# 제출 후보 빌드와 섞이지 않게 손으로만 돌린다.   tools/review_build.sh <빌드 번호> ["변경 내용"]
set -euo pipefail
cd "$(dirname "$0")/.."
N="${1:?빌드 번호}"; NOTE="${2:-리뷰 전용 빌드}"
flutter build apk --release --build-number="$N" --dart-define=REVIEW_OPEN=true -P reviewBuild=true
APK=build/app/outputs/flutter-apk/app-release.apk
mkdir -p build/review && cp "$APK" build/review/app-review.apk
# 같은 경로에 제출 후보 APK 가 남지 않게 지움 — 다음 zealot_push.sh 가 리뷰용을 올리는 사고 방지
rm -f "$APK"
~/bin/zealot-upload build/review/app-review.apk "일본어 유니버스 리뷰용" -c "$NOTE"
