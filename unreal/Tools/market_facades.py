"""V11 original Grote Markt facade shapes, adapted to ADW and current GRB frontage.
The address-specific designs are modeled interpretations, not new surveyed scans.
"""
import math
import numpy as np
from shapely import constrained_delaunay_triangles
from shapely.geometry import Polygon,Point
from shapely.geometry.polygon import orient

def choose_front(p,addresses,key,roads):
    p=orient(p,1);n0=int(''.join(i for i in key.split(',')[0] if i.isdigit()))
    target=np.array([0,-1] if n0<=3 else [-.77,.64] if n0<=6 else [0,1] if n0<=25 else [1,0])
    candidates=[]
    for aa,bb in zip(p.exterior.coords,list(p.exterior.coords)[1:]):
        a,b=np.array(aa),np.array(bb);d=b-a;w=np.linalg.norm(d)
        if w<2:continue
        u=d/w;n=np.array([u[1],-u[0]]);c=(a+b)*.5
        dist=min(Point(*c).distance(v) for v in addresses);r=roads.distance(Point(*(c+n*.8)))
        alignment=float(np.dot(n,target))
        score=alignment*min(w,30)+min(w,30)*.5-.22*dist-1.6*min(r,15)
        candidates.append((score,a,b,u,n,w))
    if not candidates:return None
    _,a,b,u,n,w=max(candidates,key=lambda v:v[0])
    # V11 combined adjacent coplanar facade segments (e.g. the town hall columns).
    # Grow a contiguous frontage only, never jump across a neighboring parcel.
    lo,hi=float(a@u),float(b@u);plane=float(a@n);remaining=[]
    for _,c,d,uu,nn,_ in candidates:
        if float(nn@n)>.94 and abs(float(((c+d)*.5)@n)-plane)<1.6:
            remaining.append((min(float(c@u),float(d@u)),max(float(c@u),float(d@u)),float(((c+d)*.5)@n)))
    changed=True;planes=[plane]
    while changed:
        changed=False
        for seg in remaining[:]:
            x,y,z=seg
            if x<=hi+1.5 and y>=lo-1.5:
                lo=min(lo,x);hi=max(hi,y);planes.append(z);remaining.remove(seg);changed=True
    plane=max(planes);a=u*lo+n*plane;b=u*hi+n*plane
    return a,b,u,n,hi-lo

