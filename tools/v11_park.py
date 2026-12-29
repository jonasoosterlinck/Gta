"""Aalst Stadspark: surveyed GRB water and parcel geometry, aerial-derived original models.
Every modeled path/plant/feature is distinguishable from measured features in the report.
"""
from v11_common import *
from shapely.ops import unary_union
from shapely.strtree import STRtree
from PIL import Image,ImageDraw
import random
L=json.loads((S/'v11_park_layout.json').read_text());W=json.loads((O/'world.json').read_text());rng=random.Random(974)
W['landmarks']=[v for v in W['landmarks'] if v['name'] not in set(L['landmarks_px'])|{'Stadspark Aalst','Melkhuisje'}];W['pedestrian_routes']=[v for v in W['pedestrian_routes'] if v['name']!='Stadspark']
def xy(p):return local(L['bbox'][0]+p[0]*.5,L['bbox'][3]-p[1]*.5)
def poly(px):return Polygon([xy(p) for p in px])
park=poly(L['outline_px']); ext=park.buffer(160); buildings=unary_union([g for f,g in features('GBG') if g.intersects(ext)]); water=unary_union([g.intersection(park.buffer(2)) for f,g in features('WTZ') if g.intersects(park)]); roads=unary_union([g.intersection(ext) for f,g in features('WBN') if g.intersects(ext)])
parkpaths=[];mapped=0
for f,g in features('Wegsegment'):
 if f['properties'].get('STATUS')!=4 or 'wandel' not in f['properties'].get('LBLMORF',''):continue
 for ln in lines(g.intersection(ext)):
  if ln.length<8:continue
  # only walk-compatible routes near city park and sports grounds.
  parkpaths.append((ln,1.3,'GRB'));mapped+=1
for p in L['paths_px']:parkpaths.append((LineString([xy(q) for q in p]),1.45,'orthophoto interpretation'))
# Avoid ponds, walls and actual building masses; leave measured paved streets intact.
block=water.buffer(.75).union(buildings.buffer(.35));paths=unary_union([l.buffer(w,cap_style=1,join_style=1) for l,w,_ in parkpaths]).intersection(ext).difference(block)
M.update({'park_lawn':('658b42','ground',.95,0),'park_woods':('596a38','ground',.98,0),'park_path':('b7ad94','ground',.94,0),'park_water':('526f66',None,.12,.12),'park_bank':('877e63','ground',.95,0),'park_sport':('467b50','ground',.92,0),'park_track':('9f5747','ground',.93,0),'park_tennis':('b47555','ground',.90,0),'park_line':('e5dfc8',None,.86,0),'park_hedge':('42622b','ground',.94,0),'park_sand':('bca77d','ground',.99,0)})
mesh=Mesh();H=lambda a,b:elev(a,b)+.13
# Terrain geometry conforms to underlying approximate V10 grade. Real water shapes unchanged.
grass=park.difference(buildings.buffer(.1)).difference(roads).difference(water.buffer(.1)).difference(paths)
mesh.surface_grid('park_lawn',grass,H,False,15)
mesh.surface_grid('park_bank',water.buffer(1.1).difference(water).intersection(park).difference(paths),lambda a,b:elev(a,b)+.16,False,6)
mesh.surface_grid('park_water',water,lambda a,b:elev(a,b)+.19,False,10)
mesh.surface_grid('park_path',paths,lambda a,b:elev(a,b)+.22,True,7)
# Park's visible grass, sports surfaces and painted stripes. Rectangles oriented by actual aerial corners.
sport=unary_union([poly(v) for v in L['sports_px'].values()]);sport_rows=[]
for name,coords in L['sports_px'].items():
 p=poly(coords); center=p.centroid;rect=p.minimum_rotated_rectangle;rc=list(rect.exterior.coords)[:4];a=np.array(rc[0]);b=np.array(rc[1]);c=np.array(rc[2]);d=np.array(rc[3]);u=b-a;v=d-a
 if np.linalg.norm(u)>np.linalg.norm(v):u,v=v,u
 width=np.linalg.norm(u);length=np.linalg.norm(v); u/=width;v/=length
 # choose basis directly from rectangle; mark all surfaces using original 3D geometry.
 mesh.surface_grid('park_track' if name in ['multi','athletics'] else ('park_tennis' if name=='tennis' else 'park_sport'),p,lambda x,y:elev(x,y)+.24,True,10)
 if name=='athletics':
  # 4 oval track lanes, aligned to the actual stadium outline; infield remains green.
  inner=p.buffer(-7.3);mesh.surface_grid('park_sport',inner,lambda x,y:elev(x,y)+.27,False,10)
  for off in [1.2,2.4,3.6,4.8,6.0]:
   ring=p.buffer(-off).boundary.buffer(.045).intersection(p);mesh.surface_grid('park_line',ring,lambda x,y:elev(x,y)+.30,False,10)
 elif name in ['football','multi']:
  pitch=p.buffer(-2.0 if name=='football' else -5.0);mesh.surface_grid('park_sport',pitch,lambda x,y:elev(x,y)+.27,False,10)
  line=pitch.boundary.buffer(.07);pts=np.array(pitch.minimum_rotated_rectangle.exterior.coords[:4]);mid=np.mean(pts,axis=0);edges=[pts[(i+1)%4]-pts[i] for i in range(4)];short=min(edges,key=lambda k:np.linalg.norm(k));short/=np.linalg.norm(short);long=np.array([-short[1],short[0]]);short_len=min(np.linalg.norm(e) for e in edges);long_len=max(np.linalg.norm(e) for e in edges)
  # center stripe, circle, two penalty-area rectangles.
  line=line.union(LineString([mid-short*short_len/2,mid+short*short_len/2]).buffer(.065)).union(Point(mid).buffer(min(6,short_len*.16),quad_segs=20).boundary.buffer(.065))
  for s in [-1,1]:
   z=mid+long*s*(long_len*.5-5);rr=Polygon([z+short*i*short_len*.28+long*j*5 for i,j in [(-1,-1),(1,-1),(1,1),(-1,1)]]);line=line.union(rr.boundary.buffer(.065).intersection(pitch))
  mesh.surface_grid('park_line',line,lambda x,y:elev(x,y)+.30,False,10)
 elif name=='tennis':
  mesh.surface_grid('park_line',p.buffer(-1.0).boundary.buffer(.06),lambda x,y:elev(x,y)+.29,False,10)
 sport_rows.append({'name':name,'centroid':xyz(center.x,center.y),'area_m2':round(p.area)})
