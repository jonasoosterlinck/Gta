"""Street surfaces inferred from surveyed GRB edges, optional OSM parking/crossings.
Coordinates Lambert72, metres; dimensions inferred unless explicitly mapped.
"""
import math,json
from shapely.geometry import Point,LineString,Polygon,box
from shapely.ops import unary_union
from shapely.strtree import STRtree
from shapely import make_valid,set_precision,intersection,difference,union_all

def polygons(g):
    if g.is_empty:return Polygon()
    if g.geom_type in ('Polygon','MultiPolygon'):return g
    if hasattr(g,'geoms'):return union_all([polygons(p) for p in g.geoms],grid_size=.01)
    return Polygon()
def clean(g):
    return set_precision(polygons(make_valid(g)),.01)
def cut(a,b):return clean(difference(a,b,grid_size=.01))
def clip(a,b):return clean(intersection(a,b,grid_size=.01))
def indexed(gs):
    gs=[q for g in gs if not g.is_empty for q in [clean(g)] if not q.is_empty]
    return gs,STRtree(gs)

def within(idx,b):
    gs,t=idx
    return clean(union_all([clip(gs[k],b) for k in t.query(b,predicate='intersects')],grid_size=.01))

def direction(line,point):
    d=line.project(point)
    a=line.interpolate(max(0,d-.5));b=line.interpolate(min(line.length,d+.5))
    dx,dy=b.x-a.x,b.y-a.y;n=math.hypot(dx,dy)
    return (dx/n,dy/n) if n>.001 else (1.,0.)

