"""Find measured reconnections of V11 exits in the newly added 500 m ring."""
import argparse,collections,heapq,json,math,pathlib
from shapely.geometry import box,Point
from compile_world import read_layer,parts,BBOX
OLD=box(125540,179600,128340,182400);NEW=box(*BBOX)
def audit(raw):
    G=collections.defaultdict(list);cross={};edge_count=0
    for f,g in read_layer(raw,'Wegsegment'):
        p=f['properties']
        if p.get('STATUS')!=4:continue
        name=next((p[k] for k in ('LSTRNM','RSTRNM') if p.get(k) not in ('nvt','',None)),'onbenoemd')
        # Actual centerlines; not a legal vehicle route (direction or grade separation).
        for l in parts(g.difference(OLD),'LineString'):
            if l.length<.5:continue
            a,b=(tuple(round(c,1) for c in pt) for pt in (l.coords[0],l.coords[-1]))
            G[a].append((b,l.length,name));G[b].append((a,l.length,name));edge_count+=1
            for u in (a,b):
                if OLD.boundary.distance(Point(u))<.2:cross[u]=name
    def route(a):
        Q=[(0,a)];dist={a:0};parent={}
        while Q:
            d,u=heapq.heappop(Q)
            if d!=dist[u]:continue
            if u!=a and u in cross:
                seq=[];cur=u
                while cur!=a:
                    cur,n=parent[cur]
                    if not seq or seq[-1]!=n:seq.append(n)
                return dict(exit=a,street=cross[a],returned=u,return_street=cross[u],length_m=round(d,1),via=seq[::-1])
            for v,w,n in G[u]:
                if NEW.boundary.distance(Point(v))<.2:continue
                if d+w<dist.get(v,float('inf')):dist[v]=d+w;parent[v]=(u,n);heapq.heappush(Q,(d+w,v))
        return dict(exit=a,street=cross[a],returned=None)
    rows=[route(a) for a in sorted(cross)];paired={tuple(sorted((tuple(r['exit']),tuple(r['returned'])))) for r in rows if r['returned'] is not None}
    return dict(v11_boundary_exits=len(rows),reconnected_exits=sum(r['returned'] is not None for r in rows),unique_return_pairs=len(paired),unconnected_exits=sum(r['returned'] is None for r in rows),outside_graph_edges=edge_count,scope='undirected measured road graph incl. pedestrian paths; not verified drivable; no synthetic links',rows=rows)
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('--raw',type=pathlib.Path,default=pathlib.Path('unreal/Data/raw'));p.add_argument('--out',type=pathlib.Path,default=pathlib.Path('unreal/Content/WorldData/expansion-audit.json'));a=p.parse_args();d=audit(a.raw);a.out.write_text(json.dumps(d,indent=2,ensure_ascii=False));print({k:v for k,v in d.items() if k!='rows'})
