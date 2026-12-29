"""CC0 MakeHuman anatomically shaped base mesh, simplified skin weights and original clothing/gait.
Source mesh and original skin weights: MakeHuman community, CC0.
The exported character has full clothing; helper and joint meshes aren't exported."""
import json,io,zipfile,math,struct,collections,sys
from pathlib import Path
import numpy as np
ROOT=Path(__file__).resolve().parent.parent;S=ROOT/'assets/people_source';OUT=ROOT/'assets/people';OUT.mkdir(exist_ok=True)
parts=sorted(S.glob('makehuman_cc0.part*'))
raw=b''.join(p.read_bytes() for p in parts) if parts else (S/'makehuman_cc0.zip').read_bytes()
with zipfile.ZipFile(io.BytesIO(raw)) as z:
 z.testzip()
 lines=z.read('base.obj').decode().splitlines();weights=json.loads(z.read('default_weights.mhw'))['weights']
vs=[];vt=[];fs=collections.defaultdict(list);grp=''
for l in lines:
 a=l.split()
 if not a:continue
 if a[0]=='v':vs.append([float(c) for c in a[1:4]])
 elif a[0]=='vt':vt.append([float(c) for c in a[1:3]])
 elif a[0]=='g':grp=a[1]
 elif a[0]=='f':fs[grp].append([(int(c.split('/')[0])-1,int(c.split('/')[1])-1 if len(c.split('/'))>1 and c.split('/')[1] else 0) for c in a[1:]])
sex=sys.argv[1] if len(sys.argv)>1 else 'male'
variant=int(sys.argv[2]) if len(sys.argv)>2 else 0
vs=np.array(vs);vt=np.array(vt)
# Genuine CC0 MakeHuman male/female adult shape morph, including matching anatomical joint helpers.
target=S/(sex+'.target')
if target.exists():
 for line in target.read_text().splitlines():
  a=line.split()
  if len(a)==4 and a[0].isdigit():vs[int(a[0])]+=np.array([float(c) for c in a[1:]])
# Distinct original adult builds; localized morph of torso, jaw and nose, matching joint helpers.
if variant:
 rng=np.random.default_rng(430+variant+(sex=="female")*300)
 scale_x=float(rng.uniform(.91,1.10));scale_z=float(rng.uniform(.88,1.12))
 yy=vs[:,1];head=yy>np.percentile(yy,89)
 vs[:,0]*=np.where(head,1.+(variant%3-1)*.045,scale_x)
 vs[:,2]*=np.where(head,1.+(variant%2)*.035,scale_z)
bodyids=sorted(set(v for f in fs['body'] for v,t in f));base=vs[bodyids,1].min();scale=1.80/(vs[bodyids,1].max()-base)
V=vs*[-scale,scale,-scale];V[:,1]-=base*scale
def jpos(g):return V[list(set(v for f in fs[g] for v,t in f))].mean(0)
names=['Root','Pelvis','Waist','Chest','Neck','Head'];parents=[-1,0,1,2,3,4];J=[np.zeros(3),jpos('joint-pelvis'),jpos('joint-spine-4'),jpos('joint-spine-1'),jpos('joint-neck'),jpos('joint-head')]
for side in ('l','r'):
 cap='L' if side=='l' else 'R'
 names += [cap+'Thigh',cap+'Calf',cap+'Foot',cap+'UpperArm',cap+'ForeArm',cap+'Hand']
 n=len(J);parents += [1,n,n+1,3,n+3,n+4]
 J += [jpos('joint-'+side+'-'+p) for p in ['upper-leg','knee','ankle','shoulder','elbow','hand']]
J=np.array(J);id_={n:i for i,n in enumerate(names)}
def simpl(n):
 side='L' if n.endswith('.L') else 'R' if n.endswith('.R') else ''
 if n.startswith('upperleg'):return side+'Thigh'
 if n.startswith('lowerleg'):return side+'Calf'
 if n.startswith(('foot','toe')):return side+'Foot'
 if n.startswith('upperarm'):return side+'UpperArm'
 if n.startswith('lowerarm'):return side+'ForeArm'
 if n.startswith(('wrist','metacarpal','finger')):return side+'Hand'
 if n.startswith(('neck',)):return 'Neck'
 if n.startswith(('head','jaw','eye','levator','oculi','orbicularis','oris','risorius','temporalis','tongue')):return 'Head'
 if n.startswith(('clavicle','shoulder','breast')):return 'Chest'
 if n.startswith('spine'):
  return 'Chest' if n in ('spine03','spine04','spine05') else 'Waist'
 return 'Pelvis'