class Streets:
    def __init__(self,layers,water,parts,raw=None):
        self.road_index=indexed([g for _,g in layers['WBN']]);self.road=unary_union(self.road_index[0])
        vehicles=[g for f,g in layers['Wegsegment'] if f['properties'].get('STATUS')==4 and not any(s in f['properties'].get('LBLMORF','') for s in ('wandel','fiets'))]
        rt=STRtree(vehicles)
        walk=[];grass=[];parks=[];mark=[];ramps=[];entrances=[]
        # Constrain the inferred verge to actual road-zone polygons. Never paint across a travel centreline.
        core=indexed([g.buffer(1.65,cap_style=2) for g in vehicles])
        def clear(g):return cut(g,within(core,box(*g.bounds))) if not g.is_empty else g
        for f,g in layers['WGO']:
            typ=f['properties'].get('TYPE')
            for line in parts(g,'LineString'):
                if line.length<.6:continue
                q=line.interpolate(.5,normalized=True);r=vehicles[int(rt.nearest(q))]
                p=r.interpolate(r.project(q));dx,dy=direction(line,q)
                sign=1 if dx*(p.y-q.y)-dy*(p.x-q.x)<0 else -1
                w=1.65 if typ==1 else 1.8 if typ==3 else 1.25
                strip=clear(line.buffer(sign*w,single_sided=True))
                if typ in (1,3):walk.append(strip)
                elif typ==2:grass.append(strip)
        for f,g in layers['GBA']:
            if 'garagetoegang' in f['properties'].get('LBLTYPE',''):ramps.append(g.buffer(.65))
        for f,g in layers['Wegsegment']:
            if 'parking' in f['properties'].get('LBLMORF',''):
                entrances.append(g.buffer(1.7,cap_style=2))
                ramps.append(g.buffer(1.7))
        # Optional OSM individual parking polygons and explicitly tagged parallel roadside parking.
        status='not fetched';osmcounts={'parking_areas':0,'parallel_sides':0,'crossings':0}
        if raw and (raw/'osm-streets.json').exists():
            doc=json.loads((raw/'osm-streets.json').read_text());status=doc.get('status','available')
            if status=='available':
                from pyproj import Transformer
                tf=Transformer.from_crs(4326,31370,always_xy=True)
                for e in doc.get('elements',[]):
                    t=e.get('tags',{});coords=[tf.transform(p['lon'],p['lat']) for p in e.get('geometry',[])]
                    if t.get('amenity') in ('parking','parking_space') and t.get('parking') not in ('underground','multi-storey','rooftop','garage','garages') and t.get('location') not in ('underground','roof') and len(coords)>=4 and coords[0]==coords[-1]:
                        p=clear(make_valid(Polygon(coords)))
                        if p.area>2:
                            parks.append(p);osmcounts['parking_areas']+=1
                            if t.get('amenity')=='parking_space':mark.append(p.boundary.buffer(.045).intersection(p))
                    if t.get('highway') and len(coords)>=2:
                        l=LineString(coords)
                        for side,sgn in [('left',1),('right',-1)]:
                            val=t.get('parking:'+side,t.get('parking:both',t.get('parking:lane:'+side,t.get('parking:lane:both',''))))
                            ori=t.get('parking:'+side+':orientation',t.get('parking:both:orientation',val))
                            if val not in ('lane','street_side','parallel') or ori!='parallel':continue
                            # Width and offset are modeled; clip to surveyed road zone and exclude core.
                            p=clear(l.buffer(sgn*5.1,single_sided=True).difference(l.buffer(sgn*2.85,single_sided=True)).intersection(self.road))
                            if p.area<8:continue
                            parks.append(p);osmcounts['parallel_sides']+=1
                            for d in range(3,int(l.length),6):
                                q=l.interpolate(d);dx,dy=direction(l,q);nx,ny=-dy*sgn,dx*sgn
                                a=(q.x+nx*2.85,q.y+ny*2.85);b=(q.x+nx*5.1,q.y+ny*5.1)
                                mark.append(LineString([a,b]).buffer(.045,cap_style=2).intersection(p))
                    if t.get('highway')=='crossing' and e.get('type')=='node' and t.get('crossing') not in ('unmarked','no','informal') and (t.get('crossing:markings') not in (None,'no') or t.get('crossing') in ('zebra','marked')):
                        q=Point(*tf.transform(e['lon'],e['lat']));l=vehicles[int(rt.nearest(q))]
                        if l.distance(q)>5:continue
                        dx,dy=direction(l,q);nx,ny=-dy,dx
                        for f in [-2.4,-1.6,-.8,0,.8,1.6,2.4]:
                            a=(q.x+nx*f-dx*1.35,q.y+ny*f-dy*1.35);b=(q.x+nx*f+dx*1.35,q.y+ny*f+dy*1.35)
                            mark.append(LineString([a,b]).buffer(.22,cap_style=2).intersection(self.road))
                        ramps.append(q.buffer(3.8));osmcounts['crossings']+=1
        self.buildings=indexed([g for _,g in layers['GBG']]);self.walk=indexed(walk);self.grass=indexed(grass);self.park=indexed(parks);self.mark=indexed(mark);self.ramps=indexed(ramps);self.entrances=indexed(entrances)
        self.report=dict(osm_attribution='© OpenStreetMap contributors, ODbL 1.0, https://www.openstreetmap.org/copyright',measured_parking_accesses=len(entrances),measured_walking_edge_strips=len(walk),measured_unpaved_edge_strips=len(grass),osm_status=status,**osmcounts)
    def zones(self,b):
        # Priority: parking > sidewalk > unpaved verge, all clipped to the actual road polygon.
        road=within(self.road_index,b)
        pa=cut(within(self.park,b),within(self.buildings,b))
        sw=cut(clip(within(self.walk,b),road),pa)
        gr=cut(cut(clip(within(self.grass,b),road),sw),pa)
        en=within(self.entrances,b)
        return cut(sw,en),cut(gr,en),pa
    def render(self,m,b,d,sw,gr,pa,deck,counts):
        water=clip(d.water,b)
        ramps=within(self.ramps,b.buffer(2))
        sidewalk=cut(sw,cut(water,deck))
        parking=cut(pa,water)
        def walkz(x,y):
            q=Point(x,y)
            return d.road_height(x,y)+.105*(min(1,ramps.distance(q)/.8) if not ramps.is_empty else 1)
        m.surface('street_pavers',sidewalk,walkz,True)
        m.surface('parking_pavers',parking,lambda x,y:d.road_height(x,y)+.012,True)
        # Exposed concrete edge, along the actual inferred sidewalk polygon boundary, excluding artificial tile cuts.
        for p in d.parts(sidewalk,'Polygon'):
            for r in [p.exterior,*p.interiors]:
                for a,c in zip(r.coords,list(r.coords)[1:]):
                    if b.boundary.distance(Point(a))<.001 and b.boundary.distance(Point(c))<.001:continue
                    m.quad('granite_curb',(*a,d.road_height(*a)),(*c,d.road_height(*c)),(*c,walkz(*c)),(*a,walkz(*a)))
        markings=cut(cut(cut(within(self.mark,b),sidewalk),gr),water)
        m.surface('street_marking',markings,lambda x,y:d.road_height(x,y)+.026,True)
        for name,g in [('sidewalk',sidewalk),('parking',parking),('marking',markings),('verge',gr)]:
            if not g.is_empty:counts['street_'+name+'_tiles']+=1
