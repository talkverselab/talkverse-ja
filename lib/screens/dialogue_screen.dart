import '../core/level_label.dart';
import '../services/usage_pages.dart';
import 'package:flutter/material.dart' hide Text;

import '../core/l10n.dart';
import '../widgets/dialogue_preview.dart';
import '../widgets/legal_links.dart';
import '../widgets/furigana_toggle.dart';
import '../core/platform.dart';
import '../core/pane.dart';
import '../core/theme.dart';
import '../services/dialogue_service.dart';
import '../services/paywall_gate.dart';
import '../services/learner_prefs.dart';
import '../services/dialogue_audio.dart';
import '../widgets/episode_lock.dart';
import '../widgets/episode_play_pane.dart';
import '../widgets/japanese_decor.dart';
import '../widgets/selectable_ja_text.dart';
import 'custom_script_screen.dart';
import 'dialogue_card_screen.dart';
import '../core/tr_text.dart';

/// 새 회화(R0~R4) 주제 목록 → 편 목록 → 편 화면 — Grok UXUI 시안 02 「만화책 읽기형」(사용자 확정 2026-11-02).
/// 아이패드: 홈 맨 위 「오늘의 컷」, 편 화면 = 왼쪽 대화 스크립트 + 오른쪽 큰 장면 컷(말풍선) + 하단 재생 컨트롤.
/// 폰: 각 단계가 push, 재생은 전체 화면(컷 위·스크립트 아래).
class DialogueHomeScreen extends StatefulWidget {
  const DialogueHomeScreen({super.key});
  @override
  State<DialogueHomeScreen> createState() => _DialogueHomeScreenState();
}

class _DialogueHomeScreenState extends State<DialogueHomeScreen> {
  bool _loading = true;

  void _onRevision() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    DialogueService.instance.revision.removeListener(_onRevision);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    DialogueService.instance.revision.addListener(_onRevision); // 늦게 온 서버 원고를 열려 있는 목록에 반영
    Future.wait([DialogueService.instance.ensureLoaded(), PaywallGate.ensure()]).then((_) {
      if (mounted) setState(() => _loading = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final svc = DialogueService.instance;
    final level = svc.level; // R0 왕초보 / R1 초보
    return Scaffold(
      backgroundColor: AppColors.washi,
      appBar: AppBar(
        title: Text(tr('회화'), style: const TextStyle(color: AppColors.sumi, fontWeight: FontWeight.w800, fontSize: 16)),
        actions: [
          const FuriganaToggleAction(),
          // 「너무 힘들면 왕초보 모드」 — 기본은 초보(R1)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(visualDensity: VisualDensity.compact, textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
              segments: [
                ButtonSegment(value: 'R0', label: Text(tr('왕초보'))),
                ButtonSegment(value: 'R1', label: Text(tr('초보'))),
              ],
              selected: {level == 'R0' ? 'R0' : 'R1'},
              onSelectionChanged: (s) async {
                await svc.setLevel(s.first);
                if (mounted) setState(() {});
              },
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.beni))
          : ListView(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + bottomInset(context)),
              children: [
                // 「토크버스 필수 회화」 같은 묶음(편 파일의 series 태그) — 맨 위 줄. 서버 원고로 태그를 달거나 빼면 빌드 없이 오르내린다.
                for (final s in svc.seriesNames) ...[
                  SeriesRow(series: s, count: svc.seriesList(s).length, onTap: () => openPane(context, (_) => DialogueListScreen.series(series: s))),
                  const SizedBox(height: 10),
                ],
                _TodayCut(level: level),
                const SizedBox(height: 10),
                // 맞춤 회화는 워커가 켜질 때까지 숨김(홈 메뉴와 같은 스위치 — 심사 2026-11-23 점검에서 이 입구가 남아 있던 것 발견)
                if (kCustomScriptLive) ...[const CustomScriptEntryCard(), const SizedBox(height: 10)],
                _hint(level),
                const SizedBox(height: 8),
                for (final lv in ['R0', 'R1', 'R2', 'R3', 'R4'])
                  if (svc.count(lv) > 0 && (lv != 'R0' && lv != 'R1' || lv == level)) ...[
                    _LevelHeader(lv: lv, count: svc.count(lv)),
                    for (final isl in svc.islandsOf(lv))
                      _IslandRow(
                        lv: lv,
                        island: isl,
                        count: svc.list(region: lv, island: isl).length,
                        onTap: () => openPane(context, (_) => DialogueListScreen(region: lv, island: isl)),
                      ),
                    const SizedBox(height: 10),
                  ],
              ],
            ),
    );
  }

  Widget _hint(String level) => Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        decoration: BoxDecoration(color: AppColors.washiDeep, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.line)),
        child: Text(
          level == 'R0'
              ? tr('왕초보: 문장이 짧은 편만 모았어요(턴당 평균 8자 이하). 익숙해지면 초보로 올라오세요.')
              : tr('초보가 기본입니다. 너무 힘들면 위의 「왕초보」로 바꾸세요 — 문장이 짧은 편들만 모아 보여 줍니다.'),
          style: const TextStyle(fontSize: 12, color: AppColors.sumiLight, height: 1.4),
        ),
      );
}

