import 'package:flutter/material.dart' hide Text;

import '../core/l10n.dart';
import '../core/theme.dart';
import '../services/content_sync.dart';
import '../widgets/japanese_decor.dart';
import '../core/tr_text.dart';

/// 시작 내려받기 화면 — 용량을 먼저 보여 주고 「지금 받기 / 나중에」를 묻는다(외부 리뷰 12-13: 묻지 않고 받던 것).
/// 받는 동안 진행률, 끝나면 홈으로. 받는 중 「앱 먼저 열기」 = 받기는 뒤에서 계속(12-23). 「나중에」 = 받기를 멈추고 앱을 연다(받기는 설정 → 내려받기에서 이어서).
class SyncScreen extends StatefulWidget {
  final Widget next;
  const SyncScreen({super.key, required this.next});

  /// 이번 실행에서 이미 지나갔는지 — 화면 언어를 바꾸면 앱이 새로 그려지는데, 그때 내려받기를 또 묻지 않는다(2026-12-25).
  static bool passed = false;

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  bool _left = false;
  bool _started = false;

  void _start() {
    setState(() => _started = true);
    ContentSync.instance.download().then((_) {
      if (mounted && !_left) _go();
    });
  }

  void _later() {
    ContentSync.instance.cancel(); // 「나중에」는 정말 멈춘다
    _go();
  }

  void _go() {
    _left = true;
    SyncScreen.passed = true;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, _, _) => widget.next,
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
        transitionDuration: const Duration(milliseconds: 350),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final (n, mb) = ContentSync.instance.estimate;
    return Scaffold(
      backgroundColor: AppColors.washi,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: ValueListenableBuilder<SyncProgress>(
                valueListenable: ContentSync.instance.progress,
                builder: (context, p, _) => Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: GradText(tr('일본어유니버스'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
                    ),
                    const SizedBox(height: 28),
                    Text(
                      tr('그림·음성 준비 중'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.sumi),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      tr('새 그림과 회화 음성을 내려받습니다. 받은 것은 다시 받지 않습니다.'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 13, color: AppColors.sumiLight, height: 1.5),
                    ),
                    const SizedBox(height: 22),
                    if (!_started) ...[
                      Text(
                        trf('그림·음성 {0}개 · 약 {1}MB', [n, mb]),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.sumi),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        tr('모바일 데이터로 받으면 요금이 들 수 있어요. Wi-Fi 에서 받기를 권해요.'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 12, color: AppColors.muted, height: 1.45),
                      ),
                      const SizedBox(height: 18),
                      FilledButton(
                        onPressed: _start,
                        style: FilledButton.styleFrom(backgroundColor: AppColors.beni, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(50), shape: const StadiumBorder()),
                        child: Text(tr('지금 받기'), style: const TextStyle(fontWeight: FontWeight.w800)),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton(
                        onPressed: _later,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.sumi,
                          side: const BorderSide(color: AppColors.line),
                          shape: const StadiumBorder(),
                        ),
                        child: Text(tr('나중에 — 앱 먼저 열기'), style: const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ] else ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(value: p.total == 0 ? null : p.ratio, minHeight: 10, backgroundColor: AppColors.washiDeep, color: AppColors.beni),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '${p.done} / ${p.total}   ·   ${trf('그림·음성 {0}개 · 약 {1}MB', [n, mb])}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 12, color: AppColors.muted),
                      ),
                      const SizedBox(height: 28),
                      // 앱을 먼저 열고 받기는 뒤에서 계속(사용자 2026-12-23) — 아직 없는 그림은 네트워크로 바로 보인다
                      FilledButton(
                        key: const ValueKey('sync-open-bg'),
                        onPressed: _go,
                        style: FilledButton.styleFrom(backgroundColor: AppColors.beni, foregroundColor: Colors.white, shape: const StadiumBorder()),
                        child: Text(tr('앱 먼저 열기 — 뒤에서 계속 받기'), style: const TextStyle(fontWeight: FontWeight.w800)),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: _later,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.sumi,
                          side: const BorderSide(color: AppColors.line),
                          shape: const StadiumBorder(),
                        ),
                        child: Text(tr('나중에 — 받기를 멈추고 앱 열기'), style: const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
