# 일본어유니버스 — 세션 인수인계 (2026-12-14)

> 새 세션은 `~/talkverse/CLAUDE.md` → `CHANGES.md` → `VI_STANDARD.md` → 이 파일 순서로 읽는다. 이 저장소의 CLAUDE.md 는 12-02 사용자 지시로 지웠다(기준 = VI_STANDARD·NOTICES·이 파일). 기기·계정은 `~/.claude/CLAUDE.md`, 출시 점검표·사용자 리뷰 안내는 `~/talkverse/READY/ja.md`(맨 위).

## 0. 멈춘 자리(2026-12-25, world 계정으로 옮기느라 멈춤 — 맥미니6 이 「재개」라고 하면 여기부터)
돌고 있는 에이전트·명령 없음. 아래 변경은 **커밋 안 함**(멈춤 지시에 따라), 파일은 모두 디스크에 있음.

**끝난 것**
- 빌드: 안드 177·178, iOS 2612230805·2612230827(12-23). 서버 원고 rev 30(L0 280문장·7일, 필수 회화 tv_01~05 Fable 판). 12-25 에는 서버에 올린 것 없음.
- 번역 1차 `r1225`(184줄 × 20개 언어) 합침·커밋 411c37d. **서버에는 아직 안 올림.**
- 필수 회화 tv_06~10 앱 자료 만듦(`tools/newdlg/tv_to_app.py` 가 01~10 을 돎, 보정은 `data/newdlg/TV/fix/`). 9·10편 학습자 「ぼく」 세 곳 → 「わたし」(Fable).
- 번역 2차 `r1225b`(tv_06~10, 122줄): 답 15개 언어 있음. 합친 것 = en de fr es it pt nl id ms fil. **답만 있고 안 합친 것 = vi th zh-Hant hi my**(검사 어긋남 0).

**재개하면 이 순서로**
1. `python3 tools/i18n/merge_todo.py r1225b <코드>` 로 vi th zh-Hant hi my 합치기.
2. 남은 km lo mn kk uz: `data/i18n/todo/r1225b_PROMPT.md` 를 주고 Agent `model: "opus"`(5.6 으로 도는지 확인) 하나로 번역 → 합치기 → 시험 → 커밋.
3. 안드로이드 구독 고침(NOTICES 12-25 「안드로이드 구독」 ①~⑤): `lib/services/purchase.dart` — 새 구독이 들어오면 옛 구독을 기억에서 지우기, 사기 직전 스토어에 묻기, 프로 ↔ 프로+시험(`lang_ja_exam_*`)도 옛 구독으로 넘기기(본보기 ko `lib/data/purchase.dart`, tr 의 isLangSub 은 exam 을 빼므로 베끼지 말 것). 아직 손 안 댐.
4. 빌드(사용자 「빌드도 바로 하라고 해」, uk 전달): 3 을 넣고 시험 통과한 뒤 `~/talkverse/READY/build_turn.sh ja <빌드 명령>` 을 백그라운드로, 안드 179 → Zealot. iOS 는 uk 가 알린 뒤. 끝나면 `flutter clean`.
5. 서버 올림: 번역 묶음(`tools/i18n/pack_ui.py`·`pack_content.py`, §2)과 원고(`script_publish.py --publish`). uk 전달로 6~10편은 번역이 끝나면 묻지 않고 올림. 다만 **7편 2줄 「タメ口でいいよ」 ↔ 제미나이 권고 「タメ口で話そうよ」** 는 사용자 답이 없음 → 고르는 창으로 묻기. publish 는 바뀐 파일을 모두 올리니 7편을 뺄 때는 파일을 옮겨 두고 돌릴 것. 서버 파일 지우기는 uk 를 거침.
6. 이어서(uk 전달 사용자 지시): 이름 없이 역할로만 적힌 회화 조연에게 이름 짓기 · 문화 점검(에이전트, 고치지 말고 목록만 `~/talkverse/READY/culture/ja.md`) · 화면 목록 `tool/usage_catalog.json` 다시 내기.
7. uk 에 한 줄씩 보고: 번역 끝 · 구독 · 빌드 번호 · rev · 이름 고친 편 수 · 문화 점검 · 화면 목록 편 수.

