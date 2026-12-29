"""Outer-city street furniture: surveyed generic GRB poles + approximate street-light placements.
No claim that generic mapped poles are lamp posts; model light spacing on measured roadway edges.
"""
from pathlib import Path
import numpy as np, json,gzip,zipfile,io,math
from shapely.geometry import shape, Point,box
from shapely.ops import transform
from shapely.strtree import STRtree
from scipy.ndimage import map_coordinates,gaussian_filter
R=Path(__file__).resolve().parents[1];S=R/'assets/pc_source';P=R/'assets/world/world.json'
w=json.loads(P.read_text())
def fs(layer):
 p=S/(layer+'.json.gz');b=p.read_bytes() if p.exists() else b''.join(q.read_bytes() for q in sorted(S.glob(layer+'.json.gz.part*')))
 return json.loads(gzip.decompress(b))['features']
def geo(f):
 return transform(lambda x,y,z=None:(np.asarray(x)-126440,np.asarray(y)-180500),shape(f['geometry']))
raw=b''.join(p.read_bytes() for p in sorted((R/'assets/world_source').glob('city_source.part*')))
z=zipfile.ZipFile(io.BytesIO(raw));d=np.load(io.BytesIO(z.read('city_geometry.npz')))
grid=np.zeros((401,401),np.float32)
for k in d.files:
 if k.endswith('_terrain_v'):
  a=d[k];grid[np.rint(a[:,1]/2.5).astype(int),np.rint(a[:,0]/2.5).astype(int)]=a[:,2]
grid=gaussian_filter(grid,1.3)
def elev(x,y):
 cx=np.clip(x,0,1000);cy=np.clip(y,0,1000);h=float(map_coordinates(grid,[[cy/2.5],[cx/2.5]],order=1,mode='nearest')[0]);k=min(math.hypot(x-cx,y-cy)/700,.55);return h*(1-k)+5.5*k
def xyz(x,y):return [round(x-400,3),round(elev(x,y)+.135,3),round(450-y,3)]
ring=box(-499,-499,1499,1499).difference(box(-1,-1,1001,1001))
roads=[geo(f) for f in fs('WBN') if f['geometry']];rt=STRtree(roads)
buildings=[geo(f) for f in fs('GBG') if f['geometry']];bt=STRtree(buildings)
props=[]
for f in fs('WPI'):
 if not f['geometry'] or f['geometry']['type']!='Point':continue
 p=geo(f)
 if not ring.contains(p) or len(bt.query(p.buffer(.3),predicate='intersects')):continue
 if f['properties'].get('LBLTYPE')=='paal':props.append(xyz(p.x,p.y))
lamps=[];cells=set()
for f in fs('Wegsegment'):
 if not f['geometry'] or f['properties'].get('STATUS')!=4:continue
 if any(c in str(f['properties'].get('LBLMORF','')) for c in ('fiets','wandel','autosnel')):continue
 l=geo(f)
 if l.geom_type!='LineString' or l.length<25:continue
 for m in np.arange(12,l.length-5,26):
  p=l.interpolate(m);q=l.interpolate(min(l.length,m+.8));dx=q.x-p.x;dy=q.y-p.y;n=max(.001,math.hypot(dx,dy))
  for off in [4.5,-4.5,3.8,-3.8,3.2,-3.2,2.7,-2.7]:
   pt=Point(p.x-dy/n*off,p.y+dx/n*off)
   if not ring.contains(pt) or len(bt.query(pt.buffer(.5),predicate='intersects')):continue
   cand=rt.query(pt,predicate='intersects')
   if not len(cand):continue
   if min(roads[int(j)].boundary.distance(pt) for j in cand)>1.30:continue
   key=(round(pt.x/12),round(pt.y/12))
   if key in cells:continue
   cells.add(key);lamps.append(xyz(pt.x,pt.y));break
w['pc_props']=props
# Keep original lamps; new lights separate and explicit provenance.
w['pc_lamps']=lamps
w['pc_extension']['generic_measured_poles']=len(props);w['pc_extension']['modeled_lamp_positions']=len(lamps)
P.write_text(json.dumps(w,ensure_ascii=False,separators=(',',':')))
rp=P.with_name('pc_report.json');r=json.loads(rp.read_text());r.update(w['pc_extension']);rp.write_text(json.dumps(r,indent=2))
print('PC DECOR',len(props),'mapped generic poles,',len(lamps),'modeled light positions')