/// 「오늘의 컷」 — 마지막으로 열었던 편(없으면 현재 레벨 첫 편)의 장면 컷 + 읽기 시작(시안 02 홈).
class _TodayCut extends StatelessWidget {
  final String level;
  const _TodayCut({required this.level});

  @override
  Widget build(BuildContext context) {
    final svc = DialogueService.instance;
    final last = svc.lastOpenedId != null ? svc.byId(svc.lastOpenedId!) : null;
    final d = PaywallGate.cardDialogue(last, svc.list(region: level));
    if (d == null) return const SizedBox.shrink();
    final wide = isWide(context);
    final t = d.turns.first;
    final info = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(tr(d != last ? '오늘의 컷' : '이어서 읽기'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.beni, letterSpacing: 1)),
      const SizedBox(height: 4),
      Text('${d.emoji} ${d.title}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.sumi)),
      const SizedBox(height: 2),
      Text('${dialogueLevelLabel(d.region)} · ${tr(DialogueService.islandKo[d.island] ?? d.island)} · ${trf('{0}턴', [d.turns.length])}', style: const TextStyle(fontSize: 11, color: AppColors.muted)),
      const SizedBox(height: 6),
      Text(d.sceneShown, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: AppColors.sumiLight, height: 1.4)),
      const SizedBox(height: 10),
      FilledButton.icon(
        onPressed: () async {
          if (!await PaywallGate.pass(context, PaywallGate.dialogueFree(d)) || !context.mounted) return;
          openWide(context, (_) => DialogueScreen(dialogue: d)); /* 넓은 화면: 레일만 남기고 목록 칸까지 — 좌 그림·우 스크립트(사용자 지시 2026-11-10) */
        },
        style: FilledButton.styleFrom(backgroundColor: AppColors.beni, foregroundColor: Colors.white, shape: const StadiumBorder(), visualDensity: VisualDensity.compact),
        icon: const Icon(Icons.menu_book_rounded, size: 18),
        label: Text(tr('읽기 시작'), style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
    ]);
    final cut = SizedBox(height: wide ? 230 : 196, child: SceneCut(dialogue: d, turn: t, bubble: true)); // 그림 + 아래 대사 띠
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.washi, border: Border.all(color: AppColors.line), borderRadius: BorderRadius.circular(16), boxShadow: kCardShadow),
      child: wide
          ? Row(crossAxisAlignment: CrossAxisAlignment.center, children: [Expanded(flex: 5, child: cut), const SizedBox(width: 14), Expanded(flex: 6, child: info)])
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [cut, const SizedBox(height: 10), info]),
    );
  }
}

class _LevelHeader extends StatelessWidget {
  final String lv;
  final int count;
  const _LevelHeader({required this.lv, required this.count});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
        child: Row(children: [
          GradText(dialogueLevelLabel(lv), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(width: 8),
          Text(tr(DialogueService.levelKo[lv] ?? lv), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.sumi)),
          const SizedBox(width: 8),
          Text(trf('{0}편', [count]), style: const TextStyle(fontSize: 11, color: AppColors.muted)),
        ]),
      );
}

