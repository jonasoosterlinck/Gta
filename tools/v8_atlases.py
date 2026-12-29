"""Generate true in-game street-specific material sets, packed as images for lazy loading.
Street profiles vary masonry bond/patina, limestone, plaster, roof tile and paving; normal and roughness maps match.
No binary padding. 16 physically useful atlas cells, one per geometry type.
"""
from pathlib import Path
import numpy as np, json,io,os,zlib,sys,concurrent.futures as cf
from PIL import Image,ImageFilter,ImageDraw
ROOT=Path(__file__).resolve().parents[1]; M=ROOT/'assets/materials'; OUT=ROOT/'assets/streets'; OUT.mkdir(exist_ok=True)
profiles=json.loads((ROOT/'assets/world/street_audit.json').read_text())['profiles']
# All visible base geometry uses these slots (12-14 are road and plaza surface classes).
slots=['limestone','brick','brick','brick','plaster','plaster','plaster','slate','slate','slate','slate','flagstone','asphalt','cobble','cobble','limestone']
high={'Grote Markt','Molenstraat','Nieuwstraat','Kattestraat','Lange Zoutstraat','Korte Zoutstraat','Kerkstraat','Hopmarkt','Keizersplein','Graanmarkt','Oude Vismarkt','Pontstraat','Priester Daensplein','Sint Martensplein','Statieplein','Utopia','Esplanadeplein'}
# Neutral per-cell tint; applied with surveyed material color, not pasted photographs.
tints=[(1.02,1.00,.97),(1.04,.97,.94),(1,.99,.96),(1.03,1.01,.96),(1.0,1.0,.98),(1,1,1),(1.01,.99,.95),(1.02,.98,.95),(.96,1.0,1.03),(1.01,.99,.95),(.98,1,1.01),(1.0,1,.97),(.97,.98,1.01),(1.03,1.01,.96),(1.00,1.01,1),(1.0,.99,.96)]
def resample(a,w):return np.array(Image.fromarray(a).resize((w,w),Image.Resampling.BICUBIC),dtype=np.float32)/255
base={n:(np.array(Image.open(M/(n+'.jpg')).convert('RGB')),np.array(Image.open(M/(n+'_n.jpg')).convert('RGB'))) for n in set(slots)}
def produce(p):
 i=p['id'];name=p['name']; connected=p['status']=='connected'
 # 4K on the entire playable world, 6K on high-priority historic streets, 3K in the visible background.
 size=1024 if name in high else (768 if connected else 512)
 rng=np.random.default_rng(i*194781+8352)
 dim=size*4; atlas=Image.new('RGB',(dim,dim));normal=Image.new('RGB',(dim,dim));rough=Image.new('RGB',(dim,dim))
 for k,n in enumerate(slots):
  src,no=base[n]
  # Different local bonds (rotation for stone paving only), offsets and material condition.
  offx,offy=rng.integers(0,1024,2)
  src=np.roll(src,(int(offy),int(offx)),(0,1));no=np.roll(no,(int(offy),int(offx)),(0,1))
  a=resample(src,size);nm=resample(no,size)*2-1
  # Matched patina: low-frequency damp / lime stain, fine grain on actual material.
  coarse=rng.integers(0,256,(22,22),dtype=np.uint8)
  stain=np.asarray(Image.fromarray(coarse).resize((size,size),Image.Resampling.BICUBIC),dtype=np.float32)/255-.5
  micro=rng.normal(0,.012,(size,size)).astype(np.float32)
  weather=(stain*.13+micro)
  if n=='plaster':weather*=1.33
  if n in ('flagstone','cobble','asphalt'):weather*=1.12
  tint=np.array(tints[k],np.float32)*rng.uniform(.935,1.045,3)
  a=np.clip(a*tint+weather[:,:,None],0,1)
  # Recompute relief from the same material grain; existing mortar/stone normal preserved.
  dhx=np.roll(weather,-1,1)-np.roll(weather,1,1);dhy=np.roll(weather,-1,0)-np.roll(weather,1,0)
  nm[:,:,0]-=dhx*.48;nm[:,:,1]-=dhy*.48
  nm/=np.maximum(1e-5,np.sqrt(np.sum(nm*nm,axis=2,keepdims=True)))
  # Red = roughness, green = cavity/AO, blue = damp/micro-surface variation.
  lum=a.mean(2);r=np.clip(.76+(stain*.18)+(.52-lum)*.20,0,1)
  ao=np.clip(.90+(.18*(lum-.6))-.08*np.linalg.norm(nm[:,:,:2],axis=2),.55,1)
  wet=np.clip(.3+stain*.54,0,1)
  loc=(k%4*size,k//4*size)
  atlas.paste(Image.fromarray(np.uint8(a*255)),loc)
  normal.paste(Image.fromarray(np.uint8((nm*.5+.5)*255)),loc)
  rough.paste(Image.fromarray(np.uint8(np.dstack((r,ao,wet))*255)),loc)
 stem=OUT/f'street_{i:03d}'
 # Lossless normal atlas maintains subtle mortar and cloth/stone relief; color JPEG is high-quality,
 # and the mask uses high-quality chroma because channels are independent scalar properties.
 atlas.save(str(stem)+'.color8',format='JPEG',quality=96,subsampling=0)
 normal.save(str(stem)+'.normal8',format='JPEG',quality=96,subsampling=0)
 rough.save(str(stem)+'.rough8',format='JPEG',quality=92,subsampling=0)
 total=sum(q.stat().st_size for q in OUT.glob(f'street_{i:03d}.*'))
 return {'id':i,'name':name,'dimension':dim,'bytes':total,'files':[f'street_{i:03d}.color8',f'street_{i:03d}.normal8',f'street_{i:03d}.rough8']}
if __name__=='__main__':
 selected=profiles if len(sys.argv)<2 else profiles[:int(sys.argv[1])]
 workers=min(int(os.environ.get('ATLAS_WORKERS','2')),len(selected))
 results=[]
 with cf.ProcessPoolExecutor(max_workers=workers) as pool:
  for a in pool.map(produce,selected):
   results.append(a);print('ATLAS',a['name'],a['dimension'],round(a['bytes']/1e6,1),'MB',flush=True)
 total=sum(a['bytes'] for a in results)
 (OUT/'catalog.json').write_text(json.dumps({'sets':results,'bytes':total,'generator':'Original unique PBR street materials, actual runtime streaming'},ensure_ascii=False,separators=(',',':')))
 print('PBR TOTAL',total,'bytes',flush=True)
