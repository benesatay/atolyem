"""Branch numbering and the delivery chain of an Atölyem change, app and kit together.

    python3 AtolyemApp/scripts/ship.py start [--kit]   # next feature/A-<n> worktree (+ kit branch)
    python3 AtolyemApp/scripts/ship.py pr              # push + PR in every repo the branch exists in
    python3 AtolyemApp/scripts/ship.py merge           # stamp check, merge both PRs, pull main, release, reopen

    python3 AtolyemApp/scripts/ship.py resume          # retry interrupted delivery from main

merge refuses unless verify.py --all stamped this exact app and kit tree; a change that only touches .md needs no
stamp and leaves the installed app alone. Whether the fixed scenario was verified is still the agent's call.
"""
from pathlib import Path
import json,os,re,subprocess,sys,time
ROOT=Path(__file__).resolve().parents[1];REPO=ROOT.parent;KIT=(ROOT/'../../atolyem-kit').resolve()
PR_SHIP=Path.home()/'.claude/scripts/pr_ship.py'
RESOLVED=ROOT/'Atolyem.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved'
sys.dont_write_bytecode=True;sys.path.insert(0,str(Path(__file__).parent))

def run(a,cwd=REPO,check=True):
    r=subprocess.run(a,cwd=cwd,capture_output=True,text=True)
    if check and r.returncode:sys.exit(f'HATA: {" ".join(map(str,a[:4]))}…: {(r.stderr or r.stdout).strip()[-400:]}')
    return r.stdout.strip()

def has_kit():return (KIT/'.git').exists()

def main_checkout():return Path(run(['git','worktree','list','--porcelain']).splitlines()[0].split(' ',1)[1])
def branch(cwd):return run(['git','branch','--show-current'],cwd)

def next_number():
    seen=[]
    for repo in (REPO,KIT) if has_kit() else (REPO,):
        run(['git','fetch','--prune','--quiet'],repo)
        seen+=run(['git','branch','-a','--format=%(refname:short)'],repo).splitlines()
        seen+=[p['headRefName'] for p in json.loads(run(['gh','pr','list','--state','all','--limit','200','--json','headRefName'],repo) or '[]')]
    return max([int(n) for s in seen for n in re.findall(r'A-(\d+)',s)] or [0])+1

def start():
    n=next_number();name=f'feature/A-{n}';main=main_checkout();path=main/'.claude/worktrees'/f'A-{n}'
    run(['git','worktree','add','-q',str(path),'-b',name,'origin/main'],main)
    print(f'{name}: worktree {path}')
    if '--kit' in sys.argv:
        if branch(KIT)!='main' or run(['git','status','--porcelain'],KIT):sys.exit(f'HATA: kit main değil ya da kirli ({branch(KIT)}); kit branch açılmadı')
        run(['git','switch','-q','-c',name,'origin/main'],KIT);print(f'{name}: kit {KIT}')

def repos():
    b=branch(REPO)
    if not b.startswith('feature/A-'):sys.exit(f'HATA: uygulama {b} üzerinde; feature/A-<n> gerekir')
    return b,[KIT,REPO] if has_kit() and branch(KIT)==b else [REPO]

def md_only(repos_):
    names=[n for r in repos_ for n in run(['git','diff','--name-only','origin/main...HEAD'],r).splitlines()]
    return bool(names) and all(n.endswith('.md') for n in names)

def pinned_kit():
    pins=json.loads(RESOLVED.read_text())['pins']
    return next(p['state']['revision'] for p in pins if p['identity']=='atolyem-kit')

def require_kit_pin():
    # Temiz klon kiti etiketten derler; etiket bu kit değişikliğini taşımazsa uygulama eski kitle derlenir.
    if pinned_kit()!=run(['git','rev-parse','HEAD'],KIT):
        sys.exit('Kit değişikliği etiketlenmedi: kit dalının son commit\'ine sürüm etiketi verip Package.resolved güncellenmeli (docs/build-ve-teslim.md).')

def deliver(repo,merge=False):
    if PR_SHIP.is_file():return run([sys.executable,str(PR_SHIP),'--repo',str(repo)]+(['--merge'] if merge else []))
    # Without the ~/.claude base git and gh run directly; the base's PR text check and merge gates are absent here.
    b=branch(repo)
    if merge:return run(['gh','pr','merge',b,'--merge'],repo)
    run(['git','push','-u','origin','HEAD'],repo)
    if json.loads(run(['gh','pr','list','--head',b,'--state','open','--json','number'],repo) or '[]'):
        return run(['gh','pr','view',b,'--json','url','--jq','.url'],repo)
    return run(['gh','pr','create','--base','main','--head',b,'--fill'],repo)

