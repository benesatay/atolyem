"""Write the icons into an app's Resources folder. Run by the Xcode target's Run Script phase."""
from pathlib import Path
import sys,shutil
ROOT=Path(__file__).resolve().parents[1]
def copy_resources(R):
 R.mkdir(parents=True,exist_ok=True)
 # Önceki paketler Python worker'ını ve lisanslarını taşıyordu; artımlı build kalıntısını kendisi silmez.
 for stale in ['python','backend','licenses']:shutil.rmtree(R/stale,ignore_errors=True)
 # Makaralar ve model kataloğu artık buluttan gelir; eski paketin filaments.json'u ve seed.json'u da kalıntıdır.
 for stale in ['dependencies.lock.json','filaments.json','seed.json']:(R/stale).unlink(missing_ok=True)
 for asset in ['AppIcon.icns','BrandMark.png']:shutil.copy2(ROOT/'Assets'/asset,R/asset)
if __name__=='__main__':copy_resources(Path(sys.argv[1]))
