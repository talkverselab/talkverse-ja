import 'package:flutter/material.dart' hide Text;

import '../core/l10n.dart';
import '../core/theme.dart';
import '../screens/paywall_screen.dart';
import '../services/dialogue_service.dart';
import '../services/paywall_gate.dart';
import '../core/tr_text.dart';

/// 편을 여는 화면의 잠금(uk 12-03 4753e41f) — 목록이 아니라 편 화면에서 막는다.
/// 커리큘럼·JLPT 준비처럼 다른 길로 들어와도 잠긴 편은 본문 대신 이 안내가 나오고 열람 기록도 남기지 않는다.
class EpisodeLock extends StatelessWidget {
  final Dialogue dialogue;
  final Widget Function() child;
  const EpisodeLock({super.key, required this.dialogue, required this.child});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: PaywallGate.changes,
        builder: (context, _) => PaywallGate.dialogueOpen(dialogue)
            ? child()
            : Scaffold(
                backgroundColor: AppColors.washi,
                appBar: AppBar(title: Text('${dialogue.emoji} ${dialogue.title}', style: const TextStyle(color: AppColors.sumi, fontWeight: FontWeight.w800, fontSize: 15))),
                body: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.lock_outline, size: 44, color: AppColors.muted),
                      const SizedBox(height: 12),
                      Text(tr('이용권이 있으면 이 편을 볼 수 있어요'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.sumi)),
                      const SizedBox(height: 16),
                      FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: AppColors.beni),
                        onPressed: () => PaywallScreen.show(context),
                        child: Text(tr('이용권 보기')),
                      ),
                    ]),
                  ),
                ),
              ),
      );
}