**사용자가 정할 것**(12-25 지시: AskUserQuestion 고르는 창 + PushNotification 으로 직접): 7편 2줄 / L0 제목 「200·5일」을 「280·7일」로 바꿀지 / 2편 11줄 카페 대사와 「駅の前」 / 1편 전화번호 꼴 / 4편 달러 환산 / 3편 설계.
**장면 그림**: 12-23 에 56편 216컷 올림. 다시 그릴 11컷 계획 `data/scene/redo_plan_20261223.json` — Grok 크레딧이 12-29 13:32 에 풀린 뒤.
**아래 §1 의 「번역 정지」·「빌드 금지」·「서버 원고는 아직 안 올림」은 옛 기록** — 이 절이 우선.

## 1. 지금 상태(12-14 — 토크버스 필수 회화 태그 빌드 176 끝, uk 보고 뒤 대기)
- **토크버스 필수 회화(12-14)**: 편 파일의 `series` 태그를 읽어 회화 목록 맨 위 줄 「⭐ 토크버스 필수 회화」·「★ 필수」 뱃지(`lib/screens/dialogue_screen.dart` SeriesRow·EssentialBadge, `DialogueService.seriesNames/seriesList/reload`). 편 id 를 코드에 박지 않음 → 서버 원고로 태그를 달거나 빼면 빌드 없이 오르내림. 5편 `assets/data/dialogues/R1/{life,friends,survival}/tv_01~05.json`(무료, rev 29), 변환기 `tools/newdlg/tv_to_app.py`(원고 `data/newdlg/TV/tv_0N.json` + 보정 `data/newdlg/TV/fix/`). 장면 그림 37컷 서버(art_scenes ja tv_01~05). 확인 시험 `integration_test/essential_test.dart`(`SHOT_MODE=test python3 tools/pane_shots.py <UDID> <폴더> …`), 컷 `~/talkverse/READY/shots/ja/essential_20261214/`.
- **남은 것(필수 회화)**: ① 이 5편은 Opus 판 → 사용자 답(12-14): Fable 로 다시 씀(장면·컷 구성 그대로, 대사만, 사용자가 고친 점 유지). 12-14 Fable 호출 429(한도, **12-19 13:00 풀림**) → uk 에 알림, 그때 다시 돌림(작업 폴더 scratchpad/fable_tv 로 받아 검토). 그때까지 지금 판 서버 유지. 원고 작성은 Fable 하위 에이전트만(실패하면 Opus 대체 금지·uk 에 알림), 검수는 Opus 하위 에이전트, 그림 컷 구성은 그대로 두고 대사만 → 서버로만 올림(빌드 불필요). ② 20개 언어 번역 정지(사용자 12-14) — 뱃지 두 문구만 vi 묶음 그대로, 5편 제목·뜻·vi 화면 문구는 번역 남음. ③ 음성은 GPU 차례 때.
- **빌드 금지(사용자 12-14 「빌드는 내가 말할때 한번에」)**: 새 빌드·빌드 잠금 대기·시뮬레이터 컷을 시작하지 않는다. 사용자가 「빌드」라고 하면 uk 가 차례를 정한다. 커밋·서버 원고·검수는 계속.
- **필수 회화 10편(12-21)**: 원고 `data/newdlg/TV/tv_01~10.json` 모두 Fable 에이전트 작성·제미나이 검수 반영. 01~05 는 컷 구성 그대로 대사만 다시 씀(b5513c4, 앱 자료 `assets/…/tv_01~05.json` 과 `fix/` 보정까지 맞춤) — **서버 원고는 아직 안 올림**(12-21 「사용자가 말할 때까지 서버 올림·빌드·번역·음성·그림 요청 없음」), 올릴 때는 `script_publish.py --publish` 만 하면 됨. 06~10(호칭·반말과 존댓말·조수사·ている·거절, 569f959)은 원고만 — 앱 변환(`tv_to_app.py` 는 01~05 만 돎)·그림 요청·태그는 말이 있을 때. 아티팩트 「일본어 필수 회화」 https://claude.ai/artifact/AUfoLxB7mvivT4JTjJaruw (만드는 도구는 남기지 않음 — 원고에서 다시 만들면 됨). 사용자가 정할 것: 2편 12줄 「明日じゃだめ?」로 바꿀지, 1편 전화번호가 실제 번호 꼴, 4편 달러 환산, 3편을 한국어 새 설계로 바꿀지(`data/newdlg/TV/COMPARE_ko_0105.md`).
- **하위 에이전트는 전부 Fable**(사용자 12-21) — 제미나이 검수도.
- **빌드**: 안드 **176**(0fb8a9e·4d3e43b, https://apps.talkverse.uk/Ultzu/1464) — 175 + 필수 회화 태그. iOS 안 올림.
- **출시 일정**: 일본어 사용자 리뷰 12-22~24 → 제출 12-28(월). `~/talkverse/READY/_schedule.tsv`.
- **이전 빌드**: 안드 **175**(6e1ee8d·3532ed6, https://apps.talkverse.uk/Ultzu/1371, PC 백업 `D:\OneDrive\app project\japanese_universe\`). iOS 는 이번에 안 올림. 리뷰용 빌드는 `tools/review_build.sh <번호>`(제출 빌드에 REVIEW_OPEN 금지).
- **안드로이드 빌드 판**: Gradle 9.5.0 · AGP 9.1.1 · Kotlin 2.4.0(Flutter 3.50 최소, `kotlin-android`·`kotlinOptions` 뺌). 릴리스는 `android/key.properties` 가 없으면 빌드가 멈춘다(디버그 키 서명 안 함). GitHub 「Release APK」 워크플로는 손으로만(자체 업데이트를 뺐으므로), 서명은 비밀값 `ANDROID_RELEASE_*` 4개 — **아직 저장소에 없음(사용자가 넣어야 CI 빌드 가능)**.
- **서버 원고 rev 29**. 화면 문구: `extract_ui.py`(이제 `${tr('…')}` 식 안 문구도 뽑음) → tr/<코드>.json → `pack_ui.py` → `script_publish.py --publish` → script_rev.json 커밋.
- **12-13 리뷰 수정 요약**: 결제(buy·restore 예외·30초 제한, 기한 지난 구독은 「복원됨」 아님, 영수증 400 만 버림, 안드 구독 기한 = 스토어가 돌려주면 지금+3일, 안드 구독 바꾸기 ChangeSubscriptionParam) · 결제창(X, N1·N2 잠금은 시험 포함 상품만, 일반/JLPT 포함/종합 묶음, 해지 「설정 → …」, 환불은 스토어 정책, JLPT 상표 한 줄) · 이용 기록 공용판(로그인 때만, 로그아웃·탈퇴 때 비움) · 탈퇴 창에 「구독은 스토어에서 따로 해지」 · 로그인·탈퇴 15초 제한 · 시작 작업 실패해도 열림·내려받기 확인 10초 제한 · 내려받기 화면은 용량 보이고 「지금 받기/나중에(멈춤)」 · 뒤로 가면 회화·발음·영상 멈춤 · 폰 탭 뒤로 가기는 「배우기」로 먼저 · 듀오 좌우 여백(`lib/core/display_feature_inset.dart`, vi 판) · 한자 일본 자형(locale ja, 번체 화면 제외) · 후리가나 0.6배(최소 11)·닫는 부호 줄 머리 금지·탭 칸 넓힘 · JLPT 대비 메뉴는 시험(12-06) 지나면 숨김(`kJlptPrepExam`) · 자체 업데이트 코드·FileProvider 삭제 · PrivacyInfo.xcprivacy · data_safety·review_notes 갱신 · 번역 79줄 × 20.
- **L0 상황 지도**: `lib/widgets/l0_map.dart`, 그림 `assets/images/map/l0_town.jpg`(서버 art/map/ja 와 같은 것), 장소 `assets/data/map_places.json`(ko 그대로), 묶음 `assets/data/sentences/ja_l0_bundles.json`(200문장 → 17묶음). 5일 과정은 그대로, 묶음 끝냄 = 그 문장을 모두 「말할 수 있음」 체크. 좁은 화면은 지도를 520 너비로 옆으로 밀어 봄(핀 44pt).
- **해당 없음**: 마이크·음성 인식 선언(ja 에 말하기 기능 없음), REQUEST_INSTALL_PACKAGES(이미 없음), 연속 학습 칩(실제 기록을 씀). **남김**: 스토어 콘솔(구독 그룹·상품 설명), CI 서명 비밀값 등록(사용자), 서버 쪽 구독 기한 판정.
- **사용자 결정 필요(그대로)**: ① 발음부·한자 가족 메뉴를 다른 화면 언어에서 숨길지 ② 언어감각 영상 한국어 자막.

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
