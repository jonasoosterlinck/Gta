"""Generate tile-local Unreal mesh data from measured GRB and DHMV II.
Coordinates: UEX=(E-126940)*100, UEY=(181000-N)*100, UEZ=TAW*100.
ADW1: magic, section count, then uint32 material/vertex/index counts,
float32 xyz cm, uint32 indices. All sections use original geometry/colors.
"""
import argparse, collections, gzip, hashlib, json, math, pathlib, random, struct
import numpy as np
import rasterio
from shapely import constrained_delaunay_triangles, make_valid
from shapely.geometry import shape, box, Polygon, Point, LineString
from shapely.ops import unary_union
from shapely.strtree import STRtree
from fetch_geo import BBOX
TILE=100; STEP=5; SIDE=38; E0,N0=126940,181000
MATS=['grass','asphalt','paving','water','rail','brick','cream','roof','glass','trim','tree','trunk','gravel','cobbles']
AREA=box(*BBOX)
def parts(g,kind):
    if g.geom_type==kind and not g.is_empty:yield g
    elif hasattr(g,'geoms'):
        for p in g.geoms:yield from parts(p,kind)
def read_layer(raw,n):
    d=json.loads(gzip.decompress((raw/(n+'.json.gz')).read_bytes()))
    assert d['bbox']==list(BBOX) and d['crs']=='EPSG:31370'
    for f in d['features']:
        if f['geometry']:
            g=shape(f['geometry'])
            if not g.is_valid:g=make_valid(g)
            g=g.intersection(AREA)
            if not g.is_empty:yield f,g
class Terrain:
    def __init__(self,path):
        with rasterio.open(path) as ds:
            assert ds.crs.to_epsg()==31370 and tuple(ds.bounds)==BBOX and ds.res==(1.,1.)
            a=ds.read(1,masked=True)
            if a.mask.any():raise ValueError('Missing DHM elevations: abort rather than invent')
            self.min,self.max=float(a.min()),float(a.max())
            ix=np.clip(np.arange(0,3801,STEP),0,3799); self.grid=np.asarray(a)[np.ix_(3799-ix,ix)]
    def z(self,x,y):
        u=max(0,min(760,(x-BBOX[0])/STEP));v=max(0,min(760,(y-BBOX[1])/STEP))
        i=min(759,int(u));j=min(759,int(v));a=u-i;b=v-j
        h=self.grid
        # Identical diagonal as terrain mesh, exact interpolation between its triangles.
        if a>=b:return float(h[j,i]+a*(h[j,i+1]-h[j,i])+b*(h[j+1,i+1]-h[j,i+1]))
        return float(h[j,i]+b*(h[j+1,i]-h[j,i])+a*(h[j+1,i+1]-h[j+1,i]))
