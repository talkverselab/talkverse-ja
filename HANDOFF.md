# 일본어유니버스 — 세션 인수인계 (2026-12-26)

> **멈춤 메모(2026-12-29, world 계정으로 옮김)**: 12-27 밤 통합 앱 상품 다섯 줄을 uk 에 넘김(`~/talkverse/READY/asc_products/ja.md`, 스토어 등록은 uk). 12-29 낮: 잠긴 회화의 문장이 「문장 단원」·낱말 예문에 나오고 거기서 「이 회화로」로 편 전체가 열리던 구멍과, 회화 첫 화면 카드에 잠긴 편의 첫 대사가 보일 수 있던 것을 막음(`test/sentence_lock_test.dart`, 다음 빌드부터, 기기 확인 안 함). 옛 「문장 카드」는 무료인 옛 이야기 1편만 읽어 해당 없음. 폴더 정리로 build·.dart_tool 등을 지워 다음 빌드는 처음부터 만든다.
> 사용자 말을 기다리는 것: ① 다음 빌드(iOS 2612261445 뒤·안드 179 뒤 — 90ba44b·95ab9e3 과 문장 잠금이 들어감) ② uk 가 새 표기에 맞춰 둔 시험 낱말 힌트 6,599개(`~/talkverse/READY/hints_run/final/exam/ja.json`)를 앱에 넣기 — 넣으라고 하면 uk 가 앱 형식으로 바꿔 줌 ③ 스토어 제출(예정일 12-28 은 지남 — 이 세션은 제출하지 않음). 나머지는 아래 §1.

> 새 세션은 `~/talkverse/CLAUDE.md` → `CHANGES.md` → `VI_STANDARD.md` → 이 파일 순서로 읽는다. 기준 = VI_STANDARD·NOTICES·이 파일. 기기·계정은 `~/.claude/CLAUDE.md`, 출시 점검표·사용자 리뷰 안내는 `~/talkverse/READY/ja.md`(맨 위).