W=np.zeros((len(V),len(J)),np.float32)
for name,rows in weights.items():
 i=id_[simpl(name)]
 for v,w in rows:
  if v<len(V):W[v,i]+=w
W[W.sum(1)<1e-8,1]=1
# Genuine CC0 MakeHuman fitted garment proxy mappings + transfer of skeletal weights.
proxy_dir=S/'pc_proxies'
outfit=(['male_casualsuit01','male_casualsuit02','male_casualsuit03'] if sex=='male' else ['female_casualsuit01','female_casualsuit02','female_sportsuit01'])[variant%3]
shoe=['shoes01','shoes02','shoes03'][variant%3]
hair_proxy=(['short01','short02','afro01'] if sex=='male' else ['bob02','ponytail01','afro01'])[variant%3]
proxy_on=(proxy_dir/(outfit+'.mhclo')).exists()
hidden=set()
def proxy_load(name):
 mapping=[];scales=[1.,1.,1.];state=''
 for line in (proxy_dir/(name+'.mhclo')).read_text().splitlines():
  a=line.split()
  if not a or a[0].startswith('#'):continue
  if a[0] in ('x_scale','y_scale','z_scale'):
   axis='xyz'.index(a[0][0]);scales[axis]=abs(vs[int(a[1]),axis]-vs[int(a[2]),axis])/float(a[3])
  elif a[0]=='verts':state='verts'
  elif a[0]=='delete_verts':state='delete'
  elif state=='verts' and a[0].lstrip('-').isdigit():
   if len(a)==1:mapping.append(([int(a[0])]*3,[1.,0.,0.],[0.,0.,0.]))
   elif len(a)==9:mapping.append(([int(i) for i in a[:3]],[float(i) for i in a[3:6]],[float(i) for i in a[6:9]]))
  elif state=='delete':
   i=0
   while i<len(a):
    if i+2<len(a) and a[i+1]=='-':hidden.update(range(int(a[i]),int(a[i+2])+1));i+=3
    else:hidden.add(int(a[i]));i+=1
 verts=[];uv=[];faces=[]
 for line in (proxy_dir/(name+'.obj')).read_text().splitlines():
  a=line.split()
  if not a:continue
  if a[0]=='v':verts.append([float(c) for c in a[1:4]])
  elif a[0]=='vt':uv.append([float(c) for c in a[1:3]])
  elif a[0]=='f':faces.append([(int(c.split('/')[0])-1,int(c.split('/')[1])-1) for c in a[1:]])
 if len(mapping)!=len(verts):raise ValueError((name,len(mapping),len(verts)))
 pos=[];weights=[]
 for inds,w,off in mapping:
  q=np.dot(w,vs[inds])+np.array(off)*np.array(scales)
  pos.append(q*[-scale,scale,-scale]-np.array([0,base*scale,0]))
  ww=np.maximum(np.dot(w,W[inds]),0);weights.append(ww/max(ww.sum(),1e-8))
 return np.array(pos),np.array(uv),faces,np.array(weights)
proxies={}
if proxy_on:
 for name in (outfit,shoe):proxies[name]=proxy_load(name)
 if (proxy_dir/(hair_proxy+'.mhclo')).exists():
  preserved=hidden.copy();proxies[hair_proxy]=proxy_load(hair_proxy);hidden.clear();hidden.update(preserved)

# Classical surface normals on original anatomical mesh.
tri=[]
for f in fs['body']:
 ids=[i for i,t in f]
 for i in range(1,len(ids)-1):tri.append([ids[0],ids[i],ids[i+1]])