def tile(x,y):return (max(0,min(37,int((x-BBOX[0])//TILE))),max(0,min(37,int((y-BBOX[1])//TILE))))
def bounds(i,j):
    x,y=BBOX[0]+i*TILE,BBOX[1]+j*TILE;return x,y,x+TILE,y+TILE
def cells(g,step):
    if g.is_empty:return
    x,y,X,Y=g.bounds
    for i in range(math.floor(x/step),math.ceil(X/step)):
        for j in range(math.floor(y/step),math.ceil(Y/step)):
            h=g.intersection(box(i*step,j*step,(i+1)*step,(j+1)*step))
            yield from parts(h,'Polygon')
class Mesh:
    def __init__(self,i,j):self.i=i;self.j=j;self.sections=collections.defaultdict(lambda:[[],[]])
    def tri(self,mat,a,b,c):
        if math.dist(a,b)<1e-5 or math.dist(a,c)<1e-5 or math.dist(b,c)<1e-5:return
        x,y,_,_=bounds(self.i,self.j);v,f=self.sections[MATS.index(mat)];k=len(v)
        v.extend(((p[0]-x)*100,(y-p[1])*100,p[2]*100) for p in (a,b,c));f.extend((k,k+1,k+2))
    def quad(self,mat,a,b,c,d):self.tri(mat,a,b,c);self.tri(mat,a,c,d)
    def surface(self,mat,g,height,subdivide=False):
        for p in (cells(g,STEP) if subdivide else parts(g,'Polygon')):
            if p.area<.01:continue
            for t in constrained_delaunay_triangles(p).geoms:
                pts=list(t.exterior.coords)[:3]
                if not t.exterior.is_ccw:pts.reverse()
                self.tri(mat,*[(x,y,height(x,y)) for x,y in pts])
    def box(self,mat,x,y,z,w,d,h):
        a,b,c,e=(x-w/2,y-d/2),(x+w/2,y-d/2),(x+w/2,y+d/2),(x-w/2,y+d/2)
        for u,v in [(a,b),(b,c),(c,e),(e,a)]:self.quad(mat,(*u,z),(*v,z),(*v,z+h),(*u,z+h))
        self.quad(mat,(*a,z+h),(*b,z+h),(*c,z+h),(*e,z+h))
    def save(self,path):
        with path.open('wb') as f:
            f.write(struct.pack('<4sI',b'ADW1',len(self.sections)))
            for mat,(v,idx) in sorted(self.sections.items()):
                f.write(struct.pack('<III',mat,len(v),len(idx)));f.write(np.asarray(v,dtype='<f4').tobytes());f.write(np.asarray(idx,dtype='<u4').tobytes())
        return sum(len(x[1])//3 for x in self.sections.values())
def building(m,p,f,z,profile=None):
    rng=random.Random(f['id']);p=p.simplify(.12,preserve_topology=True)
    if p.geom_type!='Polygon' or p.area<4:return
    verts=list(p.exterior.coords);base=min(z(x,y) for x,y in verts)-.25;top=max(z(x,y) for x,y in verts)+(3.1 if f['properties'].get('TYPE')==2 else (6.4 if p.area<105 else 9.2))
    if profile:top=max(z(x,y) for x,y in verts)+float(profile.get('floors',3))*3.05
    wall='cream' if profile and profile.get('style') not in ('brick','brick_gable') or rng.random()<.30 else 'brick'
    # A pitched roof on small main structures, fitted to the measured footprint.
    rectangle=p.minimum_rotated_rectangle;rc=list(rectangle.exterior.coords)[:4]
    dx,dy=max([(rc[(i+1)%4][0]-rc[i][0],rc[(i+1)%4][1]-rc[i][1]) for i in range(4)],key=lambda q:math.hypot(*q))
    norm=math.hypot(dx,dy);nx,ny=-dy/max(norm,.01),dx/max(norm,.01)
    low,high=min(x*nx+y*ny for x,y in verts),max(x*nx+y*ny for x,y in verts)
    mid=(low+high)/2;rise=min(3.,(high-low)*.27) if f['properties'].get('TYPE')==1 and p.area<240 else 0
    def roofz(x,y):return top+rise*max(0,1-abs(x*nx+y*ny-mid)/max(.1,(high-low)/2))
    if rise:
        from shapely.ops import split
        cx,cy=p.centroid.x,p.centroid.y;v=mid-cx*nx-cy*ny;cx+=v*nx;cy+=v*ny
        ridge=LineString([(cx-dx/norm*300,cy-dy/norm*300),(cx+dx/norm*300,cy+dy/norm*300)])
        for q in parts(split(p,ridge),'Polygon'):m.surface('roof',q,roofz)
    else:m.surface('roof',p,roofz)
    for ring in [p.exterior,*p.interiors]:
        for a,b in zip(ring.coords,list(ring.coords)[1:]):
            length=math.dist(a,b)
            if length<.1:continue
            m.quad(wall,(*a,base),(*b,base),(*b,roofz(*b)),(*a,roofz(*a)))
            if length<2 or f['properties'].get('TYPE')==2:continue
            dx,dy=(b[0]-a[0])/length,(b[1]-a[1])/length
            # Geometry on both faces slight offset; authentic footprints, interpreted facade.
            nx,ny=dy,-dx
            if not ring.is_ccw:nx,ny=-nx,-ny
            def panel(mat,x0,x1,h0,h1,offset):
                q=lambda x,h:(a[0]+dx*x+nx*offset,a[1]+dy*x+ny*offset,h)
                m.quad(mat,q(x0,h0),q(x1,h0),q(x1,h1),q(x0,h1))
            bays=max(1,round(length/3))
            if profile and length>6:bays=max(1,min(10,int(profile.get('bays',bays))))
            for k in range(bays):
                stride=length/bays;mid=(k+.5)*stride;w=min(1.3,stride*.55)
                for h in np.arange(max(z(*a),z(*b))+1.05,top-1.6,2.9):
                    panel('trim',mid-w*.6,mid+w*.6,h-.08,h+1.48,.06)
                    panel('glass',mid-w*.5,mid+w*.5,h,h+1.35,.085)
                    panel('trim',mid-.025,mid+.025,h,h+1.35,.095)
                    if profile and profile.get('style') in ('ornate','cityhall','stone','mansard'):
                        panel('trim',mid-w*.68,mid-w*.54,h-.15,h+1.53,.10)
                        panel('trim',mid+w*.54,mid+w*.68,h-.15,h+1.53,.10)
                        panel('trim',mid-w*.68,mid+w*.68,h+1.48,h+1.62,.12)
def tree(m,x,y,z,r,seed):
    h=5+min(11,r*.75);m.box('trunk',x,y,z,.30,.30,h*.72)
    rad=max(1.3,r*.48)
    ring=[(x+math.cos(i*math.tau/8)*rad,y+math.sin(i*math.tau/8)*rad,z+h*.72) for i in range(8)]
    for i in range(8):
        m.tri('tree',ring[i],ring[(i+1)%8],(x,y,z+h));m.tri('tree',ring[(i+1)%8],ring[i],(x,y,z+h*.38))
def road_audit(roads,z):
    graph=collections.defaultdict(set);rows=[];old=box(125540,179600,128340,182400);crossing=set()
    for f,g in roads:
        if f['properties'].get('STATUS')!=4:continue
        for line in parts(g,'LineString'):
            if line.length<.2:continue
            a,b=(tuple(round(c,1) for c in p[:2]) for p in (line.coords[0],line.coords[-1]))
            graph[a].add(b);graph[b].add(a)
            if line.intersects(old.boundary):crossing.add(f['id'])
            samples=[line.interpolate(d) for d in np.linspace(0,line.length,max(2,math.ceil(line.length/5)+1))]
            slopes=[abs(z(p.x,p.y)-z(q.x,q.y))/max(.01,p.distance(q)) for p,q in zip(samples,samples[1:])]
            rows.append(dict(id=f['id'],name=f['properties'].get('LSTRNM'),length=round(line.length,2),max_grade=round(max(slopes),4),points=[[round(p.x-E0,2),round(N0-p.y,2),round(z(p.x,p.y),2)] for p in samples],type=f['properties'].get('LBLMORF')))
    visited=set();sizes=[]
    for a in graph:
        if a in visited:continue
        stack=[a];visited.add(a);n=0
        while stack:
            b=stack.pop();n+=1
            for c in graph[b]-visited:visited.add(c);stack.append(c)
        sizes.append(n)
    return rows,dict(segments=len(rows),nodes=len(graph),components=len(sizes),largest_component=max(sizes,default=0),v11_boundary_intersections=len(crossing),possible_grade_issues=sum(r['max_grade']>.20 for r in rows))
def compile(raw,out,parkpath):
    out.mkdir(parents=True,exist_ok=True); t=Terrain(raw/'dtm.tif');z=t.z
    layers={n:list(read_layer(raw,n)) for n in ('GBG','WBN','WTZ','SBN','Wegsegment')}
    trees={n:STRtree([g for f,g in v]) for n,v in layers.items()}
    water=unary_union([g for _,g in layers['WTZ']]);cross=[];roadrows,audit=road_audit(layers['Wegsegment'],z)
    for f,g in layers['Wegsegment']:
        if g.intersection(water).length>3:cross.append(dict(id=f['id'],name=f['properties'].get('LSTRNM'),length_m=round(g.intersection(water).length,2)))
    park=json.loads(parkpath.read_text()); px=lambda p:(park['bbox'][0]+p[0]*.5,park['bbox'][3]-p[1]*.5)
    parkpaths=unary_union([LineString([px(p) for p in line]).buffer(1.35) for line in park['paths_px']])
    treepoints=[(*px(p),p[2]) for p in park['tree_candidates_px']];treesby=collections.defaultdict(list)
    for x,y,r in treepoints:
        if not water.covers(Point(x,y)) and not parkpaths.covers(Point(x,y)):treesby[tile(x,y)].append((x,y,r))
    # Reuse V11 address-linked individual heritage profiles, not generic photos.
    styles=json.loads((parkpath.parent/'v11_market_styles.json').read_text())['profiles']
    addr=json.loads(gzip.decompress((parkpath.parent/'v11_market_addresses.json.gz').read_bytes()))['features']
    matched={}
    for f in addr:
        k=f['properties']['HUISNR']
        profile=next((v for a,v in styles.items() if k in [x.strip() for x in a.split(',')]),None)
        if profile:
            point=shape(f['geometry']);i=int(trees['GBG'].nearest(point))
            if layers['GBG'][i][1].distance(point)<15:matched[layers['GBG'][i][0]['id']]=profile
    counts=collections.Counter(); files={}
    # Road surface classification from measured centerline hardness; central cobbles are interpreted.
    market=box(126690,180875,126910,181035)
    roadmat={}
    for f,g in layers['WBN']:
        k=int(trees['Wegsegment'].nearest(g.representative_point()));prop=layers['Wegsegment'][k][0]['properties']
        roadmat[f['id']]='gravel' if prop.get('VERH')==2 else 'asphalt'
    # Sample actual water-crossing centerlines. Estimated bridge decks only for clear bank-to-bank geometry.
    bridges=[];resolved=set()
    for f,g in layers['Wegsegment']:
        prop=f['properties']
        if prop.get('STATUS')!=4 or 'aardeweg' in prop.get('LBLMORF',''):continue
        for line in parts(g,'LineString'):
            if water.covers(Point(line.coords[0])) or water.covers(Point(line.coords[-1])):continue
            for span in parts(line.intersection(water),'LineString'):
                if not 4<span.length<100:continue
                a,b=sorted([line.project(Point(span.coords[0])),line.project(Point(span.coords[-1]))])
                if a<3 or line.length-b<3:continue
                p,q=line.interpolate(a-3),line.interpolate(b+3);z1,z2=z(p.x,p.y)+.08,z(q.x,q.y)+.08
                if abs(z1-z2)/max(p.distance(q),1)>.15:continue
                mid=span.interpolate(.5,normalized=True)
                if min(z1,z2)<z(mid.x,mid.y)+.55:continue
                axis=LineString([p,q]);width=1.6 if 'wandel' in prop.get('LBLMORF','') else 3.2
                deck=axis.buffer(width,cap_style=2)
                bridges.append((deck,axis,z1,z2));resolved.add(f['id'])
    bridge_tree=STRtree([x[0] for x in bridges])
    for i in range(SIDE):
        for j in range(SIDE):
            m=Mesh(i,j);x,y,X,Y=bounds(i,j);b=box(x,y,X,Y)
            for a in range(x,X,STEP):
                for c in range(y,Y,STEP):
                    pts=[(u,v,z(u,v)) for u,v in ((a,c),(a+STEP,c),(a+STEP,c+STEP),(a,c+STEP))]
                    m.quad('grass',*pts)
            for layer,mat,height in [('WTZ','water',.025),('SBN','rail',.045),('WBN','asphalt',.065)]:
                for k in trees[layer].query(b,predicate='intersects'):
                    f,g=layers[layer][k];h=g.intersection(b)
                    if layer=='WBN':h=h.difference(water) # no road drawn over water without verified bridge deck
                    if h.is_empty:continue
                    if layer=='WTZ':
                        # DTM is not hydrography; flat level per feature estimated from sampled perimeter.
                        for p in parts(h,'Polygon'):
                            full=list(parts(g,'Polygon'));levels=[z(*q) for poly in full for q in list(poly.exterior.coords)[::max(1,len(poly.exterior.coords)//100)]]
                            level=float(np.quantile(levels,.35))+.04
                            m.surface(mat,p,lambda a,b:level)
                    elif layer=='WBN':
                        core=h.intersection(market)
                        m.surface('cobbles',core,lambda a,b:z(a,b)+height,True)
                        m.surface(roadmat[f['id']],h.difference(market),lambda a,b:z(a,b)+height,True)
                    else:m.surface(mat,h,lambda a,b:z(a,b)+height,True)
                    counts[layer]+=1
            for k in bridge_tree.query(b,predicate='intersects'):
                deck,axis,z1,z2=bridges[k]
                m.surface('asphalt',deck.intersection(b),lambda x,y:z1+(z2-z1)*axis.project(Point(x,y),normalized=True),True)
                counts['bridge_tile_sections']+=1
            pp=parkpaths.intersection(b).difference(water)
            m.surface('gravel',pp,lambda a,b:z(a,b)+.09,True)
            for x1,y1,r in treesby[i,j]:tree(m,x1,y1,z(x1,y1),r,0);counts['park_trees']+=1
            for k in trees['GBG'].query(b,predicate='intersects'):
                f,g=layers['GBG'][k]
                for p in parts(g,'Polygon'):
                    c=p.representative_point()
                    if tile(c.x,c.y)!=(i,j):continue
                    building(m,p,f,z,matched.get(f['id']));counts['buildings']+=1
            p=out/f'{i:02}_{j:02}.adw';counts['triangles']+=m.save(p);files[p.name]=p.stat().st_size
        print('tile column',i,flush=True)
    report=dict(bbox=BBOX,dimension_m=3800,source_resolution_m=1,mesh_step_m=STEP,vertical='TAW',height_min=t.min,height_max=t.max,nodata=0,source_counts={k:len(v) for k,v in layers.items()},counts=dict(counts),road_audit=audit,market_profile_matches=len(matched),estimated_bridge_decks=len(bridges),unverified_water_crossings=[r for r in cross if r['id'] not in resolved],tiles=len(files),mesh_bytes=sum(files.values()))
    (out/'report.json').write_text(json.dumps(report,indent=2,ensure_ascii=False))
    (out/'routes.json').write_text(json.dumps(roadrows,separators=(',',':'),ensure_ascii=False))
    print(json.dumps(report,ensure_ascii=False))
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('--raw',type=pathlib.Path,default=pathlib.Path('unreal/Data/raw'));p.add_argument('--out',type=pathlib.Path,default=pathlib.Path('unreal/Content/WorldData'));p.add_argument('--park',type=pathlib.Path,default=pathlib.Path('assets/pc_source/v11_park_layout.json'));a=p.parse_args();compile(a.raw,a.out,a.park)