## 0. 지금 상태 (12-26)
- **빌드**: iOS TestFlight **2612261445**(80520d8, 12-26 — 사용자 「다하고 바로 testflight 올려」, iOS 만) · 안드 **179**(86cd173, https://apps.talkverse.uk/Ultzu/1545). 둘 다 기기에서 열어 보지는 않음. 심사 제출 안 함. iOS 새 빌드에는 들어갔고 안드 다음 빌드에 들어갈 것 = 아래 12-26 고침과 낱말 읽기·뜻 바로잡음(`tools/freq/fix_words.py` → `fix_ranks.py`, 읽기가 여럿인 표기의 기본 읽기 = `PREF`) · 거친 말·조각 낱말을 카드에서 뺌(`lib/core/hidden_words.dart`) · db 17 · 자료를 다시 채우는 도중에 꺼져도 학습 기록이 남음(표마다 한 트랜잭션, 시험 `test/seed_progress_test.dart`) · 그림은 낱말이 정확히 맞을 때만(순위·글자 겹침으로 찾던 길 없앰; L0 는 `tools/freq/l0_words.py` 가 넣은 낱말 자리 — 문장을 고치면 다시 돌릴 것) · 절벽 단어 132개의 빈 뜻 채움(`tools/freq/fill_cliff_notes.py`) · 사람 이름 낱말 삭제(db 16) · 낱말 순위 바로잡음(db 15, `tools/freq/fix_ranks.py` — 낱말을 더하면 다시 돌릴 것; 시험 과정 `jlpt/course.json` 은 옛 순위로 만든 그대로) · L0 제목 280문장·7일(7b7929b) · 켤 때 첫 화면을 바로 그림(`BootScreen`, 서버 원고는 3초까지만 기다리고 뒤에서 받음; 늦게 온 원고·번역은 열려 있는 회화 목록·문장 단원·L0·언어감각에 반영, 뜻풀이가 와도 처음 화면으로 돌아가지 않음) — 기기에서 시간을 재 보지 않았으니 빌드 뒤 새로 설치해 확인할 것.
- **12-26 에 고친 것(iOS 2612261445 부터 보임)**: ① 장면 설명 — 다른 화면 언어에서 153편이 한국어로 나오던 것. 번역을 먼저 찾고 {A} 를 이름으로(`Dialogue.sceneShown`, 표시는 `tools/i18n/mark_learner.py` → 열쇠 「@」+원문; 장면 설명이나 번역을 고치면 다시 돌리고 `pack_content.py --upload`) ② 메모 — 「💡 」 뒤를 따로 찾음(`UiLang.tr`) ③ 검색이 고른 화면 언어의 뜻에서도 찾음 ④ 장면 컷 = 대사 줄 수를 컷 수로 고르게 나눔(`ArtService.cutNo`) ⑤ 낱말 힌트 8,381개(`assets/data/hints/word_hints.json`, `widgets/word_hint.dart`; 다시 뽑기 `python3 ~/talkverse/READY/hints_run/export_app.py ja`, 검토 끝난 것 987개뿐). 전수 시험 `test/scene_note_lang_test.dart` 는 `pack_content.py` 로 묶음을 만든 뒤에만 돈다.
- **iOS 2612261445 뒤에 고친 것(다음 빌드부터)**: 힌트 파일을 L3·L4 검토본으로 바꿈(8,379개 — `READY/hints_app/ja.json` 에서 검토 표시 `r` 은 빼고 넣는다), 문법 카드 「合」 뜻 「~호, 합」 → 「합 · 홉 (단위)」. 넷째 회 목록 79개 가운데 나머지 78개는 앱에서 이미 맞았음.
- **급수 낱말 고침(12-27, 다음 빌드부터, 단어 DB 18)**: 자료·번역은 `tools/freq/exam_fix.py`(뜻을 바꾸면 이것도 돌려 20개 언어에 적고 `pack_content.py --upload`). 사용자 결정: セックス=「성 · 성별」, 心中=しんちゅう 「마음속 · 심중」, 風俗=「풍속 · 풍습」, 畜生=그대로. 표기가 바뀐 낱말의 급수 힌트는 uk 가 새로 맞춰 줄 때까지 6개(ひと月·日差し·澄ます 쪽 옛 줄·心中·風俗·セックス)를 빼 둠.
- **그 줄에 없는 메모·새 단어, 제작용 메모**(「S1 3턴 역전」「변수」)는 `tools/fix_notes.py` 가 정리.
- **서버 원고 rev 40**(메모·새 단어 26편, 앞서 39 = 회화 칩 270곳의 기본형·읽기 고침, 앞서 37 = 一人·二人): 필수 회화 tv_01~10 · 조연 이름 · 1편 전화번호 끝자리 숨김 · 「神」 번역 · 고친 대사 4줄 · 이름이 채워진 녹음 줄의 뜻 번역(r1225c, 87줄 × 20 — 녹음을 새로 하면 뜻(ko)이 번역에 있는지 볼 것). 올리기 전 사본(rev 30) `~/talkverse/READY/backup_ja_script_rev30_20261225/`.
- **낱말 뜻 번역 검수(12-26)**: 뜻 9,041개를 영어 뺀 19개 언어에서 전부 읽고 1,948개를 고쳐 서버에 올림(원어민 검수 없음). 회화 낱말 목록은 `conv_words.py` 뒤에 `fix_words.py` 를 꼭 돌릴 것 — 가나 조각에 소리만 같은 낱말의 뜻이 붙는다.
- **낱말 2차 점검(12-26, uk WORDCHECK2)**: 옛 표기 정리(終る→終わる 등, 이름 바꿈·합침은 `fix_words.py` 의 RENAME·MERGE), 영어 뜻 전체 재검수(`tools/freq/en_fix.json`), 회화 칩의 틀린 기본형·읽기는 `tools/fix_lemmas.py`(읽기는 문장 위 후리가나로도 쓰임). **`tv_to_app.py`·`add_lemmas.py` 를 돌린 뒤에는 꼭 `fix_lemmas.py`**. 낱말 뜻을 화면에 그릴 때는 `UiLang.trWord`(시험 `test/word_meaning_lang_test.dart`).
- **필수 회화 10편**: 원고 `data/newdlg/TV/tv_01~10.json`(고칠 때는 여기) + 보정 `fix/{emo,kfix,rdfix,lemfix}.json` → `~/.venvs/ja/bin/python tools/newdlg/tv_to_app.py` → 앱 자료. 20개 언어 번역 끝(원어민 검수 없음). 음성은 아직 없음(기기 음성). 그림은 01~05 만.
- **조연 이름**: 115명(107편). 편 파일의 `names` {화자: {ko, en}} 가 이름표 — 한국어 화면은 ko, 그 밖은 en(`Dialogue.speakerName`, 시험 `test/speaker_names_test.dart`). 새 편을 만들 때 역할 이름만 적지 말 것.
- **문화 점검**: `~/talkverse/READY/culture/ja.md`(상 4·중 16·하 18). 사용자가 고른 것 = 그림 5장 떼기(uk 가 일본어 앱에서만 가림; 새로 그릴 것 政治·部隊·未開) · 「神」·「バカだね」 번역 · 대사 3가지(술 권유·첫날 사생활 질문·호세) · 여자 학습자 말투. 나머지 중·하는 고치지 않음. 낱말 그림 R5 7,194장은 못 봄.
- **여자 학습자 말투**: 이미 되어 있었음 — 녹음 계획의 `f` 판이 「私」「さん」이고 화면도 녹음 글을 보인다(`Dialogue.view`). 원고 JSON 만 보면 「僕」로 보이니 오해하지 말 것.
- **다시 녹음할 줄** `~/talkverse/READY/rerecord/ja.tsv`(7줄 — 뒤 3줄은 대사는 그대로, 一人·二人 읽기만 틀림) — PC 가 다시 열린 뒤 uk 가 차례를 정함.

## 1. 하던 일·남은 일
1. (끝남 12-29) 장면 11컷을 다시 그려 서버에 올림 — l2_love_04 네 컷, l3_study_01·05, l2_love_14, l3_friends_06, l3_life_04 (ja-art 1958055ab, 매니페스트 2,592컷이 ja-art 와 모두 일치). 빌드 없이 보임.
2. 필수 회화 06~10 장면 그림, 01~10 음성 — uk 가 차례를 정함.
3. 안드로이드 구독 바꾸기(a750e81)는 단위 시험만 함 — 실제 스토어 구매로 확인 필요.
4. 사용자가 정할 것(급하지 않음): 2편 11줄 카페 장면, 3편 설계(`data/newdlg/TV/COMPARE_ko_0105.md`), 발음부·한자 가족 메뉴를 다른 화면 언어에서 숨길지, 언어감각 영상 한국어 자막.
5. 출시 일정: 제출 12-28(월) `~/talkverse/READY/_schedule.tsv`. 스토어 콘솔(구독 그룹·상품 설명)과 CI 서명 비밀값 `ANDROID_RELEASE_*` 등록은 사용자.

**에이전트 규칙**: 필수 회화 원고는 Fable 만(실패하면 다른 모델로 대신하지 말고 uk 에 알림), 번역은 Opus 5.6, 한 번에 하나. **빌드**는 사용자가 말할 때만, `~/talkverse/READY/build_turn.sh ja <명령>` 으로 줄 서기. 빌드하는 동안 파일을 고치려면 `git worktree add --detach <폴더> <커밋>` 으로 따로 빌드. 서버 파일 지우기는 uk 를 거침. 물을 것은 고르는 창(AskUserQuestion)으로.

**앱 구조에서 알아 둘 것**
- 필수 회화 줄은 편 파일의 `series` 태그로 뜬다(편 id 를 코드에 박지 않음). 무료 범위 시험은 필수 회화를 따로 센다.
- 화면 문구: `extract_ui.py` → `tr/<코드>.json` → `pack_ui.py` → publish. 서버 묶음은 옛 빌드도 읽으므로 **문구를 바꾸면 옛 문구를 `data/i18n/ui_keep.json` 에 남긴다**.
- 안드로이드: Gradle 9.5.0 · AGP 9.1.1 · Kotlin 2.4.0. `android/key.properties` 가 없으면 릴리스 빌드가 멈춘다. 리뷰용 빌드 `tools/review_build.sh <번호>`(제출 빌드에 REVIEW_OPEN 금지).
- L0: `lib/screens/l0_course_screen.dart`(하루 40문장, 날 수 = 문장 수 ÷ 40), 지도 `lib/widgets/l0_map.dart`, 묶음 `ja_l0_bundles.json`. 완주 배지는 5일(200문장) 기준 그대로.
- 마이크·음성 인식 선언, REQUEST_INSTALL_PACKAGES 는 이 앱에 해당 없음.

## 2. 뜻풀이 파이프라인(다시 돌릴 때)
- 원본 추출 `tools/i18n/extract_content.py` → 묶음 `data/i18n/content_chunks/t000~t089.json`(추적 안 함; t000~t021 회화, t022~t043 낱말, t044~t064 낱말·문법, t065~t089 문법·한자·절벽 낱말 freq, t089 동음이의 낱말) · 지침 `data/i18n/TRANSLATE_CONTENT_BRIEF.md` · 합치기 `tools/i18n/merge_content.py <코드> <묶음> <답.json>` · 검사 `tools/i18n/check_tr.py <코드> [--fix]` · 묶기 `tools/i18n/pack_content.py` → `build/i18n_content/<코드>.json` → `npx -y wrangler@4 r2 object put talkverse-art/script/ja/i18n_content/<코드>.json --file … --content-type 'application/json; charset=utf-8' --remote`.
- 하위 에이전트에 꼭 넣을 것(겪은 문제): 상황 설명의 「나·내가」는 학습자 → 2인칭(de 19줄·fr 1줄을 손으로 고침), 대사 줄을 일본어로 남기지 말 것(it·nl 에서 나옴), 메모 줄 앞 일본어 머리 그대로, 한자 묶음은 줄 빠짐 잦음 → 「ja|번역」 줄로 써서 줄마다 대조, 대조 번호는 파일에 바로 적게(문맥이 줄면 잃어버림), 「번호만 적는 건 대조가 아니다」.
- `check_tr.py` 「손볼 것」 대부분은 물결표(~ / 〜 / ～) 차이나 「=」가 설명문 안으로 녹은 것 — 오류 아님.

## 3. 출시 뒤 손볼 것
1. 원문(지금 한국어 원문을 바꾸면 그 줄의 20개 언어 뜻이 다시 빈다): 「화제영어」→和製英語 오타 · 한자 分 음독 풀이(分 단위 / 部分·이성) · my 자모 섞인 1줄 · kk 드문 한자 뜻 거친 곳 · hi 「万 येन」 8줄.
2. 확인: JLPT 문제 중 대화 속 정답(9시)이 선택지에 없다는 보고 1건, 선택지 2개뿐인 문제(t058 176~181).
3. 회화 음성 새 114편 중 기준 미달 53조각(최선판 사용) — 귀로 확인. 기록 `~/tts_work/ja_vox1210/run.log`.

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
