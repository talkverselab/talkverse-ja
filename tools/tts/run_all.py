#!/usr/bin/env python3
"""전편 회화 음성 생성 진행기(M6 에서 길게 돈다). 묶음마다: 작업 파일 → PC 생성 → 받아 오기 → 받아쓰기 검사·재생성(두 번까지) → mp4·R2·D1.
  <venv>/bin/python tools/tts/run_all.py <작업폴더> [묶음 크기=12]     끝난 편은 <작업폴더>/done.txt 에 적히고 다시 돌리면 건너뛴다.
PC 쪽은 작업 스케줄러 'TTS job 2060'(run_job.sh)이 돈다 — 참고 음성 2060, 문장 3090. 중간에 멈춰도 있는 파일은 건너뛰고 이어서 한다.
TTS_ENGINE=vox = 문장도 2060 VoxCPM2(참고 음성 복제)로 — 3090 안 씀(12-10 uk 「2060 차례」, en b5f184f 와 같음). 기본은 MOSS(3090).
TTS_EPS=<파일> = 그 파일에 적힌 편만(한 줄에 하나). TTS_PCDIR=ja/ = PC 출력을 out/ja/<편>/ 에(편 id 가 다른 언어와 겹쳐 남의 결과를 건너뛰지 않게).
TTS_TRIES=2 = 미달 조각 재생성 2차까지.
TTS_HOST=gx10 = GB10 에서 MOSS 로 만든다(12-11 uk, english d6f84d3 방식) — 작업 폴더 TTS_HOSTDIR(참고 음성은 그 안 out/ref), 가용 메모리 TTS_MINFREE GB 밑이면 기다림. 받아쓰기 검사·묶기·올림은 M6 그대로."""
import os, subprocess, sys, time
import ttslib as L
PC = 'Administrator@100.127.143.37'; HERE = os.path.dirname(os.path.abspath(__file__))
work = sys.argv[1]; N = int(sys.argv[2]) if len(sys.argv) > 2 else 12
os.makedirs(f'{work}/job', exist_ok=True); os.makedirs(f'{work}/wav', exist_ok=True)
log = lambda *a: print(time.strftime('%H:%M:%S'), *a, flush=True)
ENGINE = os.environ.get('TTS_ENGINE', 'moss')
JOBS = 'vox_jobs.json' if ENGINE == 'vox' else 'moss_jobs.json'
PCD = os.environ.get('TTS_PCDIR', '')
ROUNDS = int(os.environ.get('TTS_TRIES', '3'))


def sh(*a, check=True, **k):
    return subprocess.run(a, check=check, capture_output=True, text=True, **k)


HOST = os.environ.get('TTS_HOST')                          # 'gx10' = GB10 에서 만든다
HDIR = os.environ.get('TTS_HOSTDIR', '~/tts/job/ja_moss')   # GB10 작업 폴더(일본어 전용)
MINFREE = int(os.environ.get('TTS_MINFREE', '40'))          # GB10 가용 메모리(GB) — MOSS bf16 약 33GB, TaxQA 와 함께 쓰는 기계


def host_run():
    """GB10 에서 moss_batch.py 를 뒤로 돌리고 DONE 이 생길 때까지 기다린다(ssh 가 끊겨도 작업은 이어진다)."""
    while True:
        r = sh('ssh', HOST, "free -g | awk '/^(Mem|메모리):/{print $7}'", check=False).stdout.strip()
        if r.isdigit() and int(r) >= MINFREE:
            break
        log('GB10 가용', r or '?', 'GB — 기다림'); time.sleep(300)
    sh('scp', '-q', f'{work}/job/{JOBS}', f'{HOST}:{HDIR}/{JOBS}')
    sh('ssh', HOST, f"cd {HDIR} && rm -f DONE && (HF_HOME=~/tts/hf HF_HUB_OFFLINE=1 MOSS_BF16=1 nohup ~/tts/moss/bin/python ~/tts/moss_batch.py {JOBS} >> job.log 2>&1; echo $? > DONE) > /dev/null 2>&1 &")
    time.sleep(30)
    while sh('ssh', HOST, f'test -f {HDIR}/DONE', check=False).returncode:
        time.sleep(30)
    rc = sh('ssh', HOST, f'cat {HDIR}/DONE', check=False).stdout.strip()
    if rc != '0':
        log('GB10 생성 실패 rc', rc, '— 로그', f'{HOST}:{HDIR}/job.log'); sys.exit(4)


