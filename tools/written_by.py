#!/usr/bin/env python3
"""편마다 글쓴이 표시(written_by) — 학습자 화면에는 안 보이는 자료 칸(uk 12-03 da7bf34e).
c = Claude 밑글 그대로 · cg = Claude 밑글 + 다른 모델이 바꿔 씀 · x = 다른 모델이 처음부터 씀 · h = 사람 · ? = 근거 없음(추측 금지).
근거: 새 초안 = para_src, 앱 회화 = 그 편을 처음 넣은 커밋 제목·본문과 data/review 의 답 파일. 목록은 ~/talkverse/train/written_by/ja.tsv (저장소 밖).

  python3 tools/written_by.py"""
import glob, json, os, subprocess
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
rows = []
def put(p, d, wb):
    if d.get('written_by') != wb:
        d['written_by'] = wb; json.dump(d, open(p, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
# 1) 새 초안
for p in sorted(glob.glob(f'{R}/data/drafts/dialogues/*/*.json')):
    d = json.load(open(p, encoding='utf-8')); eid = d['id']
    pp = f'{R}/data/drafts/para/{eid}.json'; pd = json.load(open(pp, encoding='utf-8')) if os.path.exists(pp) else {}
    wb = 'cg' if pd.get('para_src', '').startswith('gemma') else 'c'
    put(p, d, wb)
    if pd: put(pp, pd, wb)
    rows.append((eid, d['level'], len(d['turns']), wb, 'n', '새 초안'))
# 2) 앱 회화 — 처음 넣은 커밋으로
out = subprocess.run("git log --format='@%h %s' --diff-filter=A --name-only -- assets/data/dialogues", shell=True, capture_output=True, text=True, cwd=R).stdout
first = {}; cur = ''
for l in out.splitlines():
    if l.startswith('@'): cur = l[1:]
    elif l.endswith('.json'): first[os.path.basename(l)[:-5]] = cur   # 가장 오래된 것이 마지막에 덮어씀
GROK_FIRST = ('Grok 작성', 'Grok 이 처음부터', '대사 전부 Grok', '새 Grok 계정')
wrote = {os.path.basename(f).split('_grok_write')[0] for f in glob.glob(f'{R}/data/review/write/*_grok_write*')}
rew = {os.path.basename(f).split('_grok')[0] for f in glob.glob(f'{R}/data/review/*_grok*') if 'prompt' not in f}
for p in sorted(glob.glob(f'{R}/assets/data/dialogues/R*/**/*.json', recursive=True)):
    d = json.load(open(p, encoding='utf-8')); eid = d['id']; msg = first.get(eid, '')
    if any(k in msg for k in GROK_FIRST) or eid in wrote: wb, why = 'x', 'Grok 이 씀(커밋·답 파일)'
    elif eid in rew: wb, why = 'cg', 'Claude 작문 + Grok 재작성(답 파일 있음)'
    else: wb, why = '?', '재작성 답 파일 없음'
    put(p, d, wb); rows.append((eid, 'L' + d['region'][1:], len(d['turns']), wb, 'y', why))
# 3) 회화 밖 자료(파일은 건드리지 않고 목록에만)
def cnt(p, f): return f(json.load(open(f'{R}/{p}', encoding='utf-8')))
rows.append(('l0_sentences', 'L0', cnt('assets/data/sentences/ja_l0_sentences.json', lambda d: len(d) if isinstance(d, list) else sum(len(v) for v in d.values() if isinstance(v, list))), 'c', 'y', 'Grok 정지 중(11-25~) Claude 세션에서 씀'))
rows.append(('sense_course', '언어감각', '', 'c', 'y', '감각 코스는 Grok 대상 아님(11-18), Claude 세션에서 씀'))
for f in ('course', 'patterns', 'prep_n1', 'confusables'):
    rows.append((f'jlpt_{f}', '시험', '', 'c', 'y', '자체 작성(11-28~, Grok 정지 중)'))
os.makedirs(os.path.expanduser('~/talkverse/train/written_by'), exist_ok=True)
with open(os.path.expanduser('~/talkverse/train/written_by/ja.tsv'), 'w', encoding='utf-8') as f:
    f.write('id\t구간\t줄 수\twritten_by\t앱\t근거\n')
    for r in rows: f.write('\t'.join(map(str, r)) + '\n')
import collections
c = collections.Counter(r[3] for r in rows if str(r[0])[:1] in 'lr' and r[0] not in ('l0_sentences',))
print('회화', dict(c), '· 전체 줄', len(rows))