tri=np.array(tri);a=V[tri];nc=np.cross(a[:,1]-a[:,0],a[:,2]-a[:,0]);N=np.zeros_like(V)
for i in range(3):np.add.at(N,tri[:,i],nc)
N/=np.maximum(np.linalg.norm(N,axis=1)[:,None],1e-10)
# Full garments. Classify by authored garment boundaries and joint weights, not exposed body.
def cat(p,w):
 x,y,z=p
 y*=1.78/1.80
 if y<.035:return 'Sole'
 if y<.135:return 'Shoes'
 if y>1.505:
  # scalp hairline follows head; keep forehead/face visible.
  if y>1.718 or (y>1.635 and z>-.008 and abs(x)<.12):return 'Hair'
  return 'Skin'
 if w[id_['LHand']]+w[id_['RHand']]>.72 and abs(x)>.31:return 'Skin'
 if y<.91 and abs(x)<.30:return 'Trousers'
 return 'Jacket'
vs2=V.copy()
for i in bodyids:
 k=cat(V[i],W[i]);off={'Skin':.0,'Hair':.011,'Shoes':.025,'Sole':.020,'Trousers':.021,'Jacket':.027,'Collar':.025}[k];vs2[i]+=N[i]*off
 x,y,z=V[i]
 # A jacket has room around the chest and waist; cloth bridges surface grooves.
 if k=='Jacket' and abs(x)<.19 and .98<y<1.42 and z<-.035:
  blend=max(0,1-(abs(y-1.22)/.23)**2)*max(0,1-(abs(x)/.19)**2)
  vs2[i,2]-=.016*blend*max(0,1-abs(x)/.10)
 if k in ('Jacket','Trousers'):
  # Fine seam/cloth fold relief at joints, never the shape of skin.
  fold=.0035*math.sin(y*63+z*18+x*12)*(.45+.55*math.exp(-((y-.53)/.22)**2))
  vs2[i]+=N[i]*fold
 if k=='Hair':
  vs2[i]+=N[i]*(.005+.004*math.sin(x*110+z*45)*math.sin(y*50))
 if k in ('Shoes','Sole'):
  # Rounded toe box and outsole instead of individual toes.
  if z<-.045:
   vs2[i,2]=min(vs2[i,2],-.158-.035*max(0,1-abs(x-np.sign(x)*.13)/.13))
   if y>.022:vs2[i,1]=max(vs2[i,1],.065+.015*(1-abs(x-np.sign(x)*.13)/.13))
  vs2[i,1]=max(.006,vs2[i,1])

# Mesh indexed by original vertex/UV/material. Body UVs use repeated fine weave mapping.
batches={}
def addface(group,f):
 pts=np.array([V[i] for i,t in f]);ww=np.mean([W[i] for i,t in f],axis=0);p=pts.mean(0)
 if group=='body':
  mat=cat(p,ww)
  if proxy_on:
   if any(i in hidden for i,t in f):return
   mat='Skin' if hair_proxy in proxies else ('Hair' if mat=='Hair' else 'Skin')
  elif mat in ('Shoes','Sole'):return
 else:
  # Sclera and iris share the real eye sphere geometry.
  cen=jpos(group);q=p-cen
  mat='Iris' if q[2]<-.0085 and math.hypot(q[0],q[1])<.009 else 'EyeWhite'
 batch=batches.setdefault(mat,{'v':[],'n':[],'uv':[],'joint':[],'w':[],'f':[],'idx':{}})
 ii=[]
 for i,t in f:
  key=(i,t)
  if key not in batch['idx']:
   nn=len(batch['v']);batch['idx'][key]=nn;batch['v'].append((V[i] if proxy_on and mat=='Skin' else vs2[i]) if group=='body' else V[i]);n=N[i] if group=='body' else V[i]-jpos(group);n=n/max(np.linalg.norm(n),1e-8);batch['n'].append(n)
   u=vt[t] if t<len(vt) else [0,0]
   # varied fabric weave uses repeated UV, not a generic skin color over naked body.
   batch['uv'].append([u[0]*12,1-u[1]*12] if mat in ('Jacket','Trousers','Shoes','Hair','Collar') else [u[0],1-u[1]])
   w=W[i].copy()
   if group!='body':w[:]=0;w[id_['Head']]=1
   top=np.argsort(w)[-4:][::-1];val=w[top];val=val/max(val.sum(),1e-8);batch['joint'].append(top);batch['w'].append(val)
  ii.append(batch['idx'][key])
 for i in range(1,len(ii)-1):batch['f'].append([ii[0],ii[i],ii[i+1]])
