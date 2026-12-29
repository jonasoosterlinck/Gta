"""Fit original decorative facade accents to surveyed wall planes at identified landmarks."""
from pathlib import Path
import numpy as np,json,zipfile,io,math,collections
from scipy.spatial import cKDTree
ROOT=Path(__file__).resolve().parents[1];S=ROOT/'assets/world_source';W=ROOT/'assets/world'
m=json.loads((S/'city_manifest.json').read_text()); audits=json.loads((W/'street_audit.json').read_text()); 
z=zipfile.ZipFile(io.BytesIO(b''.join(p.read_bytes() for p in sorted(S.glob('city_source.part*')))))
data=np.load(io.BytesIO(z.read('city_geometry.npz')))
centers=np.array([b['center'] for b in m['buildings']]);tree=cKDTree(centers); roads=[]
for s in m['streets']:
 for a,b in zip(s['points'][:-1],s['points'][1:]):roads.extend(np.linspace(a,b,max(2,int(np.linalg.norm(np.array(a)-b)/2)+1)))
rt=cKDTree(roads);rs=np.asarray(roads)
target={int(h['oid']):h for h in audits['heritage']}
walls=collections.defaultdict(list)
for k in data.files:
 if not k.endswith('_f') or k[:-2].split('_',2)[2] not in ('limestone','brick_red','brick_brown','brick_buff','plaster_cream','plaster_white','plaster_sand'):continue
 a=data[k[:-2]+'_v'][data[k]]; cross=np.cross(a[:,1]-a[:,0],a[:,2]-a[:,0]);lc=np.linalg.norm(cross,axis=1);keep=(lc>.20)&(np.abs(cross[:,2])<lc*.17)
 a=a[keep];_,ix=tree.query(a.mean(1)[:,:2])
 for q,i in zip(a,ix):
  oid=int(m['buildings'][i]['oid'])
  if oid not in target:continue
  # The wall triangles are vertically oriented; choose the widest projected segment.
  a0,b0=max([(q[t,:2],q[u,:2]) for t,u in [(0,1),(1,2),(2,0)]],key=lambda t:np.linalg.norm(t[1]-t[0]));length=np.linalg.norm(b0-a0)
  if length<.45 or q[:,2].max()-q[:,2].min()<2.5:continue
  u=(b0-a0)/length
  if u[0]<-.001 or (abs(u[0])<.001 and u[1]<0):u=-u
  n=np.array([-u[1],u[0]]); t=float(np.dot((a0+b0)*.5,n));a1=math.atan2(u[1],u[0])
  walls[oid].append((u,n,t,np.dot(a0,u),np.dot(b0,u),q[:,2].min(),q[:,2].max()))
output=[]
for oid,entries in walls.items():
 groups=collections.defaultdict(list)
 for u,n,t,lo,hi,z0,z1 in entries:groups[(round(math.atan2(u[1],u[0])/.12),round(t/.5))].append((u,n,t,min(lo,hi),max(lo,hi),z0,z1))
 choices=[]
 for key,g in groups.items():
  if len(g)<3:continue
  u,n=g[0][:2];t=np.median([a[2] for a in g]);lo=min(a[3] for a in g);hi=max(a[4] for a in g);width=hi-lo
  if width<3 or width>70:continue
  center=u*(lo+hi)*.5+n*t;base=np.quantile([a[5] for a in g],.15);top=np.quantile([a[6] for a in g],.65);height=top-base
  if height<3 or height>25:continue
  distance,ind=rt.query(center);out=rs[ind]-center
  if np.dot(out,n)<0:n=-n
  # Projected centroid should be on exterior side; reject odd internal wall groups.
  tocenter=np.array(target[oid]['center'])-center
  if np.dot(n,tocenter)>1.3:continue
  score=min(width,32)*2.5-distance*1.35
  choices.append((score,center,n,width,base,height))
 if not choices:continue
 score,center,n,width,base,height=max(choices,key=lambda a:a[0])
 # Fit decorations to same wall plane, not a fictional building location.
 e=target[oid].copy();e.update({'wall':[round(float(center[0]-400),3),round(float(base+.14),3),round(float(450-center[1]),3)],'normal':[float(n[0]),0.,float(-n[1])],'width':round(float(width),2),'height':round(float(height),2)})
 output.append(e);print(e['name'],e['wall'],e['width'],e['height'])
(W/'heritage_facades.json').write_text(json.dumps(output,ensure_ascii=False))
