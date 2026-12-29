"""V11 road-connected outer extension. Keeps the entire V10 geometry and adds real surveyed streets 400 m around it.
Outer heights, roofs, facade design, curb and road furniture are realistic modeled estimates, not survey data.
Offline reproducible from assets/pc_source/*.json.gz.
"""
import json,gzip,math,random,collections,struct,io,zipfile,runpy
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw
from shapely import make_valid,constrained_delaunay_triangles
from shapely.geometry import shape,box,Polygon,LineString,Point
from shapely.geometry.polygon import orient
from shapely.ops import transform
from shapely.strtree import STRtree
from scipy.ndimage import map_coordinates,gaussian_filter
ROOT=Path(__file__).resolve().parents[1]; OUT=ROOT/'assets/world';SRC=ROOT/'assets/pc_source'
# Reuse tested original writer and palette, without running the inner compiler a second time.
namespace={'__file__':str(ROOT/'tools/build_world.py')}
src=(ROOT/'tools/build_world.py').read_text();exec(src.split('groups=collections.defaultdict(list)')[0],namespace)
GLB=namespace['GLB']; M=namespace['M']; M['pc_ground']=('78836d','ground',.94,0); M['pc_curb']=('b6b0a4','flagstone',.83,0)
M['pc_glass']=('68747b',None,.20,.30);M['pc_frame']=('c4bcb0',None,.46,.12)
M['pc_sill']=('aaa397','limestone',.82,0); M['pc_door']=('695d50','wood',.66,0)
M['pc_gutter']=('64696c',None,.42,.55);M['pc_bands']=('b7ad9c','limestone',.85,0)
data=namespace['data']
grid=np.zeros((401,401),np.float32)
for k in data.files:
 if k.endswith('_terrain_v'):
  a=data[k];grid[np.rint(a[:,1]/2.5).astype(int),np.rint(a[:,0]/2.5).astype(int)]=a[:,2]
grid=gaussian_filter(grid,1.3)
def elev(x,y):
 # Preserve edge levels, blend gradually into a smooth low-relief estimated outer surface.
 cx=np.clip(x,0,1000);cy=np.clip(y,0,1000)
 h=float(map_coordinates(grid,[[cy/2.5],[cx/2.5]],order=1,mode='nearest')[0]);d=math.hypot(x-cx,y-cy)
 return h*(1-min(d/700,.55))+5.5*min(d/700,.55)
INNER=box(-500,-500,1500,1500); OUTER=box(-900,-900,1900,1900); RING=OUTER.difference(INNER)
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
def features(layer):
 source=SRC/('v11_'+layer+'.json.gz')
 raw=source.read_bytes() if source.exists() else b''.join(q.read_bytes() for q in sorted(SRC.glob('v11_'+layer+'.json.gz.part*')))
 d=json.loads(gzip.decompress(raw))
 for f in d['features']:
  if not f['geometry']:continue
  g=transform(lambda x,y,z=None:(np.asarray(x)-126440,np.asarray(y)-180500),shape(f['geometry']))
  if not g.is_valid:g=make_valid(g)
  yield f,g
world=json.loads((OUT/'world.json').read_text())
# Build correct outer map; keep the original classification for inner city.
img=Image.new('RGB',(5600,5600),(66,79,67));dr=ImageDraw.Draw(img)
def mp(x,y):return ((x+900)*2,(1900-y)*2)
def paint(p,c):
 dr.polygon([mp(*q[:2]) for q in p.exterior.coords],fill=c)
 for h in p.interiors:dr.polygon([mp(*q[:2]) for q in h.coords],fill=(66,79,67))
# Per-chunk material batches, with each face independent for correct flat normals.
chunks=collections.defaultdict(lambda:collections.defaultdict(lambda:[[],[],[]]))
details={'pc_glass','pc_frame','pc_sill','pc_door','pc_gutter','pc_bands'}
def tile(x,y):return (max(-9,min(18,int(math.floor(x/100)))),max(-9,min(18,int(math.floor(y/100)))))
def tri(t,mat,points,uv=None,detail=False,collide=True):
 v,f,u=chunks[t][(mat,detail,collide)]
 j=len(v);v.extend(points);f.append([j,j+1,j+2])
 if uv is None:uv=[(a/3.2,b/3.2) for a,b,c in points]
 u.extend(uv)
def quad(t,mat,a,b,c,d,uv=None,detail=False,collide=True):
 if uv is None:uv=[(0,0),(math.dist(a,b)/2,0),(math.dist(a,b)/2,math.dist(b,c)/2),(0,math.dist(b,c)/2)]
 tri(t,mat,[a,b,c],uv[:3],detail,collide);tri(t,mat,[a,c,d],[uv[0],uv[2],uv[3]],detail,collide)
