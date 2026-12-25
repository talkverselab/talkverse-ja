#!/usr/bin/env python3
"""학습 자료 뜻풀이 뽑기 — assets/data 의 한국어 뜻풀이·설명을 번역 원본 `data/i18n/content_src/<갈래>.json` 으로(vi a7b98dc 방식, 2026-12-03).

  python3 tools/i18n/extract_content.py

· 갈래 차례 = 배우는 차례(L0 문장 → 언어감각 → … → 회화). 앞 갈래에 나온 문장은 뒤 갈래에서 뺀다.
· 한글 독음(rd·read·reading)·한국 한자음(sound·hun·ko_hanja_yumeum)·도구 메모는 뽑지 않는다. 한국 한자 책(hanja/)은 한국어 화자 전용이라 뺀다.
· 항목 = {"ko": 한국어, "ja": 같은 칸의 일본어(있으면 — 번역할 때 뜻을 잡는 데 쓴다)}.
· 번역 원고 data/i18n/content_tr/<코드>/<갈래>.json {한국어: 번역} → tools/i18n/pack_content.py 가 서버 묶음으로.
"""
import glob
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / 'assets/data'
HAN = re.compile('[가-힣]')
JA = re.compile('[ぁ-んァ-ヶ一-龯]')
SKIP = {'rd', 'rd_m', 'rd_f', 'read', 'reading', 'sound', 'hun', 'ko_hanja_yumeum', '_meta', 'lemmas', 'x', 'names'}  # names = 화자 이름표(한국어·로마자) — 앱이 화면 언어에 맞춰 고른다
CTX = ('char', 'ja', 'm', 'jp', 'word', 'surface', 'text', 'phrase', 'kanji', 'expr', 'q')
AREAS = ['sentences', 'grammar', 'vocab', 'decks', 'words', 'jlpt', 'kanji', 'dialogues']


def walk(o, out, pctx=''):
    if isinstance(o, dict):
        ctx = next((o[k] for k in CTX if isinstance(o.get(k), str) and JA.search(o[k]) and not HAN.search(o[k])), '')
        for k, v in o.items():
            if k in SKIP: continue
            if isinstance(v, str):
                if HAN.search(v): out.append((v, ctx))
            else:
                walk(v, out, ctx)
    elif isinstance(o, list):
        ctx = next((v for v in o if isinstance(v, str) and JA.search(v) and not HAN.search(v)), pctx)  # [낱말, 읽기, 뜻] 꼴 · 없으면 위 칸의 일본어(한자 뜻 목록)
        for v in o:
            if isinstance(v, str):
                if HAN.search(v): out.append((v, ctx))
            else:
                walk(v, out, pctx)


def main():
    seen, dst = set(), ROOT / 'data/i18n/content_src'
    dst.mkdir(parents=True, exist_ok=True)
    ui = set(json.loads((ROOT / 'data/i18n/ui_src.json').read_text(encoding='utf-8'))['s'])
    for a in AREAS:
        files = sorted(Path(p) for p in glob.glob(str(DATA / a / '**/*.json'), recursive=True))
        out = []
        for p in files:
            walk(json.loads(p.read_text(encoding='utf-8')), out)
        rows = []
        for ko, ja in out:
            if ko in seen or ko in ui: continue
            seen.add(ko); rows.append({'ko': ko, 'ja': ja} if ja else {'ko': ko})
        (dst / f'{a}.json').write_text(json.dumps(rows, ensure_ascii=False, indent=0) + '\n', encoding='utf-8')
        print(f'{a}: {len(rows)}문장 · {sum(len(r["ko"]) for r in rows):,}글자 · 일본어 짝 {sum("ja" in r for r in rows)}')

    freq(seen | ui, dst)


def freq(seen, dst):
    """절벽 단어의 조사·조동사 뜻(freq/cliff_notes_ja.json — 낱말이 열쇠라 walk 로는 일본어 짝을 못 잡는다). 12-09 빠져 있던 것을 넣음."""
    notes = json.loads((DATA / 'freq/cliff_notes_ja.json').read_text(encoding='utf-8'))['words']
    rows, got = [], set(seen)
    for w, v in notes.items():
        ko = v.get('ko') or ''
        if not ko or ko in got or not HAN.search(ko): continue
        got.add(ko); rows.append({'ko': ko, 'ja': w})
    (dst / 'freq.json').write_text(json.dumps(rows, ensure_ascii=False, indent=0) + '\n', encoding='utf-8')
    print(f'freq: {len(rows)}문장')


if __name__ == '__main__':
    main()
