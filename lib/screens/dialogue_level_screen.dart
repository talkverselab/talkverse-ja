import 'package:flutter/material.dart' hide Text;

import '../core/l10n.dart';
import '../core/level_label.dart';
import '../core/pane.dart';
import '../core/platform.dart';
import '../core/theme.dart';
import '../services/achievement_service.dart';
import '../services/dialogue_service.dart';
import '../services/paywall_gate.dart';
import '../widgets/furigana_toggle.dart';
import 'dialogue_screen.dart' show DialogueListScreen;
import '../core/tr_text.dart';

/// 홈 정규과정의 회화 단계 한 줄(L1~L4) — 베트남어앱 `DialogueLevel` 과 같은 뜻(CHANGES 12-02 「레벨의 뜻」 사용자 확정 문구).
/// 내부 키는 회화 단계 R1~R4 그대로(화면 이름만 L1~L4).
class DialogueLevelInfo {
  final String region, title, sub, emoji;
  const DialogueLevelInfo(this.region, this.title, this.sub, this.emoji);
  String get code => dialogueLevelLabel(region);

  static const all = [
    DialogueLevelInfo('R1', '챗으로 갈 수 있는 교두보', '짧은 채팅 · 주제별 회화', '🌱'),
    DialogueLevelInfo('R2', '친구를 만들 수 있는 교두보', '친구와의 긴 대화', '💬'),
    DialogueLevelInfo('R3', '일상 회화 가능', '카페·가게·길·회사의 장면 회화', '☕'),
    DialogueLevelInfo('R4', '원하는 분야의 이야기', '주제별 회화', '🧭'),
  ];
}

/// 단계 안 — 주제 목록 → 편 목록([DialogueListScreen]).
class DialogueLevelScreen extends StatefulWidget {
  final DialogueLevelInfo level;
  const DialogueLevelScreen({super.key, required this.level});
  @override
  State<DialogueLevelScreen> createState() => _DialogueLevelScreenState();
}

class _DialogueLevelScreenState extends State<DialogueLevelScreen> {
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
    Future.wait([DialogueService.instance.ensureLoaded(), PaywallGate.ensure(), AchievementService.instance.load()]).whenComplete(() {
      if (mounted) setState(() => _loading = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final lv = widget.level;
    final svc = DialogueService.instance;
    final ach = AchievementService.instance;
    return Scaffold(
      backgroundColor: AppColors.washi,
      appBar: AppBar(
        title: Text('${lv.code} · ${tr(lv.title)}', style: const TextStyle(color: AppColors.sumi, fontWeight: FontWeight.w800, fontSize: 16)),
        actions: const [FuriganaToggleAction()],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.beni))
          : ValueListenableBuilder<int>(
              valueListenable: ach.changes,
              builder: (context, _, _) {
                final islands = svc.islandsOf(lv.region);
                return ListView(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + bottomInset(context)),
                  children: [
                    if (islands.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(tr('이 단계의 회화는 준비 중이에요'), textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted)),
                      ),
                    for (final isl in islands) _row(context, lv.region, isl),
                  ],
                );
              },
            ),
    );
  }

  Widget _row(BuildContext context, String region, String isl) {
    final (done, total) = AchievementService.instance.progress(island: isl, region: region);
    return Container(
      key: ValueKey('dlg-level-$region-$isl'),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(color: AppColors.washi, border: Border.all(color: AppColors.line), borderRadius: BorderRadius.circular(14), boxShadow: kCardShadow),
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          onTap: () => openPane(context, (_) => DialogueListScreen(region: region, island: isl)),
          leading: Text(DialogueService.islandEmoji[isl] ?? '💬', style: const TextStyle(fontSize: 26)),
          title: Text(tr(DialogueService.islandKo[isl] ?? isl), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.sumi)),
          subtitle: Text(trf('{0}편', [total]) + (done > 0 ? ' · ${trf('들은 편 {0}', [done])}' : ''), style: const TextStyle(fontSize: 11, color: AppColors.muted)),
          trailing: const Icon(Icons.chevron_right, color: AppColors.muted),
        ),
      ),
    );
  }
}