class _IslandRow extends StatelessWidget {
  final String lv;
  final String island;
  final int count;
  final VoidCallback onTap;
  const _IslandRow({required this.lv, required this.island, required this.count, required this.onTap});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(color: AppColors.washi, border: Border.all(color: AppColors.line), borderRadius: BorderRadius.circular(14), boxShadow: kCardShadow),
        child: Material(
          color: Colors.transparent,
          child: ListTile(
            onTap: onTap,
            leading: Text(DialogueService.islandEmoji[island] ?? '💬', style: const TextStyle(fontSize: 26)),
            title: Text(tr(DialogueService.islandKo[island] ?? island), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.sumi)),
            subtitle: Text(trf('{0}편', [count]), style: const TextStyle(fontSize: 11, color: AppColors.muted)),
            trailing: const Icon(Icons.chevron_right, color: AppColors.muted),
          ),
        ),
      );
}

/// 묶음 이름의 화면 문구 — 「토크버스 필수 회화」는 화면 언어 묶음에 들어 있다(그 밖의 새 이름은 번역이 생길 때까지 그대로).
String seriesLabel(String series) => series == '토크버스 필수 회화' ? tr('토크버스 필수 회화') : tr(series);

/// 「★ 필수」 뱃지 — series 태그가 있는 편.
class EssentialBadge extends StatelessWidget {
  const EssentialBadge({super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: const Color(0xFFFFF3C4), borderRadius: BorderRadius.circular(999), border: Border.all(color: const Color(0xFFE8B931))),
        child: Text(tr('★ 필수'), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF8A5A00))),
      );
}

/// 회화 목록 맨 위 묶음 줄(「⭐ 토크버스 필수 회화 · n편」).
class SeriesRow extends StatelessWidget {
  final String series;
  final int count;
  final VoidCallback onTap;
  const SeriesRow({super.key, required this.series, required this.count, required this.onTap});
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFFFFF8DC), Color(0xFFFFFDF3)]),
          border: Border.all(color: const Color(0xFFE8B931), width: 1.4),
          borderRadius: BorderRadius.circular(14),
          boxShadow: kCardShadow,
        ),
        child: Material(
          color: Colors.transparent,
          child: ListTile(
            onTap: onTap,
            leading: const Text('⭐', style: TextStyle(fontSize: 26)),
            title: Row(children: [
              Flexible(child: Text(seriesLabel(series), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.sumi))),
              const SizedBox(width: 6),
              const EssentialBadge(),
            ]),
            subtitle: Text(trf('{0}편', [count]), style: const TextStyle(fontSize: 11, color: AppColors.muted)),
            trailing: const Icon(Icons.chevron_right, color: AppColors.muted),
          ),
        ),
      );
}