def pr():
    _,rs=repos()
    for r in rs:print(deliver(r))

def gui_pids(binary):
    # The agent bridge runs the same binary with --agent-bridge; only the argument-less process is the app.
    rows=(l.strip().split(None,1) for l in run(['ps','-axo','pid=,command=']).splitlines())
    return {int(r[0]) for r in rows if len(r)==2 and r[1]==binary}

def restart():
    # Quit by path, not bundle id: every DerivedData build registers local.atolyem.mac and the id can resolve to one that isn't running.
    app=main_checkout().parent/'Atolyem.app';binary=str(app/'Contents/MacOS/Atolyem')
    old=gui_pids(binary)
    if old:
        subprocess.run(['osascript','-e',f'tell application "{app}" to quit'],capture_output=True)
        for _ in range(30):
            if not gui_pids(binary)&old:break
            time.sleep(1)
        else:sys.exit(f'HATA: Atölyem kapanmadı (pid {sorted(old)}); kurulu paket yeni ama açık uygulama eski')
    subprocess.run(['open',str(app)],check=True)
    for _ in range(15):
        if gui_pids(binary)-old:return 'kapatılıp açıldı' if old else 'açıldı'
        time.sleep(1)
    sys.exit('HATA: Atölyem açılmadı; başka bir kopyası (Xcode build) açıksa yeni paket ona devredip kapanır')

def marker(main):
    return Path(run(['git','rev-parse','--absolute-git-dir'],main))/'delivery-pending'


def finish(main, retested=False):
    from release import install, clean
    pending=marker(main)
    if not pending.exists():sys.exit('Bekleyen kurulum yok.')
    for repo in (main,main.parent/'atolyem-kit'):
        clean(repo,'main')
        run(['git','pull','--ff-only','origin','main'],repo)
    if REPO != main:
        print(run([sys.executable,'AtolyemApp/scripts/ship.py','resume'],main))
        return
    tested=pending.read_text()
    if retested:
        from verify import stamp_text
        stamp=pending.with_name('tests-green')
        if stamp.is_file() and stamp.stat().st_mtime_ns > pending.stat().st_mtime_ns and stamp.read_text()==stamp_text():
            tested=stamp.read_text()
    digest=install(tested,restart)
    receipt=pending.with_name('delivery-installed.json')
    receipt.write_text(json.dumps(dict(commit=run(['git','rev-parse','HEAD']),tested=tested,sha256=digest)))
    pending.unlink()
    print('Kurulu paket ve çalışan uygulama doğrulandı.',digest)


def merge():
    from release import clean
    from verify import stamp_text
    if not has_kit():sys.exit('Merge ve kurulum kit yanında klonluyken yapılır (docs/build-ve-teslim.md).')
    b,rs=repos();docs=md_only(rs)
    if KIT in rs:require_kit_pin()
    main=main_checkout()
    kit_main=main.parent/'atolyem-kit'
    if KIT.resolve()!=kit_main.resolve():sys.exit('Test ve kurulum için aynı kit kullanılmalı.')
    clean(REPO,b)
    clean(main,b if main==REPO else 'main')
    clean(KIT,b if KIT in rs else 'main')
    pending=marker(main)
    if not docs:
        stamp=Path(run(['git','rev-parse','--absolute-git-dir']))/'tests-green'
        tested=stamp_text()
        if not stamp.exists() or stamp.read_text()!=tested:
            sys.exit('Tam test damgası eksik veya eski.')
        if pending.exists():
            if pending.read_text()!=tested:sys.exit('Önceki kurulum bekliyor. Ana dalda tam test ve resume gerekli.')
        else:
            with pending.open('x') as f:f.write(tested)
    for r in rs:print(deliver(r,merge=True))
    for repo in rs:
        if repo in (main,KIT):run(['git','switch','main'],repo)
    if docs:
        run(['git','pull','--ff-only'],main)
        if KIT in rs:run(['git','pull','--ff-only'],KIT)
    else:finish(main)
    if REPO!=main:run(['git','worktree','remove',str(REPO)],main)


if __name__=='__main__':
    cmd=sys.argv[1] if len(sys.argv)>1 else ''
    {'start':start,'pr':pr,'merge':merge,'resume':lambda:finish(main_checkout(),retested=True)}.get(cmd,lambda:sys.exit(__doc__))()