for group in ('body','helper-l-eye','helper-r-eye'):
 for f in fs[group]:addface(group,f)
if proxy_on:
 for name,(pv,pu,pfaces,pw) in proxies.items():
  faces=[]
  for face in pfaces:
   for j in range(1,len(face)-1):faces.append([face[0],face[j],face[j+1]])
  fi=np.array([[a[0] for a in f] for f in faces]);pp=pv[fi]
  nc=np.cross(pp[:,1]-pp[:,0],pp[:,2]-pp[:,0]);nn=np.zeros_like(pv)
  for j in range(3):np.add.at(nn,fi[:,j],nc)
  nn/=np.maximum(np.linalg.norm(nn,axis=1)[:,None],1e-9)
  batch={'v':[],'n':[],'uv':[],'joint':[],'w':[],'f':[],'idx':{}}
  for face in faces:
   ff=[]
   for ix,it in face:
    key=(ix,it)
    if key not in batch['idx']:
     batch['idx'][key]=len(batch['v']);batch['v'].append(pv[ix]);batch['n'].append(nn[ix]);u=pu[it];batch['uv'].append([u[0],1-u[1]])
     ww=pw[ix];top=np.argsort(ww)[-4:][::-1];val=ww[top];val=val/max(val.sum(),1e-8);batch['joint'].append(top);batch['w'].append(val)
    ff.append(batch['idx'][key])
   batch['f'].append(ff)
  batches['Proxy_'+name]=batch

# Stitched panel strips hug the actual clothed body surface, use interpolated skin weights.
# This produces a visible placket, hem, pockets and cuffs without fixed-world accessories.
frontids=np.array([i for i in bodyids if V[i,2]<-.035 and abs(V[i,0])<.24 and .88<V[i,1]<1.50 and cat(V[i],W[i]) in ('Jacket','Collar')])
def frontpoint(x,y,offset):
 dd=(vs2[frontids,0]-x)**2+(vs2[frontids,1]-y)**2
 ix=frontids[np.argsort(dd)[:6]]
 val=1/np.maximum(np.sqrt(np.sort(dd)[:6]),.004);val/=val.sum()
 z=np.dot(val,vs2[ix,2])-offset
 weight=np.dot(val,W[ix]);top=np.argsort(weight)[-4:][::-1];wv=weight[top];wv/=max(wv.sum(),1e-8)
 return [x,y,z],[0,0,-1],top,wv
def panel(mat,x0,x1,y0,y1,offset=.003,rows=10,cols=3):
 b=batches.setdefault(mat,{'v':[],'n':[],'uv':[],'joint':[],'w':[],'f':[],'idx':{}})
 start=len(b['v'])
 for yy in np.linspace(y0,y1,rows):
  for xx in np.linspace(x0,x1,cols):
   v,n,j,w=frontpoint(xx,yy,offset);b['v'].append(v);b['n'].append(n);b['uv'].append([xx*9,yy*9]);b['joint'].append(j);b['w'].append(w)
 for a in range(rows-1):
  for c in range(cols-1):
   f=start+a*cols+c;b['f'] += [[f,f+cols,f+1],[f+1,f+cols,f+cols+1]]