class Facade:
 def __init__(self,mesh,a,b,u,n,width,base,h,mat,trim):self.mesh=mesh;self.a=a;self.b=b;self.u=u;self.n=n;self.w=width;self.z=base;self.h=h;self.mat=mat;self.trim=trim;self.count=0
 def p(self,x,z,o):q=self.a+self.u*x+self.n*o;return (*q,self.z+z)
 def panel(self,mat,x0,x1,y0,y1,o=.23):
  if x1<=x0 or y1<=y0:return
  self.mesh.quad(mat,self.p(x0,y0,o),self.p(x1,y0,o),self.p(x1,y1,o),self.p(x0,y1,o));self.count+=1
 def box(self,mat,x0,x1,y0,y1,o=.28,d=.12):
  if x1<=x0 or y1<=y0:return
  self.panel(mat,x0,x1,y0,y1,o+d)
  for a,b in [(x0,x0),(x1,x1)]:self.mesh.quad(mat,self.p(a,y0,o),self.p(a,y0,o+d),self.p(b,y1,o+d),self.p(b,y1,o))
  for y in [y0,y1]:self.mesh.quad(mat,self.p(x0,y,o),self.p(x1,y,o),self.p(x1,y,o+d),self.p(x0,y,o+d))
 def arch(self,mat,x,y,r,t,o=.44):
  for a,b in zip(np.linspace(0,math.pi,15)[:-1],np.linspace(0,math.pi,15)[1:]):
   self.mesh.quad(mat,self.p(x+r*math.cos(a),y+r*math.sin(a),o),self.p(x+r*math.cos(b),y+r*math.sin(b),o),self.p(x+(r+t)*math.cos(b),y+(r+t)*math.sin(b),o),self.p(x+(r+t)*math.cos(a),y+(r+t)*math.sin(a),o))
 def circle(self,mat,x,y,r,o=.52,inner=0):
  for a,b in zip(np.linspace(0,2*math.pi,33)[:-1],np.linspace(0,2*math.pi,33)[1:]):
   if inner:self.mesh.quad(mat,self.p(x+inner*math.cos(a),y+inner*math.sin(a),o),self.p(x+inner*math.cos(b),y+inner*math.sin(b),o),self.p(x+r*math.cos(b),y+r*math.sin(b),o),self.p(x+r*math.cos(a),y+r*math.sin(a),o))
   else:self.mesh.tri(mat,self.p(x,y,o),self.p(x+r*math.cos(a),y+r*math.sin(a),o),self.p(x+r*math.cos(b),y+r*math.sin(b),o))
 def window(self,x,b,w,h,ornate=False,arch=False,frame=None):
  frame=frame or self.trim; self.box(frame,x-w*.5-.07,x+w*.5+.07,b-.05,b+h+.07,.28,.085)
  self.panel('shop_glass',x-w*.5,x+w*.5,b,b+h,.40)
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
   self.mesh.quad(mat,self.p(x+r*math.cos(a),b,o+r*math.sin(a)),self.p(x+r*math.cos(bb),b,o+r*math.sin(bb)),self.p(x+r*math.cos(bb),b+h,o+r*math.sin(bb)),self.p(x+r*math.cos(a),b+h,o+r*math.sin(a)))
  for zz,hh in [(b,.17),(b+h-.15,.16)]:self.box(mat,x-r*1.35,x+r*1.35,zz,zz+hh,.28,.58)
 def gable(self,x,w,h,base,material=None,baroque=False):
  material=material or self.mat
  if baroque:
   # Curved Dutch/Baroque stepped profile, modeled stone scroll contours rather than image decals.
   profile=[(-.5,0),(-.49,.18),(-.39,.30),(-.34,.40),(-.37,.52),(-.24,.60),(-.19,.78),(-.15,.88),(0,1),(.15,.88),(.19,.78),(.24,.60),(.37,.52),(.34,.40),(.39,.30),(.49,.18),(.5,0)]
  else:profile=[(-.5,0),(0,1),(.5,0)]
  pts=[(x+q*w,base+z*h) for q,z in profile];p=Polygon(pts)
  for t in constrained_delaunay_triangles(p).geoms:
   q=list(t.exterior.coords)[:3];self.mesh.tri(material,*(self.p(*r,.35) for r in q))
  for (a,b),(c,d) in zip(pts[:-1],pts[1:]):
   self.mesh.quad(self.trim,self.p(a,b-.08,.37),self.p(c,d-.08,.37),self.p(c,d+.10,.44),self.p(a,b+.10,.44))
  if baroque:
   self.window(x,base+.24,w*.18,h*.43,True,True);self.circle(self.trim,x,base+h*.70,w*.065,.46,0);self.circle('market_brick',x,base+h*.70,w*.043,.48,0)
   self.circle(self.trim,x,base+h+.12,.13,.40,0)

def render_market(mesh,p,profile,key,addresses,z,top,roads):
 s=profile;style=s['style']
 if style=='belfort':return 0 # preserve the actual original surveyed landmark geometry
 front=choose_front(p,addresses,key,roads)
 if front is None:return 0
 a,b,u,n,w=front
 if w<3:return 0
 center=(a+b)*.5;base=z(*center)-.06;h=float(top-base)
 if h<4:return 0
 h=min(h,16)
 # Use exact original V11 profile colors; preserve glass/wood/iron accents.
 mat='market_wall_'+key;trim='market_trim_'+key
 # Narrow frontage may not accommodate all decorative bays; avoid overlapping frames.
 s=dict(s,bays=max(1,min(s['bays'],int(w/1.05))))
 Fd=Facade(mesh,a,b,u,n,w,base,h,mat,trim)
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
    mesh.tri('market_shutter_white',Fd.p(sx-sw/2,bottom,.45),Fd.p(sx+sw/2,bottom,.45),Fd.p(sx,(bottom+top)/2,.45));mesh.tri('market_shutter_white',Fd.p(sx-sw/2,top,.45),Fd.p(sx+sw/2,top,.45),Fd.p(sx,(bottom+top)/2,.45))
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
   Fd.box(groundmat,x-kbay*.40,x+kbay*.40,.35,ground-.54,.30,.05);Fd.panel('shop_glass',x-kbay*.34,x+kbay*.34,.40,ground-.65,.38)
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

 return Fd.count
