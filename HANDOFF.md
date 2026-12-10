# 일본어유니버스 — 세션 인수인계 (2026-12-10)

> 새 세션은 `~/talkverse/CLAUDE.md` → `CHANGES.md` → `VI_STANDARD.md` → 이 파일 순서로 읽는다. 이 저장소의 CLAUDE.md 는 12-02 사용자 지시로 지웠다(기준 = VI_STANDARD·NOTICES·이 파일). 기기·계정은 `~/.claude/CLAUDE.md`, 출시 점검표·사용자 리뷰 안내는 `~/talkverse/READY/ja.md`(맨 위).

## 1. 지금 상태(12-10 18:20 — uk 지시로 세션 닫음)
- **출시 일정**: 일본어 사용자 리뷰 12-22~24 → 제출 12-28(월). `~/talkverse/READY/_schedule.tsv`.
- **빌드**: 제출 후보 안드 **174**(9b016b4, https://apps.talkverse.uk/Ultzu/1323) · 리뷰용 빌드 1(24e1fe5, https://apps.talkverse.uk/j2HZ1/1217 — 174 기준으로 다시 만들려면 `tools/review_build.sh <번호>`). iOS 단독 빌드는 uk 판단으로 안 올림(마지막 2612032011).
- **서버 원고 rev 27**(`assets/data/script_rev.json`). 화면 문구를 바꾸면 `extract_ui.py` → `pack_ui.py` → `python3 tools/script_publish.py --publish` → script_rev.json 커밋. 사용자 「서버 접근 영구 허용」(12-08) — 범위는 이 앱의 원고·뜻풀이 올리기.
- **번역**: 뜻풀이 20개 언어 빠짐 0, 화면 문구 빈칸 채움(45b33b3), 커리큘럼 단계 이름·설명(3a226c7).
- **영어 화면 네 곳 확인 끝**(uk EN_SCREEN_CHECK, 9b016b4): 컷 `~/talkverse/READY/shots/ja/en_check/`(13장 + en_check.jpg), 시험 `integration_test/en_check_test.dart`(컷마다 남은 한글을 `HANGUL:` 로 찍음 — 마지막 실행 0건). 이용권 위 「Language Sense from S6」 확인.
- **회화 음성**: 새 회화 114편 VoxCPM2 끝(조각 1,985, 미달 53 은 최선판), 서버 매니페스트·mp4 받기·받아쓰기 일치 확인.
- uk 화면 리뷰 2차 통과(`READY/shots/ja/REVIEW.md`).
- 뒤에서 도는 것: 없음.
- **사용자 결정 필요(손대지 않음)**: ① 발음부·한자 가족 메뉴는 「한국 한자음과 같은가」를 기준으로 짠 한국어 화자용 내용이다(제목 「Phonetic component + Sino-Korean…」, 「Fully shared = 음독과 한국 한자음이 같음」). 다른 화면 언어에선 훈음만 숨겼다 — 메뉴를 숨길지 그대로 둘지. ② 언어감각 영상은 한국어 자막이 박혀 있어 다른 언어 화면엔 「The video is in Korean」 한 줄만 넣었다.

## 2. 뜻풀이 파이프라인(다시 돌릴 때)
- 원본 추출 `tools/i18n/extract_content.py` → 묶음 `data/i18n/content_chunks/t000~t089.json`(추적 안 함; t000~t021 회화, t022~t043 낱말, t044~t064 낱말·문법, t065~t089 문법·한자·절벽 낱말 freq, t089 동음이의 낱말) · 지침 `data/i18n/TRANSLATE_CONTENT_BRIEF.md` · 합치기 `tools/i18n/merge_content.py <코드> <묶음> <답.json>` · 검사 `tools/i18n/check_tr.py <코드> [--fix]` · 묶기 `tools/i18n/pack_content.py` → `build/i18n_content/<코드>.json` → `npx -y wrangler@4 r2 object put talkverse-art/script/ja/i18n_content/<코드>.json --file … --content-type 'application/json; charset=utf-8' --remote`.
- 하위 에이전트에 꼭 넣을 것(겪은 문제): 상황 설명의 「나·내가」는 학습자 → 2인칭(de 19줄·fr 1줄을 손으로 고침), 대사 줄을 일본어로 남기지 말 것(it·nl 에서 나옴), 메모 줄 앞 일본어 머리 그대로, 한자 묶음은 줄 빠짐 잦음 → 「ja|번역」 줄로 써서 줄마다 대조, 대조 번호는 파일에 바로 적게(문맥이 줄면 잃어버림), 「번호만 적는 건 대조가 아니다」.
- `check_tr.py` 「손볼 것」 대부분은 물결표(~ / 〜 / ～) 차이나 「=」가 설명문 안으로 녹은 것 — 오류 아님.

## 3. 남은 것
1. uk 2차 리뷰 판정 처리 → 필요하면 빌드. 다음 컷 때 `wait_turn.sh ja` 차례로(손으로 잠금 돌리지 말 것), 확인 컷 = 이용권 위(「S6부터」).
2. 리뷰용 빌드 방식(`tools/review_build.sh <번호>`, `--dart-define=REVIEW_OPEN=true -P reviewBuild=true`, 앱 ID `.review`, 「리뷰용」 띠)을 uk 에 알렸음 — 제출 빌드에는 절대 그 값을 넣지 말 것. 스크립트가 빌드 뒤 `app-release.apk` 를 지워 다음 `zealot_push.sh` 가 리뷰용을 올리는 사고를 막는다.
3. 원문 손볼 곳(출시 뒤 — 지금 한국어 원문을 바꾸면 그 줄의 20개 언어 뜻이 다시 빈다): 「화제영어」→和製英語 오타 · 한자 分 음독 풀이 「1分/시간」「部分/이성」(= 분 단위 / 부분·분별) · my 의 자모 섞인 1줄(묶기에서 빠짐) · kk 드문 한자 뜻 거친 곳.
4. 확인할 것: JLPT 문제 중 대화 속 정답(9시)이 선택지에 없다는 보고 1건, 선택지 2개뿐인 문제(t058 176~181) — 묶음에는 문구만 있어 실제 화면에서 확인 필요.
6. 회화 음성(VoxCPM2·2060) 새 회화 114편 끝(12-10 17:30) — 조각 1,985 · 재생성 2차 뒤에도 기준 미달 53(최선판 사용) · R2·D1 올림, 기록 `~/tts_work/ja_vox1210/run.log`. 미달 조각은 출시 뒤 귀로 확인.
7. 커리큘럼 단계 설명·상단 단계 이름 tr() 은 3a226c7 — 다음 빌드부터 화면에 번역이 보인다.
5. 디스크: M6 여유 8.4GB(30GB 기준 밑). 이 프로젝트 산출물은 `build/` 1.2GB 뿐. DerivedData 9.4GB 는 여러 앱 공용이라 손대지 않음.

## 4. 사용자 지시·결정(바꾸지 말 것)
- 공개 저장소: 출처·책·작품·사이트 이름 금지, 말뭉치·검토 자료(`data/review`, `content_chunks`) 커밋 금지, `git add -A` 금지. 서명 키 새로 만들지 않음(`android/key.properties`·`signing-key.jks` 커밋 금지). 키는 Doppler, 값은 어디에도 적지 않음.
- 언어감각 급 이름은 S1~S10(VI_STANDARD §2, NOTICES 12-09 06:00) — 「6단계」로 바꾸지 말 것. 무료 S1~S5, 혜택 줄 「S6부터」.
- 턴 번호 잠금: 학습 기록 id `s:<편>:<턴>` — 편 id·턴 번호를 다시 매기지 않는다(`data/review/turn_lock_ja.json`).
- 회화: 일상 안의 반전·러브·플러팅, 술 취함·성적 내용 숨김. 「플루언트」·「섬」 금지 → 「주제」. 12-03 편 유지.
- 가격은 `~/talkverse/PRICING.md`. 새 그림·음성 주문 금지(uk 공통). 화면이 계속 바뀌므로 UX 는 메모리에 남기지 않는다(사용자).
- 커밋 제목 「무엇을: 어떻게」, 자료만이면 `[skip ci]`. 빌드마다 `~/talkverse/BUILD_DONE.tsv` 한 줄.

## 5. 공통 절차(M6)
```bash
cd ~/talkverse/ja && flutter analyze lib && flutter test
git add <바꾼 파일만> && git commit && git push origin master
df -h /System/Volumes/Data                                   # 빌드 전
flutter build apk --release --build-number=<n> && tools/zealot_push.sh "변경 한 줄"
tools/review_build.sh <n> "변경 한 줄"                         # 리뷰용(따로 깔림)
LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 bash tools/ios_release.sh # iOS(지금은 단독 빌드 안 함)
python3 tools/i18n/extract_ui.py && python3 tools/i18n/pack_ui.py && python3 tools/script_publish.py --publish
```
