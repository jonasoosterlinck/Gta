"""Original hand-authored calibrated facade meshes for the Grote Markt.
The GRB address-to-footprint matches are factual; visual styling is interpretation, not a photoscan.
"""
from v11_common import *
from shapely.strtree import STRtree
from shapely.ops import unary_union
from scipy.spatial import cKDTree
import random
P=json.loads((S/'v11_market_styles.json').read_text());styles=P['profiles']; world=json.loads((O/'world.json').read_text());B=box(*local(126690,180875),*local(126910,181035)); F=[(f,g) for f,g in features('GBG') if g.intersects(B)];tree=STRtree([g for f,g in F]);A={}
for f,p in features('market_addresses'):
 n=f['properties']['HUISNR']; i=int(tree.nearest(p)); A.setdefault(i,{})[n]=p
road=unary_union([g.intersection(B.buffer(5)) for f,g in features('WBN') if g.intersects(B)])
# Collect measured wall vertices and assign to original building outline by exact edge distance later.
wallvertices=[]
for k in data.files:
 if not k.endswith('_v') or k[:-2].split('_',2)[2] not in ('limestone','brick_red','brick_brown','brick_buff','plaster_cream','plaster_white','plaster_sand'):continue
 a=data[k];keep=(a[:,0]>B.bounds[0]-3)&(a[:,0]<B.bounds[2]+3)&(a[:,1]>B.bounds[1]-3)&(a[:,1]<B.bounds[3]+3);wallvertices.append(a[keep])
vv=np.concatenate(wallvertices); M.update({'market_glass':('394d52',None,.21,.23),'market_dark':('2b3536',None,.65,0),'market_wood':('574337','wood',.66,0),'market_iron':('393b39',None,.41,.42),'market_shutter_red':('9f3f35','wood',.77,0),'market_shutter_white':('e4d7bf','wood',.8,0),'market_gold':('b09351',None,.46,.56),'market_roof':('555e62','slate',.82,0),'market_shop_ochre':('c19b2f',None,.72,0),'market_shop_stone':('a7a197','limestone',.82,0),'market_brick':('a5654e','brick',.82,0),'market_slate':('636a6d','slate',.82,0)})
mesh=Mesh();rows=[];rng=random.Random(44)
def nsort(n):return (int(''.join(i for i in n if i.isdigit())),n)
def choose(g,ad,k):
 p=orient(max(polys(g),key=lambda p:p.area),1);cs=list(p.exterior.coords);a0=int(nsort(k.split(',')[0])[0]);target=np.array([0,-1] if a0<=3 else [-.77,.64] if a0<=6 else [0,1] if a0<=25 else [1,.0]);
 # choose actual front edge toward the market; combine collinear microsegments e.g. town hall.
 cand=[]
 for a,b in zip(cs[:-1],cs[1:]):
  a=np.array(a);b=np.array(b);d=b-a;l=np.linalg.norm(d)
  if l<.6:continue
  u=d/l;n=np.array([u[1],-u[0]]);mid=(a+b)*.5;align=float(np.dot(n,target));dist=min(Point(*mid).distance(v) for v in ad.values());r=road.distance(Point(*(mid+n*.8)))
  if align>.58 and dist<30 and r<2.1:cand.append((align*l-0.18*dist-2*r,a,b,u,n,l,align,dist))
 if not cand:
  # fallback documented; closest actual perimeter segment, no fictional placement.
  for a,b in zip(cs[:-1],cs[1:]):
   a=np.array(a);b=np.array(b);d=b-a;l=np.linalg.norm(d)
   if l<1:continue
   u=d/l;n=np.array([u[1],-u[0]]);mid=(a+b)*.5;dist=min(Point(*mid).distance(v) for v in ad.values());cand.append((l*.6-dist,a,b,u,n,l,0,dist))
 if not cand:return None
 _,a,b,u,n,l,align,dist=max(cand,key=lambda q:q[0]);center=(a+b)*.5;cols=[(np.dot(a,u),np.dot(b,u),np.dot(a,n))]
 for _,c,d,uu,nn,ll,_,_ in cand:
  if np.dot(nn,n)>.94 and abs(np.dot((c+d)*.5-center,n))<1.6 and min(np.linalg.norm(c-a),np.linalg.norm(c-b),np.linalg.norm(d-a),np.linalg.norm(d-b))<25:
   cols.append((np.dot(c,u),np.dot(d,u),np.dot((c+d)*.5,n)))
 lo=min(min(x[0],x[1]) for x in cols);hi=max(max(x[0],x[1]) for x in cols);plane=max(x[2] for x in cols);a=u*lo+n*plane;b=u*hi+n*plane
 return a,b,u,n,hi-lo
