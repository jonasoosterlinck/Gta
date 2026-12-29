"""Audit real outside routes between V10's clipped roads. No fabricated road segments.
Road graph is undirected for free-roam geometry, not a legal vehicle route planner.
"""
from pathlib import Path
import gzip,json,heapq,math,collections
from shapely.geometry import shape,box,Point,LineString
from shapely.ops import substring
R=Path(__file__).resolve().parents[1]; S=R/'assets/pc_source'; O=R/'assets/world'; old=box(125940,180000,127940,182000);new=box(125540,179600,128340,182400)
def load(layer):
 p=S/f'v11_{layer}.json.gz'; raw=p.read_bytes() if p.exists() else b''.join(q.read_bytes() for q in sorted(S.glob(p.name+'.part*')));return json.loads(gzip.decompress(raw))['features']
# Segment clipping by V10 edge creates distinct graph nodes at each measured exit.
G=collections.defaultdict(list);crossings={}; edges={}; 
def key(pt):return tuple(round(float(c),1) for c in pt[:2])
def parts(g):
 if g.geom_type=='LineString':yield g
 elif hasattr(g,'geoms'):
  for p in g.geoms:yield from parts(p)
for f in load('Wegsegment'):
 d=f['properties']; name=d.get('LSTRNM') if d.get('LSTRNM') not in ['nvt','',None] else d.get('RSTRNM'); name='onbenoemde weg' if name in ['nvt','',None] else name
 if d.get('STATUS')!=4 or any(s in d.get('LBLMORF','') for s in ['wandel','aardeweg','autosnelweg']):continue
 for line in parts(shape(f['geometry']).intersection(new)):
  for g in parts(line.difference(old)):
   if g.length<.5:continue
   a,b=key(g.coords[0]),key(g.coords[-1]);eid=len(edges); edges[eid]=(list(g.coords),name,g.length)
   G[a].append((b,eid,g.length));G[b].append((a,eid,g.length))
   for node in [a,b]:
    if old.boundary.distance(Point(node))<.25:crossings[node]=name
# Dijkstra outside V10 to another real exit. Avoid paths along newly cut outer frontier.
def path(start):
 d={start:0};parent={};q=[(0,start)]
 while q:
  dist,u=heapq.heappop(q)
  if dist!=d[u]:continue
  if u!=start and u in crossings:
   seq=[];cur=u
   while cur!=start:
    prev,e=parent[cur];seq.append((prev,cur,e));cur=prev
   seq.reverse();coords=[];names=[]
   for a,b,e in seq:
    pts,n,_=edges[e];pts=pts if math.dist(a,pts[0])<math.dist(a,pts[-1]) else pts[::-1]
    coords.extend(pts[1:] if coords else pts)
    if not names or names[-1]!=n:names.append(n)
   return u,dist,coords,names
  for v,e,w in G[u]:
   if new.boundary.distance(Point(v))<1:continue
   if dist+w<d.get(v,float('inf')):
    d[v]=dist+w;parent[v]=(u,e);heapq.heappush(q,(dist+w,v))
 return None
rows=[];unique={}
for u,n in sorted(crossings.items()):
 r=path(u)
 if r:
  v,dist,coords,names=r;rows.append({'exit':list(u),'street':n,'return':list(v),'return_street':crossings[v],'length_m':round(dist,1),'via':names,'coordinates':coords});unique[tuple(sorted([u,v]))]=rows[-1]
 else:rows.append({'exit':list(u),'street':n,'return':None,'reason':'geen tweede V10-aansluiting binnen de gemeten uitbreiding (of echte doodlopende weg)'})
report={'v10_exits':len(rows),'reconnected_exits':sum(r['return'] is not None for r in rows),'unique_return_corridors':len(unique),'unconnected_exits':sum(r['return'] is None for r in rows),'rows':rows,'outer_extent_lambert72':list(new.bounds),'source':'Digitaal Vlaanderen GRB Wegsegment, topological graph; one-way restrictions not interpreted'}
(O/'v11_edge_audit.json').write_text(json.dumps(report,ensure_ascii=False,separators=(',',':')))
print('V11 ROAD AUDIT', {k:v for k,v in report.items() if k!='rows'})
for r in rows: print(r['street'],'->',r.get('return_street',r.get('reason')),r.get('length_m',''), ', '.join(r.get('via',[])))
