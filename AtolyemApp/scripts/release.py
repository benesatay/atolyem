"""Install only a tested main tree through the delivery chain."""
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

from verify import ROOT, REPO, KIT, stamp_text, xcode_target

ARCHIVE = ROOT / 'work/Atolyem.xcarchive'
APP = ROOT.parents[1] / 'Atolyem.app'


def git(repo, *args):
    return subprocess.check_output(['git', *args], cwd=repo, text=True).strip()


def clean(repo, expected):
    if git(repo, 'branch', '--show-current') != expected or git(repo, 'status', '--porcelain'):
        raise SystemExit(f'{repo.name} temiz değil veya beklenen dalda değil ({expected}).')


def validate(tested):
    for repo in (REPO, KIT):
        clean(repo, 'main')
        if git(repo, 'rev-parse', 'HEAD') != git(repo, 'rev-parse', 'origin/main'):
            raise SystemExit(f'{repo.name} yerel ve uzak ana dal eşleşmiyor.')
    if stamp_text() != tested:
        raise SystemExit('Kurulum durdu. Birleşen kaynaklar test edilenlerden farklı.')


def binary_hash(app):
    subprocess.run(['codesign', '--verify', '--deep', '--strict', str(app)], check=True)
    return hashlib.sha256((app / 'Contents/MacOS/Atolyem').read_bytes()).hexdigest()


def require_team(app):
    # Ad-hoc imzalı paket kurulursa ajan köprüsü önceki imza koşulunu karşılamaz (docs/ajan-erisimi.md).
    info = subprocess.run(['codesign', '-dv', str(app)], capture_output=True, text=True).stderr
    if 'TeamIdentifier=' not in info or 'TeamIdentifier=not set' in info:
        raise SystemExit('Kurulum durdu. Paket takım imzası taşımıyor: Config/Signing.local.xcconfig eksik.')


def install(tested, restart):
    validate(tested)
    env = dict(os.environ)
    env.setdefault('DEVELOPER_DIR', '/Applications/Xcode.app/Contents/Developer')
    shutil.rmtree(ARCHIVE, ignore_errors=True)
    subprocess.run(['xcodebuild', *xcode_target(), '-scheme', 'Atolyem',
                    '-configuration', 'Release', '-archivePath', str(ARCHIVE), '-quiet', 'archive'],
                   env=env, check=True)
    built = ARCHIVE / 'Products/Applications/Atolyem.app'
    require_team(built)
    digest = binary_hash(built)
    if any((built / 'Contents/Resources' / name).exists() for name in ('python', 'backend')):
        raise SystemExit('Eski paket içeriği bulundu.')
    with tempfile.TemporaryDirectory(dir=APP.parent) as tmp:
        candidate = Path(tmp) / APP.name
        subprocess.run(['ditto', str(built), str(candidate)], check=True)
        if binary_hash(candidate) != digest:
            raise SystemExit('Kopyalanan paket farklı.')
        validate(tested)
        backup = Path(tmp) / 'previous.app'
        if APP.exists():
            APP.rename(backup)
        try:
            candidate.rename(APP)
            print(restart())
            if binary_hash(APP) != digest:
                raise SystemExit('Kurulu paket doğrulanamadı.')
        except BaseException:
            if APP.exists():
                APP.rename(candidate)
            if backup.exists():
                backup.rename(APP)
            raise
    return digest


if __name__ == '__main__':
    raise SystemExit('Doğrudan kurulum kapalı. ship.py merge veya bekleyen teslim için ship.py resume kullanın.')