class Facade:
 def __init__(self,a,b,u,n,width,base,h,mat,trim):self.a=a;self.b=b;self.u=u;self.n=n;self.w=width;self.z=base;self.h=h;self.mat=mat;self.trim=trim;self.count=0
 def p(self,x,z,o):q=self.a+self.u*x+self.n*o;return (*q,self.z+z)
 def panel(self,mat,x0,x1,y0,y1,o=.23):
  if x1<=x0 or y1<=y0:return
  mesh.quad(mat,self.p(x0,y0,o),self.p(x1,y0,o),self.p(x1,y1,o),self.p(x0,y1,o),True);self.count+=1
 def box(self,mat,x0,x1,y0,y1,o=.28,d=.12):
  self.panel(mat,x0,x1,y0,y1,o+d)
  for a,b in [(x0,x0),(x1,x1)]:mesh.quad(mat,self.p(a,y0,o),self.p(a,y0,o+d),self.p(b,y1,o+d),self.p(b,y1,o),True)
  for y in [y0,y1]:mesh.quad(mat,self.p(x0,y,o),self.p(x1,y,o),self.p(x1,y,o+d),self.p(x0,y,o+d),True)
 def arch(self,mat,x,y,r,t,o=.44):
  for a,b in zip(np.linspace(0,math.pi,15)[:-1],np.linspace(0,math.pi,15)[1:]):
   mesh.quad(mat,self.p(x+r*math.cos(a),y+r*math.sin(a),o),self.p(x+r*math.cos(b),y+r*math.sin(b),o),self.p(x+(r+t)*math.cos(b),y+(r+t)*math.sin(b),o),self.p(x+(r+t)*math.cos(a),y+(r+t)*math.sin(a),o),True)
 def circle(self,mat,x,y,r,o=.52,inner=0):
  for a,b in zip(np.linspace(0,2*math.pi,33)[:-1],np.linspace(0,2*math.pi,33)[1:]):
   if inner:mesh.quad(mat,self.p(x+inner*math.cos(a),y+inner*math.sin(a),o),self.p(x+inner*math.cos(b),y+inner*math.sin(b),o),self.p(x+r*math.cos(b),y+r*math.sin(b),o),self.p(x+r*math.cos(a),y+r*math.sin(a),o),True)
   else:mesh.tri(mat,self.p(x,y,o),self.p(x+r*math.cos(a),y+r*math.sin(a),o),self.p(x+r*math.cos(b),y+r*math.sin(b),o),True)
 def window(self,x,b,w,h,ornate=False,arch=False,frame=None):
  frame=frame or self.trim; self.box(frame,x-w*.5-.07,x+w*.5+.07,b-.05,b+h+.07,.28,.085)
  self.panel('market_glass',x-w*.5,x+w*.5,b,b+h,.40)
  self.box(frame,x-.018,x+.018,b,b+h,.41,.018);self.box(frame,x-w*.5,x+w*.5,b+h*.55-.018,b+h*.55+.018,.41,.02)
  self.box(frame,x-w*.5-.15,x+w*.5+.15,b-.10,b-.035,.27,.15)
  if ornate:
   self.box(frame,x-w*.5-.11,x-w*.5-.04,b,b+h,.29,.12);self.box(frame,x+w*.5+.04,x+w*.5+.11,b,b+h,.29,.12)
   self.box(frame,x-.08,x+.08,b+h+.055,b+h+.18,.29,.13)
   for off in [-.28,.28]:self.box(frame,x+w*off-.06,x+w*off+.06,b-.23,b-.09,.28,.1)
  if arch:self.arch(frame,x,b+h-w*.25,w*.50,.11,.44)
 def column(self,x,b,h,r,mat=None,o=.55):
  mat=mat or self.trim
  for a,bb in zip(np.linspace(0,math.pi,13)[:-1],np.linspace(0,math.pi,13)[1:]):
   mesh.quad(mat,self.p(x+r*math.cos(a),b,o+r*math.sin(a)),self.p(x+r*math.cos(bb),b,o+r*math.sin(bb)),self.p(x+r*math.cos(bb),b+h,o+r*math.sin(bb)),self.p(x+r*math.cos(a),b+h,o+r*math.sin(a)),True)
  for zz,hh in [(b,.17),(b+h-.15,.16)]:self.box(mat,x-r*1.35,x+r*1.35,zz,zz+hh,.28,.58)
 def gable(self,x,w,h,base,material=None,baroque=False):
  material=material or self.mat
  if baroque:
   # Curved Dutch/Baroque stepped profile, modeled stone scroll contours rather than image decals.
   profile=[(-.5,0),(-.49,.18),(-.39,.30),(-.34,.40),(-.37,.52),(-.24,.60),(-.19,.78),(-.15,.88),(0,1),(.15,.88),(.19,.78),(.24,.60),(.37,.52),(.34,.40),(.39,.30),(.49,.18),(.5,0)]
  else:profile=[(-.5,0),(0,1),(.5,0)]
  pts=[(x+q*w,base+z*h) for q,z in profile];p=Polygon(pts)
  for t in constrained_delaunay_triangles(p).geoms:
   q=list(t.exterior.coords)[:3];mesh.tri(material,*(self.p(*r,.35) for r in q),True)
  for (a,b),(c,d) in zip(pts[:-1],pts[1:]):
   mesh.quad(self.trim,self.p(a,b-.08,.37),self.p(c,d-.08,.37),self.p(c,d+.10,.44),self.p(a,b+.10,.44),True)
  if baroque:
   self.window(x,base+.24,w*.18,h*.43,True,True);self.circle(self.trim,x,base+h*.70,w*.065,.46,0);self.circle('market_brick',x,base+h*.70,w*.043,.48,0)
   self.circle(self.trim,x,base+h+.12,.13,.40,0)

