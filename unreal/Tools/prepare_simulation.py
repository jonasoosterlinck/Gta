"""Generate lane-safe ambient routes and GPS next-hop tables, from measured geometry only."""
import argparse,collections,heapq,json,math,pathlib,random
import numpy as np
from shapely.geometry import LineString,Point
from shapely.ops import unary_union
from shapely.strtree import STRtree
from compile_world import read_layer,parts,Terrain,E0,N0
def prepare(world,raw):
    routes=json.loads((world/'routes.json').read_text());report=json.loads((world/'report.json').read_text())
    blocked={r['id'] for r in report['unverified_water_crossings']};road=unary_union([g for _,g in read_layer(raw,'WBN')]);water=unary_union([g for _,g in read_layer(raw,'WTZ')])
    from shapely import prepare;prepare_geom=prepare;prepare_geom(road);prepare_geom(water)
    terrain=Terrain(raw/'dtm.tif');key=lambda p:(round(p[0],1),round(p[1],1))
    nodes=[];ids={};edges=[];graph=collections.defaultdict(list);rng=random.Random(631)
    def node(p):
        k=key(p)
        if k not in ids:ids[k]=len(nodes);nodes.append([*k,p[2]])
        return ids[k]
    for r in routes:
        typ=(r.get('type') or '').lower()
        if r['id'] in blocked or r['max_grade']>.22 or any(k in typ for k in ['aardeweg','wandel','autosnelweg']):continue
        if r['length']<2:continue
        ps=r['points'];a,b=node(ps[0]),node(ps[-1])
        if a==b:continue
        i=len(edges);edges.append(dict(a=a,b=b,points=ps,name=r.get('name') or '',length=r['length'],id=r['id']))
        graph[a].append((b,i));graph[b].append((a,i))
    # Direction is not a legal road routing dataset; generated ambient movement uses centerlines, offset only inside road polygons.
    def lane(points):
        result=[]
        for i,p in enumerate(points):
            a=points[max(0,i-1)];b=points[min(len(points)-1,i+1)];dx,dy=b[0]-a[0],b[1]-a[1];mag=math.hypot(dx,dy)
            q=[p[0],p[1],p[2]]
            if mag>.1:
                for shift in (1.35,.8,.2,0):
                    x,y=p[0]-dy/mag*shift,p[1]+dx/mag*shift
                    if road.covers(Point(E0+x,N0-y)) or shift==0:q=[round(x,2),round(y,2),p[2]];break
            result.append(q)
        return result
    vehicles=[]
    for i,e in enumerate(edges):
        for direction in (True,False):
            a,b=(e['a'],e['b']) if direction else (e['b'],e['a']);points=list(e['points'] if direction else e['points'][::-1]);used={i}
            for _ in range(6):
                options=[(v,k) for v,k in graph[b] if k not in used]
                if not options:break
                v,k=rng.choice(options);x=edges[k];points.extend((x['points'] if x['a']==b else x['points'][::-1])[1:]);used.add(k);b=v
                if sum(math.dist(u[:2],v[:2]) for u,v in zip(points,points[1:]))>230:break
            if len(points)>14:vehicles.append(lane(points))
    # Actual weak-road-user boundaries and park paths; no legal sidewalk classification inferred from generic roads.
    pedestrians=[]
    for f,g in read_layer(raw,'WGO'):
        if 'zwakke weggebruiker' not in f['properties'].get('LBLTYPE',''):continue
        for line in parts(g,'LineString'):
            if line.length<16 or line.intersection(water).length>1:continue
            ps=[line.interpolate(d) for d in np.linspace(0,line.length,max(2,math.ceil(line.length/3)+1))]
            pedestrians.append([[round(p.x-E0,2),round(N0-p.y,2),round(terrain.z(p.x,p.y)+.15,2)] for p in ps])
    bicycles=[]
    for r in routes:
        if 'wandel' in (r.get('type') or '').lower() and r['length']>25 and r['max_grade']<.18 and r['id'] not in blocked:bicycles.append(r['points'])
    landmarks=[('Grote Markt',126810,180950),('Stadspark',127410,179930),('Station Aalst',126930,181350),('Utopia',126790,181035)]
    gps=[]
    for name,x,y in landmarks:
        dest=min(graph,key=lambda i:math.dist(nodes[i][:2],(x-E0,N0-y)));cost={dest:0};nextedge={};q=[(0,dest)]
        while q:
            d,u=heapq.heappop(q)
            if d!=cost[u]:continue
            for v,i in graph[u]:
                nd=d+edges[i]['length']
                if nd<cost.get(v,float('inf')):cost[v]=nd;nextedge[v]=i;heapq.heappush(q,(nd,v))
        nxt=[nextedge.get(i,-1) for i in range(len(nodes))]
        for i in cost:
            if i==dest:continue
            u=i;seen=set()
            while u!=dest:
                assert u not in seen;seen.add(u);e=edges[nxt[u]];u=e['b'] if e['a']==u else e['a']
        gps.append(dict(name=name,node=dest,next=nxt,reachable=len(cost)))
    signals=[nodes[i] for i,v in graph.items() if len(v)>=4 and sum(edges[k]['length']>22 for _,k in v)>=3]
    lamps=[];occupied=set()
    for f,p in read_layer(raw,'WPI'):
        if p.geom_type!='Point' or f['properties'].get('LBLTYPE')!='paal':continue
        if not road.covers(p):continue
        key=(int((p.x-E0)/36),int((N0-p.y)/36))
        if key in occupied:continue
        occupied.add(key);lamps.append([round(p.x-E0,2),round(N0-p.y,2),round(terrain.z(p.x,p.y),2)])
    # Spawn point from source road with safe building clearance.
    buildings=unary_union([g for _,g in read_layer(raw,'GBG')]);from shapely import prepare;prepare(buildings);prepare(road);prepare(water)
    candidates=[p for e in edges for p in e['points'] if road.covers(Point(E0+p[0],N0-p[1])) and not buildings.covers(Point(E0+p[0],N0-p[1]))]
    # Choose central measured path, no fabricated spawn. Distance checks are made for nearby candidates only.
    central=sorted(candidates,key=lambda p:math.dist(p[:2],[-130,40]))[:100]
    spawn=next((p for p in central if buildings.distance(Point(E0+p[0],N0-p[1]))>4 and not water.covers(Point(E0+p[0],N0-p[1]))),central[0])
    data=dict(vehicles=vehicles,pedestrians=pedestrians,bicycles=bicycles,nodes=nodes,edges=edges,destinations=gps,signals=signals,lamps=lamps,spawn=spawn)
    (world/'simulation.json').write_text(json.dumps(data,separators=(',',':'),ensure_ascii=False))
    result=dict(vehicle_paths=len(vehicles),pedestrian_paths=len(pedestrians),bicycle_paths=len(bicycles),gps_nodes=len(nodes),gps_edges=len(edges),destinations=[dict(name=g['name'],reachable=g['reachable']) for g in gps],excluded_unverified_crossing_ids=len(blocked),modeled_signal_nodes=len(signals),estimated_lamps=len(lamps),spawn=spawn,scope='offline route generation; not engine AI or legal traffic routing')
    (world/'simulation-validation.json').write_text(json.dumps(result,indent=2));print(json.dumps(result,indent=2))
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('--world',type=pathlib.Path,default=pathlib.Path('unreal/Content/WorldData'));p.add_argument('--raw',type=pathlib.Path,default=pathlib.Path('unreal/Data/raw'));a=p.parse_args();prepare(a.world,a.raw)
