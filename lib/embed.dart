import 'core/review_build.dart';
import 'package:flutter/material.dart';

import 'package:package_info_plus/package_info_plus.dart';

import 'core/embed_env.dart';
import 'core/l10n.dart';
import 'core/ui_lang.dart';
import 'screens/ui_lang_select_screen.dart';
import 'core/theme.dart';
import 'data/db/app_database.dart';
import 'data/db/seed_loader.dart';
import 'review/review_service.dart';
import 'screens/main_screen.dart';
import 'screens/sync_screen.dart';
import 'services/account.dart';
import 'services/achievement_service.dart';
import 'services/content_sync.dart';
import 'services/script_sync.dart';
import 'services/entitlement.dart';
import 'services/ko_reading.dart';
import 'services/learner_prefs.dart';
import 'services/purchase.dart';
import 'usage_log.dart';
import 'core/display_feature_inset.dart';
import 'services/dialogue_audio.dart';
import 'services/tts_service.dart';

export 'core/embed_env.dart' show embedded;

/// 통합 앱(Talkverse) 연결점 — 2026-11-09 uk 설계(talkverse-uk `docs/talkverse-app/DESIGN.md`).
/// 단독 앱 `main()` 도 이 두 함수를 쓴다: `await embedInit(standalone: true)` → `runApp(embedApp())`.
/// 통합 앱: `await embedInit()` → 이 언어 화면을 열 때 `embedApp(onSwitchLanguage: …)`.

late final AppDatabase appDb;
bool _inited = false;
bool _syncFirst = false;

/// 「다른 언어 배우기」 — 통합 앱이 넘긴 콜백(없으면 메뉴를 안 보인다).
VoidCallback? switchLanguage;

/// 초기화 전부(화면 방향·runApp 제외). 여러 번 불러도 한 번만 한다.
Future<void> embedInit({bool standalone = false}) async {
  if (_inited) return;
  _inited = true;
  embedded = !standalone;
  WidgetsFlutterBinding.ensureInitialized();
  appDb = AppDatabase();
  // 준비 작업 하나가 실패해도 시작 화면에 멈추지 않고 기본값으로 연다(외부 리뷰 12-13)
  Future<void> safe(String what, Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      debugPrint('embedInit: $what failed $e');
    }
  }
  await safe('seed', () => SeedLoader(appDb).seedIfNeeded());
  await safe('koReading', KoReadingPrefs.load);
  await safe('appLang', AppLangPrefs.load);
  await safe('review', ReviewService.instance.load);
  await safe('learner', LearnerPrefs.load);
  await safe('achievement', AchievementService.instance.load);
  // Talkverse ID 로그인(선택) + 스토어 결제 — 통합 앱이면 결제 스트림은 공용 결제가 넘겨준다(Purchase.ownStream)
  Account.load(); // 저장된 로그인 표시 + 뒤에서 토큰 갱신(기다리지 않음)
  await safe('entitlement', Entitlement.load);
  // 화면 열람 기록(환불 규정의 열람률) — 실패해도 앱 동작에는 영향 없음
  int? build;
  try {
    build = int.tryParse((await PackageInfo.fromPlatform()).buildNumber);
  } catch (_) {}
  UsageLog.init(lang: 'ja', token: Account.accessToken, appBuild: build);
  WidgetsBinding.instance.addObserver(_UsageFlush());
  Purchase.ownStream = standalone;
  // 가격·상품 ID = Talkverse 공통(사용자 최종 확정 2026-11-09, ~/talkverse/PRICING.md 「앱 정가/앱 할인가」). 스토어 판매가 = 할인가.
  Purchase.configure('ja', const [
    Plan('lang_ja_1m', 1, 3900, listKrw: 5500),
    Plan('lang_ja_3m', 3, 9000, listKrw: 12900),
    Plan('lang_ja_1y', 12, 19900, listKrw: 28500),
    Plan('lang_ja_exam_1m', 1, 5900, listKrw: 8400, exam: true),
    Plan('lang_ja_exam_3m', 3, 13500, listKrw: 19300, exam: true),
    Plan('lang_ja_exam_1y', 12, 29900, listKrw: 42700, exam: true),
    Plan('lang_ja_life', 0, 65000, listKrw: 92900),
    Plan('all_1y', 12, 79000, listKrw: 112900, bundle: true),
    Plan('all_life', 0, 329000, listKrw: 469000, bundle: true),
  ]);
  // 회화 원고는 켤 때마다 무조건 서버 판을 확인해 받는다 — 그림·음성 내려받기(선택·「나중에」)와 따로(사용자 지시 2026-11-17).
  // 느린 망에서는 startupWait 까지만 기다리고 앱을 연다(받기는 뒤에서 이어지고, 끝나면 회화 목록을 다시 읽는다).
  try {
    await ScriptSync.instance.refresh().timeout(ScriptSync.startupWait);
  } catch (_) {}
  // 그림(장면 컷·단어 그림)·회화 음성 기기 내려받기: 버전이 다르면 로딩 화면에서 받고 시작(2026-11-04)
  final v = WidgetsBinding.instance.platformDispatcher.views.first;
  final wide = v.physicalSize.shortestSide / v.devicePixelRatio >= 600;
  // 단어 그림을 급별로 골라 받을 수 있게 표기 → JLPT 급을 넘긴다(2026-11-10)
  final jlpt = <String, int>{};
  try {
    for (final r
        in await appDb
            .customSelect(
              'SELECT surface, MAX(jlpt) j FROM jlpt_words WHERE jlpt IS NOT NULL GROUP BY surface',
            )
            .get()) {
      jlpt[r.data['surface'] as String] = r.data['j'] as int;
    }
  } catch (_) {}
  // 그림·음성 목록 확인은 10초까지만 기다린다(못 받으면 내려받기 화면 없이 연다 — 받기는 설정에서)
  try {
    _syncFirst = await ContentSync.instance
        .init(large: wide, female: LearnerPrefs.isFemale, jlpt: jlpt)
        .timeout(const Duration(seconds: 10));
  } catch (e) {
    debugPrint('embedInit: ContentSync $e');
    _syncFirst = false;
  }
}