def surface(t,mat,p,height,collide=True):
 for q in constrained_delaunay_triangles(p).geoms:
  cs=list(orient(q,sign=1).exterior.coords)[:3]
  tri(t,mat,[(x,y,height(x,y)) for x,y in cs],collide=collide)
# Terrain rendered with 10 m geometry, seam closely aligns with original topography.
for x in range(-9,19):
 for y in range(-9,19):
  if -5<=x<15 and -5<=y<15:continue
  t=(x,y)
  for a in range(x*100,(x+1)*100,10):
   for b in range(y*100,(y+1)*100,10):
    pts=[(u,v,elev(u,v)) for u,v in [(a,b),(a+10,b),(a+10,b+10),(a,b+10)]]
    quad(t,'pc_ground',*pts,uv=[(u/6,v/6) for u,v,z in pts])
# Layer polygons clipped tilewise; roads are real GRB polygons, curbs modeled near edge.
road_geoms=[];road_ids=[]
for layer,mat,c,zadd in [('WTZ','water',(47,112,139),.025),('SBN','rail',(90,84,86),.045),('WBN','asphalt',(111,113,115),.075)]:
 for f,g in features(layer):
  g=g.intersection(RING)
  if g.is_empty:continue
  if layer=='WBN':road_geoms.extend(polys(g));road_ids.append(f['id'])
  for p in polys(g):
   if p.area<.3:continue
   paint(p,c)
   minx,miny,maxx,maxy=p.bounds
   for x in range(tile(minx,miny)[0],tile(maxx,maxy)[0]+1):
    for y in range(tile(minx,miny)[1],tile(maxx,maxy)[1]+1):
     hit=p.intersection(box(x*100,y*100,(x+1)*100,(y+1)*100))
     # Smaller cells avoid extended polygon triangles spanning terrain changes.
     for gp in polys(hit):
      if gp.area<.05:continue
      if layer=='WBN':
       core=gp.intersection(p.buffer(-1.35));curb=gp.difference(p.buffer(-1.35))
       for q in polys(core):surface((x,y),mat,q,lambda a,b:elev(a,b)+zadd)
       for q in polys(curb):surface((x,y),'pc_curb',q,lambda a,b:elev(a,b)+zadd+.035)
      else:surface((x,y),mat,gp,lambda a,b:elev(a,b)+zadd,collide=False)
