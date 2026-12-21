"""Package approved master artwork into standard macOS icon resolutions."""
from pathlib import Path
import subprocess,tempfile,shutil
root=Path(__file__).resolve().parents[1]
master=root/'Assets'/'atolyem_icon_master.png'
if not master.is_file():raise SystemExit('Missing icon master')
with tempfile.TemporaryDirectory(prefix='atolyem_icon_') as t:
 iconset=Path(t)/'AppIcon.iconset';iconset.mkdir()
 for points in [16,32,128,256,512]:
  for scale in [1,2]:
   px=points*scale;name=f'icon_{points}x{points}'+('@2x' if scale==2 else '')+'.png'
   subprocess.run(['sips','-z',str(px),str(px),str(master),'--out',str(iconset/name)],check=True,stdout=subprocess.DEVNULL)
 subprocess.run(['iconutil','-c','icns',str(iconset),'-o',str(root/'Assets/AppIcon.icns')],check=True)
subprocess.run(['sips','-z','256','256',str(master),'--out',str(root/'Assets/BrandMark.png')],check=True,stdout=subprocess.DEVNULL)
print(root/'Assets/AppIcon.icns')
