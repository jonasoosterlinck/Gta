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
from shapely.geometry.polygon import orient
from shapely.strtree import STRtree
from fetch_geo import BBOX
from facade_palette import PALETTE
from legacy_buildings import load_legacy
from market_facades import render_market
from centre_facades import load_profiles,render_profiles
TILE=100; STEP=5; SIDE=38; E0,N0=126940,181000
MATS=['grass','asphalt','paving','water','rail','brick','cream','roof','glass','trim','tree','trunk','gravel','cobbles','barrier','lamp_red','lamp_white','rubber','metal']
MATS += [name for name,_,_,_ in PALETTE]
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
    def add_triangles(self,mat,tri):
        x,y,_,_=bounds(self.i,self.j);v,f=self.sections[MATS.index(mat)]
        xyz=(tri.reshape(-1,3)-np.array([x,y,0.]))*np.array([100.,-100.,100.])
        start=len(v);v.extend(xyz.tolist());f.extend(range(start,len(v)))
    def save(self,path):
        with path.open('wb') as f:
            f.write(struct.pack('<4sI',b'ADW1',len(self.sections)))
            for mat,(v,idx) in sorted(self.sections.items()):
                f.write(struct.pack('<III',mat,len(v),len(idx)));f.write(np.asarray(v,dtype='<f4').tobytes());f.write(np.asarray(idx,dtype='<u4').tobytes())
        return sum(len(x[1])//3 for x in self.sections.values())
def building(m,p,f,z,profile=None,roof_measure=None):
    rng=random.Random(f['id']);p=p.simplify(.12,preserve_topology=True)
    if p.geom_type!='Polygon' or p.area<4:return
    p=orient(p,sign=1.0) # exterior CCW, courtyard rings CW; outward normals on both
    verts=list(p.exterior.coords);base=min(z(x,y) for x,y in verts)-.25;top=max(z(x,y) for x,y in verts)+(3.1 if f['properties'].get('TYPE')==2 else (6.4 if p.area<105 else 9.2))
    if profile:top=max(z(x,y) for x,y in verts)+float(profile.get('floors',3))*3.05
    if roof_measure:top=max(z(x,y) for x,y in verts)+roof_measure[0]
    wall=rng.choice(['brick_red','brick_brown','brick_buff','plaster_cream','plaster_white','plaster_sand','limestone'])
    roof_material=rng.choice(['roof_red','roof_slate','roof_brown','roof_gray'])
    # A pitched roof on small main structures, fitted to the measured footprint.
    rectangle=p.minimum_rotated_rectangle;rc=list(rectangle.exterior.coords)[:4]
    dx,dy=max([(rc[(i+1)%4][0]-rc[i][0],rc[(i+1)%4][1]-rc[i][1]) for i in range(4)],key=lambda q:math.hypot(*q))
    norm=math.hypot(dx,dy);roof_nx,roof_ny=-dy/max(norm,.01),dx/max(norm,.01)
    low,high=min(x*roof_nx+y*roof_ny for x,y in verts),max(x*roof_nx+y*roof_ny for x,y in verts)
    ridge_mid=(low+high)/2;rise=min(3.,(high-low)*.27) if f['properties'].get('TYPE')==1 and p.area<240 else 0
    if roof_measure:rise=max(0,min(8.,roof_measure[1]-roof_measure[0]))
    def roofz(x,y):return top+rise*max(0,1-abs(x*roof_nx+y*roof_ny-ridge_mid)/max(.1,(high-low)/2))
    if rise:
        from shapely.ops import split
        cx,cy=p.centroid.x,p.centroid.y;v=ridge_mid-cx*roof_nx-cy*roof_ny;cx+=v*roof_nx;cy+=v*roof_ny
        ridge=LineString([(cx-dx/norm*300,cy-dy/norm*300),(cx+dx/norm*300,cy+dy/norm*300)])
        for q in parts(split(p,ridge),'Polygon'):m.surface(roof_material,q,roofz)
    else:m.surface(roof_material,p,roofz)
    entrance_edge=max(zip(verts,verts[1:]),key=lambda e:math.dist(*e))
    for ring in [p.exterior,*p.interiors]:
        for a,b in zip(ring.coords,list(ring.coords)[1:]):
            length=math.dist(a,b)
            if length<.1:continue
            # The ridge can intersect an edge between its original vertices.
            # Split the wall there too, so gable and roof meet without holes.
            da=a[0]*roof_nx+a[1]*roof_ny-ridge_mid
            db=b[0]*roof_nx+b[1]*roof_ny-ridge_mid
            edge=[a,b]
            if rise and da*db<0:
                u=da/(da-db)
                edge.insert(1,(a[0]+u*(b[0]-a[0]),a[1]+u*(b[1]-a[1])))
            for v0,v1 in zip(edge,edge[1:]):
                m.quad(wall,(*v0,base),(*v1,base),(*v1,roofz(*v1)),(*v0,roofz(*v0)))
            if length<2 or f['properties'].get('TYPE')==2:continue
            dx,dy=(b[0]-a[0])/length,(b[1]-a[1])/length
            # Both normalized ring types keep solid building to their left.
            # The right-hand normal points away from the solid, even in courtyards.
            face_nx,face_ny=dy,-dx
            def panel(mat,x0,x1,h0,h1,offset):
                q=lambda x,h:(a[0]+dx*x+face_nx*offset,a[1]+dy*x+face_ny*offset,h)
                m.quad(mat,q(x0,h0),q(x1,h0),q(x1,h1),q(x0,h1))
            bays=max(1,round(length/3))
            if profile and length>6:bays=max(1,min(10,int(profile.get('bays',bays))))
            # Ground-floor doorway as a closed exterior detail, never an interior.
            door_ground=max(z(*a),z(*b))
            has_door=ring.is_ccw and (a,b)==entrance_edge and length>=3 and top-door_ground>2.5
            if length>4.5:panel('legacy_trim',.07,length-.07,door_ground+.20,door_ground+.37,.035)
            if length>3 and top-door_ground>2:panel('window_frame',.03,length-.03,top-.12,top-.045,.06)
            if has_door:
                door_mid=length/(2*bays)
                panel('trim',door_mid-.55,door_mid+.55,door_ground,door_ground+2.25,.065)
                panel('door',door_mid-.43,door_mid+.43,door_ground+.06,door_ground+2.10,.10)
                panel('window_frame',door_mid+.24,door_mid+.34,door_ground+1.01,door_ground+1.10,.115)
            for k in range(bays):
                stride=length/bays;bay_mid=(k+.5)*stride;w=min(1.3,stride*.55)
                ground=max(z(*a),z(*b));first=ground+1.05
                if k==0 and has_door:first+=2.9
                for h in np.arange(first,top-1.6,2.9):
                    panel('trim',bay_mid-w*.6,bay_mid+w*.6,h-.08,h+1.48,.06)
                    panel('glass',bay_mid-w*.5,bay_mid+w*.5,h,h+1.35,.085)
                    panel('window_frame',bay_mid-.025,bay_mid+.025,h,h+1.35,.095)
                    panel('window_frame',bay_mid-w*.5,bay_mid+w*.5,h+.70,h+.75,.10)
                    panel('legacy_trim',bay_mid-w*.65,bay_mid+w*.65,h-.12,h-.04,.12)
                    if h>ground+3 and length>4.5 and rng.random()<.28:panel('legacy_trim',.03,length-.03,h-.33,h-.25,.04)
                    if profile and profile.get('style') in ('ornate','cityhall','stone','mansard'):
                        panel('trim',bay_mid-w*.68,bay_mid-w*.54,h-.15,h+1.53,.10)
                        panel('trim',bay_mid+w*.54,bay_mid+w*.68,h-.15,h+1.53,.10)
                        panel('trim',bay_mid-w*.68,bay_mid+w*.68,h+1.48,h+1.62,.12)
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
    layers={n:list(read_layer(raw,n)) for n in ('GBG','WBN','WTZ','SBN','Wegsegment','KNW','WGO','WLI','WTI','TRN','WGA','WRI','WPI','GBA')}
    trees={n:STRtree([g for f,g in v]) for n,v in layers.items()}
    water=unary_union([g for _,g in layers['WTZ']]);cross=[]
    from geo_details import SurfaceRaster,Details
    dsm=SurfaceRaster(raw/'dsm.tif',raw/'dtm.tif',BBOX)
    detail=Details(layers,water,z,dsm,parts);print('DETAILS',len(detail.details),'CROSSINGS',len(detail.crossings),'BRIDGES',len(detail.bridges),flush=True)
    from street_realism import Streets,within,cut,clip
    streets=Streets(layers,water,parts,raw);print('STREETS',streets.report,flush=True)
    roadrows,audit=road_audit(layers['Wegsegment'],detail.road_height)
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
    matched={};market_addresses=collections.defaultdict(list);profile_keys={}
    for f in addr:
        k=f['properties']['HUISNR']
        key=next((a for a in styles if k in [x.strip() for x in a.split(',')]),None)
        profile=styles.get(key)
        if profile:
            point=shape(f['geometry']);i=int(trees['GBG'].nearest(point))
            if layers['GBG'][i][1].distance(point)<15:
                fid=layers['GBG'][i][0]['id'];matched[fid]=profile;profile_keys[fid]=key;market_addresses[fid].append(point)
    legacy_tiles,legacy_ids,legacy_report=load_legacy(parkpath.parent.parent/'world_source',layers['GBG'],tile)
    print('V11 RESTORE',json.dumps(legacy_report),flush=True)
    market_roads=unary_union([g.intersection(box(126670,180855,126930,181055)) for _,g in layers['WBN'] if g.intersects(box(126670,180855,126930,181055))])
    centre_profiles,centre_audit=load_profiles(pathlib.Path(__file__).resolve().parents[1]/'Data'/'Source',layers['GBG'],layers['Wegsegment'])
    centre_rendered=[]
    counts=collections.Counter(); files={}
    # Road surface classification from measured centerline hardness; central cobbles are interpreted.
    market=box(126690,180875,126910,181035)
    roadmat={}
    for f,g in layers['WBN']:
        k=int(trees['Wegsegment'].nearest(g.representative_point()));prop=layers['Wegsegment'][k][0]['properties']
        roadmat[f['id']]='gravel' if prop.get('VERH')==2 else ('cobbles' if 'Grote Markt' in (prop.get('LSTRNM'),prop.get('RSTRNM')) or any(x in prop.get('LBLMORF','') for x in ('wandel','fiets')) else 'asphalt')
    for i in range(SIDE):
        for j in range(SIDE):
            m=Mesh(i,j);x,y,X,Y=bounds(i,j);b=box(x,y,X,Y)
            sw,gr,pa=streets.zones(b)
            tilewater=clip(water,b)
            deck=unary_union([detail.bridges[k][0].intersection(b) for k in detail.bridge_tree.query(b,predicate='intersects')])
            for a in range(x,X,STEP):
                for c in range(y,Y,STEP):
                    pts=[(u,v,z(u,v)) for u,v in ((a,c),(a+STEP,c),(a+STEP,c+STEP),(a,c+STEP))]
                    m.quad('grass',*pts)
            for layer,mat,height in [('WTZ','water',.025),('SBN','rail',.045),('WBN','asphalt',.065)]:
                for k in trees[layer].query(b,predicate='intersects'):
                    f,g=layers[layer][k];h=g.intersection(b)
                    if layer=='WBN':h=cut(cut(cut(cut(cut(h,tilewater),deck),sw),gr),pa)
                    if h.is_empty:continue
                    if layer=='WTZ':
                        # DTM is not hydrography; flat level per feature estimated from sampled perimeter.
                        for p in parts(h,'Polygon'):
                            full=list(parts(g,'Polygon'));levels=[z(*q) for poly in full for q in list(poly.exterior.coords)[::max(1,len(poly.exterior.coords)//100)]]
                            level=float(np.quantile(levels,.35))+.04
                            m.surface(mat,p,lambda a,b:level)
                    elif layer=='WBN':
                        m.surface(roadmat[f['id']],h,lambda a,b:z(a,b)+height,True)
                    else:m.surface(mat,h,lambda a,b:z(a,b)+height,True)
                    counts[layer]+=1
            detail.tile_sidewalk=sw;detail.tile_ramps=within(streets.ramps,b)
            detail.render(m,b,counts)
            streets.render(m,b,detail,sw,gr,pa,deck,counts)
            pp=parkpaths.intersection(b).difference(water)
            m.surface('gravel',pp,lambda a,b:z(a,b)+.09,True)
            for x1,y1,r in treesby[i,j]:tree(m,x1,y1,z(x1,y1),r,0);counts['park_trees']+=1
            for mat,tri in legacy_tiles.get((i,j),[]):m.add_triangles(mat,tri)
            for k in trees['GBG'].query(b,predicate='intersects'):
                f,g=layers['GBG'][k]
                for p in parts(g,'Polygon'):
                    c=p.representative_point()
                    if tile(c.x,c.y)!=(i,j):continue
                    measure=dsm.roof(p);counts['dsm_roof_estimates' if measure else 'fallback_roof_estimates']+=1
                    fid=f['id'];oid=int(f['properties']['OIDN']);restored=legacy_ids.get(oid);profile=matched.get(fid)
                    if restored:counts['legacy_buildings']+=1
                    else:building(m,p,f,z,profile,measure)
                    if profile and profile['style']!='belfort':
                        top=restored['top'] if restored else max(z(*q) for q in p.exterior.coords)+(measure[0] if measure else profile['floors']*3.05)
                        panels=render_market(m,p,profile,profile_keys[fid],market_addresses[fid],z,top,market_roads)
                        if panels:counts['market_detailed_facades']+=1;counts['market_detail_panels']+=panels
                    if fid in centre_profiles and not profile:
                        top=restored['top'] if restored else max(z(*q) for q in p.exterior.coords)+(measure[0] if measure else 9.2)
                        rendered=render_profiles(m,p,centre_profiles[fid],z,top)
                        centre_rendered.extend(dict(row,building_id=fid) for row in rendered)
                        counts['centre_documented_facades']+=len(rendered)
                        counts['centre_facade_panels']+=sum(row['panels'] for row in rendered)
                    counts['buildings']+=1
            p=out/f'{i:02}_{j:02}.adw';counts['triangles']+=m.save(p);files[p.name]=p.stat().st_size
        print('tile column',i,flush=True)
    report=dict(centre_facades=dict(address_matching=centre_audit,rendered=centre_rendered,scope='Historic source descriptions plus measured footprints and modeled detail; not a modern scan'),street_realism=streets.report,legacy_restore=legacy_report,bbox=BBOX,dimension_m=3800,source_resolution_m=1,mesh_step_m=STEP,vertical='TAW',height_min=t.min,height_max=t.max,nodata=0,source_counts={k:len(v) for k,v in layers.items()},counts=dict(counts),road_audit=audit,market_profile_matches=len(matched),estimated_bridge_decks=len(detail.bridges),dsm_nodata=dsm.invalid,crossing_assessments=detail.crossings,unverified_water_crossings=[r for r in detail.crossings if 'unverified' in r['classification']],tiles=len(files),mesh_bytes=sum(files.values()))
    (out/'report.json').write_text(json.dumps(report,indent=2,ensure_ascii=False))
    (out/'routes.json').write_text(json.dumps(roadrows,separators=(',',':'),ensure_ascii=False))
    print(json.dumps(report,ensure_ascii=False))
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('--raw',type=pathlib.Path,default=pathlib.Path('unreal/Data/raw'));p.add_argument('--out',type=pathlib.Path,default=pathlib.Path('unreal/Content/WorldData'));p.add_argument('--park',type=pathlib.Path,default=pathlib.Path('assets/pc_source/v11_park_layout.json'));a=p.parse_args();compile(a.raw,a.out,a.park)