# Circular labyrinth: visual footprint and hedge rings derived from aerial position. Real layout approximated.
maze=Point(xy(L['landmarks_px']['Doolhof']));maze_disk=maze.buffer(22,quad_segs=32);mesh.surface_grid('park_path',maze_disk,lambda x,y:elev(x,y)+.24,True,5)
for i,r in enumerate([4.3,7.3,10.3,13.3,16.3,19.1]):
 gap=(i*1.78+.45)%(2*math.pi);pts=[(maze.x+r*math.cos(t),maze.y+r*math.sin(t)) for t in np.linspace(gap+.12,gap+2*math.pi-.12,72)]
 hedge=LineString(pts).buffer(.48,cap_style=2,join_style=1)
 mesh.surface('park_hedge',hedge,lambda x,y:elev(x,y)+1.2,True)
 for p in polys(hedge):
  for ring in [p.exterior,*p.interiors]:
   for a,b in zip(ring.coords[:-1],ring.coords[1:]):mesh.quad('park_hedge',(*a,elev(*a)+.15),(*b,elev(*b)+.15),(*b,elev(*b)+1.2),(*a,elev(*a)+1.2),collision=True)
# Sand play area, based on the visible clearing, not equipment survey.
play=Point(xy(L['landmarks_px']['Speelweide']));playground=play.buffer(16,quad_segs=16).difference(water).difference(paths);mesh.surface_grid('park_sand',playground,lambda x,y:elev(x,y)+.25,True,6)
# Foliage on inferred canopy positions. Remove candidates inside paths, water, buildings, lawns, maze & sports.
exclude=block.union(paths.buffer(1.5)).union(roads.buffer(.6)).union(sport.buffer(2)).union(maze_disk.buffer(1)).union(play.buffer(20))
park_trees=[];treepts=[]
for row in L['tree_candidates_px']:
 x,y=xy(row);p=Point(x,y)
 if not park.contains(p) or exclude.contains(p):continue
 if rng.random()<.30:continue
 treepts.append(p);park_trees.append(xyz(x,y,elev(x,y)+.14)+[row[2],row[3]])
# Add shrubs/reeds beside water but keep actual path clearance. Preserve water contours.
reeds=[]
for p in polys(water):
 ln=p.exterior
 for m in np.arange(0,ln.length,5.5):
  q=ln.interpolate(m);pt=q.buffer(1.1).difference(water).representative_point()
  if park.contains(pt) and not paths.buffer(.7).contains(pt) and not buildings.contains(pt) and rng.random()<.58:reeds.append(xyz(pt.x,pt.y,elev(pt.x,pt.y)+.16)+[round(rng.uniform(.5,1.1),2)])
