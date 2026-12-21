"""Run the test suites a change touches and stamp the tree when all of them pass.

    python3 AtolyemApp/scripts/verify.py          # suites picked from the diff against origin/main
    python3 AtolyemApp/scripts/verify.py --all    # every suite; required before merge

Suites: Mac (Atolyem test), kit (swift test, only with the kit cloned beside the repo).
On success the app and kit working tree hashes go to <git dir>/tests-green; ship.py refuses to merge without it.
"""
from pathlib import Path
import os,subprocess,sys
ROOT=Path(__file__).resolve().parents[1];REPO=ROOT.parent

def main_checkout():
    """The first worktree is the main clone; agent worktrees under .claude/worktrees/ resolve to it too."""
    out=subprocess.run(['git','worktree','list','--porcelain'],cwd=REPO,capture_output=True,text=True).stdout
    return Path(out.splitlines()[0].split(' ',1)[1]) if out else REPO

KIT=main_checkout().parent/'atolyem-kit'
XCODE_RUN=Path.home()/'.claude/scripts/xcode_run.py'
# Without the ~/.claude base (a fresh clone) xcodebuild runs directly; the base adds the test summary and environment guard.
RUN=[sys.executable,str(XCODE_RUN),'--label','Mac'] if XCODE_RUN.is_file() else ['xcodebuild','-quiet','-destination','platform=macOS']
HAS_KIT=(KIT/'Package.swift').is_file()
env=dict(os.environ);env.setdefault('DEVELOPER_DIR','/Applications/Xcode.app/Contents/Developer')
WORKSPACE=ROOT/'Atolyem.xcworkspace'

def xcode_target():
    """With the kit cloned beside the repo, a generated workspace builds against it instead of the tagged release."""
    if not HAS_KIT:return ['-project',str(ROOT/'Atolyem.xcodeproj')]
    WORKSPACE.mkdir(exist_ok=True)
    (WORKSPACE/'contents.xcworkspacedata').write_text('<?xml version="1.0" encoding="UTF-8"?>\n<Workspace version = "1.0">\n'
        '   <FileRef location = "group:Atolyem.xcodeproj"></FileRef>\n'
        f'   <FileRef location = "absolute:{KIT}"></FileRef>\n</Workspace>\n')
    return ['-workspace',str(WORKSPACE)]

SUITES={'Mac':(RUN+[*xcode_target(),'-scheme','Atolyem','test'],None)}
if HAS_KIT:SUITES['kit']=(['swift','test'],KIT)

def git(*a,cwd=REPO):return subprocess.run(['git',*a],cwd=cwd,capture_output=True,text=True).stdout

def changed(cwd):
    base=git('merge-base','HEAD','origin/main',cwd=cwd).strip() or 'HEAD'
    return set(git('diff','--name-only',base,cwd=cwd).split()+git('ls-files','--others','--exclude-standard',cwd=cwd).split())

def pick():
    paths,kit=changed(REPO),changed(KIT) if HAS_KIT else set()
    picked=set()
    if kit:picked|={'kit','Mac'}
    for p in paths:
        if p.startswith(('AtolyemApp/App/','AtolyemApp/AppTests/','AtolyemApp/Shared/','AtolyemApp/SharedTests/','AtolyemApp/Atolyem.xcodeproj/')):picked.add('Mac')
        # The bundle phase runs scripts/ on every Mac build.
        elif p.startswith('AtolyemApp/scripts/'):picked.add('Mac')
    return [s for s in SUITES if s in picked]

def tree_hash(cwd):
    """Hash of the working tree including untracked files; the real index is left alone."""
    gd=Path(git('rev-parse','--git-dir',cwd=cwd).strip());gd=gd if gd.is_absolute() else cwd/gd
    tmp=Path(os.environ.get('TMPDIR','/tmp'))/f'verify-index-{os.getpid()}'
    tmp.write_bytes((gd/'index').read_bytes())
    e=dict(os.environ,GIT_INDEX_FILE=str(tmp))
    subprocess.run(['git','add','-A'],cwd=cwd,env=e,check=True)
    h=subprocess.run(['git','write-tree'],cwd=cwd,env=e,capture_output=True,text=True,check=True).stdout.strip()
    tmp.unlink();return h

def stamp_text():return f'app {tree_hash(REPO)}\nkit {tree_hash(KIT) if HAS_KIT else "yok"}\n'

def main():
    full='--all' in sys.argv
    suites=list(SUITES) if full else pick()
    if not suites:print('verify: diff test takımına dokunmuyor (yalnız belge?) — --all ile hepsi');return 0
    before=stamp_text() if full else None  # hash the tree the suites actually ran against
    failed=[]
    if full and subprocess.run([sys.executable, str(ROOT/'scripts/test_delivery.py')], env=env).returncode:
        failed.append('teslim')
    for name in suites:
        cmd,cwd=SUITES[name]
        if cwd is None:
            if subprocess.run(cmd,env=env).returncode:failed.append(name)
            continue
        r=subprocess.run(cmd,cwd=cwd,env=env,capture_output=True,text=True)
        tail=(r.stdout+r.stderr).strip().splitlines()
        summary=next((l for l in reversed(tail) if 'Executed' in l or l.startswith('Ran ')),tail[-1] if tail else '')
        print(f'{name}: {"OK" if r.returncode==0 else "HATA"} — {summary.strip()}')
        if r.returncode:
            failed.append(name)
            for l in [l for l in tail if ': error' in l or 'FAIL' in l][:15]:print('  '+l[:220])
    stamp=Path(git('rev-parse','--git-dir').strip());stamp=(stamp if stamp.is_absolute() else REPO/stamp)/'tests-green'
    if failed:
        stamp.unlink(missing_ok=True);print('verify: kırmızı — '+', '.join(failed));return 1
    if full:
        if before!=stamp_text():
            stamp.unlink(missing_ok=True)
            print('verify: test sırasında kaynak değişti')
            return 1
        stamp.write_text(before);print('verify: hepsi yeşil, damga yazıldı')
    else:print('verify: seçilen takımlar yeşil (damga yalnız --all ile yazılır)')
    return 0

if __name__=='__main__':sys.exit(main())
