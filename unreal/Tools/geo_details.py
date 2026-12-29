"""Measured GRB detail geometry and DHM surface estimates. No synthetic road links.
DHMV II DSM (2013-2015) is sampled robustly, not treated as contemporary roof/deck survey.
"""
import math,collections
import numpy as np
import rasterio
from shapely import contains_xy
from shapely.geometry import Point,LineString,box
from shapely.ops import unary_union
from shapely.strtree import STRtree
class SurfaceRaster:
    def __init__(self,path,terrain_path,bbox):
        with rasterio.open(path) as a,rasterio.open(terrain_path) as b:
            assert a.crs.to_epsg()==31370 and tuple(a.bounds)==bbox and a.res==(1.,1.)
            self.dsm=a.read(1);self.dtm=b.read(1);self.bbox=bbox
            self.valid=(self.dsm!=a.nodata)&np.isfinite(self.dsm);self.invalid=int((~self.valid).sum())
    def sample(self,x,y):
        i=int(np.clip(np.floor(x-self.bbox[0]),0,3799));j=int(np.clip(np.floor(self.bbox[3]-y),0,3799))
        return float(self.dsm[j,i]) if self.valid[j,i] else None
    def roof(self,p):
        x,y,X,Y=p.bounds;e,n=self.bbox[0],self.bbox[3]
        i,I=max(0,int(x-e)),min(3800,math.ceil(X-e));j,J=max(0,int(n-Y)),min(3800,math.ceil(n-y))
        if I<=i or J<=j:return None
        xx,yy=np.meshgrid(e+np.arange(i,I)+.5,n-np.arange(j,J)-.5)
        inside=contains_xy(p.buffer(-.35),xx,yy)&self.valid[j:J,i:I]
        h=(self.dsm[j:J,i:I]-self.dtm[j:J,i:I])[inside];h=h[(h>1.8)&(h<110)]
        if len(h)<max(3,np.count_nonzero(inside)*.45):return None
        return float(np.quantile(h,.35)),float(np.quantile(h,.85))