/// 주제의 편 목록(또는 묶음의 편 목록).
class DialogueListScreen extends StatelessWidget {
  final String region;
  final String island;
  final String? series;
  const DialogueListScreen({super.key, required this.region, required this.island}) : series = null;
  const DialogueListScreen.series({super.key, required String this.series})
      : region = '',
        island = '';

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: DialogueService.instance.revision, // 늦게 온 서버 원고
        builder: (context, _, _) => _list(context),
      );

  Widget _list(BuildContext context) {
    final svc = DialogueService.instance;
    final list = series != null ? svc.seriesList(series!) : svc.list(region: region, island: island);
    return Scaffold(
      backgroundColor: AppColors.washi,
      appBar: AppBar(
        title: Text(
            series != null
                ? '⭐ ${seriesLabel(series!)}'
                : '${DialogueService.islandEmoji[island] ?? ''} ${tr(DialogueService.islandKo[island] ?? island)} · ${dialogueLevelLabel(region)}',
            style: const TextStyle(color: AppColors.sumi, fontWeight: FontWeight.w800, fontSize: 15)),
      ),
      body: ListView.separated(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + bottomInset(context)),
        itemCount: list.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, i) {
          final d = list[i];
          final locked = !PaywallGate.dialogueOpen(d); // 회화 2단계(R2) 이상은 이용권 — 숨기지 않고 자물쇠(PAYWALL_SPEC)
          return Container(
            decoration: BoxDecoration(color: AppColors.washi, border: Border.all(color: AppColors.line), borderRadius: BorderRadius.circular(14), boxShadow: kCardShadow),
            child: Material(
              color: Colors.transparent,
              child: ListTile(
                onTap: () async {
                  if (!await PaywallGate.pass(context, PaywallGate.dialogueFree(d)) || !context.mounted) return;
                  openWide(context, (_) => DialogueScreen(dialogue: d)); /* 넓은 화면: 레일만 남기고 목록 칸까지 — 좌 그림·우 스크립트(사용자 지시 2026-11-10) */
                },
                leading: Text(d.emoji, style: const TextStyle(fontSize: 24)),
                title: d.essential
                    ? Row(children: [
                        Flexible(child: Text(d.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.sumi))),
                        const SizedBox(width: 6),
                        const EssentialBadge(),
                      ])
                    : Text(d.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.sumi)),
                subtitle: Text('${d.isChat ? '💬 ' : ''}${d.sceneShown}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: AppColors.muted, height: 1.3)),
                trailing: locked ? const LockBadge() : Text(trf('{0}턴', [d.turns.length]), style: const TextStyle(fontSize: 11, color: AppColors.muted)),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// 편 화면 — 시안 02 만화책 읽기형. 아이패드: 왼쪽 대화 스크립트 + 오른쪽 큰 장면 컷(같은 패널, ▶ 로 순차 재생).
/// 폰: 버블 목록 + 맨 위 「▶ 모든 문장 듣기」(전체 화면 재생).
class DialogueScreen extends StatelessWidget {
  final Dialogue dialogue;
  const DialogueScreen({super.key, required this.dialogue});
  @override
  Widget build(BuildContext context) => EpisodeLock(dialogue: dialogue, child: () => _DialogueOpen(dialogue: dialogue));
}

class _DialogueOpen extends StatefulWidget {
  final Dialogue dialogue;
  const _DialogueOpen({required this.dialogue});
  @override
  State<_DialogueOpen> createState() => _DialogueScreenState();
}

class _DialogueScreenState extends State<_DialogueOpen> {
  Dialogue get d => widget.dialogue;
  bool _intro = true; // 회화 앞 「새 단어」→「문법 한 장」을 보는 중(vi 체크리스트 2-4·2-5, 2026-12-03)

  @override
  void initState() {
    super.initState();
    DialogueService.instance.setLastOpened(d.id);
    UsagePages.view(UsagePages.conv(d.id));
    // 편을 열 때마다 새 단어(한 칸씩·소리 자동) → 문법 한 장을 먼저 보여 준다(2026-11-08 첫 열기 시트 → 2026-12-03 vi 방식).
  }

  @override
  void dispose() {
    DialogueAudio.instance.stop();
    super.dispose();
  }

  void _openPlay({int at = 0}) => openFull(context, (_) => _PlayFull(dialogue: d, at: at));

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    return Scaffold(
      backgroundColor: AppColors.washi,
      appBar: AppBar(
        title: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${d.emoji} ${d.title}', style: const TextStyle(color: AppColors.sumi, fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 2),
          Text('${dialogueLevelLabel(d.region)} · ${tr(DialogueService.islandKo[d.island] ?? d.island)} · ${trf('{0}턴', [d.turns.length])}',
              style: const TextStyle(color: AppColors.muted, fontSize: 10, letterSpacing: 1)),
        ]),
        actions: [
          IconButton(
            tooltip: tr('새 단어 · 문법'),
            icon: const Icon(Icons.menu_book_outlined, color: AppColors.beni),
            onPressed: () => showDialoguePreview(context, d),
          ),
          const FuriganaToggleAction(),
          IconButton(
            tooltip: tr('그림 카드(글자 없이)'),
            icon: const Icon(Icons.style_outlined, color: AppColors.ai),
            onPressed: () => openFull(context, (_) => DialogueCardScreen(dialogue: d)),
          ),
        ],
      ),
      body: Column(children: [
        if (d.kind == 'custom') AiContentBanner(id: d.id), // AI 생성 표시 + 신고(2026-11-09)
        Expanded(child: _intro ? DialogueIntro(key: ValueKey('intro-${d.id}'), dialogue: d, onDone: () { if (mounted) setState(() => _intro = false); }) : _body(wide)),
      ]),
    );
  }

  Widget _body(bool wide) => wide
          ? EpisodePlayPane(key: ValueKey(d.id), dialogue: d, autoPlay: false)
          : Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                child: Row(children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _openPlay(),
                      style: FilledButton.styleFrom(backgroundColor: AppColors.beni, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 12), shape: const StadiumBorder()),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(tr('모든 문장 듣기'), style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const CumWordsToggle(),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                child: Text(d.sceneShown, style: const TextStyle(fontSize: 12, color: AppColors.sumiLight, height: 1.4)),
              ),
              const BrushDivider(height: 2),
              Expanded(
                child: ListView.builder(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + bottomInset(context)),
                  itemCount: d.turns.length,
                  itemBuilder: (context, i) => _Bubble(d: d, t: d.view(d.turns[i]), onPlayFrom: () => _openPlay(at: i)),
                ),
              ),
            ]);
}

