#!/usr/bin/env python3
"""장면 설명 번역 속 학습자 자리 「A」를 {A} 로 표시한 원고를 만든다 — data/i18n/content_tr/<코드>/scene_name.json (2026-12-26).

  python3 tools/i18n/mark_learner.py        # 여러 번 돌려도 같다. 장면 설명이나 그 번역을 고친 뒤 돌리고 pack_content.py 로 올린다.

영어 관사 A·포르투갈어 관사 A·스페인어 전치사 A 가 학습자 이름으로 바뀌지 않게 여기서 가른다.
열쇠는 「@」+원문이라 이미 깔린 앱은 이 줄을 찾지 않는다({A} 가 그대로 보일 일이 없다). 앱에서는 Dialogue.sceneShown 이 쓴다.
"""
import glob
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
L = r'A-Za-zÀ-ɏḀ-ỿА-яЁёӨөҮү'
A = re.compile(rf"(?<![{L}])([AА])(s?)(?![{L}])")
# 문장에서 관사·전치사로 쓰인 A 뒤에 오는 말
ART = {
    'en': r"(one-year|trip|phone|minute|staff|drugstore|deer|cat|maze|pilgrimage|lesson|new|company|foreign|passing|surprise|takoyaki|music|photo|small|rematch|5 a|link|game|delivery)\b",
    'pt': r'(chefe|Yuka|Misaki|Sakura|veterana|equipe|mensagem|fala 「|música|conclusão|vizinha|Rina|senhora|fantasia|«operação|サクラ|professora)',
    'es': r'(las 2|la luz)\b',
}


def mark(code, t):
    art = re.compile(r'\s+' + ART[code]) if code in ART else None

    def f(m):
        if m[2] and code != 'de': return m[0]
        if art and art.match(t, m.end()): return m[0]
        return '{A}' + m[2]
    return A.sub(f, t)


def main():
    scenes = sorted({json.loads(Path(p).read_text(encoding='utf-8')).get('scene', '') for p in glob.glob(str(ROOT / 'assets/data/dialogues/R*/*/*.json'))})
    scenes = [s for s in scenes if A.search(s) or '{' in s]
    for d in sorted((ROOT / 'data/i18n/content_tr').iterdir()):
        if not d.is_dir(): continue
        tr = json.loads((d / 'dialogues.json').read_text(encoding='utf-8'))
        out = {'@' + s: mark(d.name, tr[s]) for s in scenes if tr.get(s)}
        none = [s for s in scenes if '{A}' not in out.get('@' + s, '')]
        (d / 'scene_name.json').write_text(json.dumps(out, ensure_ascii=False, indent=0) + '\n', encoding='utf-8')
        print(f'{d.name}: {len(out)}/{len(scenes)} · 학습자 자리 없음 {len(none)}')
        if '-v' in sys.argv:
            for k, v in out.items():
                r = [m.group() for m in re.finditer(r'(?<![A-Za-zÀ-ɏ{])A(?![A-Za-zÀ-ɏ}]).{0,18}', v)]
                if r: print('   남은 A', r)


if __name__ == '__main__':
    main()