class Details:
    def __init__(self,layers,water,z,surface,parts):
        self.z=z;self.parts=parts;self.s=surface;self.water=water;self.water_edge=water.buffer(.8)
        road=unary_union([g for _,g in layers['WBN']]);self.road=road; roadbuffer=road.buffer(.35)
        from shapely import prepare
        prepare(road);prepare(roadbuffer);prepare(water)
        self.bridges=[];self.crossings=[];self.resolved=set();self.details=[];self.furniture=[]
        knw=[g for f,g in layers['KNW'] if f['properties'].get('LBLTYPE')=='overbrugging'];kt=STRtree(knw)
        roads=[g for _,g in layers['Wegsegment']];rt=STRtree(roads)
        # Each crossing evaluated from measured road geometry, GRB structure and independent DSM.
        for f,g in layers['Wegsegment']:
            if f['properties'].get('STATUS')!=4:continue
            for line in parts(g,'LineString'):
                for span in parts(line.intersection(water),'LineString'):
                    if span.length<3:continue
                    a,b=sorted([line.project(Point(span.coords[0])),line.project(Point(span.coords[-1]))])
                    aa,bb=max(0,a-10),min(line.length,b+10);axis=LineString([line.interpolate(d) for d in np.linspace(aa,bb,max(3,math.ceil(bb-aa)+1))])
                    hit=kt.query(span.buffer(.75),predicate='intersects')
                    covered=span.intersection(roadbuffer).length/max(span.length,.01)
                    obs=[surface.sample(p.x,p.y) for p in (axis.interpolate(d) for d in np.linspace(0,axis.length,max(3,math.ceil(axis.length)+1)))]
                    ds=np.linspace(0,axis.length,len(obs));pts=[axis.interpolate(d) for d in ds]
                    ground=np.array([z(p.x,p.y)+.07 for p in pts]);valid=np.array([v is not None for v in obs])
                    reason='unverified: no consistent measured deck';med=ground.copy()
                    if valid.sum()>=len(obs)*.8:
                        raw=np.array([v if v is not None else ground[i] for i,v in enumerate(obs)])
                        med=np.array([np.median(raw[max(0,i-2):i+3]) for i in range(len(raw))])
                        # Road surface evidence: a measured bridge footprint, or continuous low-relief road covering a short water crossing.
                        plausible=(np.max(med-ground)<15 and np.min(med-ground)>-2)
                        if plausible:
                            prof=np.maximum(ground,med+.04)
                            prof[0]=ground[0];prof[-1]=ground[-1]
                            # Smooth measured surface samples; DSM includes trees and railings.
                            baseline=np.linspace(ground[0],ground[-1],len(ds))
                            max_grade=max(.12,abs(ground[-1]-ground[0])/max(axis.length,.1)+.01)
                            for _ in range(3):
                                prof[1:-1]=(prof[:-2]+2*prof[1:-1]+prof[2:])*.25
                            for i in range(1,len(ds)):
                                delta=max_grade*(ds[i]-ds[i-1]);prof[i]=np.clip(prof[i],prof[i-1]-delta,prof[i-1]+delta)
                            prof[-1]=ground[-1]
                            for i in range(len(ds)-2,-1,-1):
                                delta=max_grade*(ds[i+1]-ds[i]);prof[i]=np.clip(prof[i],prof[i+1]-delta,prof[i+1]+delta)
                            prof[0]=ground[0]
                            # Limit grade for inferred culvert; for bridges retain measured profile and flag steep joins.
                            grade=float(np.max(np.abs(np.diff(prof))/np.maximum(np.diff(ds),.1)))
                            if grade<.30 or len(hit):
                                half=1.5 if 'wandel' in f['properties'].get('LBLMORF','') else 3.0
                                deck=axis.buffer(half,cap_style=2).intersection(roadbuffer.union(span.buffer(half,cap_style=2)))
                                if len(hit):
                                    measured=unary_union([knw[i] for i in hit])
                                    deck=deck.union(measured.intersection(axis.buffer(12,cap_style=2)))
                                    deck=deck.union(road.intersection(axis.buffer(half+2,cap_style=2)))
                                self.bridges.append((deck,axis,ds,prof));self.resolved.add(f['id'])
                                reason='GRB bridge + DSM profile' if len(hit) else 'modeled crossing along measured centerline with DSM profile; structure not surveyed'
                    if reason.startswith('unverified'):
                        # DSM is frequently a tree canopy, not deck elevation. Use the actual measured path
                        # and model a smooth bank-to-bank deck, explicitly low-confidence. No invented centerline.
                        from shapely.ops import nearest_points
                        endpoints=[pts[0],pts[-1]];levels=[]
                        for p in endpoints:
                            bank=nearest_points(p,water.boundary)[1] if water.covers(p) else p
                            levels.append(z(bank.x,bank.y)+.08)
                        # Avoid steep deck jumps. Retain the source-bank endpoints, report grade for inspection.
                        if len(ds)>1 and axis.length>.5:
                            prof=np.linspace(levels[0],levels[1],len(ds))
                            half=1.35 if 'wandel' in f['properties'].get('LBLMORF','') else 2.8
                            deck=axis.buffer(half,cap_style=2)
                            if len(hit):deck=deck.union(unary_union([knw[i] for i in hit]).intersection(axis.buffer(12,cap_style=2)))
                            self.bridges.append((deck,axis,ds,prof))
                            reason='modeled bank-to-bank crossing on measured centerline; exact deck unverified'
                    self.crossings.append(dict(max_surface_delta=round(float(np.max(med-ground)),2) if 'med' in locals() else None,id=f['id'],name=f['properties'].get('LSTRNM'),length=round(span.length,2),road_coverage=round(covered,3),bridge_features=len(hit),classification=reason,modeled_max_grade=round(float(np.max(np.abs(np.diff(prof))/np.maximum(np.diff(ds),.1))),3)))
        self.bridge_tree=STRtree([a[0] for a in self.bridges])
        # GRB centerlines include paths without WBN polygons. Use their real alignment with a modeled width.
        for f,g in layers['Wegsegment']:
            prop=f['properties']
            if prop.get('STATUS')!=4:continue
            pedestrian='wandel' in prop.get('LBLMORF','')
            half=1.15 if pedestrian else 2.8
            for line in parts(g,'LineString'):
                if not pedestrian and line.intersection(roadbuffer).length>line.length*.75:continue
                missing=line.buffer(half,cap_style=2).difference(roadbuffer).difference(water)
                if not missing.is_empty:self.details.append(('path',missing,line,.07))

        # Exact measured line locations; dimensions are explicit model estimates.
        for f,g in layers['WLI']:
            name=f['properties'].get('LBLTYPE','')
            for line in parts(g,'LineString'):
                if name in ('verhoogde boord- of kantsteen','niet-afgeboorde verhoging'):
                    self.details.append(('curb',line.buffer(.10,cap_style=2).difference(water),line,.12))
                elif name in ('muur, stootband','vangrail'):
                    self.details.append(('barrier',line.buffer(.10,cap_style=2).difference(water),line,.70 if name=='vangrail' else .50))
        for f,g in layers['WTI']:
            for line in parts(g,'LineString'):
                self.details.append(('bump',line.buffer(1.05,cap_style=2).intersection(road).difference(water),line,.105))
        self.details=[d for d in self.details if not d[1].is_empty]
        self.tree=STRtree([d[1] for d in self.details])
        for f,p in layers['WRI']:
            if p.geom_type=='Point' and roadbuffer.covers(p) and not water.covers(p):
                self.furniture.append(('manhole',p,f['properties'].get('LBLTYPE','')))
        for f,p in layers['WPI']:
            if p.geom_type=='Point' and not water.covers(p):
                self.furniture.append(('hydrant' if 'brandkraan' in f['properties'].get('LBLTYPE','') else 'post',p,f['properties'].get('LBLTYPE','')))
        for f,g in layers['WGA']:
            for p in parts(g,'Polygon'):self.furniture.append(('shelter',p,f['properties'].get('LBLTYPE','')))
        self.ft=STRtree([d[1] for d in self.furniture])
    def deck_height(self,k,x,y):
        deck,axis,ds,prof=self.bridges[k]
        return float(np.interp(axis.project(Point(x,y)),ds,prof))
    def road_height(self,x,y):
        p=Point(x,y)
        matches=self.bridge_tree.query(p,predicate='intersects')
        return max([self.z(x,y)+.065]+[self.deck_height(k,x,y) for k in matches])
    def render(self,m,b,counts):
        z=self.z
        # Decks are distinct solid structures with thickness. Avoid coincident decks
        # where several mapped centreline segments describe the same bridge.
        from street_realism import cut
        used=box(0,0,0,0)
        for k in sorted(self.bridge_tree.query(b,predicate='intersects')):
            deck,axis,ds,prof=self.bridges[k]
            section=cut(deck.intersection(b),used)
            if section.is_empty:continue
            used=used.union(section)
            h=lambda x,y:self.deck_height(k,x,y)
            m.surface('asphalt',cut(section,getattr(self,'tile_sidewalk',box(0,0,0,0))),h,True);counts['bridge_tile_sections']+=1
            # Only genuine edges (not tile cuts); guardrail along the water span,
            # never perpendicular to the road at an entrance.
            for poly in self.parts(deck,'Polygon'):
                for line in self.parts(LineString(poly.exterior.coords).intersection(b),'LineString'):
                    for a,c in zip(line.coords,list(line.coords)[1:]):
                        if math.dist(a,c)<.05:continue
                        if not section.buffer(.02).covers(Point((a[0]+c[0])/2,(a[1]+c[1])/2)):continue
                        m.quad('bridge_concrete',(*a,h(*a)-.65),(*c,h(*c)-.65),(*c,h(*c)),(*a,h(*a)))
                        m.quad('bridge_concrete',(*c,h(*c)-.65),(*a,h(*a)-.65),(*a,h(*a)),(*c,h(*c)))
                        q=Point((a[0]+c[0])/2,(a[1]+c[1])/2);t=axis.project(q)
                        if t<2 or t>axis.length-2 or not self.water_edge.covers(q):continue
                        p0=axis.interpolate(max(0,t-.5));p1=axis.interpolate(min(axis.length,t+.5))
                        tx,ty=p1.x-p0.x,p1.y-p0.y;vx,vy=c[0]-a[0],c[1]-a[1]
                        if abs(tx*vx+ty*vy)<.65*max(.001,math.hypot(tx,ty)*math.hypot(vx,vy)):continue
                        for level in (.48,1.05):
                            m.quad('bridge_guardrail',(*a,h(*a)+level-.055),(*c,h(*c)+level-.055),(*c,h(*c)+level),(*a,h(*a)+level))
                            m.quad('bridge_guardrail',(*c,h(*c)+level-.055),(*a,h(*a)+level-.055),(*a,h(*a)+level),(*c,h(*c)+level))
                        for i in range(max(1,math.ceil(math.dist(a,c)/2.2))):
                            f=i/max(1,math.ceil(math.dist(a,c)/2.2));x=a[0]+f*vx;y=a[1]+f*vy
                            m.box('bridge_guardrail',x,y,h(x,y),.085,.085,1.05)
                        counts['bridge_rail_edges']+=1
        for k in self.tree.query(b,predicate='intersects'):
            typ,g,line,h=self.details[k];p=g.intersection(b)
            if p.is_empty:continue
            if typ=='barrier':
                for poly in self.parts(p,'Polygon'):
                    for a,c in zip(poly.exterior.coords,list(poly.exterior.coords)[1:]):
                        m.quad('barrier',(*a,z(*a)+.06),(*c,z(*c)+.06),(*c,z(*c)+h),(*a,z(*a)+h))
                m.surface('barrier',p,lambda x,y:z(x,y)+h,True)
            else:
                # Subdivide short bumps and curbs with line-centered bands, avoiding invisible barriers.
                if typ=='curb':
                    ramp=getattr(self,'tile_ramps',box(0,0,0,0));p=cut(p,ramp)
                    # Measured 20cm-wide stone, 10.5cm above road. Approaches remain mountable.
                    for poly in self.parts(p,'Polygon'):
                        for a,c in zip(poly.exterior.coords,list(poly.exterior.coords)[1:]):
                            m.quad('granite_curb',(*a,self.road_height(*a)),(*c,self.road_height(*c)),(*c,self.road_height(*c)+.105),(*a,self.road_height(*a)+.105))
                    m.surface('granite_curb',p,lambda x,y:self.road_height(x,y)+.105,True)
                elif typ=='path':m.surface('gravel',p,lambda x,y:z(x,y)+.07,True)
                else:
                    for frac in (.33,.66,1.):
                        width=(.18 if typ=='curb' else 1.05)*frac
                        inner=line.buffer(width,cap_style=2).intersection(p)
                        outer=inner.difference(line.buffer(width-(.18 if typ=='curb' else 1.05)*.33,cap_style=2)) if frac>.33 else inner
                        m.surface('paving' if typ=='curb' else 'asphalt',outer,lambda x,y:z(x,y)+.075+h*(1-min(1,line.distance(Point(x,y))/(.18 if typ=='curb' else 1.05))),True)
            counts[typ+'_tile_sections']+=1
        for k in self.ft.query(b,predicate='intersects'):
            typ,p,label=self.furniture[k];c=p.representative_point()
            if not (b.bounds[0]<=c.x<b.bounds[2] and b.bounds[1]<=c.y<b.bounds[3]):continue
            x,y=c.x,c.y;level=self.road_height(x,y)
            if typ=='manhole':
                if 'cirkel' in label:m.surface('rail',c.buffer(.32,quad_segs=8),lambda a,b:level+.018)
                else:m.surface('rail',box(x-.3,y-.3,x+.3,y+.3),lambda a,b:level+.018)
            elif typ in ('post','hydrant'):
                # Original rounded bollards / hydrants on measured positions.
                radius=.075 if typ=='post' else .115
                high=.88 if typ=='post' else .48
                base=level
                mat='bridge_guardrail' if typ=='post' else 'barrier'
                ring=[(x+radius*math.cos(i*math.tau/10),y+radius*math.sin(i*math.tau/10)) for i in range(10)]
                for a,c1 in zip(ring,ring[1:]+ring[:1]):
                    m.quad(mat,(*a,base),(*c1,base),(*c1,base+high),(*a,base+high))
                    m.tri(mat,(*a,base+high),(*c1,base+high),(x,y,base+high+.025))
                if typ=='hydrant':m.box('brick',x,y,base+.25,.32,.13,.12)
            else:
                for a,c1 in list(zip(list(p.exterior.coords),list(p.exterior.coords)[1:]))[::max(1,len(p.exterior.coords)//4)] if p.geom_type=='Polygon' else []:m.box('barrier',a[0],a[1],z(*a),.12,.12,2.4)
                m.surface('roof',p,lambda a,b:z(a,b)+2.4)
            counts[typ]+=1