road_tree=STRtree(road_geoms)
building_geoms=[];num=0;windows=0;walls=0
palette=['brick_red','brick_brown','brick_buff','plaster_cream','plaster_white','plaster_sand','limestone']
roof_palette=['roof_red','roof_slate','roof_brown','roof_gray']
for f,g in features('GBG'):
 g=g.intersection(RING)
 if g.is_empty:continue
 rng=random.Random(str(f['id']))
 for p in polys(g):
  if p.area<6:continue
  p=orient(p,sign=1);building_geoms.append(p);num+=1;paint(p,(100,91,84))
  cen=p.representative_point();t=tile(cen.x,cen.y);base=elev(cen.x,cen.y)-.45
  # Recorded outline; heights use footprint area/type. Residential/annex/industrial differentiated.
  annex=f['properties'].get('TYPE')!=1
  floors=1 if annex or p.area<27 else (2 if p.area<95 else rng.choice([2,2,3,3,4]) if p.area<370 else rng.choice([2,3,3,4]))
  h=floors*2.85+.65;top=base+h;fac=rng.choice(palette);roof=rng.choice(roof_palette)
  # Roof built on the footprint; pitched triangulated volume for small houses; parapet on broad buildings.
  slope=0 if p.area>330 or annex or not rng.random()<.78 else rng.uniform(.98,2.4)
  rectangle=p.minimum_rotated_rectangle;rc=list(rectangle.exterior.coords)[:4];edge=max([(math.dist(rc[i],rc[(i+1)%4]),np.array(rc[i+1 if i<3 else 0])-np.array(rc[i])) for i in range(4)],key=lambda a:a[0])[1]
  edge=edge/max(np.linalg.norm(edge),1e-8);normal=np.array([-edge[1],edge[0]]);uu=np.array(list(p.exterior.coords))@normal;umin,umax=uu.min(),uu.max();mid=(umin+umax)*.5
  def roof_h(a,b):return top+slope*max(0,1-abs(np.dot([a,b],normal)-mid)/max(.2,(umax-umin)*.5))
  if slope:
   # Split roof at modeled ridge so actual two slopes are visible.
   from shapely.ops import split
   ridge=LineString([np.array([cen.x,cen.y])+normal*(mid-np.dot([cen.x,cen.y],normal))+edge*k for k in [-3000,3000]])
   try: roofs=list(polys(split(p,ridge)))
   except Exception:roofs=[p]
  else:roofs=[p]
  for q in roofs:surface(t,roof,q,roof_h)
  for ring in [p.exterior,*p.interiors]:
   coords=list(ring.coords)
   for a,b in zip(coords[:-1],coords[1:]):
    a=np.array(a);b=np.array(b);d=b-a;length=np.linalg.norm(d)
    if length<.1:continue
    unit=d/length;out=np.array([unit[1],-unit[0]])
    # Terrain-contact wall and roof gable.
    quad(t,fac,(*a,base),(*b,base),(*b,roof_h(*b)),(*a,roof_h(*a)));walls+=1
    if length<2.1 or annex:continue
    def panel(mat,start,end,bot,up,offset=.025):
     aa=a+unit*start+out*offset;bb=a+unit*end+out*offset
     quad(t,mat,(*aa,base+bot),(*bb,base+bot),(*bb,base+up),(*aa,base+up),[(0,1),(1,1),(1,0),(0,0)],True,False)
    slots=max(1,int(length/2.9));margin=length/slots
    if length>4.5:panel('pc_bands',.08,length-.08,.30,.48,.035)
    for floor in range(floors):
     if floor>0 and rng.random()<.42:panel('pc_bands',.04,length-.04,floor*2.85+.15,floor*2.85+.25,.04)
     for col in range(slots):
      xx=(col+.5)*margin;wid=min(1.33,margin*.64);bottom=floor*2.85+.84;height=1.42 if floor==0 else 1.34
      if floor==0 and col==0 and rng.random()<.2:
       panel('pc_door',xx-wid*.4,xx+wid*.4,.47,2.48,.06);continue
      x0=xx-wid/2;x1=xx+wid/2;y0=bottom;y1=bottom+height
      panel('pc_frame',x0-.065,x1+.065,y0-.065,y1+.065,.044)
      panel('pc_glass',x0,x1,y0,y1,.058);panel('pc_frame',xx-.022,xx+.022,y0,y1,.073)
      panel('pc_frame',x0,x1,y0+height*.56-.028,y0+height*.56+.028,.075)
      panel('pc_sill',x0-.11,x1+.11,y0-.11,y0-.025,.092);windows+=1
    if length>3:panel('pc_gutter',.02,length-.02,h-.14,h-.055,.035)
