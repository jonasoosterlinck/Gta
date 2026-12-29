"""Rebuild the approved GRB / LiDAR world into independent glTF chunks.
No geodata requests are made during the build. The checked-in source pieces are
the exact asset geometry approved in the visual phase."""
import sys,json,struct,zipfile,io,math,collections
from pathlib import Path
import numpy as np
ROOT=Path(__file__).resolve().parent.parent;S=ROOT/'assets/world_source';OUT=ROOT/'assets/world';OUT.mkdir(exist_ok=True)
parts=sorted(S.glob('city_source.part*'))
if parts:
 raw=b''.join(p.read_bytes() for p in parts)
else:raw=(S/'city_source.zip').read_bytes()
with zipfile.ZipFile(io.BytesIO(raw)) as z:
 z.testzip()
 for n in ('terrain_color.jpg','map.png','world.json'):(OUT/n).write_bytes(z.read(n))
 data=np.load(io.BytesIO(z.read('city_geometry.npz')))
# Approved render palette, original procedural PBR maps. Color factors use linear sRGB conversion.
M={
 'limestone':('c8c0ab','limestone',.82,0),'brick_red':('ac735c','brick',.82,0),'brick_brown':('917365','brick',.82,0),'brick_buff':('c1a28b','brick',.82,0),
 'plaster_cream':('e3dac6','plaster',.83,0),'plaster_white':('e6e1d8','plaster',.83,0),'plaster_sand':('c1b09c','plaster',.82,0),
 'roof_red':('a56551','slate',.77,0),'roof_slate':('5b6065','slate',.77,0),'roof_brown':('80665f','slate',.77,0),'roof_gray':('7f8386','slate',.78,0),
 'cobble':('c0b9a9','cobble',.80,0),'asphalt':('a29f98','asphalt',.86,0),'rail':('8f8580','ground',.89,0),
 'trim':('c6baaa','limestone',.80,0),'window_dark':('dadfe2',None,.25,.13),'window_frame':('918c7e',None,.38,.07),'shop_glass':('e3e3da',None,.24,.13),'door':('755542','wood',.66,0),
 'water':('567d88',None,.21,.15),'terrain':('ffffff','TERRAIN',.94,0),'gold':('c0a463',None,.40,.65),'bronze':('52785c',None,.40,.65)}
DETAIL={'trim','window_dark','window_frame','shop_glass','door','gold'}
COL={'terrain','asphalt','cobble','rail','water','limestone','brick_red','brick_brown','brick_buff','plaster_cream','plaster_white','plaster_sand','roof_slate','roof_red','roof_brown','roof_gray'}
def linear(h):
 a=[int(h[i:i+2],16)/255 for i in [0,2,4]]
 return [v/12.92 if v<=.04045 else ((v+.055)/1.055)**2.4 for v in a]+[1.]
class GLB:
 def __init__(self):
  self.j={'asset':{'version':'2.0','generator':'Aalst District geographic world V3'},'scene':0,'scenes':[{'nodes':[]}],'nodes':[],'meshes':[],'buffers':[{}],'bufferViews':[],'accessors':[],'materials':[],'images':[],'textures':[],'samplers':[{'magFilter':9729,'minFilter':9987,'wrapS':10497,'wrapT':10497}]}
  self.buf=bytearray();self.tex={};self.mat={}
 def acc(self,a,type_,component,target=None,limits=False):
  a=np.asarray(a);pad=(-len(self.buf))%4;self.buf.extend(b'\0'*pad);off=len(self.buf);self.buf.extend(a.tobytes());v={'buffer':0,'byteOffset':off,'byteLength':a.nbytes}
  if target:v['target']=target
  j=len(self.j['bufferViews']);self.j['bufferViews'].append(v);count=len(a);acc={'bufferView':j,'componentType':component,'count':count,'type':type_}
  if limits:acc.update(min=np.min(a,axis=0).tolist(),max=np.max(a,axis=0).tolist())
  i=len(self.j['accessors']);self.j['accessors'].append(acc);return i
 def texture(self,uri):
  if uri in self.tex:return self.tex[uri]
  i=len(self.j['images']);self.j['images'].append({'uri':uri});t=len(self.j['textures']);self.j['textures'].append({'sampler':0,'source':i});self.tex[uri]=t;return t
 def material(self,name):
  if name in self.mat:return self.mat[name]
  h,tex,r,m=M[name];p={'baseColorFactor':linear(h),'roughnessFactor':r,'metallicFactor':m};ma={'name':name,'pbrMetallicRoughness':p,'doubleSided':True}
  if name in ('window_dark','shop_glass'):
   kind='window' if name=='window_dark' else 'shop'
   p['baseColorTexture']={'index':self.texture('../materials/'+kind+'_atlas.jpg')}
   ma['emissiveTexture']={'index':self.texture('../materials/'+kind+'_emissive.jpg')}
   ma['emissiveFactor']=[.44,.36,.25]
  if tex:
   p['baseColorTexture']={'index':self.texture('terrain_color.jpg' if tex=='TERRAIN' else '../materials/'+tex+'.jpg')}
   if tex!='TERRAIN':
    ma['normalTexture']={'index':self.texture('../materials/'+tex+'_n.jpg'),'scale':.56 if tex in ('brick','limestone','cobble','slate') else .28}
  i=len(self.j['materials']);self.j['materials'].append(ma);self.mat[name]=i;return i
 def meshnode(self,name,prims):
  if not prims:return
  m=len(self.j['meshes']);self.j['meshes'].append({'name':name,'primitives':prims})
  n=len(self.j['nodes']);self.j['nodes'].append({'name':name,'mesh':m});self.j['scenes'][0]['nodes'].append(n)
 def save(self,p):
  j=self.j; j['buffers'][0]['byteLength']=len(self.buf)
  if not j['images']:
   for n in ['images','textures','samplers']:j.pop(n,None)
  jj=json.dumps(j,separators=(',',':')).encode();jj+=b' '*((-len(jj))%4);self.buf.extend(b'\0'*((-len(self.buf))%4));total=12+8+len(jj)+8+len(self.buf)
  p.write_bytes(struct.pack('<III',0x46546c67,2,total)+struct.pack('<II',len(jj),0x4e4f534a)+jj+struct.pack('<II',len(self.buf),0x004e4942)+self.buf)