/// 편의 [at] 번째 턴부터 전체 화면 재생으로 연다(단어 카드의 회화 문장 → 그 회화로).
Future<void> openDialogueAt(BuildContext context, Dialogue dialogue, int at) => openFull(context, (_) => _PlayFull(dialogue: dialogue, at: at));

class _PlayFull extends StatelessWidget {
  final Dialogue dialogue;
  final int at;
  const _PlayFull({required this.dialogue, required this.at});
  /// 문장 단원·낱말 예문에서 바로 들어오는 길도 여기서 막는다(2026-12-29 — 잠긴 편 전체가 열리던 구멍).
  @override
  Widget build(BuildContext context) => EpisodeLock(
        dialogue: dialogue,
        child: () => Scaffold(
          backgroundColor: AppColors.washi,
          appBar: AppBar(title: Text('${dialogue.emoji} ${dialogue.title}', style: const TextStyle(color: AppColors.sumi, fontWeight: FontWeight.w800, fontSize: 15))),
          body: EpisodePlayPane(dialogue: dialogue, initialIndex: at),
        ),
      );
}

class _Bubble extends StatelessWidget {
  final Dialogue d;
  final DialogueTurn t;
  final VoidCallback onPlayFrom;
  const _Bubble({required this.d, required this.t, required this.onPlayFrom});

  @override
  Widget build(BuildContext context) {
    final me = t.speaker == 'A';
    final name = d.speakerName(t.speaker);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: me ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!me) _avatar(name),
          Flexible(
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              decoration: BoxDecoration(
                color: me ? AppColors.beni.withValues(alpha: 0.08) : AppColors.washi,
                border: Border.all(color: AppColors.line),
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(16),
                  topRight: const Radius.circular(16),
                  bottomLeft: Radius.circular(me ? 16 : 4),
                  bottomRight: Radius.circular(me ? 4 : 16),
                ),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('$name${t.at != null ? ' · ${t.at}' : ''}', style: const TextStyle(fontSize: 10, color: AppColors.muted)),
                  const SizedBox(width: 6),
                  InkWell(
                    onTap: () => speakTurn(d, t),
                    child: const Icon(Icons.volume_up, size: 16, color: AppColors.beni),
                  ),
                  const SizedBox(width: 4),
                  InkWell(onTap: onPlayFrom, child: const Icon(Icons.play_circle_outline, size: 16, color: AppColors.ai)),
                ]),
                const SizedBox(height: 4),
                // 한자를 누르면 한자 팝업(글자 형성·그림) — 사용자가 좋아한 그 창 그대로
                SelectableJaText(text: LearnerPrefs.fill(t.shown), lemmas: t.lemmas, cum: true, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.sumi, height: 1.4)),
                if (t.kana.isNotEmpty && t.kana != t.ja) Text(LearnerPrefs.fill(t.kana), style: const TextStyle(fontSize: 12, color: AppColors.ai, fontWeight: FontWeight.w700)),
                if (t.rd.isNotEmpty) Text(LearnerPrefs.readingLine(t.rd, t.kana), style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                const SizedBox(height: 3),
                Text(LearnerPrefs.fill(t.ko, ko: true), style: const TextStyle(fontSize: 13, color: AppColors.sumiLight, height: 1.35)),
                if (t.note.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text('💡 ${tr(t.note)}', style: const TextStyle(fontSize: 11, color: AppColors.beniDeep, height: 1.35)),
                ],
                if (t.stamp != null) Text(t.stamp!, style: const TextStyle(fontSize: 28)),
              ]),
            ),
          ),
          if (me) _avatar(name),
        ],
      ),
    );
  }

  Widget _avatar(String name) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: CircleAvatar(
          radius: 14,
          backgroundColor: AppColors.washiDeep,
          child: Text(name.isEmpty ? '?' : name.characters.first, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.sumi)),
        ),
      );
}