print('PC buildings',num,'walls',walls,'windows',windows,flush=True)
# Named streets and plausible routes on measured public road polygons. Never create a route inside a building.
bt=STRtree(building_geoms)
existing={s['name'] for s in world['v8_profiles']};known={s['name']:s['id'] for s in world['v8_profiles']};next_id=max(known.values())+1
route_names=set(); anchors=0;routes=0;new_names=set()
def coord(q):x,y=q;return [round(float(x-400),3),round(elev(x,y)+.24,3),round(float(450-y),3)]
for f,g in features('Wegsegment'):
 pr=f['properties']; name=next((pr.get(k) for k in ['LSTRNM','RSTRNM'] if pr.get(k) not in [None,'nvt','']),None)
 if not name or pr.get('STATUS')!=4:continue
 for ln in lines(g.intersection(RING.buffer(-.3))):
  if ln.length<8:continue
  ps=list(ln.coords);world['streets'].append({'name':name,'p':[[round(q[0]-400,3),round(450-q[1],3)] for q in ps]})
  if name not in known:known[name]=next_id;next_id+=1
  def safe(p):
   q=Point(p)
   if len(bt.query(q.buffer(.65),predicate='intersects')):return False
   return len(road_tree.query(q,predicate='intersects'))>0
  good=[]
  for dist in np.linspace(2,ln.length-2,max(4,int(ln.length/3))):
   pt=ln.interpolate(dist);near=ln.interpolate(min(ln.length,dist+.6));dx=near.x-pt.x;dy=near.y-pt.y;l=max(.01,math.hypot(dx,dy))
   # Side-of-road candidate, then center in very narrow public streets.
   best=None
   for off in [2.4,-2.4,1.2,-1.2,0]:
    q=(pt.x-dy/l*off,pt.y+dx/l*off)
    if safe(q):best=q;break
   if best is not None:good.append(best)
  runs=[[]]
  for q in good:
   if runs[-1] and math.dist(q,runs[-1][-1])>8:runs.append([])
   runs[-1].append(q)
  good=max(runs,key=len)
  if len(good)>=4:
   # individual named-street segments contain no extrapolated links
   if name not in route_names and name not in existing and routes<60:
    route_names.add(name);world['v8_routes'].append({'name':name,'points':[coord(q) for q in good]});routes+=1
   if name not in existing and name not in new_names:
    new_names.add(name);a=good[len(good)//2];world['v8_profiles'].append({'id':known[name],'name':name,'status':'connected','anchor':coord(a),'alternatives':[coord(q) for q in good[::max(1,len(good)//8)]],'building_parts':0});anchors+=1
   if len(world['traffic_routes'])<55 and ln.length>45 and 'fiets' not in pr.get('LBLMORF','') and 'wandel' not in pr.get('LBLMORF',''):
    pts=[coord((ln.interpolate(d).x,ln.interpolate(d).y)) for d in np.linspace(3,ln.length-3,max(5,int(ln.length/5)))]
    if all(safe((p[0]+400,450-p[2])) for p in pts):world['traffic_routes'].append({'points':pts+pts[-2:0:-1],'name':name})
# Map: preserve original center pixels, remove the old boundary stroke by drawing new outer map around it.
for layer,c in [('WTZ',(47,112,139)),('SBN',(90,84,86)),('WBN',(111,113,115)),('GBG',(100,91,84))]:
 for f,g in features(layer):
  for p in polys(g.intersection(INNER)):
   paint(p,c)
img.save(OUT/'map.png',compress_level=4)
world['boundary']=[[-1300,1350],[1500,1350],[1500,-1450],[-1300,-1450]]
world['bounds']=[-1300,-1450,1500,1350];world['map_origin']=[-1300,-1450];world['map_size']=2800
world['building_count']+=num;world['playable_area']=7840000
world['v11_extension']={'registered_buildings':num,'window_assemblies':windows,'street_anchors':anchors,'new_routes':routes,'bbox_lambert72':[125540,179600,128340,182400],'terrain':'outer approximate heights, original LiDAR center','source':'Digitaal Vlaanderen GRB WFS'}
(OUT/'world.json').write_text(json.dumps(world,ensure_ascii=False,separators=(',',':')))
# GLB batches: detail geometry separately culled; only solid walls/roof/ground have collision.
total=0
for (x,y),g in sorted(chunks.items()):
 glb=GLB();base=[];det=[];col=[]
 for (mat,detail,collide),(v,f,u) in g.items():
  v=np.asarray(v,np.float32);f=np.asarray(f,np.int32);uv=np.asarray(u,np.float32)
  # source east/north/height to Godot X/Y/Z.
  v=np.column_stack([v[:,0]-100*x,v[:,2],100*y-v[:,1]]).astype('<f4')
  a=v[f];cross=np.cross(a[:,1]-a[:,0],a[:,2]-a[:,0]);keep=np.linalg.norm(cross,axis=1)>1e-7;f=f[keep];cross=cross[keep]
  if not len(f):continue
  no=np.zeros_like(v)
  for i in range(3):np.add.at(no,f[:,i],cross)
  no/=np.maximum(np.linalg.norm(no,axis=1)[:,None],1e-8)
  i=5123 if len(v)<65536 else 5125;idx=f.astype('<u2' if i==5123 else '<u4').ravel()
  pa=glb.acc(v,'VEC3',5126,34962,True);na=glb.acc(no.astype('<f4'),'VEC3',5126,34962);ua=glb.acc(uv.astype('<f4'),'VEC2',5126,34962);ia=glb.acc(idx,'SCALAR',i,34963)
  prim={'attributes':{'POSITION':pa,'NORMAL':na,'TEXCOORD_0':ua},'indices':ia,'material':glb.material(mat)}
  (det if detail else base).append(prim)
  if collide:col.append({'attributes':{'POSITION':pa},'indices':ia})
  total+=len(f)
 glb.meshnode('World',base);glb.meshnode('Details',det);glb.meshnode('Collision-colonly',col)
 glb.save(OUT/f'chunk_{x:02d}_{y:02d}.glb')
print('PC WORLD',len(chunks),'additional tiles',total,'triangles',world['v11_extension'],flush=True)
(OUT/'v11_extension_report.json').write_text(json.dumps({**world['v11_extension'],'additional_tiles':len(chunks),'additional_triangles':total,'total_buildings':world['building_count'],'map_m2':7840000},indent=2))