# Original rounded sneakers, modeled as cross-sections around anatomical feet.
def sneaker(side):
 j=id_[side+'Foot'];center=J[j];sign=np.sign(center[0])
 # longitudinal sections along the foot axis, from heel to rounded toe
 sections=[(.082,.026,.078),(.065,.057,.118),(.018,.064,.148),(-.045,.066,.123),(-.113,.069,.081),(-.168,.052,.054),(-.189,.012,.038)]
 for name in ('Shoes','Sole'):
  b=batches.setdefault(name,{'v':[],'n':[],'uv':[],'joint':[],'w':[],'f':[],'idx':{}})
  start=len(b['v']);segments=16
  for iz,(z,w,h) in enumerate(sections):
   for k in range(segments):
    t=2*math.pi*k/segments;xx=center[0]+math.cos(t)*(w+(.004 if name=='Sole' else 0.0))
    if name=='Shoes': yy=.029+(h-.029)*(.5+.5*math.sin(t))
    else: yy=.006+.027*(.5+.5*math.sin(t))
    zz=center[2]+z
    b['v'].append([xx,yy,zz]);nn=np.array([math.cos(t),math.sin(t),.55 if iz==0 else -.55 if iz==len(sections)-1 else 0]);b['n'].append(nn/np.linalg.norm(nn));b['uv'].append([k/segments,iz/len(sections)]);b['joint'].append([j,0,0,0]);b['w'].append([1.,0.,0.,0.])
  for iz in range(len(sections)-1):
   for k in range(segments):
    a=start+iz*segments+k;c=start+iz*segments+(k+1)%segments;d=a+segments;e=c+segments;b['f'] += [[a,c,d],[c,e,d]]
  for end in (0,len(sections)-1):
   q=start+end*segments
   for k in range(1,segments-1):b['f'].append([q,q+k,q+k+1])
if not proxy_on:
 for side in ('L','R'):sneaker(side)
 panel('Collar',-.020,.020,.94,1.475,.006,24,3)
 panel('Zip',-.004,.004,.96,1.465,.010,24,2)
 for sign in [-1,1]:
  x=sign*.101
  panel('Pocket',x-.041,x+.041,1.015,1.115,.005,7,5)
  panel('Collar',x-.043,x+.043,1.105,1.116,.010,2,7)
 panel('Collar',-.153,.153,.934,.957,.007,3,14)
 
# glTF skin with identity rest orientations, anatomically placed joints, and original foot-plant IK gait.
buf=bytearray();views=[];access=[]
def acc(a,typ,component=5126,target=None,limits=False):
 a=np.asarray(a);buf.extend(b'\0'*((-len(buf))%4));off=len(buf);buf.extend(a.tobytes());v={'buffer':0,'byteOffset':off,'byteLength':a.nbytes}
 if target:v['target']=target
 i=len(views);views.append(v);a0={'bufferView':i,'componentType':component,'count':len(a),'type':typ}
 if limits:a0.update(min=np.min(a,axis=0).tolist() if a.ndim>1 else [float(a.min())],max=np.max(a,axis=0).tolist() if a.ndim>1 else [float(a.max())])
 access.append(a0);return len(access)-1
def srgb(h):
 a=[int(h[i:i+2],16)/255 for i in [0,2,4]];return [x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4 for x in a]+[1.]
colors={'Jacket':'293644','Trousers':'35404c','Shoes':'454644','Sole':'d2c8b7','Collar':'29323c','Zip':'9b9b93','Pocket':'384858','Hair':'443526','Skin':'ffffff','EyeWhite':'e0dfd7','Iris':'394c48'}
mats=[];prims=[];tris=0
texture_names=['fabric','fabric_n','denim','denim_n',f'skin_{sex}_{variant}','hair','skin_n']
proxy_tex={}
for name in proxies:
 for tag in ('_col','_nor','_ao'):
  n=name+tag
  if (ROOT/'assets/materials'/(n+'.jpg')).exists() or (ROOT/'assets/materials'/(n+'.png')).exists():
   proxy_tex[n]=len(texture_names);texture_names.append(n)