groups=collections.defaultdict(list)
for k in data.files:
 if k.endswith('_v'):
  x,y,n=k[:-2].split('_',2);groups[(int(x),int(y))].append((n,k[:-2]))
for f in OUT.glob('chunk_*.glb'):f.unlink()
triangles=0
for (x,y),gr in sorted(groups.items()):
 glb=GLB();base=[];det=[];col=[]
 for name,k in gr:
  v=data[k+'_v'];f=np.asarray(data[k+'_f'],dtype=np.int32);uv=data[k+'_uv'].astype(np.float32).copy();uv[:,1]=1-uv[:,1]
  if not len(f):continue
  # Center chunk at its real local grid offset. Axis rotation has determinant +1.
  v=np.column_stack([v[:,0]-100*x,v[:,2],100*y-v[:,1]]).astype('<f4')
  # Remove degenerate faces and unused vertices. This also reduces unsupported tiny trim leftovers.
  a=v[f];cross=np.cross(a[:,1]-a[:,0],a[:,2]-a[:,0]);keep=np.linalg.norm(cross,axis=1)>1e-8;f=f[keep];cross=cross[keep]
  if not len(f):continue
  used,inv=np.unique(f.ravel(),return_inverse=True);f=inv.reshape(-1,3).astype(np.int32);v=v[used];uv=uv[used]
  if name in ('window_dark','shop_glass'):
   # UV islands correspond to individual panes; group connected indices to assign consistent atlas tile.
   parent=np.arange(len(v),dtype=np.int32)
   def find(a):
    while parent[a]!=a:
     parent[a]=parent[parent[a]];a=parent[a]
    return a
   for tri in f:
    a=find(tri[0])
    for b in tri[1:]:
     b=find(b)
     if a!=b:parent[b]=a
   root=np.array([find(i) for i in range(len(v))])
   tile=(root*37+x*13+y*7+(root//4)*5)%16
   uv=np.clip(uv,0,1)*.243+.0035
   uv[:,0]+=tile%4*.25;uv[:,1]+=tile//4*.25
  normals=np.zeros_like(v)
  for s in range(3):np.add.at(normals,f[:,s],cross)
  norm=np.linalg.norm(normals,axis=1);normals/=np.maximum(norm[:,None],1e-9);normals[norm<1e-8]=[0,1,0]
  # uint16 index for most surfaces; vertex data reused for collision mesh.
  itype=5123 if len(v)<65536 else 5125;idx=f.astype('<u2' if itype==5123 else '<u4').ravel()
  pa=glb.acc(v,'VEC3',5126,34962,True);na=glb.acc(normals.astype('<f4'),'VEC3',5126,34962);ua=glb.acc(uv.astype('<f4'),'VEC2',5126,34962);ia=glb.acc(idx,'SCALAR',itype,34963)
  prim={'attributes':{'POSITION':pa,'NORMAL':na,'TEXCOORD_0':ua},'indices':ia,'material':glb.material(name)}
  (det if name in DETAIL else base).append(prim)
  if name in COL:col.append({'attributes':{'POSITION':pa},'indices':ia})
  triangles+=len(f)
 glb.meshnode('World',base);glb.meshnode('Details',det);glb.meshnode('Collision-colonly',col)
 glb.save(OUT/f'chunk_{x:02d}_{y:02d}.glb')
print(f'GEO WORLD: {len(groups)} chunks, {triangles} render triangles, real GRB source')
