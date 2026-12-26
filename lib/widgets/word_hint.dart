import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../services/word_hints.dart';

/// 낱말 카드의 뜻 바로 아래 힌트(최대 2줄). 힌트가 없으면 자리도 만들지 않는다. 플래시카드는 뒷면에만 둔다.
class WordHint extends StatefulWidget {
  final String word;
  final String? alt;
  const WordHint(this.word, {super.key, this.alt});

  @override
  State<WordHint> createState() => _WordHintState();
}

class _WordHintState extends State<WordHint> {
  @override
  void initState() {
    super.initState();
    if (!WordHints.instance.ready) {
      WordHints.instance.ensureLoaded().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final lines = WordHints.instance.of(widget.word, alt: widget.alt);
    if (lines.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final l in lines)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(l, style: const TextStyle(fontSize: 13.5, color: AppColors.ai, height: 1.4)),
          ),
      ]),
    );
  }
}