for name,b in batches.items():
 v=np.asarray(b['v'],dtype='<f4');n=np.asarray(b['n'],dtype='<f4');uv=np.asarray(b['uv'],dtype='<f4');ji=np.asarray(b['joint'],dtype='<u2');w=np.asarray(b['w'],dtype='<f4');f=np.asarray(b['f'],dtype='<u2').ravel()
 mat={'name':name,'pbrMetallicRoughness':{'baseColorFactor':srgb(colors.get(name,'ffffff')),'roughnessFactor':.64 if name=='Skin' else .83,'metallicFactor':0},'doubleSided':True}
 if name.startswith('Proxy_'):
  stem=name.removeprefix('Proxy_')
  mat['pbrMetallicRoughness']['baseColorTexture']={'index':proxy_tex[stem+'_col']}
  if stem==hair_proxy:mat['alphaMode']='MASK';mat['alphaCutoff']=.36;mat['pbrMetallicRoughness']['roughnessFactor']=.70
  if stem+'_nor' in proxy_tex:mat['normalTexture']={'index':proxy_tex[stem+'_nor'],'scale':.68}
  if stem+'_ao' in proxy_tex:mat['occlusionTexture']={'index':proxy_tex[stem+'_ao'],'strength':.55}
 elif name in ('Jacket','Collar','Pocket'):mat['pbrMetallicRoughness']['baseColorTexture']={'index':0};mat['normalTexture']={'index':1,'scale':.28}
 elif name=='Trousers':mat['pbrMetallicRoughness']['baseColorTexture']={'index':2};mat['normalTexture']={'index':3,'scale':.30}
 elif name=='Skin':mat['pbrMetallicRoughness']['baseColorTexture']={'index':4};mat['normalTexture']={'index':6,'scale':.20};mat['pbrMetallicRoughness']['roughnessFactor']=.61
 elif name=='Hair':mat['pbrMetallicRoughness']['baseColorTexture']={'index':5};mat['pbrMetallicRoughness']['roughnessFactor']=.72
 elif name in ('Shoes','Sole'):mat['pbrMetallicRoughness']['roughnessFactor']=.78
 if name in ('EyeWhite','Iris'):mat['pbrMetallicRoughness']['roughnessFactor']=.28
 mid=len(mats);mats.append(mat)
 prims.append({'attributes':{'POSITION':acc(v,'VEC3',5126,34962,True),'NORMAL':acc(n,'VEC3',5126,34962),'TEXCOORD_0':acc(uv,'VEC2',5126,34962),'JOINTS_0':acc(ji,'VEC4',5123,34962),'WEIGHTS_0':acc(w,'VEC4',5126,34962)},'indices':acc(f,'SCALAR',5123,34963),'material':mid});tris+=len(f)//3
nodes=[]
for i,n in enumerate(names):
 t=J[i] if parents[i]<0 else J[i]-J[parents[i]]
 entry={'name':n,'translation':t.tolist()};child=[k for k,y in enumerate(parents) if y==i]
 if child:entry['children']=child
 nodes.append(entry)
nodes.append({'name':'ClothedHuman','mesh':0,'skin':0})
ib=[]
for p in J:
 mat=np.eye(4);mat[:3,3]=-p;ib.append(mat.T.flatten())
ibacc=acc(np.asarray(ib,dtype='<f4'),'MAT4')
# quaternion tools, xyzw
def norm(a):return a/max(np.linalg.norm(a),1e-9)
def qmul(a,b):
 x,y,z,w=a;X,Y,Z,W=b
 return np.array([w*X+x*W+y*Z-z*Y,w*Y-x*Z+y*W+z*X,w*Z+x*Y-y*X+z*W,w*W-x*X-y*Y-z*Z])
def qi(q):return np.array([-q[0],-q[1],-q[2],q[3]])
def qrot(axis,r):
 axis=norm(np.array(axis,dtype=float));return np.r_[axis*math.sin(r/2),math.cos(r/2)]
def align(a,b):
 a=norm(a);b=norm(b);d=np.dot(a,b)
 if d<-.999:return qrot([0,1,0] if abs(a[1])<.9 else [1,0,0],math.pi)
 return norm(np.r_[np.cross(a,b),1+d])