# Generate navigable routes and furniture at measured/interpreted path edges, no props inside paths/ponds.
benches=[];lamps=[];reserved=[];waypoints=[];route_seen=set();path_count=0;distance_m=0;park_routes=[]
for p,width,kind in parkpaths:
 for l in lines(p.difference(block.buffer(.50))):
  if l.length<12:continue
  pts=[];distance_m+=l.length;path_count+=1
  for m in np.linspace(1,l.length-1,max(4,int(l.length/4.0))):
   q=l.interpolate(m)
   if paths.covers(q) and not maze_disk.buffer(2).contains(q) and not playground.contains(q):pts.append(xyz(q.x,q.y,elev(q.x,q.y)+.29))
   elif pts:
    if len(pts)>=4:park_routes.append(pts)
    pts=[]
  if len(pts)>=4:park_routes.append(pts)
  for m in np.arange(8,l.length-3,24):
   q=l.interpolate(m);e=l.interpolate(min(l.length,m+.7));dx=e.x-q.x;dy=e.y-q.y;norm=max(.001,math.hypot(dx,dy))
   for off in [width+1.1,-width-1.1,width+2]:
    z=Point(q.x-dy/norm*off,q.y+dx/norm*off)
    if not park.contains(z) or exclude.contains(z) or maze_disk.buffer(2).contains(z) or sport.contains(z):continue
    if any(z.distance(a)<6 for a in reserved) or any(z.distance(a)<1.9 for a in treepts):continue
    reserved.append(z);snap=xyz(z.x,z.y,elev(z.x,z.y)+.15);yaw=math.atan2(dy,dx)
    if rng.random()<.62:benches.append(snap+[yaw]);
    else:lamps.append(snap)
    break
# Real Melkhuisje coordinate from official GRB address Erembodegemstraat 1 (not an invented position).
ml=local(127417.03,180021.29);L['landmarks_px']['Melkhuisje']=[(127417.03-126800)*2,(180400-180021.29)*2]
for name,p in L['landmarks_px'].items():
 x,y=xy(p);W['landmarks'].append({'name':name,'p':xyz(x,y,elev(x,y)+.28)})
# Park center and actual access points for navigation. Keep paths as pedestrian routes only.
W['landmarks'].append({'name':'Stadspark Aalst','p':xyz(park.centroid.x,park.centroid.y,elev(park.centroid.x,park.centroid.y)+.28)})
W['park_trees']=park_trees;W['park_reeds']=reeds;W['park_benches']=benches;W['park_lamps']=lamps;W['park_playground']=xyz(play.x,play.y,elev(play.x,play.y)+.28);W['park_maze']=xyz(maze.x,maze.y,elev(maze.x,maze.y)+.24)
# Do not create excess NPCs: select 16 distinct valid park routes.
for p in sorted(park_routes,key=len,reverse=True)[:16]:W['pedestrian_routes'].append({'name':'Stadspark','points':p})
# park anchors may be used for a runtime waypoint and navigation test
W['park_routes']=park_routes;W['park_water_boundaries']=[[xyz(x,y,elev(x,y)+.18) for x,y in p.exterior.coords[::max(1,len(p.exterior.coords)//120)]] for p in polys(water)]
# Keep trees elsewhere; no old random trees or lamps in park paths/water.
W['trees']=[a for a in W['trees'] if not park.contains(Point(a[0]+400,450-a[2]))];W['pc_lamps']=[a for a in W.get('pc_lamps',[]) if not park.contains(Point(a[0]+400,450-a[2]))];W['pc_props']=[a for a in W.get('pc_props',[]) if not park.contains(Point(a[0]+400,450-a[2]))]
mesh.save(O/'v11_park.glb');
report={'modeled_park_outline_m2':round(park.area),'surveyed_water_m2':round(water.area),'mapped_walk_segments':mapped,'aerial_traced_path_segments':len(L['paths_px']),'walkable_segments':path_count,'path_length_m':round(distance_m),'trees':len(park_trees),'reeds':len(reeds),'benches':len(benches),'park_lamps':len(lamps),'sports':sport_rows,'pedestrian_routes':min(16,len(park_routes)),'triangles':mesh.tris,'source':L['source']}
W['v11_park']=report;(O/'world.json').write_text(json.dumps(W,separators=(',',':'),ensure_ascii=False));(O/'v11_park_report.json').write_text(json.dumps(report,indent=2,ensure_ascii=False))
# Existing map uses actual GRB layers; add park-specific vectors only.
im=Image.open(O/'map.png');dr=ImageDraw.Draw(im);s=im.width/2800
def mp(x,y):return ((x+900)*s,(1900-y)*s)
def draw(g,color):
 for p in polys(g):dr.polygon([mp(*q[:2]) for q in p.exterior.coords],fill=color)
draw(park,(66,102,62));draw(sport,(91,127,83));draw(paths,(172,164,132));draw(water,(55,115,130));draw(maze_disk,(104,124,75));draw(buildings.intersection(park),(100,91,84));im.save(O/'map.png',compress_level=4)
print('V11 PARK',report,flush=True)
