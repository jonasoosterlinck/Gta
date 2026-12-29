"""Optional smaller mobile QA build. Same world geometry/material slots, max 1536px atlas files.
Run only after the complete 1.22GB version is exported and verified."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from PIL import Image
import json,os
root=Path(__file__).resolve().parents[1]/'assets/streets'
cat=json.loads((root/'catalog.json').read_text())
def shrink(name):
 p=root/name
 with Image.open(p) as im:
  im=im.convert('RGB')
  if im.width>1536:im=im.resize((1536,1536),Image.Resampling.LANCZOS)
  tmp=p.with_suffix(p.suffix+'.tmp')
  im.save(tmp,format='JPEG',quality=72,subsampling=0,optimize=True)
  os.replace(tmp,p)
 return p.stat().st_size
names=[f for s in cat['sets'] for f in s['files']]
with ThreadPoolExecutor(max_workers=4) as pool:sizes=dict(zip(names,pool.map(shrink,names)))
for s in cat['sets']:
 s['bytes']=sum(sizes[n] for n in s['files'])
 s['dimension']=min(1536,s['dimension'])
cat['bytes']=sum(sizes.values());cat['variant']='compact';cat['generator']+=' | V9 QA compact atlas'
(root/'catalog.json').write_text(json.dumps(cat,separators=(',',':')))
print('COMPACT',len(sizes),'maps',cat['bytes'],'bytes, 1536px max')
assert len(sizes)==309 and cat['bytes']<200_000_000
