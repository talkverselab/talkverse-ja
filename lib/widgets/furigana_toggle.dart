import 'package:flutter/material.dart' hide Text;

import '../core/l10n.dart';
import '../core/theme.dart';
import '../services/learner_prefs.dart';
import '../core/tr_text.dart';

/// 후리가나 표시/미표시 버튼(앱바용) — 전역 `LearnerPrefs.furigana` 하나를 바꾼다. 기본 미표시.
/// 표시로 켤 때는 「힘들어도 후리가나를 보지 않고 익혀보세요」를 한 번 알린다(사용자 지시 2026-11-07).
class FuriganaToggleAction extends StatelessWidget {
  const FuriganaToggleAction({super.key});

  static Future<void> toggle(BuildContext context) async {
    final on = !LearnerPrefs.furigana.value;
    await LearnerPrefs.setFurigana(on);
    if (on && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(tr('힘들어도 후리가나를 보지 않고 익혀보세요')),
          duration: const Duration(seconds: 3),
          backgroundColor: AppColors.sumi,
        ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final base = IconTheme.of(context).color ?? Theme.of(context).colorScheme.onSurface;
    return ValueListenableBuilder<bool>(
      valueListenable: LearnerPrefs.furigana,
      builder: (context, on, _) {
        final color = on ? AppColors.ai : base.withValues(alpha: 0.35);
        return IconButton(
          tooltip: on ? tr('후리가나 숨기기') : tr('후리가나 표시'),
          onPressed: () => toggle(context),
          icon: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(border: Border.all(color: color, width: 1.2), borderRadius: BorderRadius.circular(6)),
            child: Text('ふ', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: color, decoration: on ? null : TextDecoration.lineThrough)),
          ),
        );
      },
    );
  }
}

/// 「누적 단어 포함」 버튼(회화 화면용) — 켜면 레마 밖의 앞 단계 낱말에도 노란 줄을 긋고 누르면 단어 카드(vi 체크리스트 2-6).
/// 전역 `LearnerPrefs.cumWords` 하나를 바꾼다. 기본 꺼짐.
class CumWordsToggle extends StatelessWidget {
  const CumWordsToggle({super.key});

  static const yellow = Color(0xFFF5B800);

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: LearnerPrefs.cumWords,
        builder: (context, on, _) => Tooltip(
          message: tr('앞 단계 낱말에도 노란 줄을 긋고, 누르면 단어 카드를 띄워요'),
          child: InkWell(
            key: const ValueKey('cum-words'),
            borderRadius: BorderRadius.circular(999),
            onTap: () => LearnerPrefs.setCumWords(!on),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: on ? const Color(0xFFFFF3C4) : AppColors.washi,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: on ? yellow : AppColors.line, width: on ? 1.6 : 1),
              ),
              child: Text(tr('누적 단어 포함'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: on ? AppColors.sumi : AppColors.muted)),
            ),
          ),
        ),
      );
}