def qvec(q,v):return qmul(qmul(q,np.r_[v,0]),qi(q))[:3]
I=np.array([0.,0.,0.,1.])
animations=[]
for clip,length,step,stance,amp in [('Idle',2.4,.0,.63,0.),('Walk',1.08,.365,.63,1.),('Run',.76,.49,.48,1.0),('Phone',3.4,0.,.63,0.),('Talk',2.8,0.,.63,0.),('Sit',3.0,0.,.63,0.),('Pedal',1.0,0.,.63,0.),('Jump',.85,0.,.63,0.)]:
 frames=65;ts=np.linspace(0,length,frames,dtype='<f4');ti=acc(ts,'SCALAR',limits=True);local={n:[] for n in names};hips=[]
 for it,t in enumerate(ts):
  c=t/length;ss=math.sin(2*math.pi*c);cc=math.cos(2*math.pi*c)
  running=clip=='Run';idle=clip not in ('Walk','Run');seated=clip in ('Sit','Pedal')
  bob=(-.003 if idle else (-.033 if running else -.013)) + (.006 if idle else .022 if not running else .045)*(1-math.cos(4*math.pi*c))/2
  hip_t=J[1]-J[0]+np.array([.011*ss*(not idle),bob,0]);
  if seated:hip_t[1]-=.43 if clip=='Sit' else .17
  hips.append(hip_t)
  global_q=[I.copy() for n in names];global_q[1]=qmul(qrot([0,1,0],.045*ss*amp),qrot([0,0,1],.015*cc*amp));global_q[2]=qrot([1,0,0],.02 if not running else -.13);global_q[3]=qmul(qrot([0,1,0],-.067*ss*amp),qrot([1,0,0],-.008 if idle else -.025 if not running else -.14));global_q[4]=qrot([0,0,1],.012*ss);global_q[5]=qrot([0,1,0],.022*ss)
  # Compute world centers after torso motion using actual skin rest skeletal offsets.
  world=[J[0].copy(),hip_t.copy()]
  for k in range(2,len(J)):
   pa=parents[k];world.append(world[pa]+qvec(global_q[pa],J[k]-J[pa]))
  for si,side in enumerate(('L','R')):
   th,ca,ft,ua,fa,ha=[id_[side+n] for n in ('Thigh','Calf','Foot','UpperArm','ForeArm','Hand')]
   phase=(c+si*.5)%1;sign=np.sign(J[th,0]);L1=np.linalg.norm(J[ca]-J[th]);L2=np.linalg.norm(J[ft]-J[ca]);hip=world[th]
   if idle:zz=(-.015 if si==0 else .015);lift=0.;pitch=0.
   elif phase<stance:
    q=phase/stance;zz=-step+2*step*q;lift=0.;pitch=.17*(1-q)-.26*max(0,(q-.75)/.25)
   else:
    q=(phase-stance)/(1-stance);ease=q*q*(3-2*q);zz=step-2*step*ease;lift=(.22 if running else .084)*math.sin(math.pi*q);pitch=-.19*math.sin(math.pi*q)+.17*q
   ankle=np.array([J[ft,0]*1.02,J[ft,1]+lift+.008,zz+J[ft,2]])
   if clip=='Sit':ankle=np.array([sign*.125,J[ft,1]+.01,-.40])
   if clip=='Pedal':ankle=np.array([sign*.14,.38+.155*math.sin(2*math.pi*phase),-.05+.17*math.cos(2*math.pi*phase)])
   if clip=='Jump':ankle[1]+=.14*math.sin(math.pi*c);ankle[2]-=.08*math.sin(math.pi*c)
   delta=ankle-hip;dist=np.clip(np.linalg.norm(delta),abs(L1-L2)+.002,L1+L2-.002);direction=norm(delta);ankle=hip+direction*dist;l=(L1*L1-L2*L2+dist*dist)/(2*dist);height=math.sqrt(max(0,L1*L1-l*l));forward=np.array([0,0,-1.]);bend=norm(forward-direction*np.dot(forward,direction));knee=hip+direction*l+bend*height
   global_q[th]=align(J[ca]-J[th],knee-hip);global_q[ca]=align(J[ft]-J[ca],ankle-knee);global_q[ft]=qrot([1,0,0],pitch)
   # relaxed swing, opposed to the leg; shoulders lower from MakeHuman A-pose.
   L3=np.linalg.norm(J[fa]-J[ua]);L4=np.linalg.norm(J[ha]-J[fa]);shoulder=world[ua]
   armz=(.135 if not running else .22)*math.cos(2*math.pi*(phase-.05))*amp
   ve=np.array([np.sign(J[ua,0])*.043,-math.sqrt(max(.0001,L3*L3-.043**2-armz**2)),armz])
   vf=np.array([np.sign(J[ua,0])*.010,-.065 if running else -L4*.985,-L4*.92 if running else -L4*.15])
   if clip=='Phone' and si==1:
    ve=np.array([np.sign(J[ua,0])*.055,-L3*.77,-L3*.62]);vf=np.array([-np.sign(J[ua,0])*.07,L4*.94,-L4*.28]);global_q[5]=qrot([0,1,0],.08)
   elif clip=='Talk':
    ve=np.array([np.sign(J[ua,0])*.08,-L3*.84,-L3*.52]);vf=np.array([np.sign(J[ua,0])*.08,-L4*.20,-L4*(.8+.12*ss)])
   elif clip=='Sit':
    ve=np.array([np.sign(J[ua,0])*.045,-L3*.96,-L3*.10]);vf=np.array([0,-L4*.50,-L4*.86])
   elif clip=='Pedal':
    ve=np.array([np.sign(J[ua,0])*.05,-L3*.57,-L3*.82]);vf=np.array([0,-L4*.33,-L4*.94])
   elif clip=='Jump':
    ve=np.array([np.sign(J[ua,0])*.12,-L3*.75,-L3*.45]);vf=np.array([0,-L4*.32,-L4*.91])
   global_q[ua]=align(J[fa]-J[ua],ve);global_q[fa]=align(J[ha]-J[fa],norm(vf)*L4);global_q[ha]=global_q[fa]
  for k,n in enumerate(names):
   q=global_q[k] if parents[k]<0 else qmul(qi(global_q[parents[k]]),global_q[k]);q=norm(q)
   if local[n] and np.dot(local[n][-1],q)<0:q=-q
   local[n].append(q)
 # exactly seamless endpoint. For Idle, positions breathe. Walk and Run no root motion; game translates skeleton.
 anim={'name':clip,'samplers':[],'channels':[]}
 for k,n in enumerate(names):
  ar=np.asarray(local[n],dtype='<f4');ar[-1]=ar[0];o=acc(ar,'VEC4');sam=len(anim['samplers']);anim['samplers'].append({'input':ti,'output':o,'interpolation':'LINEAR'});anim['channels'].append({'sampler':sam,'target':{'node':k,'path':'rotation'}})
 hp=np.asarray(hips,dtype='<f4');hp[-1]=hp[0];o=acc(hp,'VEC3');sam=len(anim['samplers']);anim['samplers'].append({'input':ti,'output':o,'interpolation':'LINEAR'});anim['channels'].append({'sampler':sam,'target':{'node':1,'path':'translation'}})
 animations.append(anim)