for i,ad in sorted(A.items(),key=lambda z:min(nsort(n) for n in z[1])):
 f,g=F[i];k=','.join(sorted(ad,key=nsort));s=styles[k];style=s['style'];oid=f['properties']['OIDN'];a,b,u,n,w=choose(g,ad,k);center=(a+b)*.5
 # Use original terrain plane and measured source wall vertices for correct height relative to adjacent buildings.
 base=elev(*center)-.1;qs=vv[:,:2]-a;along=qs@u;normal=qs@n;mask=(along>-.6)&(along<w+.6)&(np.abs(normal)<1.9)&(vv[:,2]>base+3.0);samples=vv[mask,2];height=float(np.quantile(samples,.88)-base) if len(samples)>6 else 9.2
 h=float(np.clip(height,6.6,15.5));
 if style=='cityhall':h=float(np.clip(height,11.8,15.5))
 if style=='beurs':h=float(np.clip(height,7.8,10.5))
 mat='market_wall_'+str(oid);trim='market_trim_'+str(oid);M[mat]=(s['color'],'brick' if style in ['beurs','brick_shop','modern_brick'] else 'limestone' if style in ['stone','cityhall','belfort','classic_shop'] else 'plaster',.83,0);M[trim]=(s['trim'],'limestone',.82,0)
 Fd=Facade(a,b,u,n,w,base,h,mat,trim)
 # Belfort special preserved (original surveyed silhouette and existing spires); add only fitted readable stone tracery where visible.
 if style=='belfort':
  # Use actual long west and east walls, avoid reshaping tower geometry. Detailing at low floors.
  p=orient(max(polys(g),key=lambda p:p.area),1)
  for aa,bb in zip(p.exterior.coords[:-1],p.exterior.coords[1:]):
   aa=np.array(aa);bb=np.array(bb);ll=np.linalg.norm(bb-aa)
   if ll<8:continue
   uu=(bb-aa)/ll;nn=np.array([uu[1],-uu[0]]);ff=Facade(aa,bb,uu,nn,ll,elev(*((aa+bb)/2))-.08,10,mat,trim)
   for yy in [2.95,6.0,9.0]:ff.box(trim,.1,ll-.1,yy,yy+.10,.08,.07)
   for j in range(max(2,round(ll/4))):
    x=(j+.5)*ll/max(2,round(ll/4));
    for y in [3.3,6.6]:ff.window(x,y,.95,1.42,True,False)
   Fd.count+=ff.count
  rows.append({'addresses':list(sorted(ad,key=nsort)),'oid':oid,'name':s['name'],'style':style,'frontage_m':round(w,2),'height_m':None,'detail_panels':Fd.count,'source':s['source'],'confidence':s['confidence'],'geometry':'existing LiDAR-based landmark retained; original stone detailing fitted','center':xyz(*center,base)})
  continue
 # Full individually colored facade cladding. Depth 0.23 m is an artistic offset, not a change to collision mass.
 Fd.panel(mat,.03,w-.03,.02,h,.23);Fd.box(trim,.02,w-.02,.02,.28,.23,.09)
 if style=='beurs':
  ground=h*.49; bay=w/11;spring=ground-bay*.5-.10
  Fd.box(trim,.02,w-.02,ground-.04,ground+.22,.25,.16)
  Fd.box(trim,.02,w-.02,h-.18,h+.08,.25,.19)
  for j in range(11):
   x=(j+.5)*bay;r=bay*.40;Fd.panel('market_dark',x-r,x+r,.12,spring,.36)
   Fd.circle('market_dark',x,spring,r,.37,0);Fd.arch(trim,x,spring,r,.13,.48)
   Fd.column(j*bay,0,spring,.14,trim,.54);Fd.window(x,ground+.47,bay*.62,min(2.15,h-ground-.75),False,False,trim)
   # Alternating red/ivory original geometric shutters.
   for side in [-1,1]:
    sx=x+side*bay*.36;sw=bay*.20;bottom=ground+.47;top=bottom+min(2.15,h-ground-.75);Fd.panel('market_shutter_red',sx-sw/2,sx+sw/2,bottom,top,.44)
    mesh.tri('market_shutter_white',Fd.p(sx-sw/2,bottom,.45),Fd.p(sx+sw/2,bottom,.45),Fd.p(sx,(bottom+top)/2,.45),True);mesh.tri('market_shutter_white',Fd.p(sx-sw/2,top,.45),Fd.p(sx+sw/2,top,.45),Fd.p(sx,(bottom+top)/2,.45),True)
  Fd.column(w,.0,spring,.14,trim,.54)
  for j in range(4):Fd.gable((j+.5)*w/4,w*.205,2.7,h,baroque=True)
  # fine stone frieze and alternating medallions.
  for j in range(22):Fd.circle(trim,(j+.5)*w/22,ground+.20,.095,.46)
 elif style=='cityhall':
  ground=h*.32;bay=w/7; Fd.panel('market_shop_stone',0,w,0,ground,.30)
  for j in range(9):Fd.box(trim,0,w,(j+.5)*ground/9,(j+.5)*ground/9+.035,.31,.08)
  Fd.box(trim,0,w,ground-.10,ground+.18,.32,.20);Fd.box(trim,0,w,h-.4,h-.06,.25,.32);Fd.box(trim,0,w,h,h+.20,.27,.35)
  for j in range(7):
   x=(j+.5)*bay;Fd.window(x,ground+.5,bay*.57,h*.30,True);Fd.window(x,h*.75,bay*.46,h*.13,True)
   if j!=3:Fd.window(x,.75,bay*.55,ground-1.10,True)
  Fd.box(trim,w*.41,w*.59,.05,ground-.2,.33,.15);Fd.panel('market_dark',w*.455,w*.545,.09,ground-.45,.55)
  for j in range(4):Fd.column(w*(.28+j*.145),ground+.18,h-ground-.82,.20,trim,.52)
  Fd.arch(trim,w*.5,h*.75,w*.11,.18,.51);Fd.circle(trim,w*.5,h*.80,w*.043,.50);Fd.circle(mat,w*.5,h*.80,w*.03,.52)
  # balustrade above rusticated base.
  for j in range(25):
   x=w*.26+j*w*.48/24;Fd.box(trim,x-.045,x+.045,ground+.09,ground+.56,.47,.12)
  Fd.box(trim,w*.25,w*.75,ground+.55,ground+.65,.43,.20)
 else:
  bay=w/max(1,s['bays']); ground=min(3.55,h*.34); upper=(h-ground-.35)/max(1,s['floors']-1);orn=style in ['ornate','stone','pediment','green_trim','classic_shop','mansard'];frame=trim if orn else 'market_iron' if 'modern' in style else trim
  groundmat='market_shop_stone' if s['ground']=='stone' else 'market_shop_ochre' if s['ground']=='ochre' else 'market_dark'
  Fd.panel(groundmat,.07,w-.07,.30,ground-.02,.28)
  for j in range(max(2,min(s['bays'],int(w/1.35)+1))):
   kbay=w/max(2,min(s['bays'],int(w/1.35)+1));x=(j+.5)*kbay
   Fd.box(groundmat,x-kbay*.40,x+kbay*.40,.35,ground-.54,.30,.05);Fd.panel('market_glass',x-kbay*.34,x+kbay*.34,.40,ground-.65,.38)
   Fd.box(frame,x-.025,x+.025,.40,ground-.65,.38,.04)
  Fd.box(groundmat,.03,w-.03,ground-.53,ground-.07,.30,.12);Fd.box(trim,.03,w-.03,ground-.04,ground+.10,.24,.14)
  for floor in range(s['floors']-1):
   bot=ground+floor*upper+upper*.23;wh=upper*(.60 if floor==0 else .52)
   if style=='stone' and floor==1:bot+=upper*.13;wh*=.69
   for j in range(s['bays']):
    x=(j+.5)*bay;ww=min(bay*.66,1.62);Fd.window(x,bot,ww,wh,orn,style in ['ornate','brick_shop'] and floor==0,frame)
   if orn:Fd.box(trim,.04,w-.04,ground+(floor+1)*upper-.07,ground+(floor+1)*upper+.05,.24,.11)
  if style=='stone':
   for j in range(10):Fd.box(trim,0,w,j*h/10,j*h/10+.025,.24,.04)
  if style in ['ornate','classic_shop','green_trim']:
   for xx in [.12,w-.12]:Fd.box(trim,xx-.04,xx+.04,ground+.20,h-.24,.26,.12)
   for j in range(max(5,int(w/.40))):
    x=(j+.5)*w/max(5,int(w/.40));Fd.box(trim,x-.036,x+.036,h-.38,h-.18,.28,.12)
  if style=='pediment':Fd.gable(w*.75,w*.46,.9,h-.10,mat);Fd.circle(trim,w*.75,h+.18,.15,.46)
  if 'mansard' in style:
   Fd.panel('market_roof',.04,w-.04,h-.16,h+.75,.32)
   for j in range(s['bays']):Fd.window((j+.5)*bay,h+.03,min(bay*.48,1.0),.55,False,False,'market_iron')
  Fd.box(trim,.03,w-.03,h-.17,h+.015,.25,.17)
 rows.append({'addresses':list(sorted(ad,key=nsort)),'oid':oid,'name':s['name'],'style':style,'frontage_m':round(w,2),'height_m':round(h,2),'detail_panels':Fd.count,'source':s['source'],'confidence':s['confidence'],'center':xyz(*center,base),'front_a':xyz(*a,base),'front_b':xyz(*b,base),'normal':[round(float(n[0]),4),0,round(float(-n[1]),4)]})
mesh.save(O/'v11_market.glb');report={'official_address_count':sum(len(a) for a in A.values()),'unique_buildings':len(rows),'facades':rows,'triangles':mesh.tris,'reference_date':P['reference_date'],'sources':P['references']};(O/'v11_market_report.json').write_text(json.dumps(report,indent=2,ensure_ascii=False));world['v11_market']={'addresses':report['official_address_count'],'facade_buildings':len(rows),'triangles':mesh.tris};(O/'world.json').write_text(json.dumps(world,separators=(',',':'),ensure_ascii=False))
print('V11 MARKET',len(rows),'unique buildings',report['official_address_count'],'addresses',mesh.tris,'triangles',flush=True)
for r in rows:print(r['addresses'],r['style'],r['frontage_m'],r['height_m'],r['detail_panels'],r['confidence'])