/// 앱이 뒤로 가면 모아 둔 열람 기록을 보낸다.
class _UsageFlush with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      UsageLog.flush();
      // 뒤로 가면 소리를 멈춘다(외부 리뷰 12-13 — 듣던 회화·발음이 계속 나오던 것)
      DialogueAudio.instance.stop();
      TtsService.instance.stop();
    }
  }
}

/// runApp 에 넘기는 위젯(통합 앱은 이 언어 화면으로). [onSwitchLanguage] 가 있으면 설정 및 프로필에 「다른 언어 배우기」.
/// [onOrientation] = 단독 앱이 화면 방향을 다시 계산할 때(통합 앱은 넘기지 않는다).
Widget embedApp({
  VoidCallback? onSwitchLanguage,
  void Function(double shortest)? onOrientation,
}) {
  switchLanguage = onSwitchLanguage;
  return JapaneseUniverseApp(
    syncFirst: _syncFirst,
    onOrientation: onOrientation,
  );
}

class JapaneseUniverseApp extends StatelessWidget {
  final bool syncFirst;
  final void Function(double shortest)? onOrientation;
  const JapaneseUniverseApp({
    super.key,
    this.syncFirst = false,
    this.onOrientation,
  });

  @override
  Widget build(BuildContext context) {
    // 표시 언어가 바뀌면 key 가 바뀌어 앱 전체가 새로 그려진다 (홈으로 돌아감).
    return ValueListenableBuilder<String>(
      valueListenable: AppLangPrefs.lang,
      builder: (context, lang, _) => ValueListenableBuilder<int>(
        valueListenable: UiLang.contentRev,
        builder: (context, rev, _) => MaterialApp(
          key: ValueKey('$lang#$rev'),
          title: tr('일본어유니버스'),
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: ThemeMode.light,
          // 첫 실행 차례 = 내려받기 → 화면 언어 고르기 → 홈(전 언어 공통, 2026-12-08)
          home: syncFirst
              ? const SyncScreen(next: _FirstLang(child: MainScreen()))
              : const _FirstLang(child: MainScreen()),
          // 아이폰 Dynamic Type·갤럭시 글자 크기 설정이 커도 타일이 깨지지 않게 1.2배까지만
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            if (onOrientation != null)
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => onOrientation!(mq.size.shortestSide),
              );
            // 한자는 일본 자형으로(휴대폰 언어가 한국어·중국어여도 直·骨·海 가 일본 교재 모양) — 중국어(번체·간체) 화면만 빼고(외부 리뷰 12-13)
            Widget inner = child ?? const SizedBox.shrink();
            if (UiLang.code != 'zh-Hant' && UiLang.code != 'zh-Hans') {
              inner = DefaultTextStyle.merge(style: const TextStyle(locale: Locale('ja', 'JP')), child: inner);
            }
            final body = MediaQuery(
              data: mq.copyWith(
                textScaler: mq.textScaler.clamp(maxScaleFactor: 1.2),
              ),
              // 두 화면 기기(듀오)·좌우 시스템 여백 — 모든 화면 공통 여백(외부 리뷰 12-13, vi 와 같은 틀)
              // 아랍어·페르시아어 화면은 오른쪽에서 왼쪽으로(12-13) — 대화상자·메뉴도 이 아래라 함께 바뀐다
              child: Directionality(
                textDirection: UiLang.isRtl(lang) ? TextDirection.rtl : TextDirection.ltr,
                child: DisplayFeatureInset(child: inner),
              ),
            );
            return kReviewOpen ? Banner(message: '리뷰용', location: BannerLocation.topEnd, color: const Color(0xFFD32F2F), child: body) : body;
          },
        ),
      ),
    );
  }
}

/// 처음 실행이면 홈 앞에서 화면 언어를 고른다(29개, 내려받기 뒤). 통합 앱 안에서는 묻지 않는다.
class _FirstLang extends StatefulWidget {
  final Widget child;
  const _FirstLang({required this.child});
  @override
  State<_FirstLang> createState() => _FirstLangState();
}

class _FirstLangState extends State<_FirstLang> {
  late bool _ask = !embedded && !UiLang.chosen;
  @override
  Widget build(BuildContext context) => _ask
      ? UiLangSelectScreen(onDone: () => setState(() => _ask = false))
      : widget.child;
}