def pc_run():
    """작업 스케줄러를 돌리고 JOB_END 까지 기다린다."""
    if HOST:
        return host_run()
    while 'Ready' not in sh('ssh', PC, "(Get-ScheduledTask -TaskName 'TTS job 2060').State", check=False).stdout:
        time.sleep(30)                     # 앞선 작업(참고 음성 등)이 끝날 때까지
    other = 'moss_jobs.json' if ENGINE == 'vox' else 'vox_jobs.json'
    sh('ssh', PC, f"Remove-Item D:\\tts_test\\job\\{other} -ErrorAction SilentlyContinue", check=False)   # 다른 엔진 작업 파일이 같이 돌지 않게
    if ENGINE == 'vox' and os.path.exists(f'{work}/job/moss_jobs.json'):   # 같은 목록(out·text·reference)을 VoxCPM2 가 읽는다 — language 칸은 무시됨
        os.replace(f'{work}/job/moss_jobs.json', f'{work}/job/vox_jobs.json')
    sh('scp', '-q', f'{work}/job/{JOBS}', f'{PC}:D:/tts_test/job/{JOBS}')
    sh('ssh', PC, "Start-ScheduledTask -TaskName 'TTS job 2060'")
    time.sleep(20)
    while True:
        r = sh('ssh', PC, "(Get-ScheduledTask -TaskName 'TTS job 2060').State", check=False).stdout
        if 'Ready' in r:
            return
        time.sleep(30)


def fetch(path):
    os.makedirs(os.path.dirname(f'{work}/wav/{path}'), exist_ok=True)
    sh('scp', '-q', '-r', f'{HOST}:{HDIR}/out/{PCD}{path}' if HOST else f'{PC}:D:/tts_test/job/out/{PCD}{path}', os.path.dirname(f'{work}/wav/{path}') + '/', check=False)


done = set(open(f'{work}/done.txt').read().split()) if os.path.exists(f'{work}/done.txt') else set()
only = os.environ.get('TTS_ONLY', '')   # 편 이름 앞부분으로 거르기(예: TTS_ONLY=l0_)
ids = [e for e in sorted(L.EP) if e not in done and e.startswith(only)]
if os.environ.get('TTS_EPS'):
    keep = set(open(os.environ['TTS_EPS']).read().split())
    ids = [e for e in ids if e in keep]
log('남은 편', len(ids))
for i in range(0, len(ids), N):
    if os.path.exists(f'{work}/STOP'):
        log('STOP — 묶음 경계에서 멈춤'); break
    eps = ids[i:i + N]
    sh(sys.executable, f'{HERE}/make_jobs.py', f'{work}/job', *eps); pc_run()
    for ep in eps:
        fetch(ep)
    for rnd in range(ROUNDS):
        r = sh(sys.executable, f'{HERE}/qa.py', f'{work}/wav', *eps, '--jobs', f'{work}/job/moss_jobs.json'); log(r.stdout.strip())
        if ' 재생성 0' in r.stdout:
            break
        pc_run()
        for ep in eps:
            fetch(f'retake/{ep}')
    # 마지막(3회째) 재생성본도 검사·반영한 뒤 묶는다 — 빠지면 받아만 두고 예전 판을 올린다(uk 11-24). --jobs 없이 = 재생성 요청 없음
    r = sh(sys.executable, f'{HERE}/qa.py', f'{work}/wav', *eps); log('마지막 검사', r.stdout.strip())
    for ep in eps:
        r = sh(sys.executable, f'{HERE}/pack.py', f'{work}/wav', ep, '--upload', check=False)
        if r.returncode:
            log('실패', ep, (r.stderr or r.stdout)[-300:]); continue
        log(r.stdout.strip()); open(f'{work}/done.txt', 'a').write(ep + '\n')
log('끝')
