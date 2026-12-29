"""Offline geometry validation and reproducible topology probes; not engine playtests."""
import argparse, collections, heapq, json, math, pathlib, random, struct
import numpy as np
from compile_world import BBOX,TILE,SIDE,MATS,Terrain,bounds
def inspect(p):
    data=p.read_bytes()
    magic,n=struct.unpack_from('<4sI',data);assert magic==b'ADW1' and 0<n<=len(MATS),p
    pos=8;result={};total=0
    for _ in range(n):
        mat,v,i=struct.unpack_from('<III',data,pos);pos+=12
        assert mat<len(MATS) and mat not in result and i%3==0 and v>0
        xyz=np.frombuffer(data,dtype='<f4',count=v*3,offset=pos).reshape(-1,3);pos+=v*12
        idx=np.frombuffer(data,dtype='<u4',count=i,offset=pos);pos+=i*4
        assert np.isfinite(xyz).all() and int(idx.max())<v,p
        assert xyz[:,2].min()>-1000 and xyz[:,2].max()<15000,p
        result[mat]=xyz;total+=i//3
    assert pos==len(data),p
    return result,total
def graph_probe(routes):
    g=collections.defaultdict(list)
    key=lambda p:tuple(round(x,1) for x in p[:2])
    for r in routes:
        a,b=key(r['points'][0]),key(r['points'][-1]);w=r['length'];g[a].append((b,w));g[b].append((a,w))
    unseen=set(g);groups=[]
    while unseen:
        start=min(unseen);unseen.remove(start);q=[start];group=[]
        while q:
            a=q.pop();group.append(a)
            for b,w in g[a]:
                if b in unseen:unseen.remove(b);q.append(b)
        groups.append(sorted(group))
    largest=max(groups,key=len);rng=random.Random(12)
    def distance(a,b):
        costs={a:0};q=[(0,a)]
        while q:
            d,u=heapq.heappop(q)
            if d!=costs[u]:continue
            if u==b:return d
            for v,w in g[u]:
                x=d+w
                if x<costs.get(v,float('inf')):costs[v]=x;heapq.heappush(q,(x,v))
        return None
    d=[]
    for _ in range(1000):
        a,b=rng.sample(largest,2);x=distance(a,b);assert x is not None and x>=math.dist(a,b)-.3;d.append(x)
    return dict(probes=len(d),passed=len(d),largest_component_nodes=len(largest),components=len(groups),median_route_m=round(float(np.median(d)),1),scope='undirected topology of largest component; not driving or NPC simulation')
def main():
    p=argparse.ArgumentParser();p.add_argument('--world',type=pathlib.Path,default=pathlib.Path('unreal/Content/WorldData'));p.add_argument('--raw',type=pathlib.Path,default=pathlib.Path('unreal/Data/raw'));a=p.parse_args()
    terrain=Terrain(a.raw/'dtm.tif');count=0;worst=0.;tri=0;edges={}
    for i in range(SIDE):
        for j in range(SIDE):
            sections,n=inspect(a.world/f'{i:02}_{j:02}.adw');tri+=n
            assert 0 in sections
            v=sections[0];x,y,X,Y=bounds(i,j)
            for u,w,h in v[::9]:
                err=abs(h/100-terrain.z(x+u/100,y-w/100));worst=max(worst,err)
            # Compare serialized mesh boundaries, not only the mathematical source sampler.
            edge=lambda axis,value,other:sorted(set((round(float(q[other]),3),round(float(q[2]),3)) for q in v[np.abs(v[:,axis]-value)<.001]))
            edges[i,j]=(edge(0,0,1),edge(0,10000,1),edge(1,0,0),edge(1,-10000,0))
            count+=1
    assert worst<.002,worst
    comparisons=0
    for i in range(SIDE):
        for j in range(SIDE):
            if i:
                assert edges[i,j][0]==edges[i-1,j][1],(i,j,'east/west')
                comparisons+=1
            if j:
                assert edges[i,j][2]==edges[i,j-1][3],(i,j,'north/south')
                comparisons+=1
    report=json.loads((a.world/'report.json').read_text());assert count==report['tiles'] and tri==report['counts']['triangles']
    for name in ('car','sedan','suv','van'):inspect(a.world/(name+'.adw'))
    routes=json.loads((a.world/'routes.json').read_text());g=graph_probe(routes)
    result=dict(tiles=count,triangles=tri,terrain_sample_error_m=float(worst),mesh_index_and_finite_checks='PASS',seams='PASS',seam_pairs=comparisons,car_mesh='PASS (4 external variants)',route_topology=g,unreal_compilation='NOT RUN',physics_playtests='NOT RUN')
    (a.world/'validation.json').write_text(json.dumps(result,indent=2));print(json.dumps(result,indent=2))
if __name__=='__main__':main()