j={'asset':{'version':'2.0','generator':'Aalst District original garment and gait / MakeHuman CC0 mesh and weights'},'scene':0,'scenes':[{'nodes':[0,len(names)]}],'nodes':nodes,'meshes':[{'name':'DressedCharacter','primitives':prims}],'skins':[{'name':'HumanRig','inverseBindMatrices':ibacc,'skeleton':0,'joints':list(range(len(names)))}],'animations':animations,'materials':mats,'textures':[{'source':i,'sampler':0} for i in range(len(texture_names))],'images':[{'uri':'../materials/'+n+('.png' if (ROOT/'assets/materials'/(n+'.png')).exists() else '.jpg')} for n in texture_names],'samplers':[{'magFilter':9729,'minFilter':9987,'wrapS':10497,'wrapT':10497}],'buffers':[{'byteLength':len(buf)}],'bufferViews':views,'accessors':access}
jj=json.dumps(j,separators=(',',':')).encode();jj+=b' '*((-len(jj))%4);buf.extend(b'\0'*((-len(buf))%4))
(OUT/((('citizen' if sex=='male' else 'citizen_female')+('_'+str(variant) if variant else ''))+'.glb')).write_bytes(struct.pack('<III',0x46546c67,2,12+8+len(jj)+8+len(buf))+struct.pack('<II',len(jj),0x4e4f534a)+jj+struct.pack('<II',len(buf),0x004e4942)+buf)
print('CITIZEN',tris,'triangles',len(names),'bones',len(animations),'in-place animations')

