"""Shared surveyed coordinate system and original mesh writer."""
from pathlib import Path
import json,gzip,math,collections
import numpy as np
from scipy.ndimage import map_coordinates,gaussian_filter
from shapely.geometry import shape,Polygon,LineString,Point,box
from shapely.geometry.polygon import orient
from shapely.ops import transform
from shapely import constrained_delaunay_triangles,make_valid
ROOT=Path(__file__).resolve().parents[1]; S=ROOT/'assets/pc_source'; O=ROOT/'assets/world'
ns={'__file__':str(ROOT/'tools/build_world.py')}; exec((ROOT/'tools/build_world.py').read_text().split('groups=collections.defaultdict(list)')[0],ns)
GLB,M,data=ns['GLB'],ns['M'],ns['data']; grid=np.zeros((401,401),np.float32)
for k in data.files:
 if k.endswith('_terrain_v'):
  a=data[k];grid[np.rint(a[:,1]/2.5).astype(int),np.rint(a[:,0]/2.5).astype(int)]=a[:,2]
grid=gaussian_filter(grid,1.3)
def elev(x,y):
 cx=np.clip(x,0,1000);cy=np.clip(y,0,1000);h=float(map_coordinates(grid,[[cy/2.5],[cx/2.5]],order=1,mode='nearest')[0]);k=min(math.hypot(x-cx,y-cy)/700,.55);return h*(1-k)+5.5*k
def local(x,y):return (x-126440,y-180500)
def xyz(x,y,z=None):return [round(float(x-400),3),round(float(elev(x,y) if z is None else z),3),round(float(450-y),3)]
def features(layer,v11=True):
 p=S/((('v11_' if v11 else '')+layer)+'.json.gz');raw=p.read_bytes() if p.exists() else b''.join(q.read_bytes() for q in sorted(S.glob(p.name+'.part*')))
 for f in json.loads(gzip.decompress(raw))['features']:
  if f['geometry']:
   g=transform(lambda x,y,z=None:(np.asarray(x)-126440,np.asarray(y)-180500),shape(f['geometry']))
   if not g.is_valid:g=make_valid(g)
   yield f,g
def polys(g):
 if g.is_empty:return
 if g.geom_type=='Polygon':yield g
 elif hasattr(g,'geoms'):
  for p in g.geoms:yield from polys(p)
def lines(g):
 if g.is_empty:return
 if g.geom_type=='LineString':yield g
 elif hasattr(g,'geoms'):
  for p in g.geoms:yield from lines(p)
class Mesh:
 def __init__(self):self.mesh=collections.defaultdict(lambda:[[],[],[]]);self.tris=0
 def tri(self,mat,a,b,c,detail=False,collision=False,uv=None):
  v,f,u=self.mesh[mat,detail,collision];i=len(v);v.extend([a,b,c]);f.append([i,i+1,i+2]);u.extend(uv or [(float(p[0])/3,float(p[1])/3) for p in [a,b,c]])
 def quad(self,mat,a,b,c,d,detail=False,collision=False,uv=None):
  uv=uv or [(0,0),(math.dist(a,b)/2,0),(math.dist(a,b)/2,math.dist(b,c)/2),(0,math.dist(b,c)/2)]
  self.tri(mat,a,b,c,detail,collision,uv[:3]);self.tri(mat,a,c,d,detail,collision,[uv[0],uv[2],uv[3]])
 def surface(self,mat,g,height,collision=False,detail=False):
  for p in polys(g):
   if p.area<.02:continue
   for t in constrained_delaunay_triangles(p).geoms:
    a,b,c=list(orient(t,1).exterior.coords)[:3]
    self.tri(mat,*(tuple(q)+(height(*q),) for q in [a,b,c]),detail,collision)
 def surface_grid(self,mat,g,height,collision=False,cell=12):
  if g.is_empty:return
  a,b,c,d=g.bounds
  for x in range(math.floor(a/cell),math.ceil(c/cell)):
   for y in range(math.floor(b/cell),math.ceil(d/cell)):
    hit=g.intersection(box(x*cell,y*cell,(x+1)*cell,(y+1)*cell))
    self.surface(mat,hit,height,collision)
 def save(self,path):
  glb=GLB(); base=[];det=[];col=[]
  for (mat,detail,collision),(v,f,u) in self.mesh.items():
   v=np.asarray(v,np.float32);f=np.asarray(f,np.int32);uv=np.asarray(u,np.float32)
   v=np.column_stack([v[:,0]-400,v[:,2],450-v[:,1]]).astype('<f4');a=v[f];cross=np.cross(a[:,1]-a[:,0],a[:,2]-a[:,0]);keep=np.linalg.norm(cross,axis=1)>1e-8;f=f[keep];cross=cross[keep]
   if not len(f):continue
   no=np.zeros_like(v)
   for i in range(3):np.add.at(no,f[:,i],cross)
   no/=np.maximum(np.linalg.norm(no,axis=1)[:,None],1e-8)
   ct=5123 if len(v)<65536 else 5125;idx=f.astype('<u2' if ct==5123 else '<u4').ravel()
   pa=glb.acc(v,'VEC3',5126,34962,True);na=glb.acc(no.astype('<f4'),'VEC3',5126,34962);ua=glb.acc(uv.astype('<f4'),'VEC2',5126,34962);ia=glb.acc(idx,'SCALAR',ct,34963)
   prim={'attributes':{'POSITION':pa,'NORMAL':na,'TEXCOORD_0':ua},'indices':ia,'material':glb.material(mat)};(det if detail else base).append(prim)
   if collision:col.append({'attributes':{'POSITION':pa},'indices':ia})
   self.tris+=len(f)
  glb.meshnode('World',base);glb.meshnode('Details',det);glb.meshnode('Collision-colonly',col);glb.save(path)
